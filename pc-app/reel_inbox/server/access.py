"""Who may use the server.

- This PC's own browser: everything.
- Other devices on the network: only with the secret from the pairing code, and never the
  settings, imports or pairing pages.
"""
import hmac
from urllib.parse import urlsplit

from starlette.requests import Request
from starlette.responses import JSONResponse, PlainTextResponse

from .. import config

COOKIE = "reel_inbox"
# A web page on another site cannot add this header, so it cannot act on your behalf.
HEADER = "x-reel-inbox"
PC_ONLY = ("/api/settings", "/api/pairing", "/api/import")
# These check the secret themselves, or hold nothing private.
OPEN = ("/pair", "/inbox", "/app.apk", "/web/style.css", "/web/icon-180.png")

SECURITY_HEADERS = {
    "Content-Security-Policy": "default-src 'self'; img-src 'self' data:; frame-ancestors 'none'",
    "X-Content-Type-Options": "nosniff",
    "Referrer-Policy": "no-referrer",
}


def is_this_pc(request: Request) -> bool:
    # The Host check stops other websites from reaching us through a disguised address.
    name = urlsplit(f"//{request.headers.get('host', '')}").hostname
    return (
        request.client is not None
        and request.client.host in ("127.0.0.1", "::1")
        and name in ("127.0.0.1", "localhost")
    )


def token_matches(given: str) -> bool:
    return hmac.compare_digest(given.encode(), config.load()["token"].encode())


def refusal(request: Request):
    """A response saying no, or None when the request is fine."""
    path = request.url.path
    bearer = request.headers.get("authorization", "").removeprefix("Bearer ").strip()
    if path == "/share":
        # iPhone Shortcuts are easiest to set up with one address that holds everything.
        if token_matches(bearer or request.query_params.get("token", "")):
            return None
        return PlainTextResponse("Not connected. Copy the address from your PC's code again.", 401)
    if not is_this_pc(request):
        if path in OPEN:
            return None
        if any(path == p or path.startswith(p + "/") for p in PC_ONLY):
            return JSONResponse({"error": "Only available on the PC itself."}, 403)
        if not token_matches(bearer or request.cookies.get(COOKIE, "")):
            return PlainTextResponse(
                "This phone is not connected yet. On your PC, open Reel Inbox, choose"
                " Settings, then scan the code under Connect a phone.", 401,
            )
    if request.method not in ("GET", "HEAD") and not bearer and HEADER not in request.headers:
        return JSONResponse({"error": "Request refused."}, 403)
    return None


class Access:
    def __init__(self, app) -> None:
        self.app = app

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            return await self.app(scope, receive, send)
        refused = refusal(Request(scope))

        async def send_with_headers(message):
            if message["type"] == "http.response.start":
                message["headers"] = [*message["headers"]] + [
                    (name.lower().encode(), value.encode())
                    for name, value in SECURITY_HEADERS.items()
                ]
            await send(message)

        await (refused or self.app)(scope, receive, send_with_headers)
