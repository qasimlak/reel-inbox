"""Web addresses the PC page and the phone app use."""
import contextlib
import html
import secrets
import shutil
from pathlib import Path
from urllib.parse import quote, urlencode

import qrcode
import qrcode.image.svg
from starlette.applications import Starlette
from starlette.concurrency import run_in_threadpool
from starlette.exceptions import HTTPException
from starlette.middleware import Middleware
from starlette.requests import Request
from starlette.responses import FileResponse, HTMLResponse, JSONResponse, PlainTextResponse
from starlette.routing import Mount, Route
from starlette.staticfiles import StaticFiles

from .. import config, notes, store
from ..pipeline import Worker, write_summary
from ..reading.media import IMAGE_TYPES, VIDEO_TYPES
from ..sources import Link
from ..sources.instagram import find_links
from ..sources.instagram_export import import_export
from .access import COOKIE, Access, token_matches
from .discovery import lan_address

WEB = Path(__file__).parent / "web"
PHONE_APP = Path(__file__).resolve().parents[3] / "phone-app" / "ReelInbox.apk"
MAX_UPLOAD = 300 * 1024 * 1024


def problem(message: str, status: int = 400) -> JSONResponse:
    return JSONResponse({"error": message}, status)


def shown(reel: dict) -> dict:
    return reel | {"title": notes.title_of(reel)}


def home(request: Request):
    return FileResponse(WEB / "index.html")


def list_reels(request: Request):
    ask = request.query_params
    done = {"1": True, "0": False}.get(ask.get("done", ""))
    reels = store.search(
        ask.get("q", ""), ask.get("status", ""), ask.get("source", ""), done,
        prepared=ask.get("prepared") == "1",
        limit=min(int(ask.get("limit") or 50), 200), offset=int(ask.get("offset") or 0),
    )
    return JSONResponse({"reels": [shown(reel) for reel in reels], "counts": store.counts()})


async def add_reels(request: Request):
    """{"text": anything containing reel links, "note": why it was saved}"""
    try:
        body = await request.json()
        text, note = str(body["text"]), str(body.get("note") or "")[:2000]
    except (ValueError, KeyError, TypeError, AttributeError):
        return problem("Send the reel link as text.")
    links = find_links(text)[:20]
    if not links:
        return problem("No Instagram reel link found in that text.")
    added = [store.add(link, "shared", note)[0] for link in links]
    return JSONResponse({"added": [shown(reel) for reel in added]}, 201)


async def share(request: Request):
    """The iPhone shortcut. It shows our answer as a notification, so every answer is a sentence."""
    try:
        if "json" in request.headers.get("content-type", ""):
            body = await request.json()
        else:
            body = dict(await request.form(max_files=0))
        text, note = str(body.get("text") or ""), str(body.get("note") or "")[:2000]
    except (ValueError, AttributeError, HTTPException):
        return PlainTextResponse("The shortcut sent something unexpected. Check its steps.", 400)
    links = find_links(text)[:20]
    if not links:
        return PlainTextResponse("No reel link arrived. Share a reel from Instagram.", 400)
    for link in links:
        store.add(link, "shared", note)
    return PlainTextResponse("Saved. Your PC is preparing it.")


async def upload(request: Request):
    async with request.form(max_files=1) as form:
        file = form.get("file")
        if file is None or not getattr(file, "filename", ""):
            return problem("Choose a video or a picture.")
        kind = Path(file.filename).suffix.lower()
        if kind not in VIDEO_TYPES | IMAGE_TYPES:
            return problem("This kind of file is not supported. Use a video or a picture.")
        if (file.size or 0) > MAX_UPLOAD:
            return problem("This file is too large (limit 300 MB).", 413)
        code = f"file_{secrets.token_hex(5)}"
        folder = config.reels_dir() / code
        folder.mkdir()
        with (folder / f"original{kind}").open("wb") as target:
            await run_in_threadpool(shutil.copyfileobj, file.file, target)
        reel, _ = store.add(Link(code, ""), "uploaded", str(form.get("note") or "")[:2000])
        store.update(code, caption=f"Added by hand: {file.filename}")
    return JSONResponse({"added": [shown(store.get(reel["code"]))]}, 201)


def _reel_or_none(request: Request) -> dict | None:
    code = request.path_params["code"]
    return store.get(code) if store.valid_code(code) else None


async def change_reel(request: Request):
    reel = _reel_or_none(request)
    if not reel:
        return problem("This reel is not in the inbox.", 404)
    try:
        body = await request.json()
        changes = {}
        if "note" in body:
            changes["note"] = str(body["note"])[:2000].strip()
        if "done" in body:
            changes["done"] = int(bool(body["done"]))
    except (ValueError, TypeError):
        return problem("That change was not understood.")
    if changes:
        store.update(reel["code"], **changes)
        reel = store.get(reel["code"])
        if reel["status"] == "ready":
            notes.write(reel)
    return JSONResponse(shown(reel))


