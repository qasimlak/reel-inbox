import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../choices.dart';
import '../colour.dart';
import '../food.dart';
import '../inbox.dart';
import '../look.dart';
import '../pc.dart';
import '../phone.dart';
import '../reel.dart';
import '../results.dart';
import '../summary.dart';
import '../widgets/cover.dart';
import '../widgets/playful.dart';
import 'ask_screen.dart';
import 'kitchen_screen.dart';
import 'reality_check.dart';
import 'remind_sheet.dart';
import 'result_sheet.dart';
import 'shopping_screen.dart';
import 'steps_screen.dart';
import 'watch_screen.dart';

/// Everything about one reel, on a page in the colour of its picture.
class ReelScreen extends StatelessWidget {
  const ReelScreen({super.key, required this.inbox, required this.reel, this.pairing});

  final Inbox inbox;
  final Reel reel;
  final Pairing? pairing;

  @override
  Widget build(BuildContext context) => InColour(
    reel: reel,
    inbox: inbox,
    builder: (context, colour) => Theme(
      data: Look.world(context, colour),
      child: _ReelPage(inbox: inbox, reel: reel, pairing: pairing),
    ),
  );
}

class _ReelPage extends StatefulWidget {
  const _ReelPage({required this.inbox, required this.reel, this.pairing});

  final Inbox inbox;
  final Reel reel;
  final Pairing? pairing;

