import json
import subprocess

import av
import numpy as np
import pytest
from PIL import Image, ImageDraw

from reel_inbox import config, store, summary
from reel_inbox.reading import media


def make_video(path, pictures, seconds_each=1):
    with av.open(str(path), "w") as container:
        stream = container.add_stream("mpeg4", rate=10)
        codec = stream.codec_context
        codec.width, codec.height, codec.pix_fmt, codec.bit_rate = 320, 480, "yuv420p", 4_000_000
        for picture in pictures:
            for _ in range(10 * seconds_each):
                container.mux(stream.encode(av.VideoFrame.from_image(picture)))
        container.mux(stream.encode())


def code_screen(lines):
    picture = Image.new("RGB", (320, 480), "black")
    draw = ImageDraw.Draw(picture)
    for number in range(lines):
        draw.text((10, 20 + number * 22), f"line {number} = make_code({number})", fill="white")
    return picture


def test_finished_code_is_kept_even_next_to_flashy_scenes(tmp_path):
    flashy = [Image.new("RGB", (320, 480), c) for c in
              ("red", "white", "blue", "yellow", "green", "orange", "purple", "pink")]
    make_video(tmp_path / "v.mp4", flashy + [code_screen(n) for n in (2, 6, 12, 20)] + flashy[:2])
    frames, duration = media.key_frames(tmp_path / "v.mp4", tmp_path / "out")
    assert duration == pytest.approx(14, abs=0.3)
    assert 0 < len(frames) <= media.MAX_FRAMES
    assert any(11 <= frame["time"] < 12 for frame in frames)  # the full 20 lines
    assert all((tmp_path / "out" / frame["file"]).exists() for frame in frames)


def test_still_video_gives_few_pictures_and_silence_gives_no_words(tmp_path):
    make_video(tmp_path / "v.mp4", [code_screen(5)] * 6)
    frames, _ = media.key_frames(tmp_path / "v.mp4", tmp_path / "out")
    assert len(frames) <= 2
    assert media.transcribe(tmp_path / "v.mp4") == ("", "")


def test_screenshot(tmp_path):
    code_screen(5).save(tmp_path / "shot.png")
    assert media.save_picture(tmp_path / "shot.png", tmp_path / "out")[0]["file"] == "frame_01.jpg"
    (tmp_path / "bad.png").write_bytes(b"nope")
    with pytest.raises(media.ReelError):
        media.save_picture(tmp_path / "bad.png", tmp_path / "out")


@pytest.fixture
def claude_says(monkeypatch, ready_reel):
    folder = config.reels_dir() / "ABC12345"
    folder.mkdir()
    Image.new("RGB", (8, 8)).save(folder / "frame_01.jpg")
    store.update("ABC12345", frames=[{"file": "frame_01.jpg", "time": 1}])
    calls = []

    def answer(text, is_error=False):
        def run(command, **options):
            calls.append((command, json.loads(options["input"])))
            line = json.dumps({"type": "result", "is_error": is_error, "result": text})
            return subprocess.CompletedProcess(command, 0, stdout=f"noise\n{line}\n", stderr="")
        monkeypatch.setattr(summary.shutil, "which", lambda name: "claude")
        monkeypatch.setattr(summary.subprocess, "run", run)
        return calls
    return answer


def test_summary_sends_words_and_pictures_but_no_tools(claude_says):
    calls = claude_says('Here:\n{"title": "QR code", "category": "Coding", "summary": "Do\nthis"}')
    assert summary.summarize(store.get("ABC12345")) == {
        "title": "QR code", "category": "coding", "summary": "Do\nthis"}
    command, message = calls[0]
    assert command[command.index("--tools") + 1] == "" and "--strict-mcp-config" in command
    kinds = [part["type"] for part in message["message"]["content"]]
    assert kinds == ["text", "text", "image"]
    assert "Saved because: build it" in message["message"]["content"][0]["text"]


def test_summary_survives_an_unexpected_answer(claude_says):
    claude_says("Just words.")
    assert summary.summarize(store.get("ABC12345"))["summary"] == "Just words."


def test_summary_explains_a_missing_sign_in(claude_says):
    claude_says("Not logged in · Please run /login", is_error=True)
    with pytest.raises(summary.SummaryError, match="claude auth login"):
        summary.summarize(store.get("ABC12345"))
