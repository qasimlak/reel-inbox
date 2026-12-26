import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../choices.dart';
import '../food.dart';
import '../look.dart';
import '../widgets/playful.dart';

/// Everything to buy, from recipes and by hand.
class ShoppingScreen extends StatefulWidget {
  const ShoppingScreen({super.key});

  @override
  State<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends State<ShoppingScreen> {
  final _new = TextEditingController();
  final _focus = FocusNode();
  late final _list = Tools.of(context).shopping;

  @override
  void dispose() {
    _new.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final text = _new.text.trim();
    if (text.isEmpty) return;
    _new.clear();
    _focus.requestFocus(); // ready for the next one
    await _list.add([Ingredient(text)]);
  }

  Future<void> _tick(Item item) async {
    HapticFeedback.selectionClick();
    final last = !item.bought && _list.left == 1;
    await _list.tick(item);
    if (last && mounted) celebrate(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _list,
    builder: (context, _) {
      final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
      final items = _list.items, left = _list.left;
      return BigPage(
        title: context.t('Shopping list'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Look.side, 4, Look.side, 8),
            sliver: SliverList.list(
              children: [
                Text(
                  items.isEmpty
                      ? context.t('Nothing to buy yet.')
                      : left == 0
                      ? context.t('You have everything!')
                      : context.t('{n} left to buy', {'n': left}),
                  style: text.bodyLarge!.copyWith(color: colors.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _new,
                  focusNode: _focus,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(
                    hintText: context.t('Add something, like 2 lemons'),
                    suffixIcon: IconButton(
                      icon: const Icon(CupertinoIcons.add),
                      tooltip: context.t('Add'),
                      onPressed: _add,
                    ),
                  ),
                ),
                if (items.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(CupertinoIcons.paperplane, size: 19),
                          label: FittedBox(child: Text(context.t('Send the list'))),
                          onPressed: left == 0
                              ? null
                              : () => SharePlus.instance.share(
                                  ShareParams(text: _list.asText(context.t('Shopping list'))),
                                ),
                        ),
                      ),
                      if (left < items.length) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _list.clearBought,
                            child: FittedBox(child: Text(context.t('Clear bought'))),
                          ),
                        ),
                      ],
                    ],
                  ),
                ] else ...[
                  const SizedBox(height: 18),
                  Text(
                    context.t(
                      'Save a cooking reel, open its ingredients and add them here with one tap.',
                    ),
                    style: text.bodyLarge,
                  ),
                ],
              ],
            ),
          ),
          SliverList.builder(
            itemCount: items.length,
            itemBuilder: (context, index) => _row(items[index]),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 28)),
        ],
      );
    },
  );

  Widget _row(Item item) {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey('item${item.id}'),
      onDismissed: (_) => _list.remove(item),
      background: ColoredBox(color: colors.surfaceContainerHighest),
      child: Semantics(
        checked: item.bought,
        child: Press(
          onTap: () => _tick(item),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: Look.side),
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.outlineVariant)),
            ),
            child: Row(
              children: [
                Tick(on: item.bought),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.apart(item.what.item),
                        style: text.titleMedium!.copyWith(
                          color: item.bought ? colors.onSurfaceVariant : null,
                          decoration: item.bought ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (item.from.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.from,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall!.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
                if (item.what.measure.isNotEmpty) ...[
                  const SizedBox(width: 10),
                  Text(
                    item.what.measure,
                    textDirection: directionOf(item.what.measure),
                    style: text.titleMedium,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
