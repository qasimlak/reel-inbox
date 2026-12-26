import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../choices.dart';
import '../look.dart';
import '../reel.dart';

/// The reel itself, with the step that is on screen written under it.
class WatchScreen extends StatefulWidget {
  const WatchScreen({super.key, required this.reel, required this.file});

  final Reel reel;
  final File file;

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  late final _video = VideoPlayerController.file(widget.file);
  bool _ready = false, _broken = false;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  Future<void> _begin() async {
    try {
      await _video.initialize();
      await _video.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _broken = true);
    }
  }

  @override
  void dispose() {
    _video.dispose();
    super.dispose();
  }

  /// The last step that has begun.
  int? _stepAt(Duration time) {
    int? step;
    for (var i = 0; i < widget.reel.points.length; i++) {
      if (widget.reel.momentOf(i) case final moment? when moment.from <= time) step = i;
    }
    return step;
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Theme(
      data: Look.dark(context),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconButton(
                  icon: const Icon(CupertinoIcons.xmark, color: Colors.white),
                  tooltip: context.t('Close'),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              Expanded(
                child: Center(
                  child: _broken
                      ? Text(context.t('The phone cannot play this video.'))
                      : !_ready
                      ? const SizedBox.shrink()
                      : GestureDetector(
                          onTap: () => _video.value.isPlaying ? _video.pause() : _video.play(),
                          child: AspectRatio(
                            aspectRatio: _video.value.aspectRatio,
                            child: VideoPlayer(_video),
                          ),
                        ),
                ),
              ),
              if (_ready) _controls(),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _controls() => ValueListenableBuilder(
    valueListenable: _video,
    builder: (context, now, _) {
      final step = _stepAt(now.position), text = Theme.of(context).textTheme;
      final words = step == null ? '' : widget.reel.points[step].text;
      return Padding(
        padding: const EdgeInsets.fromLTRB(Look.side, 14, Look.side, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (words.isNotEmpty) ...[
              Text(
                words,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textDirection: directionOf(words),
                style: text.titleMedium,
              ),
              const SizedBox(height: 12),
            ],
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      now.isPlaying ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                      color: Colors.white,
                    ),
                    tooltip: context.t(now.isPlaying ? 'Pause' : 'Play'),
                    onPressed: now.isPlaying ? _video.pause : _video.play,
                  ),
                  Expanded(
                    child: VideoProgressIndicator(
                      _video,
                      allowScrubbing: true,
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      colors: const VideoProgressColors(
                        playedColor: Colors.white,
                        bufferedColor: Color(0x4DFFFFFF),
                        backgroundColor: Color(0x33FFFFFF),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}
