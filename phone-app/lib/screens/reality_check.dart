import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../choices.dart';
import '../inbox.dart';
import '../look.dart';
import '../phone.dart';
import '../reel.dart';
import '../results.dart';
import '../widgets/playful.dart';
import '../widgets/reel_card.dart';

/// Whether to trust a reel: what its maker gains, what is left out, which claims are doubtful, and
/// what the person's other reels say about the same thing.
class RealityCheck extends StatefulWidget {
  const RealityCheck({super.key, required this.phone, required this.reel, required this.onOpen});

  final Phone phone;
  final Reel reel;
  final void Function(Reel reel) onOpen;

  @override
  State<RealityCheck> createState() => RealityCheckState();
}

class RealityCheckState extends State<RealityCheck> {
  bool _busy = false;

  /// The other reels of the person that the check speaks of.
  Map<String, Reel> _others = {};

  @override
  void initState() {
    super.initState();
    _findOthers();
  }

  @override
  void didUpdateWidget(RealityCheck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reel != widget.reel) _findOthers();
  }

  Future<void> _findOthers() async {
    final check = widget.reel.check;
    if (check == null || check.others.isEmpty) return;
    final all = await widget.phone.everything();
    if (mounted) setState(() => _others = {for (final reel in all) reel.code: reel});
  }

  Future<void> run() async {
    if (_busy) return;
    setState(() => _busy = true);
    String? problem;
    try {
      await widget.phone.weigh(widget.reel);
    } on InboxProblem catch (found) {
      problem = found.message;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t(problem))));
  }

  @override
  Widget build(BuildContext context) {
    final check = widget.reel.check;
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 28),
        const Divider(),
        Heading(
          context.t('Reality check'),
          about: check == null
              ? context.t(
                  'What the maker gains, what the reel leaves out, and what your other reels say '
                  'about it.',
                )
              : null,
        ),
        if (_busy)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Look.side, vertical: 14),
            child: Row(
              children: [
                const SoundBars(),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    context.t('Comparing with your other reels'),
                    style: text.titleMedium,
                  ),
                ),
              ],
            ),
          )
        else if (check == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Look.side, 4, Look.side, 0),
            child: OutlinedButton.icon(
              icon: const Icon(CupertinoIcons.checkmark_shield, size: 21),
              label: Text(context.t('Check this reel')),
              onPressed: run,
            ),
          )
        else ...[
          ..._found(context, check),
          Padding(
            padding: const EdgeInsets.fromLTRB(Look.side, 16, Look.side, 0),
            child: Text(
              context.t(
                'This comes from what Gemini knows, without looking on the web. For health and '
                'money, ask an expert.',
              ),
              style: text.bodySmall!.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Look.side - 12),
              child: TextButton(onPressed: run, child: Text(context.t('Check again'))),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _found(BuildContext context, Check check) {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    final others = [
      for (final one in check.others)
        if (_others[one.code] case final other?) (reel: other, agrees: one.agrees, why: one.why),
    ];
    final against = others.any((one) => !one.agrees), doubtful = check.doubts.isNotEmpty;
    Widget part(IconData icon, String name, List<Widget> children) => Padding(
      padding: const EdgeInsets.fromLTRB(Look.side, 14, Look.side, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 21, color: colors.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(context.t(name), style: text.titleMedium),
                const SizedBox(height: 4),
                ...children,
              ],
            ),
          ),
        ],
      ),
    );
    Widget words(String line, {bool strong = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        line,
        textAlign: context.side,
        textDirection: directionOf(line),
        style: strong
            ? text.bodyLarge!.copyWith(fontWeight: FontWeight.w600)
            : text.bodyLarge!.copyWith(color: colors.onSurfaceVariant),
      ),
    );
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: Look.side),
        child: Panel(
          child: Row(
            children: [
              Icon(
                doubtful || against
                    ? CupertinoIcons.exclamationmark_triangle_fill
                    : CupertinoIcons.checkmark_shield_fill,
                color: doubtful || against ? Look.fair : Look.good,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  context.t(
                    doubtful
                        ? 'Be careful with what this reel claims.'
                        : against
                        ? 'Your reels do not agree about this.'
                        : check.selling.isNotEmpty || check.leftOut.isNotEmpty
                        ? 'No false claims found, but read this first.'
                        : 'I found nothing wrong with it.',
                  ),
                  style: text.titleMedium,
                ),
              ),
            ],
          ),
        ),
      ),
      if (check.selling.isNotEmpty)
        part(CupertinoIcons.tag, 'What the maker gains', [words(check.selling)]),
      if (check.leftOut.isNotEmpty)
        part(CupertinoIcons.eye_slash, 'What it leaves out', [
          for (final line in check.leftOut) words(line),
        ]),
      if (doubtful)
        part(CupertinoIcons.question_circle, 'Doubtful claims', [
          for (final (:claim, :why) in check.doubts) ...[words(claim, strong: true), words(why)],
        ]),
      if (others.isNotEmpty) ...[
        part(CupertinoIcons.square_stack, 'Your other reels', const []),
        for (final one in others)
          ReelRow(
            reel: one.reel,
            inbox: widget.phone,
            onTap: () => widget.onOpen(one.reel),
            children: [
              Text(
                context.t(one.agrees ? 'Says the same' : 'Says the opposite'),
                style: text.titleSmall!.copyWith(
                  color: one.agrees ? colors.onSurface : colors.secondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                one.why,
                textAlign: context.side,
                textDirection: directionOf(one.why),
                style: text.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
      ],
    ];
  }
}
