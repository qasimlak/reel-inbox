import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../choices.dart';
import '../inbox.dart';
import '../look.dart';
import '../phone.dart';
import '../widgets/buddy.dart';
import 'connect_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';

/// The first screen: a free Gemini key makes the phone work alone. A PC is the other way.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key, required this.phone, required this.onReady, required this.onCode});

  final Phone phone;
  final VoidCallback onReady;
  final void Function(String text) onCode;

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  static final _keyPage = Uri.https('aistudio.google.com', '/apikey');

  final _key = TextEditingController();
  bool _checking = false;
  String? _problem;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _use() async {
    final key = _key.text.trim();
    if (key.isEmpty) return setState(() => _problem = 'Paste your key here first.');
    setState(() {
      _checking = true;
      _problem = null;
    });
    try {
      await widget.phone.useKey(key);
      if (mounted) widget.onReady();
    } on InboxProblem catch (problem) {
      if (mounted) {
        setState(() {
          _checking = false;
          _problem = problem.message;
        });
      }
    }
  }

  Future<void> _paste() async {
    final copied = await Clipboard.getData(Clipboard.kTextPlain);
    if (copied?.text case final text? when mounted) setState(() => _key.text = text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final quiet = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget step(int number, String title, Widget child) => Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [NumberedLine(number, title), const SizedBox(height: 4), child],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Look.side, 12, Look.side, 12),
                children: [
                  const Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: SizedBox(width: 176, child: LanguagePills()),
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Buddy(
                      size: 112,
                      mood: _checking
                          ? Mood.listening
                          : (_problem == null ? Mood.calm : Mood.worried),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(context.t('Set up Reel Inbox'), style: text.headlineMedium),
                  const SizedBox(height: 8),
                  Text(
                    context.t(
                      'I listen to the reels you share and write them up with Gemini. For that I '
                      'need your own free key from Google.',
                    ),
                    style: text.bodyLarge!.copyWith(color: quiet),
                  ),
                  step(
                    1,
                    context.t('Make a key and copy it'),
                    OutlinedButton.icon(
                      icon: const Icon(CupertinoIcons.arrow_up_right),
                      label: Text(context.t('Get a free key from Google')),
                      onPressed: () => launchUrl(_keyPage, mode: LaunchMode.externalApplication),
                    ),
                  ),
                  step(
                    2,
                    context.t('Paste it here'),
                    TextField(
                      controller: _key,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      onSubmitted: (_) => _use(),
                      decoration: InputDecoration(
                        hintText: context.t('Your key'),
                        errorText: _problem == null ? null : context.t(_problem!),
                        errorMaxLines: 3,
                        suffixIcon: IconButton(
                          icon: const Icon(CupertinoIcons.doc_on_clipboard),
                          tooltip: context.t('Paste'),
                          onPressed: _paste,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    [
                      context.t(
                        'With a free key, Google may use what you send to improve its products, '
                        'and people may read it. Do not add private videos.',
                      ),
                      context.t(
                        'You must be 18 or older. The key stays in the protected storage of this '
                        'phone.',
                      ),
                    ].join(' '),
                    style: text.bodyMedium!.copyWith(color: quiet),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (context) => ConnectScreen(
                          onCode: (code) {
                            Navigator.pop(context);
                            widget.onCode(code);
                          },
                        ),
                      ),
                    ),
                    child: Text(context.t('Use Reel Inbox on my PC instead')),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Look.side, 8, Look.side, 14),
              child: FilledButton(
                onPressed: _checking ? null : _use,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                child: Text(context.t(_checking ? 'Checking the key' : 'Start')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
