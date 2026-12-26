import asyncio
import io
import json

import pytest
from mcp.server.mcpserver.exceptions import ToolError
from PIL import Image
from starlette.testclient import TestClient

from reel_inbox import config, connector, store
from reel_inbox.server import discovery
from reel_inbox.server.app import create_app

REEL = "https://www.instagram.com/reel/DC_zpM2A1vW/?igsh=x"
OURS = {"X-Reel-Inbox": "1"}


@pytest.fixture
def pc():
    return TestClient(create_app(background=False), base_url="http://localhost:8787",
                      client=("127.0.0.1", 5000))


@pytest.fixture
def phone():
    return TestClient(create_app(background=False), base_url="http://192.168.1.10:8787",
                      client=("192.168.1.77", 5000))


def bearer():
    return {"Authorization": f"Bearer {config.load()['token']}"}


def test_phone_needs_the_secret(phone):
    for path in ("/", "/api/reels", "/web/app.js", "/api/hello"):
        assert phone.get(path).status_code == 401
        assert phone.get(path, headers={"Authorization": "Bearer wrong"}).status_code == 401
        assert phone.get(path, headers=bearer()).status_code == 200


def test_phone_shares_a_reel(phone):
    sent = {"text": f"Watch this {REEL}", "note": "build it"}
    assert phone.post("/api/reels", json=sent).status_code == 401
    answer = phone.post("/api/reels", json=sent, headers=bearer())
    assert answer.status_code == 201
    assert answer.json()["added"][0]["code"] == "DC_zpM2A1vW"
    assert phone.post("/api/reels", json={"text": "hi"}, headers=bearer()).status_code == 400
    assert phone.post("/api/reels", content="[]", headers=bearer()).status_code == 400


def test_phone_never_reaches_settings(phone):
    for path in ("/api/settings", "/api/pairing", "/api/import"):
        assert phone.get(path, headers=bearer()).status_code == 403


def test_scanning_the_code_connects_a_phone_browser(phone):
    assert phone.get("/pair?token=wrong", follow_redirects=False).status_code == 401
    phone.get("/pair", params={"token": config.load()["token"]})
    assert phone.get("/api/reels").status_code == 200
    # The cookie alone must not be enough to change things from another website.
    assert phone.post("/api/reels", json={"text": REEL}).status_code == 403
    assert phone.post("/api/reels", json={"text": REEL}, headers=OURS).status_code == 201


def test_iphone_shortcut(phone):
    address = f"/share?token={config.load()['token']}"
    sent = phone.post(address, json={"text": REEL, "note": "build it"})
    assert (sent.status_code, sent.text) == (200, "Saved. Your PC is preparing it.")
    assert store.get("DC_zpM2A1vW")["note"] == "build it"
    assert phone.post(address, data={"text": REEL.replace("DC_", "DD_")}).status_code == 200
    assert store.get("DD_zpM2A1vW")["status"] == "queued"
    for nothing in ({}, {"text": None}, {"text": "hello"}, []):
        assert phone.post(address, json=nothing).status_code == 400
    assert phone.post(address, content="{", headers={"Content-Type": "application/json"}).status_code == 400


def test_share_address_always_needs_the_secret(phone, pc):
    for visitor in (phone, pc):
        for address in ("/share", "/share?token=wrong"):
            assert visitor.post(address, json={"text": REEL}).status_code == 401
    assert store.search() == []


def test_home_screen_address_connects_itself(phone):
    assert phone.get("/inbox?token=wrong").status_code == 401
    assert phone.get("/api/reels").status_code == 401
    assert "Reel Inbox" in phone.get("/inbox", params={"token": config.load()["token"]}).text
    assert phone.get("/api/reels").status_code == 200


def test_setup_page_fits_the_phone(phone):
    def page(device):
        return phone.get("/pair", params={"token": config.load()["token"]},
                         headers={"User-Agent": device}).text

    iphone, android = page("Mozilla/5.0 (iPhone; CPU iPhone OS 19_0)"), page("Mozilla/5.0 (Linux; Android 17)")
    assert f"http://192.168.1.10:8787/share?token={config.load()['token']}" in iphone
    assert "<section hidden>\n    <h2>Android" in iphone
    assert "<section hidden>\n    <h2>iPhone" in android
    assert "{" not in iphone + android


