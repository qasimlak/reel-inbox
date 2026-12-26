import pytest

from reel_inbox import config, notes, pipeline, store
from reel_inbox.sources import Download, Link, ReelError

LINK = Link("ABC12345", "https://www.instagram.com/reel/ABC12345/")


def test_sharing_again_reopens_and_keeps_both_notes(ready_reel):
    store.update("ABC12345", done=1)
    reel, created = store.add(LINK, "shared", "use it at work")
    assert not created
    assert reel["note"] == "build it\nuse it at work"
    assert (reel["done"], reel["status"]) == (False, "ready")


def test_sharing_an_imported_reel_prepares_it():
    store.add(LINK, "liked", status="waiting")
    assert store.add(LINK, "shared")[0]["status"] == "queued"


def test_import_never_overrides_what_you_shared(ready_reel):
    reel, created = store.add(LINK, "liked", when=1.0, status="waiting")
    assert not created and reel == ready_reel


def test_your_own_shares_go_first():
    store.add(Link("LIKED001", ""), "liked", when=9e9)
    store.add(LINK, "shared", when=1.0)
    assert [store.claim_next()["code"], store.claim_next()["code"]] == ["ABC12345", "LIKED001"]
    assert store.claim_next() is None
    store.requeue_interrupted()
    assert store.counts()["queued"] == 2


def test_search_treats_wildcards_as_text(ready_reel):
    assert store.search("qrcode maker")
    assert not store.search("%")
    assert not store.search("nothing")


@pytest.mark.parametrize("code", ["../data", "a/b", "", "a" * 99])
def test_delete_refuses_strange_codes(code):
    with pytest.raises(ValueError):
        store.delete(code)


def test_settings_are_checked(tmp_path):
    with pytest.raises(ValueError):
        config.update({"token": "guess"})
    with pytest.raises(ValueError):
        config.update({"auto_summary": "yes"})
    with pytest.raises(ValueError):
        config.update({"notes_folder": str(tmp_path / "missing")})
    first = config.load()["token"]
    assert len(first) > 20 and config.load()["token"] == first


def test_note_follows_the_title_and_goes_with_the_reel(tmp_path, ready_reel):
    config.update({"notes_folder": str(tmp_path)})
    notes.write(ready_reel)
    store.update("ABC12345", title='Make: a "QR" code?', summary="Four lines of Python.")
    notes.write(store.get("ABC12345"))
    (path,) = tmp_path.glob("*.txt")
    assert path.name.endswith("Make a QR code (ABC12345).txt")
    text = path.read_text(encoding="utf-8")
    assert "Four lines of Python." in text and "pip install qrcode" in text
    notes.remove("ABC12345")
    assert not list(tmp_path.glob("*.txt"))


def test_prepare_saves_everything_and_keeps_no_video(tmp_path, monkeypatch):
    config.update({"auto_summary": False, "notes_folder": str(tmp_path)})
    seen = []

    def download(url, folder):
        seen.append(folder)
        (folder / "video.mp4").write_bytes(b"x")
        return Download(folder / "video.mp4", folder / "video.mp4", "maker", "A caption")

    monkeypatch.setattr(pipeline.instagram, "download", download)
    monkeypatch.setattr(pipeline.media, "key_frames",
                        lambda video, folder: ([{"file": "frame_01.jpg", "time": 1}], 12.0))
    monkeypatch.setattr(pipeline.media, "transcribe", lambda audio: ("[0:00] hello", "en"))
    store.add(LINK, "shared")
    pipeline.prepare(store.claim_next())
    reel = store.get("ABC12345")
    assert (reel["status"], reel["stage"], reel["author"]) == ("ready", "", "maker")
    assert reel["transcript"] == "[0:00] hello"
    assert not seen[0].exists()
    assert len(list(tmp_path.glob("*(ABC12345).txt"))) == 1


@pytest.mark.parametrize("error, message", [
    (ReelError("This is private."), "This is private."),
    (RuntimeError("C:/secret/path"), "Something went wrong. Try again."),
])
def test_failures_are_shown_in_plain_words(monkeypatch, error, message):
    def fail(url, folder):
        raise error

    monkeypatch.setattr(pipeline.instagram, "download", fail)
    store.add(LINK, "shared")
    pipeline.prepare(store.claim_next())
    assert (store.get("ABC12345")["status"], store.get("ABC12345")["error"]) == ("failed", message)
