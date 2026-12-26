import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../choices.dart';
import '../look.dart';
import '../phone.dart';
import '../reel.dart';
import '../results.dart';
import '../widgets/playful.dart';
import '../widgets/reel_card.dart';
import 'kitchen_screen.dart';
import 'reel_screen.dart';
import 'settings_screen.dart';

/// What the person tried, what came of it, and whose reels can be relied on.
class MeScreen extends StatefulWidget {
  const MeScreen({super.key, required this.phone, required this.onForgotten});

  final Phone phone;
  final VoidCallback onForgotten;

  @override
  State<MeScreen> createState() => _MeScreenState();
}

class _MeScreenState extends State<MeScreen> {
  List<Reel> _all = [];

  @override
  void initState() {
    super.initState();
    widget.phone.addListener(_refresh);
    _refresh();
  }

  @override
  void dispose() {
    widget.phone.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    final all = await widget.phone.everything();
    if (mounted) setState(() => _all = all);
  }

  void _push(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), text = theme.textTheme, colors = theme.colorScheme;
    final tried = [..._all.where((reel) => reel.result != null)], records = recordsOf(tried);
    int count(Result result) => tried.where((reel) => reel.result == result).length;
    final worked = count(Result.worked);
    return BigPage(
      title: context.t('What works for you'),
      actions: [
        IconButton(
          icon: const Icon(CupertinoIcons.gear),
          tooltip: context.t('Settings'),
          onPressed: () =>
              _push(SettingsScreen(inbox: widget.phone, onForgotten: widget.onForgotten)),
        ),
      ],
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Look.side, 10, Look.side, 0),
          sliver: SliverList.list(
            children: [
              Text('$worked', style: text.displayLarge),
              Text(
                context.t('of {tried} reels you tried worked. You saved {all}.', {
                  'tried': tried.length,
                  'all': _all.length,
                }),
                style: text.bodyLarge!.copyWith(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 18),
              if (tried.isEmpty)
                Panel(
                  child: Text(
                    context.t(
                      'When you finish a reel, tell me if it worked. After a few, you see here '
                      'whose advice is worth your time.',
                    ),
                    style: text.bodyLarge,
                  ),
                )
              else ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(7),
                  child: Row(
                    children: [
                      for (final result in Result.values)
                        if (count(result) > 0)
                          Expanded(
                            flex: count(result),
                            child: Container(
                              height: 14,
                              margin: const EdgeInsetsDirectional.only(end: 2),
                              color: result.color,
                            ),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 18,
                  runSpacing: 6,
                  children: [
                    for (final result in Result.values)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(result.icon, size: 16, color: result.color),
                          const SizedBox(width: 6),
                          Text(
                            '${context.t(result.label)}  ${count(result)}',
                            style: text.titleSmall,
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        if (records.isNotEmpty) ...[
          SliverToBoxAdapter(child: Heading(context.t('Whose reels work'))),
          SliverList.separated(
            itemCount: records.take(10).length,
            separatorBuilder: (_, _) => const Divider(indent: Look.side, endIndent: Look.side),
            itemBuilder: (context, index) {
              final record = records[index];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: Look.side, vertical: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.apart(record.by),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium,
                      ),
                    ),
                    const SizedBox(width: 12),
                    // One mark for every try.
                    for (final reel in record.tried.take(6))
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 4),
                        child: Icon(reel.result!.icon, size: 18, color: reel.result!.color),
                      ),
                    const SizedBox(width: 6),
                    Text(
                      context.t('{n} of {all}', {'n': record.worked, 'all': record.tried.length}),
                      style: text.titleSmall,
                    ),
                  ],
                ),
              );
            },
          ),
        ],
        if (tried.isNotEmpty) ...[
          SliverToBoxAdapter(child: Heading(context.t('What you tried'))),
          SliverList.builder(
            itemCount: tried.length,
            itemBuilder: (context, index) {
              final reel = tried[index];
              return ReelRow(
                reel: reel,
                inbox: widget.phone,
                onTap: () => _push(ReelScreen(inbox: widget.phone, reel: reel)),
                children: [
                  ResultLine(reel.result!),
                  if (reel.learned.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      reel.learned,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textAlign: context.side,
                      textDirection: directionOf(reel.learned),
                      style: text.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }
}
