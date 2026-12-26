import 'dart:io';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Plays the part of a reel that belongs to one step, again and again.
class StepClip extends StatefulWidget {
  const StepClip({
    super.key,
    required this.file,
    required this.from,
    required this.to,
    required this.sound,
    required this.held,
    required this.onBroken,
  });

  final File file;
  final Duration from, to;
  final bool sound, held;

  /// The phone cannot play this video.
  final VoidCallback onBroken;

  @override
  State<StepClip> createState() => _StepClipState();
}

class _StepClipState extends State<StepClip> {
  late final _video = VideoPlayerController.file(
    widget.file,
    videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
  );
  bool _ready = false, _moving = false;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  Future<void> _begin() async {
    try {
      await _video.initialize();
      await _video.setVolume(widget.sound ? 1 : 0);
      await _video.seekTo(widget.from);
      if (!mounted) return;
      _video
        ..addListener(_watch)
        ..play();
      setState(() => _ready = true);
    } catch (_) {
      if (mounted) widget.onBroken();
    }
  }

  @override
  void didUpdateWidget(StepClip old) {
    super.didUpdateWidget(old);
    if (!_ready) return;
    if (old.sound != widget.sound) _video.setVolume(widget.sound ? 1 : 0);
    if (old.from != widget.from) _restart();
    if (old.held != widget.held) widget.held ? _video.pause() : _video.play();
  }

  void _watch() {
    final now = _video.value;
    if (!_moving && (now.position >= widget.to || now.isCompleted)) _restart();
  }

  Future<void> _restart() async {
    _moving = true;
    await _video.seekTo(widget.from);
    await _video.play();
    _moving = false;
  }

  @override
  void dispose() {
    _video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: !_ready
        ? null
        : FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox.fromSize(size: _video.value.size, child: VideoPlayer(_video)),
          ),
  );
}
