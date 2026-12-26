import 'dart:math';

import 'package:flutter/material.dart';

/// The colours, letters and shapes of the whole app. Change the look here.
///
/// Three rules keep it clean: a page has one colour, and it comes from the picture of its reel; the
/// app around it is paper and ink with much space; and what matters most is large.
abstract final class Look {
  static const accent = Color(0xFFD93A17), accentOnDark = Color(0xFFFF6B4A);
  static const ink = Color(0xFF15161A), paper = Color(0xFFF4F3F0);

  /// How something went.
  static const good = Color(0xFF1A8052), fair = Color(0xFFB97D0B), bad = Color(0xFF85878F);

  /// Space at the sides of every screen.
  static const side = 18.0;
  static const round = 20.0;

  static final _themes = <(Brightness, bool), ThemeData>{};
  static final _worlds = <(Color, bool), ThemeData>{};

  /// Urdu gets taller lines and no squeezed letters, because its letters join and hang lower.
  static ThemeData theme(Brightness brightness, {required bool urdu}) =>
      _themes[(brightness, urdu)] ??= _theme(brightness, urdu);

  /// For pages that are always dark, such as the player.
  static ThemeData dark(BuildContext context) =>
      theme(Brightness.dark, urdu: Localizations.localeOf(context).languageCode == 'ur');

  /// A page in the colour of a reel: deep behind, bright on what can be touched.
  static ThemeData world(BuildContext context, Color mood) {
    final urdu = Localizations.localeOf(context).languageCode == 'ur';
    return _worlds[(mood, urdu)] ??= _dress(_worldColors(mood), urdu);
  }

  /// The bright form of a reel's colour. Ink stays readable on it.
  static Color glow(Color mood) {
    final hsl = HSLColor.fromColor(mood);
    if (hsl.saturation < 0.12) return paper;
    final loud = hsl.hue > 70 && hsl.hue < 200; // green shouts sooner than the others
    var bright = HSLColor.fromAHSL(1, hsl.hue, loud ? 0.45 : 0.85, 0.7);
    // Blue is dark to the eye, so it is lightened until it can be read.
    while (bright.toColor().computeLuminance() < 0.36) {
      bright = bright.withLightness(bright.lightness + 0.02);
    }
    return bright.toColor();
  }

  /// The reel's colour as a light behind the list.
  static Color wash(Color mood, Brightness brightness) {
    final hsl = HSLColor.fromColor(mood), dark = brightness == Brightness.dark;
    return HSLColor.fromAHSL(
      1,
      hsl.hue,
      min(hsl.saturation, dark ? 0.5 : 0.75),
      dark ? 0.2 : 0.84,
    ).toColor();
  }

  /// Poster letters. Letters that join, as in Urdu, are set smaller and get more room.
  static TextStyle poster(double size, {bool joined = false}) => joined
      ? TextStyle(fontSize: size * 0.72, fontWeight: FontWeight.w700, height: 1.5)
      : TextStyle(
          fontFamily: 'Poster',
          fontSize: size,
          fontWeight: FontWeight.w700,
          height: 1.02,
          letterSpacing: size * -0.012,
        );

  /// The button for the one thing a screen is about.
  static ButtonStyle loud(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FilledButton.styleFrom(
      backgroundColor: colors.secondary,
      foregroundColor: colors.onSecondary,
    );
  }

  /// One steady colour per reel, for reels without a cover picture. White stays readable on all.
  static Color tint(String code) => const [
    Color(0xFF2F4858),
    Color(0xFF7A3B2E),
    Color(0xFF35523F),
    Color(0xFF5B4A78),
    Color(0xFF6E5516),
  ][code.codeUnits.fold(0, (sum, unit) => sum + unit) % 5];

