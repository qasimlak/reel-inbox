import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../choices.dart';
import '../look.dart';
import '../phone.dart';
import '../reel.dart';
import '../results.dart';
import '../widgets/playful.dart';

/// Asks how it went, and what to do differently the next time.
Future<void> askHowItWent(BuildContext context, Phone phone, Reel reel) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _HowItWent(phone: phone, reel: reel),
    );

class _HowItWent extends StatefulWidget {
  const _HowItWent({required this.phone, required this.reel});

  final Phone phone;
  final Reel reel;

  @override
  State<_HowItWent> createState() => _HowItWentState();
}

class _HowItWentState extends State<_HowItWent> {
  late final _learned = TextEditingController(text: widget.reel.learned);
  late Result? _result = widget.reel.result;

  @override
  void dispose() {
    _learned.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.phone.remember(widget.reel, _result, _learned.text.trim());
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        Look.side,
        2,
        Look.side,
        18 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(context.t('Did it work for you?'), style: text.headlineSmall),
          const SizedBox(height: 4),
          Text(
            context.t(widget.reel.title),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              for (final result in Result.values) ...[
                if (result != Result.values.first) const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    selected: _result == result,
                    child: Press(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _result = result);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(Look.round),
                          border: Border.all(
                            width: 1.5,
                            color: _result == result ? result.color : colors.outlineVariant,
                          ),
                        ),
                        child: Column(
                          children: [
                            Icon(
                              result.icon,
                              size: 28,
                              color: _result == result || _result == null
                                  ? result.color
                                  : colors.outline,
                            ),
                            const SizedBox(height: 8),
                            FittedBox(child: Text(context.t(result.label), style: text.titleSmall)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _learned,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            inputFormatters: [LengthLimitingTextInputFormatter(300)],
            decoration: InputDecoration(hintText: context.t('What will you change next time?')),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _result == null ? null : _save,
            child: Text(context.t('Remember this')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.t('Not tried yet')),
          ),
        ],
      ),
    );
  }
}
