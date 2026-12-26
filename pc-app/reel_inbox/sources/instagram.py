"""Everything that knows about Instagram's website: its links and how to fetch one public post.

This is the only file to replace if you switch to an official or licensed way of getting reels.
"""
import re
import warnings
from pathlib import Path

import av

from . import Download, Link, ReelError

warnings.filterwarnings("ignore", message="Unable to find acceptable character detection")

MAX_VIDEO_BYTES = 300 * 1024 * 1024

_LINK = re.compile(
    r"https?://(?:www\.|m\.)?(?:instagram\.com|instagr\.am)/"
    r"(?P<share>share/)?"
    r"(?:(?!share/|reels?/|p/|tv/)[\w.]+/)?"
    r"(?:(?P<kind>reels?|p|tv)/)?"
    r"(?P<code>[\w-]{5,})",
    re.ASCII,
)


def find_links(text: str) -> list[Link]:
    """Every distinct reel/post link in the text, tracking parameters removed."""
    found: dict[str, Link] = {}
    for match in _LINK.finditer(text or ""):
        kind, code = match["kind"], match["code"]
        if match["share"]:
            # Short share links redirect to the real post; the code is not the post's own.
            path = f"share/{kind + '/' if kind else ''}{code}/"
            link = Link(f"share_{code}", f"https://www.instagram.com/{path}")
        elif kind:
            kind = "reel" if kind.startswith("reel") else kind
            link = Link(code, f"https://www.instagram.com/{kind}/{code}/")
        else:
            continue  # a profile page, not a post
        found.setdefault(link.code, link)
    return list(found.values())


class _Quiet:
    def debug(self, message): pass
    def info(self, message): pass
    def warning(self, message): pass
    def error(self, message): pass


def download(url: str, folder: Path) -> Download:
    """Fetch one public post without logging in. The caller deletes the video afterwards."""
    import yt_dlp

    url = _real_address(url)
    options = {
        "quiet": True,
        "noprogress": True,
        "logger": _Quiet(),
        "outtmpl": str(folder / "video.%(format_id)s.%(ext)s"),
        # One combined file if there is one, otherwise picture and sound as two files.
        "format": "b/bv*,ba/bv*",
        "noplaylist": True,
        "playlist_items": "1",
        "max_filesize": MAX_VIDEO_BYTES,
        "socket_timeout": 30,
        "fixup": "never",
    }
    try:
        with yt_dlp.YoutubeDL(options) as downloader:
            info = downloader.extract_info(url, download=True)
    except yt_dlp.utils.DownloadError as error:
        raise ReelError(_explain(str(error))) from error
    # A post with several videos arrives as a list; the first one is used.
    info = next(iter(info.get("entries") or [info]), None) or {}
    video, audio = _streams(folder)
    return Download(
        video=video,
        audio=audio,
        author=info.get("channel") or info.get("uploader") or "",
        caption=(info.get("description") or "").strip(),
    )


def _real_address(url: str) -> str:
    """Short share links only point at the post, so follow them to the real one."""
    if "/share/" not in url:
        return url
    from curl_cffi import requests

    try:
        landed = requests.get(url, impersonate="chrome", timeout=30).url
    except requests.RequestsError as error:
        raise ReelError("Could not reach Instagram. Check the internet connection.") from error
    links = [link for link in find_links(landed) if "/share/" not in link.url]
    if not links:
        raise ReelError("This share link did not lead to a reel. Open the reel and share it again.")
    return links[0].url


def _streams(folder: Path) -> tuple[Path, Path]:
    video = audio = None
    for path in sorted(folder.glob("video.*")):
        with av.open(str(path)) as container:
            if container.streams.video:
                video = video or path
            if container.streams.audio:
                audio = audio or path
    if not video:
        raise ReelError("Instagram did not give a video for this link, or it is too large.")
    return video, audio or video


def _explain(message: str) -> str:
    lowered = message.lower()
    if "no video" in lowered:
        return "This is a photo post, not a video. Add a screenshot of it instead."
    if "empty media response" in lowered or "login" in lowered or "not granting access" in lowered:
        return (
            "Instagram only shows this one to logged-in people (private account, age limit or"
            " removed). Save the video or a screen recording and add the file instead."
        )
    if "rate" in lowered and "limit" in lowered or "429" in lowered:
        return "Instagram asked us to slow down. Try this one again later."
    if any(word in lowered for word in ("timed out", "getaddrinfo", "connection", "resolve")):
        return "Could not reach Instagram. Check the internet connection and try again."
    return "Instagram did not let us open this reel. " + message.split("ERROR:")[-1].strip()[:200]
