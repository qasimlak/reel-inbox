import 'package:flutter/material.dart';

import '../choices.dart';
import '../look.dart';
import '../pc.dart';
import 'home_screen.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key, required this.onCode});

  final void Function(String text) onCode;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _link = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _connect() {
    final good = Pairing.parse(_link.text) != null;
    setState(() => _problem = good ? null : context.t('This is not the link from your PC.'));
    if (good) widget.onCode(_link.text);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Look.side, 8, Look.side, 24),
          children: [
            Text(context.t('Connect to your PC'), style: text.headlineMedium),
            const SizedBox(height: 12),
            Text(
              context.t(
                'Reels you share go to Reel Inbox on your own PC, which prepares them for Claude.',
              ),
              style: text.bodyLarge,
            ),
            const SizedBox(height: 24),
            for (final (number, step) in [
              (1, context.t('Put this phone on the same Wi-Fi as your PC.')),
              (2, context.t('On the PC, open Reel Inbox and choose Settings.')),
              (3, context.t('Scan the code with the camera, then tap Connect the app.')),
            ])
              NumberedLine(number, step),
            const SizedBox(height: 24),
            TextField(
              controller: _link,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: InputDecoration(
                hintText: context.t('Or paste the link behind the code'),
                errorText: _problem,
              ),
              onSubmitted: (_) => _connect(),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton(onPressed: _connect, child: Text(context.t('Connect'))),
            ),
          ],
        ),
      ),
    );
  }
}
