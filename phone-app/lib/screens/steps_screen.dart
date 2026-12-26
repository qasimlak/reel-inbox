import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../alerts.dart';
import '../choices.dart';
import '../colour.dart';
import '../food.dart';
import '../host.dart';
import '../links.dart';
import '../look.dart';
import '../phone.dart';
import '../reel.dart';
import '../widgets/clip.dart';
import '../widgets/cover.dart';
import '../widgets/playful.dart';

/// One step at a time in large letters, over the moment of the reel that shows it, with timers. For
/// busy hands and a phone on the counter: a touch on the right goes on, one on the left goes back,
/// and a long one holds the picture.
class StepsScreen extends StatefulWidget {
  const StepsScreen({
    super.key,
    required this.phone,
    required this.reel,
    this.ingredients = const [],
  });

  final Phone phone;
  final Reel reel;

  /// Already for the right number of people.
  final List<Ingredient> ingredients;

  @override
  State<StepsScreen> createState() => _StepsScreenState();
}

class _StepsScreenState extends State<StepsScreen> {
  late final _steps = [for (final point in widget.reel.points) point.text];
  late final Alerts _alerts;
  final _pages = PageController();
  int _at = 0;

  /// The reel's own video, when it is on this phone and can be played.
  File? _video;
  bool _sound = false, _held = false;

