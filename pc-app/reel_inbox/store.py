"""The inbox itself: one SQLite file, shared by the app and Claude's connector."""
import json
import re
import shutil
import sqlite3
import time
from contextlib import contextmanager

from . import config
from .sources import Link

# waiting: known, not prepared yet. queued -> working -> ready / failed.
STATUSES = ("waiting", "queued", "working", "ready", "failed")
SOURCES = ("shared", "saved", "liked", "uploaded")

_SCHEMA = """
CREATE TABLE IF NOT EXISTS reels (
    code TEXT PRIMARY KEY,
    url TEXT NOT NULL DEFAULT '',
    source TEXT NOT NULL,
    note TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL,
    stage TEXT NOT NULL DEFAULT '',
    error TEXT NOT NULL DEFAULT '',
    author TEXT NOT NULL DEFAULT '',
    caption TEXT NOT NULL DEFAULT '',
    duration REAL NOT NULL DEFAULT 0,
    transcript TEXT NOT NULL DEFAULT '',
    language TEXT NOT NULL DEFAULT '',
    frames TEXT NOT NULL DEFAULT '[]',
    title TEXT NOT NULL DEFAULT '',
    category TEXT NOT NULL DEFAULT '',
    summary TEXT NOT NULL DEFAULT '',
    summary_error TEXT NOT NULL DEFAULT '',
    done INTEGER NOT NULL DEFAULT 0,
    added_at REAL NOT NULL,
    liked_at REAL NOT NULL
);
CREATE INDEX IF NOT EXISTS reels_order ON reels (liked_at DESC);
"""

_EDITABLE = {
    "url", "note", "status", "stage", "error", "author", "caption", "duration", "transcript",
    "language", "frames", "title", "category", "summary", "summary_error", "done",
}


@contextmanager
def _db():
    db = sqlite3.connect(config.data_dir() / "inbox.db", timeout=15)
    db.row_factory = sqlite3.Row
    try:
        db.execute("PRAGMA journal_mode=WAL")
        db.executescript(_SCHEMA)
        with db:
            yield db
    finally:
        db.close()


def _reel(row) -> dict:
    reel = dict(row)
    reel["frames"] = json.loads(reel["frames"])
    reel["done"] = bool(reel["done"])
    return reel


def valid_code(code: str) -> bool:
    return bool(re.fullmatch(r"[A-Za-z0-9_-]{3,80}", code))


def get(code: str) -> dict | None:
    with _db() as db:
        row = db.execute("SELECT * FROM reels WHERE code = ?", (code,)).fetchone()
    return _reel(row) if row else None


def add(link: Link, source: str, note: str = "", when: float | None = None,
        status: str = "queued") -> tuple[dict, bool]:
    """Add a reel, or join the new information onto one we already have."""
    now = time.time()
    note = note.strip()
    with _db() as db:
        cursor = db.execute(
            "INSERT OR IGNORE INTO reels (code, url, source, note, status, added_at, liked_at)"
            " VALUES (?, ?, ?, ?, ?, ?, ?)",
            (link.code, link.url, source, note, status, now, when or now),
        )
        created = cursor.rowcount == 1
        if not created and source == "shared":
            old = db.execute("SELECT * FROM reels WHERE code = ?", (link.code,)).fetchone()
            notes = old["note"]
            if note and note not in notes:
                notes = f"{notes}\n{note}".strip()
            # Sharing it again is a clear "I want this one": prepare it and put it on top.
            new_status = "queued" if old["status"] in ("waiting", "failed") else old["status"]
            db.execute(
                "UPDATE reels SET note = ?, status = ?, error = '', done = 0, liked_at = ?"
                " WHERE code = ?",
                (notes, new_status, now, link.code),
            )
    return get(link.code), created


def update(code: str, **changes) -> None:
    unknown = set(changes) - _EDITABLE
    if unknown:
        raise ValueError(f"Cannot change {unknown}")
    if "frames" in changes:
        changes["frames"] = json.dumps(changes["frames"])
    columns = ", ".join(f"{name} = ?" for name in changes)
    with _db() as db:
        db.execute(f"UPDATE reels SET {columns} WHERE code = ?", (*changes.values(), code))


def search(text: str = "", status: str = "", source: str = "", done: bool | None = None,
           prepared: bool = False, limit: int = 50, offset: int = 0) -> list[dict]:
    where, values = [], []
    if status:
        where.append("status = ?")
        values.append(status)
    if source:
        where.append("source = ?")
        values.append(source)
    if prepared:  # leaves out imports nobody asked to prepare yet
        where.append("status != 'waiting'")
    if done is not None:
        where.append("done = ?")
        values.append(int(done))
    for word in text.split():
        escaped = word.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        where.append(
            "(title || ' ' || caption || ' ' || transcript || ' ' || summary || ' ' || note"
            " || ' ' || author || ' ' || category || ' ' || code) LIKE ? ESCAPE '\\'"
        )
        values.append(f"%{escaped}%")
    sql = "SELECT * FROM reels"
    if where:
        sql += " WHERE " + " AND ".join(where)
    sql += " ORDER BY liked_at DESC, added_at DESC LIMIT ? OFFSET ?"
    with _db() as db:
        return [_reel(row) for row in db.execute(sql, (*values, limit, offset))]


def counts() -> dict:
    with _db() as db:
        rows = db.execute("SELECT status, COUNT(*) AS n FROM reels GROUP BY status").fetchall()
    return {status: 0 for status in STATUSES} | {row["status"]: row["n"] for row in rows}


def claim_next() -> dict | None:
    """Take the next queued reel. Things you shared yourself go before imports."""
    with _db() as db:
        row = db.execute(
            "UPDATE reels SET status = 'working', error = '' WHERE code = ("
            " SELECT code FROM reels WHERE status = 'queued'"
            " ORDER BY source IN ('shared', 'uploaded') DESC, liked_at DESC LIMIT 1"
            ") RETURNING *"
        ).fetchone()
    return _reel(row) if row else None


def requeue_interrupted() -> None:
    with _db() as db:
        db.execute("UPDATE reels SET status = 'queued', stage = '' WHERE status = 'working'")


def delete(code: str) -> None:
    if not valid_code(code):
        raise ValueError("Bad reel code")
    with _db() as db:
        db.execute("DELETE FROM reels WHERE code = ?", (code,))
    shutil.rmtree(config.reels_dir() / code, ignore_errors=True)