  @override
  State<_ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends State<_ReelPage> {
  final _scroll = ScrollController();
  final _check = GlobalKey<RealityCheckState>();
  bool _busy = false;
  String? _tab;
  late Reel reel = widget.reel;
  late final Tools _tools;

  /// The picture has scrolled away, and the bar shows the title.
  bool _shut = false;

  /// How this maker's other reels did.
  Record? _record;

  /// How many people to cook for, or how many times the recipe when the reel names no number.
  int? _people;

  /// Ingredients that are at home already, by their place in the recipe.
  final _athome = <int>{};

  List<Ingredient> get _needs => [
    for (final one in reel.ingredients)
      one.times((_people ?? _usual) / (reel.serves == 0 ? 1 : reel.serves)),
  ];

  int get _usual => reel.serves == 0 ? 1 : reel.serves;

  @override
  void initState() {
    super.initState();
    _tools = Tools.of(context); // needed while closing, when it can no longer be looked up
    widget.inbox.addListener(_update);
    _scroll.addListener(() {
      final shut = _scroll.offset > _pictureHeight * 0.55;
      if (shut != _shut) setState(() => _shut = shut);
    });
    _update();
  }

  @override
  void dispose() {
    widget.inbox.removeListener(_update);
    _scroll.dispose();
    super.dispose();
  }

  double get _pictureHeight {
    final size = MediaQuery.sizeOf(context);
    // Whole pixels, so that no line shows where the picture meets the page.
    final dots = MediaQuery.devicePixelRatioOf(context);
    return (min(size.width * 1.3, size.height * 0.6) * dots).floor() / dots;
  }

  /// Follows a reel that this phone is reading right now.
  Future<void> _update() async {
    final inbox = widget.inbox;
    if (inbox is! Phone) return;
    final now = await inbox.find(reel.code), all = await inbox.everything();
    if (now == null || !mounted) return;
    if (reel.busy && now.ready && !now.busy) HapticFeedback.mediumImpact();
    setState(() {
      reel = now;
      _record = recordsOf(
        all.where((one) => one.author.toLowerCase() == now.author.toLowerCase()),
      ).firstOrNull;
    });
  }

  /// Does one thing, then goes back to the list, which shows the result.
  Future<void> _do(Future<void> Function() work, {bool party = false}) async {
    setState(() => _busy = true);
    String? problem;
    try {
      await work();
    } on InboxProblem catch (found) {
      problem = found.message;
    }
    if (!mounted) return;
    if (problem == null) {
      if (party) celebrate(context);
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
      _say(context.t(problem));
    }
  }

  Future<void> _finish() {
    final done = !reel.done, inbox = widget.inbox, ask = done && reel.result == null;
    return _do(party: done, () async {
      await inbox.setDone(reel, done);
      if (ask && inbox is Phone && mounted) await askHowItWent(context, inbox, reel);
    });
  }

  Future<void> _again() async {
    final inbox = widget.inbox;
    if (inbox is Phone) {
      await inbox.prepare(reel, pictures: reel.usesPictures); // stay here and follow it
    } else {
      await _do(() => inbox.prepare(reel));
    }
  }

  Future<void> _attach() async {
    final video = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (video != null) await (widget.inbox as Phone).attach(reel, video.path);
  }

  Future<void> _delete() async {
    if (!await confirmDelete(context, widget.inbox)) return;
    _tools.alerts.forget(reel);
    await _do(() => widget.inbox.delete(reel));
  }

  void _say(String text, [SnackBarAction? action]) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(text), persist: false, action: action));

  /// Plays the reel here when its video is on this phone, otherwise where it came from.
  Future<void> _watch() async {
    final inbox = widget.inbox;
    final file = inbox is Phone ? await inbox.video(reel) : null;
    if (!mounted) return;
    if (file != null) return _push(WatchScreen(reel: reel, file: file));
    if (reel.url.isNotEmpty) {
      await launchUrl(Uri.parse(reel.url), mode: LaunchMode.externalApplication);
    }
  }

  void _toCheck() {
    final place = _check.currentContext;
    if (place == null) return;
    Scrollable.ensureVisible(
      place,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      alignment: 0.12,
    );
    if (reel.check == null) _check.currentState?.run();
  }

  Future<void> _addToList() async {
    final needs = [
      for (final (index, one) in _needs.indexed)
        if (!_athome.contains(index)) one,
    ];
    HapticFeedback.mediumImpact();
    await _tools.shopping.add(needs, from: reel.title);
    if (!mounted) return;
    _say(
      context.t('Added to your shopping list.'),
      SnackBarAction(label: context.t('Open'), onPressed: () => _push(const ShoppingScreen())),
    );
  }

  /// For reels from before the app kept ingredients.
  Future<void> _sort() async {
    setState(() => _busy = true);
    String? problem;
    try {
      await (widget.inbox as Phone).sort(reel);
    } on InboxProblem catch (found) {
      problem = found.message;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem != null) return _say(context.t(problem));
    if (reel.ingredients.isEmpty) _say(context.t('This reel has no ingredients.'));
  }

  Future<void> _push(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _tick(int point, int all) async {
    final ticked = reel.ticked;
    if (!ticked.remove(point)) ticked.add(point);
    HapticFeedback.selectionClick();
    // Shown at once; the phone's memory follows.
    setState(() => reel = Reel({...reel.json, 'ticked': ticked.toList()}));
    if (ticked.length == all) celebrate(context);
    await (widget.inbox as Phone).tick(reel, ticked);
  }

  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.lightImpact();
    if (mounted) _say(context.t('Copied'));
  }

  void _send() => SharePlus.instance.share(ShareParams(text: reel.forAi()));

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      bottomNavigationBar: reel.busy ? null : _actions(),
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          _picture(),
          SliverToBoxAdapter(child: _body()),
        ],
      ),
    ),
  );

  Widget _picture() {
    final text = Theme.of(context).textTheme, title = context.t(reel.title);
    final surface = Theme.of(context).colorScheme.surface;
    Widget button(IconData icon, String name, VoidCallback? onTap) => IconButton(
      icon: Icon(
        icon,
        color: Colors.white,
        shadows: _shut ? null : const [Shadow(color: Color(0x80000000), blurRadius: 10)],
      ),
      tooltip: name,
      onPressed: onTap,
    );
    return SliverAppBar(
      pinned: true,
      expandedHeight: _pictureHeight,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      leading: button(
        context.urdu ? CupertinoIcons.arrow_right : CupertinoIcons.arrow_left,
        context.t('Back'),
        () => Navigator.maybePop(context),
      ),
      titleSpacing: 0,
      title: AnimatedOpacity(
        opacity: _shut ? 1 : 0,
        duration: const Duration(milliseconds: 160),
        child: ExcludeSemantics(
          child: _shut ? Text(title, maxLines: 1, style: text.titleMedium) : null,
        ),
      ),
      actions: [
        button(CupertinoIcons.trash, context.t('Delete'), _busy ? null : _delete),
        const SizedBox(width: 6),
      ],
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: GestureDetector(
          onTap: _watch,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Hero(
                tag: 'cover:${reel.code}',
                child: Cover(reel: reel, inbox: widget.inbox, pairing: widget.pairing),
              ),
              // The picture runs out into the page.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0x59000000),
                      surface.withValues(alpha: 0),
                      surface.withValues(alpha: 0.72),
                      surface,
                    ],
                    stops: const [0, 0.36, 0.72, 0.97],
                  ),
                ),
              ),
              // Gone before it would reach the buttons at the top.
              ListenableBuilder(
                listenable: _scroll,
                builder: (_, child) {
                  final way = _scroll.hasClients ? _scroll.offset / _pictureHeight : 0.0;
                  return Opacity(opacity: (1 - (way - 0.3) / 0.2).clamp(0, 1), child: child);
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(Look.side, 90, Look.side, 18),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              [
                                if (reel.folder.isNotEmpty) context.t(reel.folder),
                                if (reel.author.isNotEmpty) context.apart(reel.by),
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.titleSmall!.copyWith(color: const Color(0xFFE4E4E6)),
                            ),
                            const SizedBox(height: 6),
                            Flexible(child: Poster(title, size: 46, lines: 4)),
                          ],
                        ),
                      ),
                      if (reel.url.isNotEmpty || reel.file.isNotEmpty) ...[
                        const SizedBox(width: 14),
                        Semantics(
                          button: true,
                          label: context.t('Watch the reel'),
                          child: const DecoratedBox(
                            decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(18, 16, 14, 16),
                              child: Icon(CupertinoIcons.play_fill, size: 24, color: Look.ink),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    final theme = Theme.of(context), text = theme.textTheme, colors = theme.colorScheme;
    final inbox = widget.inbox, ready = reel.ready && !reel.busy;
    final tabs = {
      if (reel.ingredients.isNotEmpty) 'Ingredients': _needs.join('\n'),
      if (reel.summary.isNotEmpty) 'Summary': reel.summary,
      if (reel.transcript.isNotEmpty) 'Spoken': reel.transcript,
      if (reel.caption.isNotEmpty) 'Caption': reel.caption,
    };
    final tab = tabs.containsKey(_tab) ? _tab : tabs.keys.firstOrNull;
    Widget inside(Widget child, {double top = 16}) =>
        Padding(padding: EdgeInsets.fromLTRB(Look.side, top, Look.side, 0), child: child);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (inbox is Phone && ready) _shortcuts(inbox),
        if (_record case final record? when ready) inside(_Trust(record)),
        if (inbox is Phone && ready && (reel.done || reel.result != null))
          inside(_howItWent(inbox)),
        if (reel.note.isNotEmpty)
          inside(
            Text(
              context.t('You asked: {note}', {'note': reel.note}),
              style: text.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        if (reel.busy) inside(_progress()),
        if (reel.problem.isNotEmpty && !reel.busy)
          inside(
            Panel(
              color: colors.tertiaryContainer,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.t('Needs attention'),
                    style: text.titleMedium!.copyWith(color: colors.onTertiaryContainer),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.t(reel.problem),
                    style: text.bodyLarge!.copyWith(color: colors.onTertiaryContainer),
                  ),
                ],
              ),
            ),
          ),
        if (tab != null) ...[
          const SizedBox(height: 8),
          if (tabs.length > 1)
            TextTabs(
              choices: {for (final name in tabs.keys) name: context.t(name)},
              chosen: tab,
              onChosen: (name) => setState(() => _tab = name),
            ),
          inside(
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: KeyedSubtree(
                key: ValueKey(tab),
                child: switch (tab) {
                  'Ingredients' => _ingredients(),
                  'Summary' => _Summary(
                    summary: reel.summary,
                    ticked: reel.ticked,
                    onTick: inbox is Phone && !reel.busy ? _tick : null,
                    onCopy: _copy,
                  ),
                  _ => _Selectable(tabs[tab]!),
                },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Look.side - 12, 6, Look.side, 0),
            child: Wrap(
              children: [
                _quiet(CupertinoIcons.doc_on_doc, 'Copy', () => _copy(tabs[tab]!)),
                if (ready && inbox is Phone && !reel.usesPictures)
                  _quiet(
                    CupertinoIcons.eye,
                    'Look at the pictures too',
                    () => inbox.prepare(reel, pictures: true),
                  ),
                // Reels from before the app knew the moment of each step.
                if (ready && inbox is Phone && reel.points.isNotEmpty && !reel.timed)
                  _quiet(
                    CupertinoIcons.film,
                    'Add a clip to every step',
                    () => inbox.prepare(reel, pictures: reel.usesPictures),
                  ),
                if (ready && inbox is Phone && reel.folder.isEmpty)
                  _quiet(CupertinoIcons.list_bullet, 'Find the ingredients', _busy ? null : _sort),
              ],
            ),
          ),
        ],
        if (reel.pictures.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: SizedBox(
              height: 240,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Look.side),
                itemCount: reel.pictures.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (_, index) => ClipRRect(
                  borderRadius: BorderRadius.circular(Look.round),
                  child: SizedBox(
                    width: 135,
                    child: Cover(
                      reel: reel,
                      inbox: inbox,
                      pairing: widget.pairing,
                      path: reel.pictures[index],
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (inbox is Phone && ready)
          RealityCheck(
            key: _check,
            phone: inbox,
            reel: reel,
            onOpen: (other) => _push(ReelScreen(inbox: inbox, reel: other)),
          ),
        const SizedBox(height: 32),
      ],
    );
  }

  Widget _quiet(IconData icon, String name, VoidCallback? onTap) => TextButton.icon(
    icon: Icon(icon, size: 18),
    label: Text(context.t(name)),
    style: TextButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
      textStyle: Theme.of(context).textTheme.titleSmall,
    ),
    onPressed: onTap,
  );

  Widget _shortcuts(Phone phone) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final button in [
          IconAction(
            icon: CupertinoIcons.chat_bubble,
            label: context.t('Ask'),
            // It keeps the colour of the reel.
            onTap: () => _push(
              Theme(
                data: Theme.of(context),
                child: AskScreen(phone: phone, reel: reel),
              ),
            ),
          ),
          IconAction(
            icon: CupertinoIcons.checkmark_shield,
            label: context.t('Is it true?'),
            onTap: _toCheck,
          ),
          IconAction(
            icon: reel.reminder == null ? CupertinoIcons.bell : CupertinoIcons.bell_fill,
            label: context.t('Remind me'),
            on: reel.reminder != null,
            onTap: () => askWhenToRemind(context, phone, reel),
          ),
          IconAction(icon: CupertinoIcons.paperplane, label: context.t('Send'), onTap: _send),
        ])
          Expanded(child: button),
      ],
    ),
  );

  Widget _howItWent(Phone phone) {
    final text = Theme.of(context).textTheme, result = reel.result;
    return Press(
      onTap: () => askHowItWent(context, phone, reel),
      child: Panel(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (result == null)
                    Text(context.t('Did it work for you?'), style: text.titleMedium)
                  else
                    ResultLine(result),
                  if (reel.learned.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      reel.learned,
                      textDirection: directionOf(reel.learned),
                      style: text.bodyLarge,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(
              context.urdu ? CupertinoIcons.chevron_left : CupertinoIcons.chevron_right,
              size: 17,
            ),
          ],
        ),
      ),
    );
  }

  /// The ingredients for the chosen number of people. What is at home can be left out.
  Widget _ingredients() {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    final needs = _needs, people = _people ?? _usual, left = needs.length - _athome.length;
    Widget step(IconData icon, String name, VoidCallback? onTap) => IconButton.outlined(
      style: IconButton.styleFrom(side: BorderSide(color: colors.outline)),
      icon: Icon(icon, size: 18),
      tooltip: context.t(name),
      onPressed: onTap,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reel.serves == 0
                        ? context.t('{n} times the recipe', {'n': people})
                        : context.t(people == 1 ? 'For 1 person' : 'For {n} people', {'n': people}),
                    style: text.titleLarge,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.t('Tap what you have at home.'),
                    style: text.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            step(
              CupertinoIcons.minus,
              'Less',
              people > 1 ? () => setState(() => _people = people - 1) : null,
            ),
            step(
              CupertinoIcons.plus,
              'More',
              people < 50 ? () => setState(() => _people = people + 1) : null,
            ),
          ],
        ),
        const SizedBox(height: 10),
        for (final (index, one) in needs.indexed) ...[
          if (index > 0) const Divider(),
          Semantics(
            checked: _athome.contains(index),
            child: Press(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _athome.remove(index) || _athome.add(index));
              },
              child: ColoredBox(
                color: Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    children: [
                      Tick(on: _athome.contains(index)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          one.item,
                          style: text.bodyLarge!.copyWith(
                            color: _athome.contains(index) ? colors.onSurfaceVariant : null,
                            decoration: _athome.contains(index) ? TextDecoration.lineThrough : null,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        one.measure,
                        textDirection: directionOf(one.measure),
                        style: text.titleMedium!.copyWith(color: colors.secondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        OutlinedButton.icon(
          icon: const Icon(CupertinoIcons.cart_badge_plus, size: 21),
          label: Text(context.t('Add {n} to the shopping list', {'n': left})),
          onPressed: left == 0 ? null : _addToList,
        ),
      ],
    );
  }

  Widget _progress() {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    return Panel(
      child: Row(
        children: [
          const SoundBars(),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t(reel.stage.isEmpty ? 'Waiting for its turn' : reel.stage),
                  style: text.titleMedium,
                ),
                if (widget.inbox is Phone) ...[
                  const SizedBox(height: 2),
                  Text(
                    context.t(
                      defaultTargetPlatform == TargetPlatform.android
                          ? 'You can leave the app. I will tell you when it is ready.'
                          : 'Keep the app open. If you leave, I carry on when you are back.',
                    ),
                    style: text.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The one thing to do next, and marking the reel as done.
  Widget _actions() {
    final inbox = widget.inbox, food = reel.folder == 'Food' || reel.ingredients.isNotEmpty;
    final Widget first, second;
    if (reel.ready) {
      first = OutlinedButton.icon(
        icon: Icon(
          reel.done ? CupertinoIcons.arrow_uturn_left : CupertinoIcons.checkmark_alt,
          size: 20,
        ),
        label: Text(context.t(reel.done ? 'To do' : 'Done')),
        onPressed: _busy ? null : _finish,
      );
      second = inbox is Phone && reel.points.isNotEmpty
          ? FilledButton(
              style: Look.loud(context),
              onPressed: () => _push(StepsScreen(phone: inbox, reel: reel, ingredients: _needs)),
              child: FittedBox(child: Text(context.t(food ? 'Cook' : 'Step by step'))),
            )
          : FilledButton(
              onPressed: _send,
              child: FittedBox(child: Text(context.t('Send to Claude or Gemini'))),
            );
    } else {
      first = OutlinedButton(onPressed: _busy ? null : _again, child: Text(context.t('Try again')));
      second = inbox is Phone
          ? FilledButton(
              onPressed: _attach,
              child: FittedBox(child: Text(context.t('Choose the video'))),
            )
          : const SizedBox.shrink();
    }
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Look.side, 10, Look.side, 10),
          child: Row(
            children: [
              first,
              const SizedBox(width: 10),
              Expanded(child: second),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks before a reel is gone for good.
Future<bool> confirmDelete(BuildContext context, Inbox inbox) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Delete this reel?')),
        content: Text(
          context.t(
            inbox is Phone
                ? 'It is removed from this phone. This cannot be undone.'
                : 'It is removed from your PC. This cannot be undone.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.t('Cancel')),
          ),
          FilledButton(
            style: Look.loud(context),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t('Delete')),
          ),
        ],
      ),
    ) ??
    false;

/// How this maker's reels did for the person before.
class _Trust extends StatelessWidget {
  const _Trust(this.record);

  final Record record;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final reel in record.tried.take(4))
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 4),
          child: Icon(reel.result!.icon, size: 18, color: reel.result!.color),
        ),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          context.t('{n} of {all} reels from {by} worked for you.', {
            'n': record.worked,
            'all': record.tried.length,
            'by': context.apart(record.by),
          }),
          style: Theme.of(context).textTheme.titleSmall,
        ),
      ),
    ],
  );
}

