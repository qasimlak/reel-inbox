import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../look.dart';

/// Gives a little under the finger.
class Press extends StatefulWidget {
  const Press({super.key, required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;

  void _set(bool down) => setState(() => _down = down);

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      child: AnimatedScale(
        scale: _down ? 0.97 : 1,
        duration: const Duration(milliseconds: 110),
        child: widget.child,
      ),
    ),
  );
}

/// A row of choices with a marker that slides to the chosen one.
class Pills<T> extends StatelessWidget {
  const Pills({super.key, required this.choices, required this.chosen, required this.onChosen});

  final Map<T, String> choices;
  final T chosen;
  final ValueChanged<T> onChosen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final at = choices.keys.toList().indexOf(chosen), last = choices.length - 1;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: AlignmentDirectional(last == 0 ? 0 : at / last * 2 - 1, 0),
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / choices.length,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.brightness == Brightness.dark
                        ? colors.outline
                        : colors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(9.5),
                    boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 4)],
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final MapEntry(:key, :value) in choices.entries)
                Expanded(
                  child: _Choice(
                    chosen: key == chosen,
                    onTap: () => onChosen(key),
                    child: SizedBox(
                      height: 42,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(value, style: theme.textTheme.titleSmall),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.chosen, required this.onTap, required this.child});

  final bool chosen;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: chosen,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (chosen) return;
        HapticFeedback.selectionClick();
        onTap();
      },
      child: child,
    ),
  );
}

/// Large words side by side. The chosen one is dark, the others step back.
class TextTabs<T> extends StatelessWidget {
  const TextTabs({
    super.key,
    required this.choices,
    required this.chosen,
    required this.onChosen,
    this.style,
  });

  final Map<T, String> choices;
  final T chosen;
  final ValueChanged<T> onChosen;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: Look.side),
      child: Row(
        children: [
          for (final MapEntry(:key, :value) in choices.entries)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 20),
              child: _Choice(
                chosen: key == chosen,
                onTap: () => onChosen(key),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  alignment: Alignment.center,
                  child: AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    style: (style ?? theme.textTheme.titleLarge!).copyWith(
                      color: colors.onSurface.withValues(alpha: key == chosen ? 1 : 0.55),
                    ),
                    child: Text(value),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small choice that filters a list.
class FilterButton extends StatelessWidget {
  const FilterButton({super.key, required this.label, required this.chosen, required this.onTap});

  final String label;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    return Semantics(
      selected: chosen,
      child: Press(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          constraints: const BoxConstraints(minHeight: 36),
          decoration: BoxDecoration(
            color: chosen ? colors.primary : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: theme.textTheme.titleSmall!.copyWith(
              color: chosen ? colors.onPrimary : colors.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

/// An icon with its name under it, for a row of things to do.
class IconAction extends StatelessWidget {
  const IconAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.on = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    return Press(
      onTap: onTap,
      child: ColoredBox(
        color: Colors.transparent, // the whole field can be tapped
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
          child: Column(
            children: [
              Icon(icon, size: 24, color: on ? colors.secondary : colors.onSurface),
              const SizedBox(height: 7),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One line of a menu or of the settings.
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.title,
    this.icon,
    this.about,
    this.trailing,
    this.onTap,
    this.strong = false,
  });

  final String title;
  final IconData? icon;
  final String? about;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Something that cannot be undone.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final ink = strong ? colors.secondary : colors.onSurface;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Look.side, vertical: 14),
        child: Row(
          children: [
            if (icon != null) ...[Icon(icon, size: 23, color: ink), const SizedBox(width: 16)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleMedium!.copyWith(color: ink)),
                  if (about != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      about!,
                      style: theme.textTheme.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      ),
    );
  }
}

/// The box or circle that something is ticked off with.
class Tick extends StatelessWidget {
  const Tick({super.key, required this.on, this.mark = ''});

  final bool on;

  /// What stands in it while it is empty, such as the number of a step.
  final String mark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? colors.primary : Colors.transparent,
        border: Border.all(color: on ? colors.primary : colors.outline, width: 1.5),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 160),
        transitionBuilder: (child, value) => ScaleTransition(scale: value, child: child),
        child: on
            ? Icon(CupertinoIcons.checkmark_alt, size: 17, color: colors.onPrimary)
            : Text(
                mark,
                key: ValueKey(mark),
                textScaler: TextScaler.noScaling,
                style: theme.textTheme.labelMedium!.copyWith(fontWeight: FontWeight.w600),
              ),
      ),
    );
  }
}

/// The name of a part of a screen.
class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.about});

  final String text;
  final String? about;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Look.side, 28, Look.side, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: theme.textTheme.titleLarge),
          if (about != null) ...[
            const SizedBox(height: 4),
            Text(
              about!,
              style: theme.textTheme.bodyMedium!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Dancing bars, shown while a reel is being listened to.
class SoundBars extends StatefulWidget {
  const SoundBars({super.key});

  @override
  State<SoundBars> createState() => _SoundBarsState();
}

class _SoundBarsState extends State<SoundBars> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.disableAnimationsOf(context) ? _time.stop() : _time.repeat();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _time,
    builder: (_, _) => SizedBox(
      width: 26,
      height: 20,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var bar = 0; bar < 4; bar++)
            Container(
              width: 4,
              height: 6 + 14 * sin((_time.value * (1 + bar % 2) + bar * 0.23) * pi).abs(),
              decoration: ShapeDecoration(
                color: Theme.of(context).colorScheme.secondary,
                shape: const StadiumBorder(),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Throws confetti over whatever is on screen, also while that is changing.
void celebrate(BuildContext context) {
  HapticFeedback.mediumImpact();
  if (MediaQuery.disableAnimationsOf(context)) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1100),
        onEnd: () => entry.remove(),
        builder: (_, time, _) =>
            CustomPaint(painter: _Confetti(time), child: const SizedBox.expand()),
      ),
    ),
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
}

class _Confetti extends CustomPainter {
  const _Confetti(this.time);

  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(7); // the same throw in every frame
    final paint = Paint();
    for (var piece = 0; piece < 46; piece++) {
      final angle = -pi / 2 + (random.nextDouble() - 0.5) * 2.2;
      final speed = size.height * (0.5 + random.nextDouble() * 0.75);
      final spin = random.nextDouble() * 14, wide = 6 + random.nextDouble() * 7;
      final x = size.width / 2 + cos(angle) * speed * time;
      final y = size.height * 0.78 + sin(angle) * speed * time + size.height * 0.95 * time * time;
      paint.color = [
        Look.accentOnDark,
        Look.paper,
        Look.accent,
        Color(0xFFFFC94D),
      ][piece % 4].withValues(alpha: time < 0.7 ? 1 : (1 - time) / 0.3);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(spin * time)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: wide, height: wide * 0.6),
            const Radius.circular(2),
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.time != time;
}
