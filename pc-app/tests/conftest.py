import pytest

from reel_inbox import store
from reel_inbox.sources import Link


@pytest.fixture(autouse=True)
def private_data(tmp_path, monkeypatch):
    """Every test gets its own empty inbox; the real one is never touched."""
    monkeypatch.setenv("REEL_INBOX_DATA", str(tmp_path / "data"))


@pytest.fixture
def ready_reel():
    store.add(Link("ABC12345", "https://www.instagram.com/reel/ABC12345/"), "shared", "build it")
    store.update("ABC12345", status="ready", author="maker", caption="QR codes\n#python",
                 transcript="[0:00] pip install qrcode")
    return store.get("ABC12345")
