"""Spoken words and key frames from a video file. Runs entirely on this PC."""
import threading
from pathlib import Path

import av
import numpy as np
from PIL import Image, ImageOps

from .. import config
from ..sources import ReelError

MAX_FRAMES = 12
FRAME_SIZE = 1024
VIDEO_TYPES = {".mp4", ".mov", ".m4v", ".webm", ".mkv"}
IMAGE_TYPES = {".jpg", ".jpeg", ".png", ".webp"}

_model = None
_model_name = ""
_model_lock = threading.Lock()


def _speech_model():
    global _model, _model_name
    from faster_whisper import WhisperModel, download_model

    name = config.load()["speech_model"]
    with _model_lock:
        if _model is None or _model_name != name:
            folder = config.data_dir() / "speech-models" / name
            if not (folder / "complete").exists():
                download_model(name, output_dir=str(folder))
                (folder / "complete").touch()
            _model = WhisperModel(str(folder), device="cpu", compute_type="int8")
            _model_name = name
        return _model


def clock(seconds: float) -> str:
    return f"{int(seconds) // 60}:{int(seconds) % 60:02d}"


def _sound(path: Path) -> np.ndarray | None:
    """The soundtrack as 16 kHz mono, which is what the speech model expects."""
    with av.open(str(path)) as container:
        if not container.streams.audio:
            return None
        resampler = av.AudioResampler(format="s16", layout="mono", rate=16000)
        pieces = []
        for frame in container.decode(container.streams.audio[0]):
            pieces += [part.to_ndarray() for part in resampler.resample(frame)]
        pieces += [part.to_ndarray() for part in resampler.resample(None)]
    if not pieces:
        return None
    return np.concatenate(pieces, axis=1).flatten().astype(np.float32) / 32768


def transcribe(path: Path) -> tuple[str, str]:
    """(spoken words with times, language). Both empty when nobody speaks."""
    sound = _sound(path)
    if sound is None:
        return "", ""
    segments, info = _speech_model().transcribe(sound, vad_filter=True, beam_size=5)
    lines = [f"[{clock(part.start)}] {part.text.strip()}" for part in segments if part.text.strip()]
    return "\n".join(lines), info.language if lines else ""


def key_frames(video: Path, folder: Path) -> tuple[list[dict], float]:
    """Save frames that cover the whole video and favour on-screen text, code and steps."""
    samples = []  # (time, small grey copy, amount of fine detail, picture)
    with av.open(str(video)) as container:
        stream = container.streams.video[0]
        stream.codec_context.thread_type = "AUTO"
        duration = float(container.duration or 0) / av.time_base
        # About two looks per second, fewer for long videos so memory stays small.
        step = max(0.5, duration / 180)
        next_look, last_time = 0.0, 0.0
        for frame in container.decode(stream):
            last_time = float(frame.time or 0)
            if last_time + 1e-6 < next_look:
                continue
            next_look = last_time + step
            picture = frame.to_image()
            picture.thumbnail((FRAME_SIZE, FRAME_SIZE))
            grey = np.asarray(picture.convert("L"), dtype=np.float32)
            small = np.asarray(picture.convert("L").resize((64, 64)), dtype=np.float32)
            samples.append((last_time, small, _detail(grey), picture))
    if not samples:
        raise ReelError("This video has no readable pictures in it.")
    duration = duration or last_time

    chosen = _choose([small for _, small, _, _ in samples], [detail for _, _, detail, _ in samples])
    folder.mkdir(parents=True, exist_ok=True)
    frames = []
    for number, index in enumerate(chosen, 1):
        when, _, _, picture = samples[index]
        name = f"frame_{number:02d}.jpg"
        picture.convert("RGB").save(folder / name, quality=78, optimize=True)
        frames.append({"file": name, "time": round(when, 1)})
    return frames, duration


def _detail(grey: np.ndarray) -> float:
    """Share of sharp edges. Text and code have many, faces and scenery few."""
    return float((np.abs(np.diff(grey, axis=1)) > 40).mean())


def _choose(pictures: list[np.ndarray], details: list[float]) -> list[int]:
    stack = np.stack(pictures).reshape(len(pictures), -1)

    def distance(index: int) -> np.ndarray:
        return np.abs(stack - stack[index]).mean(axis=1)

    # First the most text-filled moment of each stretch, so nothing late in the video is lost:
    # code is usually complete only just before the scene changes.
    picked: list[int] = []
    nearest = np.full(len(stack), np.inf)
    for stretch in np.array_split(np.arange(len(stack)), min(MAX_FRAMES * 2 // 3, len(stack))):
        index = int(max(stretch, key=lambda i: (details[i], i)))
        if nearest[index] >= 1:
            picked.append(index)
            nearest = np.minimum(nearest, distance(index))
    # Then whatever looks least like what we already have.
    while len(picked) < min(MAX_FRAMES, len(stack)):
        index = int(nearest.argmax())
        if nearest[index] < 4:
            break
        picked.append(index)
        nearest = np.minimum(nearest, distance(index))
    return sorted(picked)


def save_picture(source: Path, folder: Path) -> list[dict]:
    """A screenshot someone added by hand."""
    folder.mkdir(parents=True, exist_ok=True)
    try:
        with Image.open(source) as picture:
            picture = ImageOps.exif_transpose(picture).convert("RGB")
            picture.thumbnail((1568, 1568))
            picture.save(folder / "frame_01.jpg", quality=85, optimize=True)
    except OSError as error:
        raise ReelError("This picture could not be opened.") from error
    return [{"file": "frame_01.jpg", "time": 0}]
