import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../choices.dart';
import '../inbox.dart';
import '../incoming.dart';
import '../instagram.dart';
import '../links.dart';
import '../pc.dart';
import '../reel.dart';
import '../widgets/playful.dart';
import 'save_screen.dart';

/// Asks for a link or a video and saves it. Returns the reel when this phone reads it itself.
Future<Reel?> addReel(BuildContext context, Inbox inbox) async {
  Source? source;
  final link = inbox is Pc
      ? true
      : await showModalBottomSheet<bool>(
          context: context,
          showDragHandle: true,
          builder: (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MenuRow(
                  icon: CupertinoIcons.link,
                  title: context.t('Paste a link'),
                  about: 'Instagram, YouTube, TikTok, Facebook',
                  onTap: () => Navigator.pop(context, true),
                ),
                MenuRow(
                  icon: CupertinoIcons.film,
                  title: context.t('Choose a video from this phone'),
                  about: context.t('A reel you downloaded, or a screen recording'),
                  onTap: () => Navigator.pop(context, false),
                ),
                const SizedBox(height: 10),
              ],
            ),
          ),
        );
  if (link == null || !context.mounted) return null;
  if (link) {
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _LinkDialog(onlyInstagram: inbox is Pc),
    );
    if (text != null) source = SharedText(text);
  } else {
    final video = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (video != null) source = SavedVideo(video.path);
  }
  if (source == null || !context.mounted) return null;
  return Navigator.of(context).push(
    MaterialPageRoute<Reel>(
      builder: (context) => SaveScreen(
        inbox: inbox,
        source: source!,
        onClose: (reel) => Navigator.pop(context, reel),
      ),
    ),
  );
}

class _LinkDialog extends StatefulWidget {
  const _LinkDialog({required this.onlyInstagram});

  /// The PC reads nothing else.
  final bool onlyInstagram;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  final _link = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _use() {
    final text = _link.text;
    if ((widget.onlyInstagram ? Instagram.find(text) : findLink(text)) != null) {
      return Navigator.pop(context, text);
    }
    setState(() => _problem = context.t('That has no video link in it.'));
  }

  Future<void> _paste() async {
    final copied = await Clipboard.getData(Clipboard.kTextPlain);
    if (copied?.text case final text? when mounted) setState(() => _link.text = text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.t('Add a reel')),
    content: TextField(
      controller: _link,
      autofocus: true,
      autocorrect: false,
      keyboardType: TextInputType.url,
      onSubmitted: (_) => _use(),
      decoration: InputDecoration(
        hintText: context.t('Paste the link'),
        errorText: _problem,
        suffixIcon: IconButton(
          icon: const Icon(CupertinoIcons.doc_on_clipboard),
          tooltip: context.t('Paste'),
          onPressed: _paste,
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Cancel'))),
      FilledButton(onPressed: _use, child: Text(context.t('Next'))),
    ],
  );
}
