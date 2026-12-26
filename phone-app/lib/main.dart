import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'alerts.dart';
import 'choices.dart';
import 'food.dart';
import 'host.dart';
import 'inbox.dart';
import 'incoming.dart';
import 'instagram.dart';
import 'links.dart';
import 'look.dart';
import 'pc.dart';
import 'phone.dart';
import 'reel.dart';
import 'screens/save_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/shell.dart';

void main() {
  LicenseRegistry.addLicense(() async* {
    WidgetsFlutterBinding.ensureInitialized();
    final words = await rootBundle.loadString('assets/fonts/LICENSE.txt');
    yield LicenseEntryWithLineBreaks(const ['Roboto Condensed'], words);
  });
  runApp(ReelInboxApp(phone: Phone(), pc: Pc()));
}

class ReelInboxApp extends StatefulWidget {
  const ReelInboxApp({super.key, required this.phone, required this.pc});

  final Phone phone;
  final Pc pc;

  @override
  State<ReelInboxApp> createState() => _ReelInboxAppState();
}

class _ReelInboxAppState extends State<ReelInboxApp> {
  final _choices = Choices(), _shopping = ShoppingList(), _alerts = Alerts();

  @override
  Widget build(BuildContext context) => Tools(
    choices: _choices,
    shopping: _shopping,
    alerts: _alerts,
    child: ListenableBuilder(
      listenable: _choices,
      builder: (context, _) => MaterialApp(
        title: 'Reel Inbox',
        debugShowCheckedModeBanner: false,
        theme: Look.theme(Brightness.light, urdu: _choices.urdu),
        darkTheme: Look.theme(Brightness.dark, urdu: _choices.urdu),
        locale: Locale(_choices.urdu ? 'ur' : 'en'),
        supportedLocales: const [Locale('en'), Locale('ur')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Start(phone: widget.phone, pc: widget.pc),
      ),
    ),
  );
}

/// Decides what to show: the save screen for a share, otherwise the inbox or setting up.
class Start extends StatefulWidget {
  const Start({super.key, required this.phone, required this.pc});

  final Phone phone;
  final Pc pc;

  @override
  State<Start> createState() => _StartState();
}

class _StartState extends State<Start> {
  late final _tools = Tools.of(context);
  bool _checked = false;

  /// The phone or the PC, whichever was set up last. Only one is in use at a time.
  Inbox? _inbox;
  Source? _shared;

  /// A reel to show right away, and how often that happened, so the same one can be shown again.
  Reel? _open;
  int _opened = 0;
  String _onWidget = '';

  @override
  void initState() {
    super.initState();
    final phone = widget.phone, choices = _tools.choices;
    phone
      ..language = (() => choices.writeIn)
      ..holdTitle = (() => translate('Reading your reel', urdu: choices.urdu))
      ..onFinished = _tell
      ..addListener(_showOnWidget);
    choices.addListener(_showOnWidget);
    _begin();
  }

  @override
  void dispose() {
    widget.phone.removeListener(_showOnWidget);
    _tools.choices.removeListener(_showOnWidget);
    super.dispose();
  }

  Future<void> _begin() async {
    await _tools.choices.load();
    await _tools.shopping.load();
    await _check();
    Incoming.listen((source) {
      if (source is SharedText) return _receive(source.text);
      if (mounted) _save(source);
    });
    await _tools.alerts.start(_show);
  }

  Future<void> _check() async {
    final onPhone = await widget.phone.key() != null;
    final onPc = await widget.pc.pairing() != null;
    if (!mounted) return;
    setState(() {
      _checked = true;
      _inbox = onPhone ? widget.phone : (onPc ? widget.pc : null);
    });
    _showOnWidget();
  }

  /// A reel is read. Only worth a notification when the person is not looking at the app.
  void _tell(Reel reel) {
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) return;
    final urdu = _tools.choices.urdu, worked = reel.problem.isEmpty;
    _tools.alerts.show(
      reel,
      translate(worked ? 'Your reel is ready' : 'A reel needs your help', urdu: urdu),
      worked ? reel.title : translate(reel.problem, urdu: urdu),
    );
  }

  /// Opens the reel whose notification was tapped.
  Future<void> _show(String code) async {
    final reel = await widget.phone.find(code);
    if (reel == null || !mounted || _inbox != widget.phone) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {
      _shared = null;
      _open = reel;
      _opened++;
    });
  }

  /// Keeps the home screen widget in step with the list.
  Future<void> _showOnWidget() async {
    if (_inbox != widget.phone) return;
    final (reels, _) = await widget.phone.load(done: false);
    final title = reels.isEmpty
        ? translate('Nothing waiting. Bring me a reel!', urdu: _tools.choices.urdu)
        : translate('{n} to use', urdu: _tools.choices.urdu, fill: {'n': reels.length});
    final names = [for (final reel in reels.take(3)) reel.title];
    if (_onWidget == '$title$names') return;
    _onWidget = '$title$names';
    await Host.widget(title, names);
  }

  void _save(Source source) {
    // A reel may be open on top; the new one must not hide behind it.
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => _shared = source);
  }

  void _receive(String text) {
    if (!mounted) return;
    final pairing = Pairing.parse(text);
    if (pairing != null) {
      _confirm(pairing);
    } else if (_inbox is Pc ? Instagram.find(text) != null : findLink(text) != null) {
      _save(SharedText(text));
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.t('That has no video link in it.'))));
    }
  }

  // A web page could open this link too, so the person decides.
  Future<void> _confirm(Pairing pairing) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Connect to this PC?')),
        content: Text(
          [
            context.t('Reels you share will go to {pc}.', {'pc': pairing.address.host}),
            if (_inbox == widget.phone)
              context.t('Gemini is no longer used, and your key is removed from this phone.'),
            context.t('Only continue if you just scanned the code on your own PC.'),
          ].join(' '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t('Connect')),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    var said = 'Connected to your PC.';
    try {
      await widget.pc.connect(pairing);
      await widget.phone.forgetKey();
      await widget.pc.sendWaiting();
    } on PcUnreachable {
      said = 'Could not reach the PC. Use the same Wi-Fi and try again.';
    } on PcRefused catch (refused) {
      said = refused.message;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t(said))));
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked) return const Scaffold();
    final inbox = _inbox, shared = _shared;
    if (inbox == null) {
      return SetupScreen(
        phone: widget.phone,
        onReady: () async {
          await widget.pc.disconnect();
          await _check();
        },
        onCode: _receive,
      );
    }
    // Videos are read on the phone itself; the PC takes them on its own page.
    if (shared != null && (shared is SharedText || inbox is Phone)) {
      return SaveScreen(
        key: ValueKey(shared),
        inbox: inbox,
        source: shared,
        shared: true,
        onClose: (reel) {
          // Without a reel to show, go back to Instagram, where the person was.
          if (reel == null) Host.leave();
          setState(() {
            _shared = null;
            _open = reel;
            _opened++;
          });
        },
      );
    }
    return Shell(key: ValueKey(_opened), inbox: inbox, open: _open, onForgotten: _check);
  }
}
