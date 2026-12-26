import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _coral = Color(0xFFFF7A59), _coralDeep = Color(0xFFE9552F);
const _sun = Color(0xFFFFC94D), _ink = Color(0xFF12343B);

enum Mood { calm, listening, happy, worried }

/// The little film reel with headphones. It spins while it listens and jumps when it is touched.
class Buddy extends StatefulWidget {
  const Buddy({super.key, this.size = 96, this.mood = Mood.calm});

  final double size;
  final Mood mood;

  @override
  State<Buddy> createState() => _BuddyState();
}

class _BuddyState extends State<Buddy> with TickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  late final _jump = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  late final _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  Timer? _next;
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _follow();
  }

  @override
  void didUpdateWidget(Buddy old) {
    super.didUpdateWidget(old);
    if (old.mood == widget.mood) return;
    _follow();
    if (widget.mood == Mood.happy && !_still) _jump.forward(from: 0);
  }

  void _follow() {
    _next?.cancel();
    if (_still) return _spin.stop();
    if (widget.mood == Mood.listening) {
      if (!_spin.isAnimating) _spin.repeat();
    } else {
      _spin.stop();
      _wait();
    }
  }

  // A timer, not an endless animation, so a resting buddy does not use the battery.
  void _wait() => _next = Timer(Duration(milliseconds: 2600 + Random().nextInt(2600)), () {
    _blink.forward(from: 0);
    _wait();
  });

  void _touch() {
    HapticFeedback.lightImpact();
    if (!_still) _jump.forward(from: 0);
  }

  @override
  void dispose() {
    _next?.cancel();
    _spin.dispose();
    _jump.dispose();
    _blink.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _touch,
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: Listenable.merge([_spin, _jump, _blink]),
          builder: (_, _) {
            final up = sin(_jump.value * pi), blink = 1 - sin(_blink.value * pi);
            return Transform.translate(
              offset: Offset(0, -widget.size * 0.14 * up),
              child: CustomPaint(
                size: Size.square(widget.size),
                painter: BuddyPainter(
                  mood: widget.mood,
                  turn: _spin.value + Curves.easeInOut.transform(_jump.value),
                  eyes: blink,
                  sound: _spin.isAnimating ? _spin.value * 4 % 1 : null,
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
}

class BuddyPainter extends CustomPainter {
  const BuddyPainter({this.mood = Mood.calm, this.turn = 0, this.eyes = 1, this.sound});

  final Mood mood;

  /// How far the reel has turned, 1 being all the way round.
  final double turn;

  /// 1 is wide open, 0 is shut.
  final double eyes;

  /// Where the sound waves are on their way out, or null for silence.
  final double? sound;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide * 0.38;
    canvas.translate(size.width / 2, size.height / 2 + r * 0.12);
    final fill = Paint()..isAntiAlias = true;
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;

    if (sound case final wave?) {
      for (final side in [0.0, pi]) {
        canvas.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: r * (1.2 + wave * 0.32)),
          side - 0.42,
          0.84,
          false,
          line(_coral.withValues(alpha: 1 - wave), r * 0.07),
        );
      }
    }

    // The headband, then the reel, then the ear cups over its edge.
    canvas.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: r * 1.1),
      pi + 0.12,
      pi - 0.24,
      false,
      line(const Color(0xFF2FC2AE), r * 0.15),
    );
    canvas.drawCircle(Offset.zero, r, fill..color = _coral);
    canvas.drawCircle(Offset.zero, r * 0.96, line(_coralDeep, r * 0.08));
    for (var hole = 0; hole < 8; hole++) {
      final angle = (hole / 8 + turn) * 2 * pi;
      canvas.drawCircle(
        Offset(cos(angle), sin(angle)) * r * 0.79,
        r * 0.085,
        fill..color = const Color(0xFFFFE3A3),
      );
    }
    canvas.drawCircle(Offset.zero, r * 0.64, fill..color = const Color(0xFFFFEDE4));
    for (final side in [-1, 1]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(side * r * 1.08, r * 0.04),
            width: r * .3,
            height: r * .56,
          ),
          Radius.circular(r * 0.15),
        ),
        fill..color = _sun,
      );
    }

    final ink = line(_ink, r * 0.075);
    for (final side in [-1, 1]) {
      final eye = Offset(side * r * 0.24, -r * 0.08);
      canvas.drawCircle(
        Offset(side * r * 0.41, r * 0.13),
        r * 0.095,
        fill..color = const Color(0xFFFFB5A0),
      );
      if (mood == Mood.happy || mood == Mood.listening) {
        final happy = mood == Mood.happy;
        final box = Rect.fromCenter(center: eye, width: r * 0.24, height: r * 0.2);
        canvas.drawArc(box, happy ? pi : 0, pi, false, ink);
      } else {
        final open = max(r * 0.04, r * 0.25 * eyes);
        canvas.drawOval(
          Rect.fromCenter(center: eye, width: r * 0.17, height: open),
          fill..color = _ink,
        );
        if (eyes > 0.6) {
          final light = eye + Offset(r * 0.03, -r * 0.06);
          canvas.drawCircle(light, r * 0.033, fill..color = Colors.white);
        }
      }
    }
    switch (mood) {
      case Mood.happy:
        final mouth = Path()
          ..addArc(Rect.fromCircle(center: Offset(0, r * 0.12), radius: r * 0.17), 0, pi)
          ..close();
        canvas.drawPath(mouth, fill..color = _ink);
      case Mood.worried:
        canvas.drawArc(
          Rect.fromCenter(center: Offset(0, r * 0.3), width: r * 0.24, height: r * 0.2),
          pi + 0.3,
          pi - 0.6,
          false,
          ink,
        );
      case Mood.calm || Mood.listening:
        canvas.drawArc(
          Rect.fromCenter(center: Offset(0, r * 0.13), width: r * 0.28, height: r * 0.24),
          0.25,
          pi - 0.5,
          false,
          ink,
        );
    }
  }

  @override
  bool shouldRepaint(BuddyPainter old) =>
      old.mood != mood || old.turn != turn || old.eyes != eyes || old.sound != sound;
}
