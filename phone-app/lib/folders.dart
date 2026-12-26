import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/widgets.dart';

/// Where Gemini files a reel. The names are what Gemini answers with, so changing one also needs
/// its Urdu word in urdu.dart.
const folders = <String, IconData>{
  'Food': CupertinoIcons.flame,
  'Coding': CupertinoIcons.chevron_left_slash_chevron_right,
  'Money': CupertinoIcons.money_dollar_circle,
  'Fitness': CupertinoIcons.bolt,
  'Style': CupertinoIcons.tag,
  'Travel': CupertinoIcons.airplane,
  'Home': CupertinoIcons.house,
  'Learning': CupertinoIcons.book,
  'Fun': CupertinoIcons.smiley,
  'Other': CupertinoIcons.folder,
};