  /// When the timer rings, and the step it was started for.
  DateTime? _rings;
  int _for = 0;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _alerts = Tools.of(context).alerts;
    Host.awake(true);
    widget.phone.video(widget.reel).then((file) {
      if (mounted) setState(() => _video = file);
    });
  }

  @override
  void dispose() {
    Host.awake(false);
    _clock?.cancel();
    _pages.dispose();
    super.dispose();
  }

  void _go(int step) => _pages.animateToPage(
    step,
    duration: const Duration(milliseconds: 300),
    curve: Curves.easeOutCubic,
  );

  void _start(Duration wait) {
    HapticFeedback.mediumImpact();
    _clock?.cancel();
    setState(() {
      _rings = DateTime.now().add(wait);
      _for = _at;
    });
    _clock = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (DateTime.now().isBefore(_rings!)) return setState(() {});
      _stop();
      HapticFeedback.vibrate();
      SystemSound.play(SystemSoundType.alert);
      _alerts.show(widget.reel, context.t('Time is up'), _steps[_for]);
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.t('Time is up')),
          content: Text(_steps[_for], textDirection: directionOf(_steps[_for])),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.t('OK'))),
          ],
        ),
      );
    });
  }

  void _stop() {
    _clock?.cancel();
    setState(() => _rings = null);
  }

  void _needs() => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(Look.side, 0, Look.side, 32),
        children: [
          Text(context.t('Ingredients'), style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 10),
          for (final one in widget.ingredients)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  Expanded(child: Text(one.item, style: Theme.of(context).textTheme.bodyLarge)),
                  Text(
                    one.measure,
                    textDirection: directionOf(one.measure),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: InColour(
      reel: widget.reel,
      inbox: widget.phone,
      builder: (context, colour) => Theme(
        data: Look.world(context, colour),
        child: Builder(builder: _build),
      ),
    ),
  );

  void _touch(TapUpDetails touch) {
    final right = touch.globalPosition.dx > MediaQuery.sizeOf(context).width / 3;
    final on = right != context.urdu ? _at + 1 : _at - 1;
    if (on >= 0 && on < _steps.length) _go(on);
  }

  Widget _build(BuildContext context) {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    final last = _at == _steps.length - 1, rings = _rings, learned = widget.reel.learned;
    final wait = waitIn(_steps[_at]), moment = widget.reel.momentOf(_at), video = _video;
    final online = widget.reel.site == Site.youtube && moment != null;
    final food = widget.reel.ingredients.isNotEmpty || widget.reel.folder == 'Food';
    final clip = video != null && moment != null;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (clip)
            StepClip(
              file: video,
              from: moment.from,
              to: moment.to,
              sound: _sound,
              held: _held,
              onBroken: () => setState(() => _video = null),
            )
          else if (Cover.exists(widget.reel, widget.phone))
            Cover(reel: widget.reel, inbox: widget.phone),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  const Color(0x99000000),
                  colors.surface.withValues(alpha: 0),
                  // Close to solid, or the reel's own captions would show between the words.
                  colors.surface.withValues(alpha: 0.92),
                  colors.surface,
                ],
                stops: const [0, 0.3, 0.68, 0.8],
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Look.side - 2, 10, Look.side - 2, 2),
                  child: Row(
                    children: [
                      for (var step = 0; step < _steps.length; step++)
                        Expanded(
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            height: 3,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: step <= _at ? 1 : 0.35),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(CupertinoIcons.xmark),
                      tooltip: context.t('Close'),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Text(
                        widget.reel.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleSmall,
                      ),
                    ),
                    if (clip)
                      IconButton(
                        icon: Icon(
                          _sound ? CupertinoIcons.speaker_2 : CupertinoIcons.speaker_slash,
                        ),
                        tooltip: context.t('Sound of the reel'),
                        onPressed: () => setState(() => _sound = !_sound),
                      ),
                    if (widget.ingredients.isNotEmpty)
                      IconButton(
                        icon: const Icon(CupertinoIcons.list_bullet),
                        tooltip: context.t('Ingredients'),
                        onPressed: _needs,
                      ),
                    const SizedBox(width: 6),
                  ],
                ),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: _touch,
                    onLongPressStart: (_) => setState(() => _held = true),
                    onLongPressEnd: (_) => setState(() => _held = false),
                    child: PageView.builder(
                      controller: _pages,
                      itemCount: _steps.length,
                      onPageChanged: (step) {
                        HapticFeedback.selectionClick();
                        setState(() => _at = step);
                      },
                      itemBuilder: (context, step) => Align(
                        alignment: AlignmentDirectional.bottomStart,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(Look.side + 4, 16, Look.side + 4, 22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                context.t('Step {n} of {all}', {
                                  'n': step + 1,
                                  'all': _steps.length,
                                }),
                                style: text.titleSmall!.copyWith(color: colors.secondary),
                              ),
                              const SizedBox(height: 10),
                              Poster(_steps[step], size: 44),
                              if (step == 0 && learned.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Text(
                                  context.t('Your note from last time: {note}', {'note': learned}),
                                  style: text.bodyLarge,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (rings != null) ...[
                  _Running(left: rings.difference(DateTime.now()), onStop: _stop),
                  const SizedBox(height: 4),
                  Text(
                    context.t('It rings while this screen is open.'),
                    style: text.bodySmall!.copyWith(color: colors.onSurfaceVariant),
                  ),
                ] else if (wait != null || online)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Look.side),
                    child: Row(
                      children: [
                        if (wait != null)
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(CupertinoIcons.timer, size: 21),
                              label: FittedBox(
                                child: Text(
                                  context.t('Start a timer: {time}', {'time': clock(wait)}),
                                ),
                              ),
                              onPressed: () => _start(wait),
                            ),
                          ),
                        if (wait != null && online) const SizedBox(width: 10),
                        if (online)
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(CupertinoIcons.play, size: 20),
                              label: FittedBox(child: Text(context.t('See this step'))),
                              onPressed: () => launchUrl(
                                Uri.parse('${widget.reel.url}&t=${moment.from.inSeconds}s'),
                                mode: LaunchMode.externalApplication,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(Look.side, 12, Look.side, 14),
                  child: Row(
                    children: [
                      if (_at > 0) ...[
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                          onPressed: () => _go(_at - 1),
                          child: Icon(
                            context.urdu ? CupertinoIcons.arrow_right : CupertinoIcons.arrow_left,
                            semanticLabel: context.t('Step before'),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton(
                          style: last ? Look.loud(context) : null,
                          onPressed: () {
                            if (!last) return _go(_at + 1);
                            celebrate(context);
                            Navigator.pop(context);
                          },
                          child: Text(
                            context.t(
                              !last
                                  ? 'Next step'
                                  : food
                                  ? 'Enjoy your meal!'
                                  : 'That was all',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "4:05", or "1:00:00" from an hour on.
String clock(Duration time) {
  String two(int number) => '$number'.padLeft(2, '0');
  final seconds = two(time.inSeconds % 60), minutes = time.inMinutes % 60;
  return time.inHours > 0 ? '${time.inHours}:${two(minutes)}:$seconds' : '$minutes:$seconds';
}

class _Running extends StatelessWidget {
  const _Running({required this.left, required this.onStop});

  final Duration left;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const SizedBox(width: 48),
      Text(
        clock(left.isNegative ? Duration.zero : left),
        textDirection: TextDirection.ltr,
        style: Theme.of(context).textTheme.displayMedium!.copyWith(
          color: Theme.of(context).colorScheme.secondary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      IconButton(
        icon: const Icon(CupertinoIcons.xmark_circle),
        tooltip: context.t('Stop the timer'),
        onPressed: onStop,
      ),
    ],
  );
}
