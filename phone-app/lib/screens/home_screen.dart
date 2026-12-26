import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../choices.dart';
import '../colour.dart';
import '../folders.dart';
import '../inbox.dart';
import '../look.dart';
import '../pc.dart';
import '../phone.dart';
import '../reel.dart';
import '../widgets/buddy.dart';
import '../widgets/playful.dart';
import '../widgets/reel_card.dart';
import 'reel_screen.dart';
import 'remind_sheet.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.inbox, this.open});

  final Inbox inbox;

  /// A reel that was just shared, shown right away.
  final Reel? open;

  @override
  State<HomeScreen> createState() => HomeScreenState();
}

class HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _words = TextEditingController(), _scroll = ScrollController();
  List<Reel>? _reels;
  Pairing? _pairing;
  bool _done = false, _searching = false;

  /// Which of the large cards is in the middle. Its colour lights the page.
  int _front = 0;

  /// Whether there is any reel at all, also a finished one.
  bool _any = false;

  /// The folder that is shown, or null for all of them.
  String? _folder;
  String? _notice;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.inbox.addListener(_refresh);
    _refresh();
    final open = widget.open;
    if (open != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open(open));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.inbox.removeListener(_refresh);
    _timer?.cancel();
    _words.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    } else {
      _timer?.cancel();
    }
  }

  /// Something was saved. The reel is shown when this phone reads it itself.
  Future<void> added(Reel? reel) => reel == null ? _refresh() : _open(reel);

  Future<void> _refresh() async {
    _timer?.cancel();
    final done = _done, inbox = widget.inbox;
    final (reels, notice) = await inbox.load(done: done);
    final pairing = inbox is Pc ? await inbox.pairing() : null;
    final any = reels.isNotEmpty || (inbox is Phone && (await inbox.everything()).isNotEmpty);
    if (!mounted || done != _done) return;
    setState(() {
      _any = any;
      _reels = reels;
      _pairing = pairing;
      _notice = notice;
      if (!reels.any((reel) => reel.folder == _folder)) _folder = null;
    });
    if (inbox is! Pc) return; // this phone tells us itself when something changes
    final soon = notice == null && reels.any((reel) => reel.busy);
    _timer?.cancel();
    _timer = Timer(Duration(seconds: soon ? 3 : 20), _refresh);
  }

  Future<void> _open(Reel reel) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReelScreen(inbox: widget.inbox, reel: reel, pairing: _pairing),
      ),
    );
    await _refresh();
  }

  /// What can be done with a reel without opening it.
  Future<void> _menu(Reel reel) async {
    final inbox = widget.inbox;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // A reel that is still being read has nothing to finish yet.
            if (reel.ready)
              MenuRow(
                icon: reel.done ? CupertinoIcons.arrow_uturn_left : CupertinoIcons.checkmark_circle,
                title: context.t(reel.done ? 'Move to To do' : 'Mark as done'),
                onTap: () => Navigator.pop(context, 'done'),
              ),
            if (reel.ready && inbox is Phone)
              MenuRow(
                icon: CupertinoIcons.bell,
                title: context.t('Remind me'),
                onTap: () => Navigator.pop(context, 'remind'),
              ),
            MenuRow(
              icon: CupertinoIcons.trash,
              title: context.t('Delete'),
              strong: true,
              onTap: () => Navigator.pop(context, 'delete'),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (chosen) {
      case 'done':
        await _finish(reel);
      case 'remind':
        await askWhenToRemind(context, inbox as Phone, reel);
      case 'delete':
        if (await confirmDelete(context, inbox) && mounted) await _remove(reel);
    }
  }

  /// Moves a reel to the other list. It can be taken back.
  Future<void> _finish(Reel reel) async {
    final messenger = ScaffoldMessenger.of(context), done = !reel.done;
    final undo = context.t('Undo'), said = context.t(done ? 'Moved to Done' : 'Moved to To do');
    setState(() => _reels?.remove(reel));
    if (await _try(() => widget.inbox.setDone(reel, done))) {
      messenger
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(said),
            persist: false,
            action: SnackBarAction(
              label: undo,
              onPressed: () async {
                await _try(() => widget.inbox.setDone(reel, !done));
                if (mounted) await _refresh();
              },
            ),
          ),
        );
    }
    if (mounted) await _refresh();
  }

  Future<void> _remove(Reel reel) async {
    setState(() => _reels?.remove(reel));
    Tools.of(context).alerts.forget(reel);
    await _try(() => widget.inbox.delete(reel));
    if (mounted) await _refresh();
  }

  Future<bool> _try(Future<void> Function() work) async {
    try {
      await work();
      return true;
    } on InboxProblem catch (problem) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.t(problem.message))));
      }
      return false;
    }
  }

  bool _matches(Reel reel) {
    if (_folder != null && reel.folder != _folder) return false;
    final all = [
      reel.title,
      reel.author,
      reel.note,
      reel.learned,
      reel.summary,
      reel.caption,
      reel.transcript,
      ...reel.ingredients.map((one) => one.item),
    ].join('\n').toLowerCase();
    return _words.text.toLowerCase().split(RegExp(r'\s+')).every(all.contains);
  }

  void _show(bool done) {
    setState(() {
      _done = done;
      _front = 0;
      _reels = null;
      _folder = null;
    });
    _refresh();
  }

  void _search(bool on) => setState(() {
    _searching = on;
    if (!on) _words.clear();
  });

  @override
  Widget build(BuildContext context) {
    final reels = _reels, notice = _notice ?? '';
    final theme = Theme.of(context), text = theme.textTheme, colors = theme.colorScheme;
    final looking = _words.text.trim().isNotEmpty;
    final shown = [...?reels?.where(_matches)];
    final used = [
      for (final folder in folders.keys)
        if (reels?.any((reel) => reel.folder == folder) ?? false) folder,
    ];
    // The newest ones are shown large, except among search results.
    final large = [if (!looking && !_done) ...shown.take(5)];
    final rest = shown.skip(large.length).toList();
    final front = large.isEmpty ? null : large[min(_front, large.length - 1)];
    final width = MediaQuery.sizeOf(context).width, columns = (width ~/ 210).clamp(2, 5);
    final cell = (width - 2 * Look.side - 12 * (columns - 1)) / columns;
    Widget card(Reel reel, {bool large = false, double away = 0}) => ReelCard(
      key: ValueKey(reel.code),
      reel: reel,
      inbox: widget.inbox,
      pairing: _pairing,
      large: large,
      away: away,
      onTap: () => _open(reel),
      onMore: () => _menu(reel),
    );
    final page = RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverAppBar(
            pinned: true,
            toolbarHeight: 64,
            titleSpacing: _searching ? Look.side : 0,
            // Clear at first, so that the colour of the reel shows through.
            backgroundColor: WidgetStateColor.resolveWith(
              (states) => states.contains(WidgetState.scrolledUnder)
                  ? colors.surface
                  : colors.surface.withValues(alpha: 0),
            ),
            title: _searching
                ? TextField(
                    controller: _words,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 11),
                      hintText: context.t('Search your reels'),
                      prefixIcon: const Icon(CupertinoIcons.search, size: 20),
                    ),
                  )
                : TextTabs(
                    choices: {false: context.t('To do'), true: context.t('Done')},
                    chosen: _done,
                    onChosen: _show,
                    style: text.headlineMedium,
                  ),
            actions: [
              IconButton(
                icon: Icon(_searching ? CupertinoIcons.xmark : CupertinoIcons.search),
                tooltip: context.t(_searching ? 'Clear' : 'Search'),
                onPressed: () => _search(!_searching),
              ),
              const SizedBox(width: 6),
            ],
          ),
          if (used.length > 1 || _folder != null)
            SliverToBoxAdapter(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(Look.side, 6, Look.side - 8, 0),
                child: Row(
                  children: [
                    for (final folder in [null, ...used])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: FilterButton(
                          label: context.t(folder ?? 'All'),
                          chosen: _folder == folder,
                          onTap: () => setState(() => _folder = _folder == folder ? null : folder),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (notice.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Look.side, 16, Look.side, 0),
              sliver: SliverToBoxAdapter(
                child: Panel(
                  color: colors.tertiaryContainer,
                  child: Text(
                    context.t(notice),
                    style: text.bodyMedium!.copyWith(color: colors.onTertiaryContainer),
                  ),
                ),
              ),
            ),
          if (reels != null && reels.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _done
                  ? const _Empty('Reels you finish are kept here.')
                  : _any
                  ? const _Empty('All done. Share a reel when you see one you like.')
                  : const _HowTo(),
            ),
          if (reels != null && reels.isNotEmpty && shown.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  context.t('Nothing found.'),
                  style: text.bodyLarge!.copyWith(color: colors.onSurfaceVariant),
                ),
              ),
            ),
          if (large.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.only(top: 16),
              sliver: SliverToBoxAdapter(
                child: _Stage(
                  // Another choice of reels begins at the first one again.
                  key: ValueKey(_folder),
                  count: large.length,
                  onFront: (front) => setState(() => _front = front),
                  card: (index, away) => card(large[index], large: true, away: away),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(Look.side, 24, Look.side, 28),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: 12,
                mainAxisSpacing: 20,
                mainAxisExtent: ReelCard.heightFor(context, cell),
              ),
              itemCount: reels == null ? 4 : rest.length,
              itemBuilder: (context, index) => reels == null
                  ? const _Loading()
                  : _FadeIn(key: ValueKey('in:${rest[index].code}'), child: card(rest[index])),
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      body: Stack(
        children: [
          if (front != null)
            InColour(
              reel: front,
              inbox: widget.inbox,
              builder: (context, mood) => _Light(Look.wash(mood, theme.brightness), _scroll),
            ),
          page,
        ],
      ),
    );
  }
}

