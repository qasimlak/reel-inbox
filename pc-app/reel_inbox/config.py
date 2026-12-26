"""Where things are stored, and the few settings a person can change."""
import json
import os
import secrets
import threading
from pathlib import Path

DEFAULTS = {
    "port": 8787,
    # Secret the phone uses to prove it is yours. Created on first run.
    "token": "",
    # tiny / base / small / medium / large-v3-turbo. Bigger is more accurate and slower.
    "speech_model": "small",
    # Ask Claude for a summary as soon as a reel is ready.
    "auto_summary": True,
    # Optional Claude model name for summaries. Empty means your Claude default.
    "claude_model": "",
    # Finished reels are also written here as notes, e.g. a Google Drive folder.
    "notes_folder": "",
    # Instagram export files that land in this folder are imported automatically.
    "exports_folder": "",
    # How many of the newest saves/likes to prepare after each import.
    "import_prepare_limit": 10,
}

_lock = threading.Lock()


def data_dir() -> Path:
    # Outside the project, so moving or updating the app never touches your reels, and short,
    # because some Windows libraries fail on long paths.
    path = Path(os.environ.get("REEL_INBOX_DATA") or Path.home() / ".reel-inbox" / "data")
    path.mkdir(parents=True, exist_ok=True)
    return path


def reels_dir() -> Path:
    path = data_dir() / "reels"
    path.mkdir(exist_ok=True)
    return path


def _file() -> Path:
    return data_dir() / "settings.json"


def _write(values: dict) -> None:
    tmp = _file().with_suffix(".tmp")
    tmp.write_text(json.dumps(values, indent=2), encoding="utf-8")
    tmp.replace(_file())


def load() -> dict:
    with _lock:
        values = dict(DEFAULTS)
        if _file().exists():
            # utf-8-sig: Notepad may add a byte-order mark when someone edits the file.
            values.update(json.loads(_file().read_text(encoding="utf-8-sig")))
        if not values["token"]:
            values["token"] = secrets.token_urlsafe(24)
            _write(values)
        return values


def update(changes: dict) -> dict:
    values = load()
    for key, value in changes.items():
        if key not in DEFAULTS or key == "token":
            raise ValueError(f"Unknown setting: {key}")
        if type(value) is not type(DEFAULTS[key]):
            raise ValueError(f"Wrong kind of value for {key}")
        if key in ("notes_folder", "exports_folder") and value and not Path(value).is_dir():
            raise ValueError(f"This folder does not exist: {value}")
        values[key] = value
    with _lock:
        _write(values)
    return values
