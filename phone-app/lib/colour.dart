import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'inbox.dart';
import 'look.dart';
import 'phone.dart';
import 'reel.dart';

final _known = <String, Color>{};
final _looking = <String, Future<void>>{};

/// Gives its child the colour of a reel, taken from the cover picture. Until that is known, and for
/// reels without a picture, it is a steady colour of the reel's own.
class InColour extends StatefulWidget {
  const InColour({super.key, required this.reel, required this.inbox, required this.builder});

  final Reel reel;
  final Inbox inbox;
  final Widget Function(BuildContext context, Color color) builder;

  @override
  State<InColour> createState() => _InColourState();
}

class _InColourState extends State<InColour> {
  @override
  void initState() {
    super.initState();
    widget.inbox.addListener(_look);
    _look();
  }

  @override
  void didUpdateWidget(InColour old) {
    super.didUpdateWidget(old);
    if (old.reel.code != widget.reel.code) _look();
  }

  @override
  void dispose() {
    widget.inbox.removeListener(_look);
    super.dispose();
  }

  Future<void> _look() async {
    final inbox = widget.inbox, code = widget.reel.code;
    if (_known.containsKey(code) || inbox is! Phone) return;
    final file = inbox.cover(widget.reel);
    if (file == null) return;
    await (_looking[code] ??= _colourOf(file).then((colour) {
      if (colour != null) _known[code] = colour;
      _looking.remove(code);
    }));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _known[widget.reel.code] ?? Look.tint(widget.reel.code));
}

Future<Color?> _colourOf(File file) async {
  try {
    final codec = await ui.instantiateImageCodec(await file.readAsBytes(), targetWidth: 32);
    final picture = (await codec.getNextFrame()).image;
    final bytes = await picture.toByteData();
    picture.dispose();
    codec.dispose();
    return bytes == null ? null : strongest(bytes.buffer.asUint8List());
  } catch (_) {
    return null; // not a picture this phone can read
  }
}

/// The colour that stands out in a picture of red, green, blue and alpha bytes: not the most
/// common one, which is often a wall or a table, but the one with the most life in it.
Color strongest(List<int> bytes) {
  final weight = List.filled(12, 0.0), sums = List.generate(12, (_) => [0.0, 0.0, 0.0]);
  for (var at = 0; at + 3 < bytes.length; at += 4) {
    final hsl = HSLColor.fromColor(Color.fromARGB(255, bytes[at], bytes[at + 1], bytes[at + 2]));
    // Very dark and very light spots have a colour on paper only.
    final life = hsl.saturation * (1 - (2 * hsl.lightness - 1).abs()) + 0.001;
    final slot = (hsl.hue / 30).floor() % 12;
    weight[slot] += life;
    for (var part = 0; part < 3; part++) {
      sums[slot][part] += bytes[at + part] * life;
    }
  }
  var best = 0;
  for (var slot = 1; slot < 12; slot++) {
    if (weight[slot] > weight[best]) best = slot;
  }
  if (weight[best] == 0) return Look.ink;
  int part(int index) => (sums[best][index] / weight[best]).round();
  return Color.fromARGB(255, part(0), part(1), part(2));
}
