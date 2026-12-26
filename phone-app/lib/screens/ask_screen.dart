import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../choices.dart';
import '../inbox.dart';
import '../look.dart';
import '../phone.dart';
import '../reel.dart';
import '../widgets/playful.dart';

/// Questions about one reel, answered from what was already written down.
class AskScreen extends StatefulWidget {
  const AskScreen({super.key, required this.phone, required this.reel});

  final Phone phone;
  final Reel reel;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  final _question = TextEditingController();
  late Reel _reel = widget.reel;

  /// The question that is being answered right now.
  String? _waiting;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _ask(String question) async {
    if (question.isEmpty || _waiting != null) return;
    HapticFeedback.selectionClick();
    _question.clear();
    setState(() => _waiting = question);
    String? problem;
    try {
      await widget.phone.ask(_reel, question);
    } on InboxProblem catch (found) {
      problem = found.message;
    }
    final now = await widget.phone.find(_reel.code);
    if (!mounted) return;
    setState(() {
      _waiting = null;
      _reel = now ?? _reel;
    });
    if (problem == null) return;
    _question.text = question; // nothing typed is lost
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.t(problem))));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    final ideas = _reel.ingredients.isNotEmpty
        ? const [
            'What can I use if something is missing?',
            'How do I make it less spicy?',
            'How long can I keep it?',
          ]
        : const ['Explain it in simpler words', 'What do I need to start?', 'Is this true?'];
    Widget mine(String question) => Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        margin: const EdgeInsetsDirectional.only(start: 48, bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(question, textDirection: directionOf(question), style: text.bodyLarge),
      ),
    );
    // Newest at the bottom, where the question was typed.
    final talk = [
      for (final one in _reel.asked) ...[
        mine(one.question),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 26),
          child: SelectableText(
            one.answer,
            textDirection: directionOf(one.answer),
            style: text.bodyLarge,
          ),
        ),
      ],
      if (_waiting case final question?) ...[
        mine(question),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(padding: EdgeInsets.all(14), child: SoundBars()),
        ),
      ],
    ];
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          context.t(_reel.title),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text.titleMedium,
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: talk.isEmpty
                  ? Align(
                      alignment: AlignmentDirectional.bottomStart,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(Look.side, 0, Look.side, 12),
                              child: Text(
                                context.t('What would you like to know?'),
                                style: text.headlineMedium,
                              ),
                            ),
                            for (final idea in ideas)
                              MenuRow(
                                title: context.t(idea),
                                trailing: Icon(
                                  CupertinoIcons.arrow_up,
                                  size: 17,
                                  color: colors.onSurfaceVariant,
                                ),
                                onTap: () => _ask(context.t(idea)),
                              ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(Look.side, 12, Look.side, 12),
                      itemCount: talk.length,
                      itemBuilder: (_, index) => talk[talk.length - 1 - index],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Look.side, 8, Look.side, 12),
              child: TextField(
                controller: _question,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                textCapitalization: TextCapitalization.sentences,
                inputFormatters: [LengthLimitingTextInputFormatter(500)],
                onSubmitted: (question) => _ask(question.trim()),
                decoration: InputDecoration(
                  hintText: context.t('Your question'),
                  suffixIcon: IconButton(
                    icon: Icon(
                      CupertinoIcons.arrow_up_circle_fill,
                      size: 30,
                      color: colors.secondary,
                    ),
                    tooltip: context.t('Send'),
                    onPressed: () => _ask(_question.text.trim()),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