def test_other_websites_cannot_use_the_pc_page(pc):
    assert pc.post("/api/reels", json={"text": REEL}).status_code == 403
    assert pc.get("/api/reels", headers={"Host": "evil.example"}).status_code == 401
    assert pc.get("/").headers["content-security-policy"].startswith("default-src 'self'")


def test_pc_manages_reels(pc, ready_reel):
    assert pc.get("/api/reels?done=0&prepared=1").json()["reels"][0]["title"] == "QR codes"
    changed = pc.patch("/api/reels/ABC12345", json={"done": True, "note": "later"}, headers=OURS)
    assert (changed.json()["done"], changed.json()["note"]) == (True, "later")
    assert pc.delete("/api/reels/ABC12345", headers=OURS).json() == {"deleted": True}
    assert pc.patch("/api/reels/ABC12345", json={}, headers=OURS).status_code == 404


def test_settings_hide_the_secret(pc):
    assert "token" not in pc.get("/api/settings").json()
    assert pc.patch("/api/settings", json={"auto_summary": False}, headers=OURS).json()["auto_summary"] is False
    assert pc.patch("/api/settings", json={"token": "x"}, headers=OURS).status_code == 400
    assert "<svg" in pc.get("/api/pairing").json()["code"]


def test_upload_and_pictures(pc):
    file = io.BytesIO()
    Image.new("RGB", (20, 20)).save(file, "PNG")
    good = pc.post("/api/upload", files={"file": ("shot.png", file.getvalue())}, headers=OURS)
    code = good.json()["added"][0]["code"]
    assert (config.reels_dir() / code / "original.png").exists()
    assert pc.get(f"/api/reels/{code}/pictures/original.png").status_code == 404
    assert pc.post("/api/upload", files={"file": ("x.exe", b"MZ")}, headers=OURS).status_code == 400


def test_discovery_proves_itself_only_for_a_real_question():
    question = json.dumps({"find": "reel-inbox", "nonce": "n" * 32}).encode()
    reply = json.loads(discovery.answer(question))
    assert reply == {"port": 8787, "proof": discovery.proof(config.load()["token"], "n" * 32)}
    assert config.load()["token"] not in str(reply)
    for junk in (b"", b"\xff", b"[]", b'{"find": "reel-inbox", "nonce": "x"}', b'{"nonce": 5}'):
        assert discovery.answer(junk) is None


def call(name, **arguments):
    result = asyncio.run(connector.server.call_tool(name, arguments))
    return getattr(result, "content", result)


def test_claude_reads_and_finishes_a_reel(ready_reel):
    folder = config.reels_dir() / "ABC12345"
    folder.mkdir()
    Image.new("RGB", (8, 8)).save(folder / "frame_01.jpg")
    store.update("ABC12345", frames=[{"file": "frame_01.jpg", "time": 1}])
    assert "ABC12345 | QR codes" in call("list_reels")[0].text
    parts = call("get_reel", code="https://www.instagram.com/reel/ABC12345/")
    assert [part.type for part in parts] == ["text", "text", "image"]
    assert "Saved because: build it" in parts[0].text
    call("save_summary", code="ABC12345", title="QR", summary="Steps", category="coding")
    call("finish_reel", code="ABC12345")
    reel = store.get("ABC12345")
    assert (reel["title"], reel["summary"], reel["done"]) == ("QR", "Steps", True)
    assert call("list_reels")[0].text == "No reels match."


def test_claude_adds_and_wakes_reels():
    assert "Added" in call("add_reel", link=REEL)[0].text
    store.update("DC_zpM2A1vW", status="waiting")
    assert "being prepared" in call("get_reel", code="DC_zpM2A1vW")[0].text
    assert store.get("DC_zpM2A1vW")["status"] == "queued"


def test_claude_is_told_what_went_wrong():
    with pytest.raises(ToolError, match="Use list_reels"):
        call("get_reel", code="nope")
    with pytest.raises(ToolError, match="not an Instagram reel link"):
        call("add_reel", link="https://example.com")