/// The colour of a reel behind the top of the list. It goes up with the page.
class _Light extends StatelessWidget {
  const _Light(this.color, this.scroll);

  final Color color;
  final ScrollController scroll;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    return ListenableBuilder(
      listenable: scroll,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, scroll.hasClients ? -max(0.0, scroll.offset) : 0),
        child: child,
      ),
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: const Duration(milliseconds: 450),
        builder: (_, now, _) => Container(
          height: MediaQuery.sizeOf(context).height * 0.72,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [now!, surface.withValues(alpha: 0)],
            ),
          ),
        ),
      ),
    );
  }
}

/// The large cards, one after the other under the finger.
class _Stage extends StatefulWidget {
  const _Stage({super.key, required this.count, required this.card, required this.onFront});

  final int count;
  final Widget Function(int index, double away) card;
  final ValueChanged<int> onFront;

  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> {
  PageController? _pages;

  @override
  void didUpdateWidget(_Stage old) {
    super.didUpdateWidget(old);
    _measure();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _measure();
  }

  void _measure() {
    // On a tablet a card does not grow as wide as the screen.
    final width = MediaQuery.sizeOf(context).width;
    final part = min(widget.count == 1 ? 1.0 : 0.9, 420 / width);
    if (_pages?.viewportFraction == part) return;
    final old = _pages;
    _pages = PageController(viewportFraction: part, initialPage: old?.initialPage ?? 0);
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), pages = _pages!;
    final wide = size.width * pages.viewportFraction;
    return Container(
      height: min(wide * 1.22, size.height * 0.56),
      padding: const EdgeInsets.symmetric(horizontal: Look.side - 6),
      child: PageView.builder(
        controller: pages,
        padEnds: false, // the first card begins where everything else does
        clipBehavior: Clip.none,
        itemCount: widget.count,
        onPageChanged: (front) {
          HapticFeedback.selectionClick();
          widget.onFront(front);
        },
        itemBuilder: (context, index) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: ListenableBuilder(
            listenable: pages,
            builder: (context, _) {
              final now = pages.position.hasContentDimensions ? pages.page ?? 0 : 0.0;
              return widget.card(index, (index - now).clamp(-1.0, 1.0));
            },
          ),
        ),
      ),
    );
  }
}