class _Selectable extends StatelessWidget {
  const _Selectable(this.words, {this.style});

  final String words;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => SelectableText(
    words,
    textDirection: directionOf(words),
    style: style ?? Theme.of(context).textTheme.bodyLarge,
  );
}

/// The summary with its steps to tick off and its code to copy.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.summary,
    required this.ticked,
    required this.onTick,
    required this.onCopy,
  });

  final String summary;
  final Set<int> ticked;
  final void Function(int point, int all)? onTick;
  final void Function(String text) onCopy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    final parts = partsOf(summary);
    final points = parts.whereType<Point>().toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final part in parts)
          switch (part) {
            Words(:final isHeading) => Padding(
              padding: EdgeInsets.only(top: isHeading ? 10 : 0, bottom: 10),
              child: _Selectable(part.text, style: isHeading ? text.titleMedium : null),
            ),
            Point() => _point(context, part, points.indexOf(part), points.length),
            Code() => Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.only(left: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF1B1C20),
                borderRadius: BorderRadius.circular(Look.round),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: SelectableText(
                        part.text,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 13.5,
                          height: 1.55,
                          color: Color(0xFFE9E8E4),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(CupertinoIcons.doc_on_doc, size: 18, color: Colors.white70),
                    tooltip: context.t('Copy the code'),
                    onPressed: () => onCopy(part.text),
                  ),
                ],
              ),
            ),
          },
        if (points.length > 1 && onTick != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                Expanded(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: ticked.length / points.length),
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOutCubic,
                    builder: (_, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(2),
                      color: colors.onSurface,
                      backgroundColor: colors.outlineVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  context.t('{n} of {all}', {'n': ticked.length, 'all': points.length}),
                  style: text.titleSmall,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _point(BuildContext context, Point point, int index, int all) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final done = ticked.contains(index), tick = onTick;
    final row = Directionality(
      textDirection: directionOf(point.text),
      child: ColoredBox(
        color: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Tick(on: done, mark: point.mark),
              const SizedBox(width: 14),
              Expanded(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style: theme.textTheme.bodyLarge!.copyWith(
                    color: done ? colors.onSurfaceVariant : colors.onSurface,
                    decoration: done ? TextDecoration.lineThrough : null,
                  ),
                  child: Text(point.text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (tick == null) return row;
    return Semantics(
      checked: done,
      child: Press(onTap: () => tick(index, all), child: row),
    );
  }
}
