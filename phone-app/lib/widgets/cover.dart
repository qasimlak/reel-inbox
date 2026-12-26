import 'dart:io';

import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../folders.dart';
import '../inbox.dart';
import '../links.dart';
import '../look.dart';
import '../pc.dart';
import '../phone.dart';
import '../reel.dart';

/// The picture of a reel, or a coloured block when there is none.
class Cover extends StatelessWidget {
  const Cover({
    super.key,
    required this.reel,
    required this.inbox,
    this.pairing,
    this.path,
    this.shown,
  });

  final Reel reel;
  final Inbox inbox;
  final Pairing? pairing;

  /// One particular picture on the PC, instead of the first.
  final String? path;

  /// How wide it is on screen, when that is small. The picture then takes less memory.
  final double? shown;

  static bool exists(Reel reel, Inbox inbox) =>
      inbox is Phone ? inbox.cover(reel) != null : reel.pictures.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final block = _Block(reel);
    final inbox = this.inbox, pairing = this.pairing;
    final picture = path ?? reel.pictures.firstOrNull;
    if (inbox is Phone) {
      final File? file = inbox.cover(reel);
      if (file == null) return block;
      final image = Image.file(
        file,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        cacheWidth: shown == null
            ? null
            : (shown! * MediaQuery.devicePixelRatioOf(context)).round(),
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => block,
      );
      if (reel.site != Site.youtube) return image;
      // YouTube puts black bars above and below its pictures.
      return ClipRect(child: Transform.scale(scale: 1.34, child: image));
    }
    if (picture == null || pairing == null) return block;
    return Image.network(
      '${pairing.address.resolve(picture)}',
      headers: {'Authorization': 'Bearer ${pairing.token}'},
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => block,
    );
  }
}

/// Stands in for a missing picture: the colour of the reel with a quiet mark in the middle.
class _Block extends StatelessWidget {
  const _Block(this.reel);

  final Reel reel;

  @override
  Widget build(BuildContext context) {
    final color = Look.tint(reel.code);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(color, Colors.white, 0.18)!, color],
        ),
      ),
      child: FractionallySizedBox(
        widthFactor: 0.3,
        heightFactor: 0.3,
        child: FittedBox(
          child: Icon(
            folders[reel.folder] ?? CupertinoIcons.film,
            color: Colors.white.withValues(alpha: 0.55),
          ),
        ),
      ),
    );
  }
}