/// The shape of a card, for the moment before the list is there.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const AspectRatio(
        aspectRatio: 3 / 4,
        child: Panel(child: SizedBox.expand()),
      ),
      const SizedBox(height: 10),
      Container(
        width: 110,
        height: 13,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(5),
        ),
      ),
    ],
  );
}

class _FadeIn extends StatelessWidget {
  const _FadeIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0, end: 1),
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOut,
    builder: (_, value, child) => Opacity(opacity: value, child: child),
    child: child,
  );
}

class _Empty extends StatelessWidget {
  const _Empty(this.words);

  final String words;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(36),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Buddy(size: 112),
        const SizedBox(height: 14),
        Text(
          context.t(words),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ],
    ),
  );
}

/// How to share the first reel, shown while there is none.
class _HowTo extends StatelessWidget {
  const _HowTo();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Look.side + 6, 28, Look.side + 6, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Buddy(size: 104),
          const SizedBox(height: 14),
          Text(context.t('Your first reel'), style: text.headlineMedium),
          const SizedBox(height: 18),
          for (final (index, step) in [
            context.t('Open a reel in Instagram.'),
            context.t('Tap Share and pick Reel Inbox.'),
            context.t('Come back here for the summary.'),
          ].indexed)
            NumberedLine(index + 1, step),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => launchUrl(
              Uri.https('www.instagram.com', '/'),
              mode: LaunchMode.externalApplication,
            ),
            child: Text(context.t('Open Instagram')),
          ),
        ],
      ),
    );
  }
}

/// A step of an explanation.
class NumberedLine extends StatelessWidget {
  const NumberedLine(this.number, this.step, {super.key});

  final int number;
  final String step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '$number',
              style: theme.textTheme.titleMedium!.copyWith(color: theme.colorScheme.secondary),
            ),
          ),
          Expanded(child: Text(step, style: theme.textTheme.bodyLarge)),
        ],
      ),
    );
  }
}
