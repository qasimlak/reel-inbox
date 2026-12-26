import io
import json
import os
import time
import zipfile

import pytest

from reel_inbox import config, pipeline, store
from reel_inbox.sources.instagram import _explain, find_links
from reel_inbox.sources.instagram_export import import_export

REEL = "https://www.instagram.com/reel/DC_zpM2A1vW/"


@pytest.mark.parametrize("text, code, url", [
    ("Look! https://www.instagram.com/reel/DC_zpM2A1vW/?igsh=abc123== wow", "DC_zpM2A1vW", REEL),
    ("https://instagram.com/reels/DC_zpM2A1vW", "DC_zpM2A1vW", REEL),
    ("https://www.instagram.com/some.maker/reel/DC_zpM2A1vW/", "DC_zpM2A1vW", REEL),
    ("https://www.instagram.com/p/DC_zpM2A1vW/", "DC_zpM2A1vW", "https://www.instagram.com/p/DC_zpM2A1vW/"),
    ("https://www.instagram.com/share/reel/BAx12_-z", "share_BAx12_-z",
     "https://www.instagram.com/share/reel/BAx12_-z/"),
    ("https://www.instagram.com/share/BAx12_-z", "share_BAx12_-z",
     "https://www.instagram.com/share/BAx12_-z/"),
])
def test_finds_links(text, code, url):
    (link,) = find_links(text)
    assert (link.code, link.url) == (code, url)


@pytest.mark.parametrize("text", [
    "", "no link", "https://www.instagram.com/realpython/",
    "https://evil.example/www.instagram.com/reel/DC_zpM2A1vW/",
    "https://instagram.com.evil.example/reel/DC_zpM2A1vW/",
])
def test_ignores_everything_else(text):
    assert find_links(text) == []


def test_same_link_twice_is_one():
    assert len(find_links(f"{REEL} and {REEL}?igsh=1")) == 1


def reel(code):
    return f"https://www.instagram.com/reel/{code}/"


LIKED = {"likes_media_likes": [
    {"title": "a", "string_list_data": [{"href": reel("LIKED001"), "value": "x", "timestamp": 1700000100}]},
    {"title": "b", "string_list_data": [{"href": reel("LIKED002"), "value": "x", "timestamp": 1700000300}]},
]}
SAVED = {"saved_saved_media": [
    {"title": "a", "string_map_data": {"Saved on": {"href": reel("SAVED001"), "timestamp": 1700000200}}},
]}
NEWER = [{"timestamp": 1700000400, "media": [], "label_values": [
    {"label": "URL", "value": reel("SAVED002"), "href": reel("SAVED002")}]}]


def archive(files):
    file = io.BytesIO()
    with zipfile.ZipFile(file, "w") as target:
        for name, content in files.items():
            target.writestr(name, content if isinstance(content, str) else json.dumps(content))
    file.seek(0)
    return file


def test_imports_every_known_layout_newest_first():
    config.update({"import_prepare_limit": 2})
    result = import_export("instagram.zip", archive({
        "your_instagram_activity/likes/liked_posts.json": LIKED,
        "your_instagram_activity/saved/saved_posts.json": SAVED,
        "your_instagram_activity/saved/saved_collections.json": NEWER,
        "messages/inbox/message_1.json": {"text": reel("PRIVATE1")},
    }))
    assert result == {"found": 4, "new": 4, "preparing": 2}
    assert [(r["code"], r["source"], r["status"]) for r in store.search()] == [
        ("SAVED002", "saved", "queued"), ("LIKED002", "liked", "queued"),
        ("SAVED001", "saved", "waiting"), ("LIKED001", "liked", "waiting"),
    ]
    assert store.get("PRIVATE1") is None


def test_importing_again_only_adds_what_is_new():
    file = lambda: archive({"liked_posts.json": LIKED})
    import_export("a.zip", file())
    assert import_export("a.zip", file()) == {"found": 2, "new": 0, "preparing": 0}


def test_html_export():
    page = f'<div><a target="_blank" href="{reel("LIKED001")}">x</a></div>'.encode()
    assert import_export("liked_posts.html", io.BytesIO(page))["new"] == 1


@pytest.mark.parametrize("name, content", [
    ("holiday.zip", b"not a zip"), ("liked_posts.json", b"{broken"), ("other.json", b"{}"),
])
def test_wrong_files_give_a_plain_message(name, content):
    with pytest.raises(ValueError, match="export"):
        import_export(name, io.BytesIO(content))


def test_watched_folder_is_imported_once(tmp_path):
    folder = tmp_path / "drive" / "meta-export"
    folder.mkdir(parents=True)
    config.update({"exports_folder": str(folder.parent)})
    path = folder / "liked_posts.json"
    path.write_text(json.dumps(LIKED))
    pipeline.scan_exports()
    assert store.search() == []  # may still be arriving
    old = time.time() - 60
    os.utime(path, (old, old))
    pipeline.scan_exports()
    assert len(store.search()) == 2
    store.delete("LIKED001")
    pipeline.scan_exports()
    assert store.get("LIKED001") is None


def test_download_problems_are_explained():
    assert "logged-in" in _explain("ERROR: Instagram sent an empty media response")
    assert "photo post" in _explain("ERROR: There is no video in this post")
