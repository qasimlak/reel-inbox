import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../choices.dart';
import '../inbox.dart';
import '../phone.dart';
import '../reel.dart';
import 'add_reel.dart';
import 'home_screen.dart';
import 'kitchen_screen.dart';
import 'me_screen.dart';
import 'settings_screen.dart';
import 'shopping_screen.dart';

typedef _Place = ({String name, IconData icon, IconData chosen, Widget page});

/// The main screens and the bar at the bottom that switches between them.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.inbox, required this.onForgotten, this.open});

  final Inbox inbox;

  /// A reel that was just shared, shown right away.
  final Reel? open;
  final VoidCallback onForgotten;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  final _home = GlobalKey<HomeScreenState>();
  int _at = 0;

  Future<void> _add() async {
    HapticFeedback.lightImpact();
    final reel = await addReel(context, widget.inbox);
    if (!mounted) return;
    setState(() => _at = 0);
    await _home.currentState?.added(reel);
  }

  void _go(int at) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() => _at = at);
  }

  @override
  Widget build(BuildContext context) {
    final shopping = Tools.of(context).shopping, inbox = widget.inbox;
    final colors = Theme.of(context).colorScheme;
    final places = <_Place>[
      (
        name: 'Reels',
        icon: CupertinoIcons.square_grid_2x2,
        chosen: CupertinoIcons.square_grid_2x2_fill,
        page: HomeScreen(key: _home, inbox: inbox, open: widget.open),
      ),
      if (inbox is Phone) ...[
        (
          name: 'Kitchen',
          icon: CupertinoIcons.flame,
          chosen: CupertinoIcons.flame_fill,
          page: KitchenScreen(phone: inbox),
        ),
        (
          name: 'Shopping',
          icon: CupertinoIcons.cart,
          chosen: CupertinoIcons.cart_fill,
          page: const ShoppingScreen(),
        ),
        (
          name: 'You',
          icon: CupertinoIcons.person_crop_circle,
          chosen: CupertinoIcons.person_crop_circle_fill,
          page: MeScreen(phone: inbox, onForgotten: widget.onForgotten),
        ),
      ] else
        (
          name: 'Settings',
          icon: CupertinoIcons.gear,
          chosen: CupertinoIcons.gear_solid,
          page: SettingsScreen(inbox: inbox, onForgotten: widget.onForgotten),
        ),
    ];
    final buttons = [
      for (final (index, place) in places.indexed)
        Expanded(
          child: _BarButton(place: place, chosen: index == _at, onTap: () => _go(index)),
        ),
    ];
    return PopScope(
      canPop: _at == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _at = 0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _at,
          children: [
            // A page that is not showing does not move, which spares the battery.
            for (final (index, place) in places.indexed)
              TickerMode(enabled: index == _at, child: place.page),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(color: colors.surface),
          child: SafeArea(
            top: false,
            child: ListenableBuilder(
              listenable: shopping,
              builder: (context, _) => SizedBox(
                height: 60,
                child: Row(
                  children: [
                    ...buttons.take(places.length ~/ 2),
                    Expanded(
                      child: Center(
                        child: IconButton.filled(
                          onPressed: _add,
                          tooltip: context.t('Add a reel'),
                          style: IconButton.styleFrom(
                            fixedSize: const Size(54, 40),
                            foregroundColor: colors.onPrimary,
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(CupertinoIcons.add, size: 22),
                        ),
                      ),
                    ),
                    ...buttons.skip(places.length ~/ 2),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.place, required this.chosen, required this.onTap});

  final _Place place;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), shopping = Tools.of(context).shopping;
    final color = chosen ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: chosen,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: place.name == 'Shopping' && shopping.left > 0,
              backgroundColor: theme.colorScheme.secondary,
              textColor: theme.colorScheme.onSecondary,
              label: Text('${shopping.left}'),
              child: Icon(chosen ? place.chosen : place.icon, size: 24, color: color),
            ),
            const SizedBox(height: 4),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                child: Text(
                  context.t(place.name),
                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
                  style: theme.textTheme.labelSmall!.copyWith(color: color),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
