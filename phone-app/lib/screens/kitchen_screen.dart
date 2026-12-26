import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../choices.dart';
import '../inbox.dart';
import '../look.dart';
import '../phone.dart';
import '../reel.dart';
import '../results.dart';
import '../widgets/playful.dart';
import '../widgets/reel_card.dart';
import 'reel_screen.dart';

/// What can be cooked right now: the food at home, held against the person's own saved recipes.
class KitchenScreen extends StatefulWidget {
  const KitchenScreen({super.key, required this.phone});

  final Phone phone;

  @override
  State<KitchenScreen> createState() => _KitchenScreenState();
}

class _KitchenScreenState extends State<KitchenScreen> {
  final _typed = TextEditingController();
  List<String> _home = [];
  List<Reel> _recipes = [];

  /// The answer, or null while there is none for the food that is listed now.
  List<Meal>? _meals;

  /// What is going on, or nothing.
  String _doing = '';

  @override
  void initState() {
    super.initState();
    widget.phone.addListener(_refresh);
    widget.phone.atHome().then((home) {
      if (mounted) setState(() => _home = [...home]);
    });
    _refresh();
    _lostPhoto();
  }

  @override
  void dispose() {
    widget.phone.removeListener(_refresh);
    _typed.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final all = await widget.phone.everything();
    if (!mounted) return;
    setState(() => _recipes = [...all.where((reel) => reel.ingredients.isNotEmpty)]);
  }

  /// Android may close the app while the camera is open, and hands over the photo afterwards.
  Future<void> _lostPhoto() async {
    try {
      final lost = await ImagePicker().retrieveLostData();
      if (lost.type == RetrieveType.image && lost.file != null && mounted) await _look(lost.file!);
    } catch (_) {
      // Only Android has this.
    }
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t(text))));

  /// Does something that takes a moment. Returns null after showing what went wrong.
  Future<T?> _wait<T>(String doing, Future<T> Function() work) async {
    setState(() => _doing = doing);
    T? result;
    try {
      result = await work();
    } on InboxProblem catch (problem) {
      if (mounted) _say(problem.message);
    }
    if (mounted) setState(() => _doing = '');
    return result;
  }

  Future<void> _photo(ImageSource source) async {
    final photo = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 80,
    );
    if (photo != null && mounted) await _look(photo);
  }

  Future<void> _look(XFile photo) async {
    final food = await _wait(
      'Looking at your photo',
      () async => widget.phone.foodIn(await photo.readAsBytes()),
    );
    if (food == null || !mounted) return;
    if (food.isEmpty) return _say('I see no food in this photo.');
    HapticFeedback.mediumImpact();
    _change(() => _put(food));
  }

  void _put(Iterable<String> items) {
    for (final item in items) {
      if (!_home.any((one) => one.toLowerCase() == item.toLowerCase())) _home.add(item);
    }
  }

  void _type() {
    final items = _typed.text.split(RegExp('[,،\n]')).map((item) => item.trim());
    _typed.clear();
    _change(() => _put(items.where((item) => item.isNotEmpty)));
  }

  void _change(VoidCallback change) {
    setState(() {
      change();
      _meals = null;
    });
    widget.phone.keepAtHome(_home);
  }

  Future<void> _find() async {
    final meals = await _wait('Comparing with your recipes', () => widget.phone.mealsFrom(_home));
    if (meals != null && mounted) setState(() => _meals = meals);
  }

  Future<void> _buy(Meal meal) async {
    final list = Tools.of(context).shopping;
    HapticFeedback.mediumImpact();
    await list.add([
      for (final place in meal.missing) meal.reel.ingredients[place],
    ], from: meal.reel.title);
    if (mounted) _say('Added to your shopping list.');
  }

  void _open(Reel reel) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ReelScreen(inbox: widget.phone, reel: reel),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), text = theme.textTheme, colors = theme.colorScheme;
    final meals = _meals, busy = _doing.isNotEmpty;
    return BigPage(
      title: context.t('What can I cook?'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(Look.side, 4, Look.side, 0),
          sliver: SliverList.list(
            children: [
              Text(
                context.t('Show me your fridge. I find which of your own saved recipes fit.'),
                style: text.bodyLarge!.copyWith(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 18),
              _Camera(
                doing: _doing,
                onPhoto: () => _photo(ImageSource.camera),
                onGallery: () => _photo(ImageSource.gallery),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _typed,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _type(),
                decoration: InputDecoration(
                  hintText: context.t('Or type it, like eggs, rice, onions'),
                  suffixIcon: IconButton(
                    icon: const Icon(CupertinoIcons.add),
                    tooltip: context.t('Add'),
                    onPressed: _type,
                  ),
                ),
              ),
              if (_home.isNotEmpty) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in _home)
                      _Food(item, onRemove: () => _change(() => _home.remove(item))),
                  ],
                ),
                const SizedBox(height: 16),
                if (meals == null && _recipes.isNotEmpty && !busy)
                  FilledButton(
                    style: Look.loud(context),
                    onPressed: _find,
                    child: Text(context.t('Find my recipes')),
                  ),
              ],
            ],
          ),
        ),
        if (meals != null) ...[
          SliverToBoxAdapter(
            child: Heading(
              context.t('From your reels'),
              about: context.t('Water and salt count as always at home.'),
            ),
          ),
          SliverList.builder(
            itemCount: meals.take(12).length,
            itemBuilder: (context, index) => _meal(meals[index]),
          ),
        ] else ...[
          SliverToBoxAdapter(
            child: Heading(
              context.t('Your recipes'),
              about: _recipes.isEmpty
                  ? context.t('Save a cooking reel and its recipe appears here.')
                  : null,
            ),
          ),
          SliverList.builder(
            itemCount: _recipes.length,
            itemBuilder: (context, index) {
              final reel = _recipes[index];
              return ReelRow(
                reel: reel,
                inbox: widget.phone,
                onTap: () => _open(reel),
                children: [
                  Text(
                    context.t('{n} ingredients', {'n': reel.ingredients.length}),
                    style: text.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
                  ),
                  if (reel.result case final result?) ResultLine(result),
                ],
              );
            },
          ),
        ],
        const SliverToBoxAdapter(child: SizedBox(height: 28)),
      ],
    );
  }

  Widget _meal(Meal meal) {
    final theme = Theme.of(context), text = theme.textTheme, colors = theme.colorScheme;
    final needs = [for (final place in meal.missing) meal.reel.ingredients[place].item];
    return ReelRow(
      reel: meal.reel,
      inbox: widget.phone,
      onTap: () => _open(meal.reel),
      children: [
        if (needs.isEmpty)
          Text(context.t('You have everything'), style: text.titleSmall!.copyWith(color: Look.good))
        else
          Text(
            context.t('Missing: {items}', {'items': needs.join(context.urdu ? '، ' : ', ')}),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: text.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
          ),
        if (meal.swap.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            meal.swap,
            textAlign: context.side,
            textDirection: directionOf(meal.swap),
            style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w500),
          ),
        ],
        if (needs.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                foregroundColor: colors.secondary,
                textStyle: text.titleSmall,
              ),
              onPressed: () => _buy(meal),
              child: Text(context.t('Add {n} to the shopping list', {'n': needs.length})),
            ),
          ),
      ],
    );
  }
}

