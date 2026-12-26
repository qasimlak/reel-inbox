"""Prepares queued reels one at a time in the background."""
import json
import logging
import shutil
import tempfile
import threading
import time
from pathlib import Path

from . import config, notes, store
from .reading import media
from .sources import ReelError, instagram, instagram_export
from .summary import SummaryError, summarize

log = logging.getLogger("reel_inbox")

PAUSE_BETWEEN_DOWNLOADS = 5  # seconds; no need to hurry Instagram
EXPORT_SCAN_SECONDS = 30
LARGEST_EXPORT = 1024**3


def prepare(reel: dict) -> None:
    code = reel["code"]
    folder = config.reels_dir() / code
    folder.mkdir(exist_ok=True)
    try:
        for old in folder.glob("frame_*.jpg"):
            old.unlink()
        original = next(folder.glob("original.*"), None)
        if original:
            _read(code, original, original, folder)
            original.unlink()
        else:
            store.update(code, stage="Getting the video")
            with tempfile.TemporaryDirectory(prefix="reel-inbox-") as temporary:
                found = instagram.download(reel["url"], Path(temporary))
                store.update(code, author=found.author, caption=found.caption)
                _read(code, found.video, found.audio, folder)
        store.update(code, status="ready", stage="", error="")
    except ReelError as error:
        store.update(code, status="failed", stage="", error=str(error))
        return
    except Exception:
        log.exception("Could not prepare %s", code)
        store.update(code, status="failed", stage="", error="Something went wrong. Try again.")
        return
    if config.load()["auto_summary"]:
        write_summary(code)
    finish(code)


def _read(code: str, video: Path, audio: Path, folder: Path) -> None:
    if video.suffix.lower() in media.IMAGE_TYPES:
        store.update(code, frames=media.save_picture(video, folder))
        return
    store.update(code, stage="Picking the important pictures")
    frames, duration = media.key_frames(video, folder)
    store.update(code, frames=frames, duration=duration, stage="Listening to what is said")
    transcript, language = media.transcribe(audio)
    store.update(code, transcript=transcript, language=language)


def write_summary(code: str) -> None:
    store.update(code, stage="Claude is writing the summary", summary_error="")
    try:
        store.update(code, stage="", **summarize(store.get(code)))
    except SummaryError as error:
        store.update(code, stage="", summary_error=str(error))


def finish(code: str) -> None:
    """Update the note, or clean up if the reel was deleted while we worked on it."""
    reel = store.get(code)
    if reel is None:
        shutil.rmtree(config.reels_dir() / code, ignore_errors=True)
        return
    try:
        notes.write(reel)
    except OSError:
        log.exception("Could not write the note for %s", code)


class Worker(threading.Thread):
    def __init__(self) -> None:
        super().__init__(daemon=True, name="reel-worker")
        self._stopping = threading.Event()

    def stop(self) -> None:
        self._stopping.set()

    def run(self) -> None:
        store.requeue_interrupted()
        next_scan = 0.0
        while not self._stopping.is_set():
            try:
                if time.monotonic() >= next_scan:
                    scan_exports()
                    next_scan = time.monotonic() + EXPORT_SCAN_SECONDS
                reel = store.claim_next()
                if reel:
                    prepare(reel)
            except Exception:
                log.exception("Background work failed")
                reel = None
            self._stopping.wait(PAUSE_BETWEEN_DOWNLOADS if reel else 1.5)


def scan_exports() -> None:
    """Import Instagram export files that appeared in the chosen folder."""
    chosen = config.load()["exports_folder"]
    if not chosen or not Path(chosen).is_dir():
        return
    memory = config.data_dir() / "imported-exports.json"
    seen = json.loads(memory.read_text(encoding="utf-8")) if memory.exists() else {}
    for path in Path(chosen).rglob("*"):
        if not path.is_file() or not instagram_export.looks_like_export(path):
            continue
        facts = path.stat()
        mark = f"{facts.st_size}-{int(facts.st_mtime)}"
        still_arriving = time.time() - facts.st_mtime < 20
        if seen.get(str(path)) == mark or still_arriving or facts.st_size > LARGEST_EXPORT:
            continue
        try:
            with path.open("rb") as file:
                log.info("Imported %s: %s", path.name, instagram_export.import_export(path.name, file))
        except ValueError as error:
            log.info("Skipped %s: %s", path.name, error)
        except OSError:
            continue  # still syncing or locked; try again on the next look
        seen[str(path)] = mark
        memory.write_text(json.dumps(seen), encoding="utf-8")