  static ThemeData _theme(Brightness brightness, bool urdu) {
    final dark = brightness == Brightness.dark;
    Color pick(int light, int night) => Color(dark ? night : light);
    final colors = ColorScheme.fromSeed(seedColor: ink, brightness: brightness).copyWith(
      primary: pick(0xFF15161A, 0xFFF4F3F0),
      onPrimary: pick(0xFFFFFFFF, 0xFF15161A),
      primaryContainer: pick(0xFFF4F3F0, 0xFF1D1E22),
      onPrimaryContainer: pick(0xFF15161A, 0xFFF4F3F0),
      secondary: dark ? accentOnDark : accent,
      onSecondary: pick(0xFFFFFFFF, 0xFF1D0A04),
      secondaryContainer: pick(0xFFFBE9E3, 0xFF3A1A11),
      onSecondaryContainer: pick(0xFF7A1F0A, 0xFFFFC9BA),
      tertiaryContainer: pick(0xFFFFF3D6, 0xFF332808),
      onTertiaryContainer: pick(0xFF4A3500, 0xFFFFE9B0),
      surface: pick(0xFFFFFFFF, 0xFF0F1012),
      surfaceContainerLowest: pick(0xFFFFFFFF, 0xFF17181B),
      surfaceContainerLow: pick(0xFFFFFFFF, 0xFF17181B),
      surfaceContainerHigh: pick(0xFFFFFFFF, 0xFF1D1E22),
      surfaceContainerHighest: pick(0xFFF4F3F0, 0xFF1D1E22),
      onSurface: pick(0xFF15161A, 0xFFF4F3F0),
      onSurfaceVariant: pick(0xFF63646B, 0xFFA5A7AE),
      outline: pick(0xFFC6C5C0, 0xFF43454B),
      outlineVariant: pick(0xFFE8E7E3, 0xFF292B30),
      inverseSurface: pick(0xFF15161A, 0xFFF4F3F0),
      onInverseSurface: pick(0xFFFFFFFF, 0xFF15161A),
      inversePrimary: pick(0xFFFF6B4A, 0xFFD93A17),
      surfaceTint: Colors.transparent,
    );
    return _dress(colors, urdu);
  }

  static ColorScheme _worldColors(Color mood) {
    final hsl = HSLColor.fromColor(mood), bright = glow(mood);
    Color tone(double most, double light) =>
        HSLColor.fromAHSL(1, hsl.hue, min(hsl.saturation, most), light).toColor();
    const white = Color(0xFFFAF8F4);
    return ColorScheme.fromSeed(seedColor: mood, brightness: Brightness.dark).copyWith(
      primary: bright,
      onPrimary: ink,
      primaryContainer: tone(0.5, 0.2),
      onPrimaryContainer: white,
      secondary: bright,
      onSecondary: ink,
      secondaryContainer: tone(0.5, 0.26),
      onSecondaryContainer: white,
      tertiaryContainer: const Color(0xFF3A2D08),
      onTertiaryContainer: const Color(0xFFFFE9B0),
      surface: tone(0.6, 0.1),
      surfaceContainerLowest: tone(0.5, 0.14),
      surfaceContainerLow: tone(0.5, 0.14),
      surfaceContainerHigh: tone(0.5, 0.18),
      surfaceContainerHighest: tone(0.5, 0.18),
      onSurface: white,
      onSurfaceVariant: tone(0.3, 0.77),
      outline: tone(0.35, 0.42),
      outlineVariant: tone(0.4, 0.24),
      inverseSurface: white,
      onInverseSurface: ink,
      inversePrimary: accent,
      surfaceTint: Colors.transparent,
    );
  }