def prepare_reel(request: Request):
    reel = _reel_or_none(request)
    if not reel:
        return problem("This reel is not in the inbox.", 404)
    if reel["status"] in ("waiting", "failed"):
        store.update(reel["code"], status="queued", error="")
    elif reel["status"] == "ready" and not reel["stage"]:
        write_summary(reel["code"])
        notes.write(store.get(reel["code"]))
    return JSONResponse(shown(store.get(reel["code"])))


def delete_reel(request: Request):
    reel = _reel_or_none(request)
    if reel:
        store.delete(reel["code"])
        notes.remove(reel["code"])
    return JSONResponse({"deleted": bool(reel)})


def picture(request: Request):
    reel = _reel_or_none(request)
    name = request.path_params["name"]
    if not reel or name not in {frame["file"] for frame in reel["frames"]}:
        return problem("No such picture.", 404)
    return FileResponse(config.reels_dir() / reel["code"] / name)


async def import_file(request: Request):
    async with request.form(max_files=1) as form:
        file = form.get("file")
        if file is None or not getattr(file, "filename", ""):
            return problem("Choose the file Instagram gave you.")
        try:
            result = await run_in_threadpool(import_export, file.filename, file.file)
        except ValueError as error:
            return problem(str(error))
    return JSONResponse(result)


def read_settings(request: Request):
    return JSONResponse({k: v for k, v in config.load().items() if k != "token"})


async def write_settings(request: Request):
    try:
        config.update(await request.json())
    except (ValueError, AttributeError) as error:
        return problem(str(error))
    return read_settings(request)


def pairing(request: Request):
    settings = config.load()
    address = f"http://{lan_address()}:{settings['port']}"
    link = f"{address}/pair?token={quote(settings['token'])}"
    image = qrcode.make(link, image_factory=qrcode.image.svg.SvgPathImage, border=2)
    return JSONResponse({
        "address": address, "link": link, "code": image.to_string(encoding="unicode"),
        "phone_app": PHONE_APP.exists(),
    })


def pair(request: Request):
    """Opened on the phone by scanning the code."""
    token = request.query_params.get("token", "")
    if not token_matches(token):
        return PlainTextResponse("This code is no longer valid. Scan the one on your PC again.", 401)
    address = f"http://{request.url.hostname}:{config.load()['port']}"
    device = request.headers.get("user-agent", "")
    iphone, android = "iPhone" in device or "iPad" in device, "Android" in device
    page = (WEB / "connected.html").read_text(encoding="utf-8")
    for name, value in {
        "app_link": "reelinbox://pair?" + urlencode({"address": address, "token": token}),
        "share_address": f"{address}/share?token={quote(token)}",
        "inbox_link": f"/inbox?token={quote(token)}",
        "no_android": "hidden" if iphone or not PHONE_APP.exists() else "",
        "no_iphone": "hidden" if android else "",
    }.items():
        page = page.replace("{" + name + "}", html.escape(value))
    return _remember(HTMLResponse(page), token)


def inbox(request: Request):
    """The inbox at an address that connects itself. iPhone home screen apps do not share
    Safari's cookies, so an icon made from the plain page would open disconnected."""
    token = request.query_params.get("token", "")
    if not token_matches(token):
        return PlainTextResponse("This code is no longer valid. Scan the one on your PC again.", 401)
    return _remember(home(request), token)


def _remember(response, token: str):
    response.set_cookie(COOKIE, token, max_age=365 * 86400, httponly=True, samesite="strict")
    return response


def phone_app(request: Request):
    if not PHONE_APP.exists():
        return PlainTextResponse("The phone app has not been built yet.", 404)
    return FileResponse(PHONE_APP, media_type="application/vnd.android.package-archive")


def hello(request: Request):
    return JSONResponse({"app": "reel-inbox"})


def create_app(background: bool = True) -> Starlette:
    @contextlib.asynccontextmanager
    async def lifespan(app):
        worker = Worker() if background else None
        if worker:
            worker.start()
        yield
        if worker:
            worker.stop()

    return Starlette(
        lifespan=lifespan,
        middleware=[Middleware(Access)],
        routes=[
            Route("/", home),
            Route("/pair", pair),
            Route("/inbox", inbox),
            Route("/share", share, methods=["POST"]),
            Route("/app.apk", phone_app),
            Route("/api/hello", hello),
            Route("/api/reels", list_reels, methods=["GET"]),
            Route("/api/reels", add_reels, methods=["POST"]),
            Route("/api/upload", upload, methods=["POST"]),
            Route("/api/reels/{code}", change_reel, methods=["PATCH"]),
            Route("/api/reels/{code}", delete_reel, methods=["DELETE"]),
            Route("/api/reels/{code}/prepare", prepare_reel, methods=["POST"]),
            Route("/api/reels/{code}/pictures/{name}", picture),
            Route("/api/import", import_file, methods=["POST"]),
            Route("/api/settings", read_settings, methods=["GET"]),
            Route("/api/settings", write_settings, methods=["PATCH"]),
            Route("/api/pairing", pairing),
            Mount("/web", StaticFiles(directory=WEB)),
        ],
    )
