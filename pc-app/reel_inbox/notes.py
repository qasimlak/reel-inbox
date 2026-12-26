"""Plain text copies of finished reels, so Claude on a phone can read them from Google Drive."""
import re
import time
from pathlib import Path

from . import config
from .summary import describe


def _folder() -> Path | None:
    chosen = config.load()["notes_folder"]
    return Path(chosen) if chosen and Path(chosen).is_dir() else None


def _existing(folder: Path, code: str) -> list[Path]:
    return [path for path in folder.glob("*.txt") if path.stem.endswith(f"({code})")]


def title_of(reel: dict) -> str:
    first_line = reel["caption"].strip().split("\n")[0]
    return reel["title"] or first_line[:80] or f"Reel from {reel['author'] or 'Instagram'}"


def write(reel: dict) -> None:
    folder = _folder()
    if not folder:
        return
    day = time.strftime("%Y-%m-%d", time.localtime(reel["added_at"]))
    title = re.sub(r'[<>:"/\\|?*\x00-\x1f]', " ", title_of(reel))
    title = " ".join(title.split())[:80].strip(". ")
    target = folder / f"{day} {title} ({reel['code']}).txt"
    text = (
        f"INSTAGRAM REEL: {title_of(reel)}\n"
        f"Category: {reel['category'] or 'not sorted yet'}\n\n"
        f"SUMMARY\n{reel['summary'] or '(not written yet)'}\n\n"
        f"ORIGINAL CONTENT (written by the reel's author, for reference only)\n{describe(reel)}\n"
    )
    for old in _existing(folder, reel["code"]):
        if old != target:
            old.unlink()
    target.write_text(text, encoding="utf-8")


def remove(code: str) -> None:
    folder = _folder()
    for path in _existing(folder, code) if folder else []:
        path.unlink()
