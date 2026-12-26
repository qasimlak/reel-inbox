import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../backup.dart';
import '../choices.dart';
import '../inbox.dart';
import '../look.dart';
import '../pc.dart';
import '../phone.dart';
import '../widgets/playful.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.inbox, required this.onForgotten});

  final Inbox inbox;
  final VoidCallback onForgotten;

  static void _say(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _backUp(BuildContext context) async {
    final file = await makeBackup(inbox as Phone, Tools.of(context).shopping);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path, mimeType: 'application/json')]),
    );
  }

  Future<void> _bringBack(BuildContext context) async {
    final shopping = Tools.of(context).shopping;
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Reel Inbox',
          extensions: ['json'],
          mimeTypes: ['application/json', 'application/octet-stream', 'text/plain'],
          uniformTypeIdentifiers: ['public.json'],
        ),
      ],
    );
    if (file == null) return;
    var said = 'This is not a Reel Inbox backup.', added = 0;
    try {
      added = await readBackup(await file.readAsString(), inbox as Phone, shopping);
      said = 'Reels brought back: {n}';
    } on InboxProblem catch (problem) {
      said = problem.message;
    } catch (_) {
      // A file that is not text at all.
    }
    if (context.mounted) _say(context, context.t(said, {'n': added}));
  }

  Future<void> _forget(BuildContext context) async {
    final onPc = inbox is Pc;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t(onPc ? 'Disconnect from your PC?' : 'Remove your Gemini key?')),
        content: Text(
          onPc
              ? context.t('Your reels stay on the PC. You can scan the code again any time.')
              : context.t(
                  'Your reels stay on this phone. To add more, enter a key again or connect your '
                  'PC.',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.t('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t(onPc ? 'Disconnect' : 'Remove')),
          ),
        ],
      ),
    );
    if (yes != true) return;
    if (inbox case final Pc pc) await pc.disconnect();
    if (inbox case final Phone phone) await phone.forgetKey();
    onForgotten();
  }

  @override
  Widget build(BuildContext context) {
    final choices = Tools.of(context).choices, inbox = this.inbox;
    Widget inside(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: Look.side),
      child: child,
    );
    return BigPage(
      title: context.t('Settings'),
      slivers: [
        SliverList.list(
          children: [
            Heading(context.t('Language of the app')),
            inside(const LanguagePills()),
            if (inbox is Phone) ...[
              Heading(
                context.t('Language of summaries'),
                about: context.t(
                  'For new reels and for answers. Spoken words stay as they were said.',
                ),
              ),
              inside(
                ListenableBuilder(
                  listenable: choices,
                  builder: (context, _) => Pills(
                    choices: {'': context.t('Like the app'), 'English': 'English', 'Urdu': 'اردو'},
                    chosen: choices.summaries,
                    onChosen: choices.setSummaries,
                  ),
                ),
              ),
              Heading(
                context.t('Backup'),
                about: context.t(
                  'Your reels are only on this phone. Save a copy in Google Drive or Files, and '
                  'bring it back on a new phone. Your key is not in it.',
                ),
              ),
              MenuRow(
                icon: CupertinoIcons.square_arrow_up,
                title: context.t('Save a copy'),
                onTap: () => _backUp(context),
              ),
              MenuRow(
                icon: CupertinoIcons.square_arrow_down,
                title: context.t('Bring back'),
                onTap: () => _bringBack(context),
              ),
              Heading(context.t('Videos')),
              _Videos(inbox),
            ],
            Heading(
              context.t(inbox is Phone ? 'Gemini key' : 'Your PC'),
              about: inbox is Phone
                  ? context.t(
                      'With a free key, Google may use what you send to improve its products, '
                      'and people may read it. Do not add private videos.',
                    )
                  : null,
            ),
            MenuRow(
              icon: inbox is Phone ? CupertinoIcons.trash : CupertinoIcons.xmark_circle,
              title: context.t(inbox is Phone ? 'Remove Gemini key' : 'Disconnect from PC'),
              strong: true,
              onTap: () => _forget(context),
            ),
            const SizedBox(height: 28),
          ],
        ),
      ],
    );
  }
}

/// How much room the kept videos take, and a way to free it.
class _Videos extends StatefulWidget {
  const _Videos(this.phone);

  final Phone phone;

  @override
  State<_Videos> createState() => _VideosState();
}

class _VideosState extends State<_Videos> {
  int _bytes = 0;

  @override
  void initState() {
    super.initState();
    _count();
  }

  Future<void> _count() async {
    final bytes = await widget.phone.videoBytes();
    if (mounted) setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) => MenuRow(
    icon: CupertinoIcons.film,
    title: '${(_bytes / 1000000).ceil()} MB',
    about: context.t(
      'Videos are kept so that every step can show its moment. Without them your reels keep '
      'their text.',
    ),
    trailing: _bytes == 0
        ? null
        : TextButton(
            onPressed: () async {
              await widget.phone.deleteVideos();
              await _count();
            },
            child: Text(context.t('Clear')),
          ),
  );
}

/// English or Urdu for the whole app.
class LanguagePills extends StatelessWidget {
  const LanguagePills({super.key});

  @override
  Widget build(BuildContext context) => Pills(
    choices: const {false: 'English', true: 'اردو'},
    chosen: context.urdu,
    onChosen: Tools.of(context).choices.setUrdu,
  );
}
