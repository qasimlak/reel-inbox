import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../choices.dart';
import '../inbox.dart';
import '../look.dart';
import '../pc.dart';
import '../phone.dart';
import '../reel.dart';
import 'cover.dart';
import 'playful.dart';

/// Folder, progress and result of a reel, in a few words.
String metaOf(BuildContext context, Reel reel, {required bool onPhone}) => [
  if (reel.result case final result?) context.t(result.label),
  if (reel.folder.isNotEmpty) context.t(reel.folder),
  if (reel.result == null && reel.points.length > 1 && onPhone)
    context.t('{n} of {all} steps', {'n': reel.ticked.length, 'all': reel.points.length}),
  if (reel.reminder != null) context.t('Reminder'),
].join(' · ');

/// One reel in the list: its picture with the words under it, or large with them on the picture.
class ReelCard extends StatelessWidget {
  const ReelCard({
    super.key,
    required this.reel,
    required this.inbox,
    required this.pairing,
    required this.onTap,
    required this.onMore,
    this.large = false,
    this.away = 0,
  });

  final Reel reel;
  final Inbox inbox;
  final Pairing? pairing;
  final VoidCallback onTap, onMore;
  final bool large;

  /// How many cards a large one is away from the middle. Its picture lags a little behind.
  final double away;

  /// How tall a card of this width is, so that every row of the grid lines up.
  static double heightFor(BuildContext context, double width) {
    final text = Theme.of(context).textTheme, scale = MediaQuery.textScalerOf(context);
    double line(TextStyle style) => scale.scale(style.fontSize!) * style.height!;
    return width * 4 / 3 + 10 + 2 * line(text.titleSmall!) + 3 + line(text.bodySmall!) + 2;
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: GestureDetector(
      onLongPress: onMore,
      child: Press(onTap: onTap, child: large ? _large(context) : _small(context)),
    ),
  );

  Widget _more(BuildContext context) => PositionedDirectional(
    top: 6,
    end: 6,
    child: IconButton(
      icon: const Icon(
        CupertinoIcons.ellipsis,
        color: Colors.white,
        size: 21,
        shadows: [Shadow(color: Color(0x99000000), blurRadius: 8)],
      ),
      tooltip: context.t('More for this reel'),
      onPressed: onMore,
    ),
  );

  Widget _picture({double? shown}) => Hero(
    tag: 'cover:${reel.code}',
    child: Cover(reel: reel, inbox: inbox, pairing: pairing, shown: shown),
  );

  static const _warning = Icon(
    CupertinoIcons.exclamationmark_circle,
    color: Colors.white,
    size: 34,
  );

  /// It could not be read.
  bool get _stuck => !reel.busy && reel.summary.isEmpty;

  /// What is going on with it, or else its folder and progress.
  String _about(BuildContext context) => reel.busy
      ? context.t(reel.stage.isEmpty ? 'Waiting for its turn' : reel.stage)
      : _stuck && reel.problem.isNotEmpty
      ? context.t('Needs attention')
      : metaOf(context, reel, onPhone: inbox is Phone);

  Widget _large(BuildContext context) {
    final text = Theme.of(context).textTheme, title = context.t(reel.title);
    final about = _about(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Transform.translate(
            offset: Offset((context.urdu ? 34 : -34) * away, 0),
            child: Transform.scale(scale: 1 + 0.22 * away.abs().clamp(0, 1), child: _picture()),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x33000000), Color(0x00000000), Color(0xD6000000)],
                stops: [0, 0.42, 1],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (reel.busy || _stuck) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: reel.busy ? const SoundBars() : _warning,
                  ),
                  const SizedBox(height: 14),
                ],
                Flexible(child: Poster(title, size: 40, lines: 4, color: Colors.white)),
                if (about.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    about,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall!.copyWith(color: const Color(0xFFE9E8E6)),
                  ),
                ],
              ],
            ),
          ),
          _more(context),
        ],
      ),
    );
  }

  Widget _small(BuildContext context) {
    final theme = Theme.of(context), text = theme.textTheme, colors = theme.colorScheme;
    final title = context.t(reel.title);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 3 / 4,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Look.round),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _picture(shown: 200),
                if (reel.busy || _stuck)
                  ColoredBox(
                    color: const Color(0x8C000000),
                    child: Center(child: reel.busy ? const SoundBars() : _warning),
                  ),
                _more(context),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: context.side,
          textDirection: directionOf(title),
          style: text.titleSmall,
        ),
        const SizedBox(height: 3),
        Text(
          _about(context),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.bodySmall!.copyWith(
            color: _stuck ? colors.secondary : colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// A reel in one line, for lists that are about something else than the reel itself.
class ReelRow extends StatelessWidget {
  const ReelRow({
    super.key,
    required this.reel,
    required this.inbox,
    required this.onTap,
    required this.children,
  });

  final Reel reel;
  final Inbox inbox;
  final VoidCallback onTap;

  /// What stands under the title.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Look.side, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 78,
              height: 104,
              child: Cover(reel: reel, inbox: inbox, shown: 78),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  context.t(reel.title),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: context.side,
                  textDirection: directionOf(context.t(reel.title)),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                ...children,
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