  static ThemeData _dress(ColorScheme colors, bool urdu) {
    final base = ThemeData(colorScheme: colors, splashFactory: NoSplash.splashFactory);
    TextStyle type(double size, FontWeight weight, double height, [double tight = 0]) => TextStyle(
      fontFamily: base.textTheme.bodyLarge!.fontFamily,
      fontSize: size,
      fontWeight: weight,
      height: urdu ? height + 0.25 : height,
      letterSpacing: urdu ? 0 : tight,
      color: colors.onSurface,
    );
    const half = FontWeight.w600, plain = FontWeight.w400;
    TextStyle big(double size) => poster(size, joined: urdu).copyWith(
      fontFamily: urdu ? base.textTheme.bodyLarge!.fontFamily : null,
      color: colors.onSurface,
    );
    final text = base.textTheme.copyWith(
      displayLarge: big(132),
      displayMedium: big(58),
      headlineMedium: big(38),
      headlineSmall: big(29),
      titleLarge: big(23),
      titleMedium: type(16, half, 1.3, -0.15),
      titleSmall: type(14.5, half, 1.3, -0.1),
      bodyLarge: type(16, plain, 1.55),
      bodyMedium: type(14, plain, 1.45),
      bodySmall: type(12.5, plain, 1.4),
      labelLarge: type(15.5, half, 1.2, -0.1),
      labelMedium: type(12.5, FontWeight.w500, 1.25),
      labelSmall: type(11, FontWeight.w500, 1.2),
    );
    final corner = RoundedRectangleBorder(borderRadius: BorderRadius.circular(round));
    const pill = StadiumBorder(), tall = Size(56, 56);
    const padding = EdgeInsets.symmetric(horizontal: 22);
    return base.copyWith(
      textTheme: text,
      scaffoldBackgroundColor: colors.surface,
      highlightColor: colors.onSurface.withValues(alpha: 0.05),
      dividerTheme: DividerThemeData(color: colors.outlineVariant, thickness: 1, space: 1),
      iconTheme: IconThemeData(color: colors.onSurface, size: 23),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: colors.onSurface, size: 23),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: tall,
          padding: padding,
          shape: pill,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.onSurface,
          minimumSize: tall,
          padding: padding,
          shape: pill,
          side: BorderSide(color: colors.outline),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.onSurface,
          textStyle: text.labelLarge,
          shape: pill,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerHighest,
        hintStyle: text.bodyLarge!.copyWith(color: colors.onSurfaceVariant),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(round),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(round),
          borderSide: BorderSide(color: colors.onSurface, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        shape: corner,
        backgroundColor: colors.inverseSurface,
        contentTextStyle: text.titleSmall!.copyWith(color: colors.onInverseSurface),
        actionTextColor: colors.inversePrimary,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceContainerLowest,
        dragHandleColor: colors.outline,
        dragHandleSize: const Size(36, 4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyLarge!.copyWith(color: colors.onSurfaceVariant),
      ),
    );
  }
}

/// A quiet block for something that stands apart from the text around it.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.color, this.padding = 16});

  final Widget child;
  final Color? color;
  final double padding;

  @override
  Widget build(BuildContext context) => Material(
    color: color ?? Theme.of(context).colorScheme.surfaceContainerHighest,
    borderRadius: BorderRadius.circular(Look.round),
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: EdgeInsets.all(padding), child: child),
  );
}

/// A page with a large title, which stays while the page moves under it.
class BigPage extends StatelessWidget {
  const BigPage({super.key, required this.title, required this.slivers, this.actions = const []});

  final String title;
  final List<Widget> actions, slivers;

  @override
  Widget build(BuildContext context) {
    final back = Navigator.of(context).canPop();
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            toolbarHeight: 64,
            automaticallyImplyLeading: false,
            leading: back ? const BackButton() : null,
            titleSpacing: back ? 4 : Look.side,
            title: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(title, style: Theme.of(context).textTheme.headlineMedium),
            ),
            actions: [...actions, const SizedBox(width: 6)],
          ),
          ...slivers,
        ],
      ),
    );
  }
}

/// A title in poster letters. Long ones are set a little smaller.
class Poster extends StatelessWidget {
  const Poster(this.words, {super.key, required this.size, this.lines, this.color, this.align});

  final String words;
  final double size;
  final int? lines;
  final Color? color;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) {
    final way = directionOf(words), urdu = Localizations.localeOf(context).languageCode == 'ur';
    final fit = words.length > 90
        ? 0.62
        : words.length > 56
        ? 0.76
        : words.length > 34
        ? 0.88
        : 1.0;
    return Text(
      words,
      maxLines: lines,
      overflow: lines == null ? null : TextOverflow.ellipsis,
      // Titles keep to the side where lines begin, in any language.
      textAlign: align ?? (urdu ? TextAlign.right : TextAlign.left),
      textDirection: way,
      style: Look.poster(size * fit, joined: way == TextDirection.rtl).copyWith(
        fontFamilyFallback: [?Theme.of(context).textTheme.bodyLarge!.fontFamily],
        color: color ?? Theme.of(context).colorScheme.onSurface,
      ),
    );
  }
}

/// Right to left for Urdu, Arabic and the like, judged by the first letter.
TextDirection directionOf(String text) {
  final letter = RegExp(r'\p{L}', unicode: true).firstMatch(text)?[0];
  return letter != null && RegExp(r'[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]').hasMatch(letter)
      ? TextDirection.rtl
      : TextDirection.ltr;
}
