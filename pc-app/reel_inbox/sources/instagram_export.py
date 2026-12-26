"""Reads Instagram's own "Export your information" files for saved and liked posts.

Instagram has changed the layout of these files several times, so this looks for post links
and the timestamp nearest to them instead of relying on one exact layout.
"""
import html
import json
import re
import zipfile
from pathlib import Path, PurePosixPath
from typing import BinaryIO

from .. import config, store
from .instagram import find_links

MAX_FILE = 200 * 1024 * 1024


def _source_for(name: str) -> str | None:
    stem = PurePosixPath(name.replace("\\", "/")).name.lower()
    if not stem.endswith((".json", ".html")):
        return None
    if stem.startswith("saved_"):
        return "saved"
    if stem.startswith("liked_posts"):
        return "liked"
    return None


def _timestamp(node) -> float | None:
    """First plausible unix time directly inside this piece of the file."""
    if isinstance(node, dict):
        value = node.get("timestamp") or node.get("timestamp_value")
        if isinstance(value, (int, float)) and value > 1_000_000_000:
            return float(value) / (1000 if value > 100_000_000_000 else 1)
    return None


def _nested_timestamp(node) -> float | None:
    found = _timestamp(node)
    if found:
        return found
    children = node.values() if isinstance(node, dict) else node if isinstance(node, list) else ()
    for child in children:
        found = _nested_timestamp(child)
        if found:
            return found
    return None


def _from_json(node, when=None):
    if isinstance(node, str):
        for link in find_links(node):
            yield link, when
    elif isinstance(node, dict):
        when = _timestamp(node) or when
        for child in node.values():
            yield from _from_json(child, when)
    elif isinstance(node, list):
        for child in node:
            # Each list entry is normally one post, so its date may sit beside the link.
            yield from _from_json(child, _nested_timestamp(child) or when)


def _read_one(name: str, content: bytes):
    source = _source_for(name)
    if not source:
        return
    if name.lower().endswith(".json"):
        for link, when in _from_json(json.loads(content.decode("utf-8-sig"))):
            yield source, link, when
    else:
        text = html.unescape(content.decode("utf-8", "replace"))
        for href in re.findall(r'href="([^"]+)"', text):
            for link in find_links(href):
                yield source, link, None


def read_export(name: str, file: BinaryIO) -> list[tuple]:
    """All (source, link, when) entries in a zip, JSON or HTML export file."""
    if zipfile.is_zipfile(file):
        entries = []
        with zipfile.ZipFile(file) as archive:
            for info in archive.infolist():
                if _source_for(info.filename) and info.file_size <= MAX_FILE:
                    entries += _read_one(info.filename, archive.read(info))
        return entries
    file.seek(0)
    return list(_read_one(name, file.read(MAX_FILE)))


def looks_like_export(path: Path) -> bool:
    return path.suffix.lower() == ".zip" or _source_for(path.name) is not None


def import_export(name: str, file: BinaryIO) -> dict:
    try:
        entries = read_export(name, file)
    except (ValueError, zipfile.BadZipFile) as error:
        raise ValueError("This file could not be read as an Instagram export.") from error
    if not entries:
        raise ValueError(
            "No saved or liked posts found in this file. In Instagram's export, include"
            " 'Saved' and 'Likes'."
        )
    new = []
    # Newest first. HTML exports carry no usable date, but already list newest first.
    dated = sorted(entries, key=lambda entry: entry[2] or 0, reverse=True)
    for source, link, when in dated:
        reel, created = store.add(link, source, when=when, status="waiting")
        if created:
            new.append(reel["code"])
    prepare = new[: config.load()["import_prepare_limit"]]
    for code in prepare:
        store.update(code, status="queued")
    return {"found": len({link.code for _, link, _ in entries}), "new": len(new), "preparing": len(prepare)}
