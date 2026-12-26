import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../choices.dart';
import '../inbox.dart';
import '../incoming.dart';
import '../look.dart';
import '../phone.dart';
import '../reel.dart';
import '../widgets/buddy.dart';
import '../widgets/playful.dart';

/// Shown over Instagram after Share: one optional question, then the result.
class SaveScreen extends StatefulWidget {
  const SaveScreen({
    super.key,
    required this.inbox,
    required this.source,
    required this.onClose,
    this.shared = false,
  });

  final Inbox inbox;
  final Source source;

  /// It came from another app's Share menu, so the person goes back there after saving.
  final bool shared;

  /// Receives the reel to show next, or null to go back.
  final void Function(Reel? reel) onClose;

  @override
  State<SaveScreen> createState() => _SaveScreenState();
}

class _SaveScreenState extends State<SaveScreen> {
  static const _ideas = [
    ('Summarise it', CupertinoIcons.text_alignleft),
    ('Give me the steps', CupertinoIcons.list_number),
    ('Give me the recipe', CupertinoIcons.flame),
    ('Build this for me', CupertinoIcons.hammer),
    ('Teach me this', CupertinoIcons.book),
    ('Check if it is true', CupertinoIcons.checkmark_shield),
  ];

  final _note = TextEditingController();
  bool _pictures = false;
  bool _saving = false;
  Saved? _result;

  /// A reel that still needs its video, and whether this video is the one.
  Reel? _waiting;
  bool _belongs = false;

  @override
  void initState() {
    super.initState();
    if (widget.inbox case final Phone phone when widget.source is SavedVideo) {
      phone.waitingForVideo().then((reel) {
        if (reel == null || !mounted) return;
        final age = DateTime.now().millisecondsSinceEpoch - reel.added;
        setState(() {
          _waiting = reel;
          _belongs = age < const Duration(hours: 1).inMilliseconds;
        });
      });
    }
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _pick(String idea) {
    HapticFeedback.selectionClick();
    setState(() => _note.text = _note.text == idea ? '' : idea);
  }

  Future<void> _save() async {
    HapticFeedback.lightImpact();
    setState(() => _saving = true);
    final inbox = widget.inbox, note = _note.text.trim(), alerts = Tools.of(context).alerts;
    final waiting = _belongs ? _waiting : null;
    var saved = await switch (widget.source) {
      SavedVideo(:final path) when waiting != null => (inbox as Phone).attach(
        waiting,
        path,
        note: note,
        pictures: _pictures,
      ),
      SavedVideo(:final path) => (inbox as Phone).saveVideo(path, note, pictures: _pictures),
      SharedText(:final text) => inbox.save(text, note, pictures: _pictures),
    };
    // Android goes on reading in the background, and a notification tells when it is done. An
    // iPhone stops, and a video that has to be brought needs a word first, so both show the reel.
    final reel = saved.reel;
    if (reel != null &&
        widget.shared &&
        defaultTargetPlatform == TargetPlatform.android &&
        (reel.file.isNotEmpty || (reel.site?.fetchable ?? false)) &&
        await alerts.allowed()) {
      saved = const Saved('Saved. I will tell you when it is ready.');
    }
    if (!mounted) return;
    if (saved.reel == null) {
      setState(() => _result = saved);
      await Future<void>.delayed(Duration(milliseconds: saved.waits ? 2600 : 1100));
    }
    if (mounted) widget.onClose(saved.reel);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final result = _result;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('Save this reel'), style: text.titleMedium),
        leading: IconButton(
          icon: const Icon(CupertinoIcons.xmark),
          tooltip: context.t('Cancel'),
          onPressed: _saving ? null : () => widget.onClose(null),
        ),
      ),
      body: SafeArea(
        child: result != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Buddy(size: 132, mood: result.waits ? Mood.worried : Mood.happy),
                      const SizedBox(height: 16),
                      Text(
                        context.t(result.message),
                        textAlign: TextAlign.center,
                        style: text.titleLarge,
                      ),
                    ],
                  ),
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(Look.side, 4, Look.side, 20),
                      children: [
                        Text(context.t('What should I do with it?'), style: text.headlineMedium),
                        const SizedBox(height: 6),
                        Text(
                          context.t('Pick one, or just save it.'),
                          style: text.bodyLarge!.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (_waiting case final reel?) ...[
                          Panel(
                            padding: 6,
                            child: SwitchListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                              title: Text(context.t('This is the video of a reel I saved')),
                              subtitle: Text(
                                [
                                  context.t(reel.title),
                                  if (reel.author.isNotEmpty) reel.by,
                                  if (reel.note.isNotEmpty) reel.note,
                                ].join(' · '),
                              ),
                              value: _belongs,
                              onChanged: (on) => setState(() => _belongs = on),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],
                        for (var row = 0; row < _ideas.length; row += 2)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (final (words, icon) in _ideas.skip(row).take(2)) ...[
                                    if (words != _ideas[row].$1) const SizedBox(width: 10),
                                    Expanded(
                                      child: _Idea(
                                        words: context.t(words),
                                        icon: icon,
                                        chosen: _note.text == context.t(words),
                                        onTap: () => _pick(context.t(words)),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        TextField(
                          controller: _note,
                          minLines: 1,
                          maxLines: 4,
                          inputFormatters: [LengthLimitingTextInputFormatter(500)],
                          textCapitalization: TextCapitalization.sentences,
                          textDirection: _note.text.isEmpty ? null : directionOf(_note.text),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: context.t('Or say it in your own words'),
                          ),
                        ),
                        if (widget.inbox is Phone) ...[
                          const SizedBox(height: 12),
                          Panel(
                            padding: 6,
                            child: SwitchListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                              title: Text(context.t('Look at the pictures too')),
                              subtitle: Text(
                                context.t(
                                  'For code or text on screen. Uses more data and more of your '
                                  'free limit.',
                                ),
                              ),
                              value: _pictures,
                              onChanged: (on) => setState(() => _pictures = on),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Look.side, 8, Look.side, 14),
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      style: Look.loud(
                        context,
                      ).merge(FilledButton.styleFrom(minimumSize: const Size.fromHeight(54))),
                      child: Text(context.t(_saving ? 'Saving' : 'Save')),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _Idea extends StatelessWidget {
  const _Idea({required this.words, required this.icon, required this.chosen, required this.onTap});

  final String words;
  final IconData icon;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final ink = chosen ? colors.onPrimary : colors.onSurface;
    return Semantics(
      selected: chosen,
      child: Press(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: chosen ? colors.primary : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(Look.round),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(chosen ? CupertinoIcons.checkmark_alt : icon, color: ink, size: 22),
              const SizedBox(height: 16),
              Text(words, style: theme.textTheme.titleSmall!.copyWith(color: ink)),
            ],
          ),
        ),
      ),
    );
  }
}