/// How it went, as a small coloured line.
class ResultLine extends StatelessWidget {
  const ResultLine(this.result, {super.key});

  final Result result;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 3),
    child: Row(
      children: [
        Icon(result.icon, size: 16, color: result.color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(context.t(result.label), style: Theme.of(context).textTheme.titleSmall),
        ),
      ],
    ),
  );
}

class _Food extends StatelessWidget {
  const _Food(this.name, {required this.onRemove});

  final String name;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.t('Remove {item}', {'item': name}),
    child: Press(
      onTap: onRemove,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 9, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: Text(name, style: Theme.of(context).textTheme.titleSmall)),
            const SizedBox(width: 6),
            const Icon(CupertinoIcons.xmark, size: 13),
          ],
        ),
      ),
    ),
  );
}

/// The large place to take a photo of the food. It also shows what is going on.
class _Camera extends StatelessWidget {
  const _Camera({required this.doing, required this.onPhoto, required this.onGallery});

  final String doing;
  final VoidCallback onPhoto, onGallery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), text = theme.textTheme, colors = theme.colorScheme;
    return Panel(
      padding: 0,
      child: SizedBox(
        height: 224,
        child: doing.isNotEmpty
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SoundBars(),
                  const SizedBox(height: 16),
                  Text(context.t(doing), style: text.titleMedium),
                ],
              )
            : Column(
                children: [
                  Expanded(
                    child: Press(
                      onTap: onPhoto,
                      child: ColoredBox(
                        color: Colors.transparent, // the whole field can be tapped
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: colors.onSurface, width: 2),
                              ),
                              child: CircleAvatar(
                                radius: 32,
                                backgroundColor: colors.primary,
                                child: Icon(
                                  CupertinoIcons.camera_fill,
                                  size: 26,
                                  color: colors.onPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(context.t('Take a photo'), style: text.titleMedium),
                          ],
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: colors.onSurfaceVariant,
                      textStyle: text.titleSmall,
                      minimumSize: const Size(120, 48),
                    ),
                    onPressed: onGallery,
                    child: Text(context.t('Gallery')),
                  ),
                  const SizedBox(height: 4),
                ],
              ),
      ),
    );
  }
}
