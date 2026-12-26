"""Where reels come from. Each source is one module; the rest of the app only sees these types."""
from dataclasses import dataclass
from pathlib import Path


class ReelError(Exception):
    """A problem worth showing to the person, in plain words."""


@dataclass(frozen=True)
class Link:
    code: str
    url: str


@dataclass
class Download:
    video: Path
    audio: Path  # the same file, unless picture and sound only came separately
    author: str
    caption: str
