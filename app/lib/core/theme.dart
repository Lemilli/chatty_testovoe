import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Design tokens from the Claude Design file (docs/design/source, `.t-light` / `.t-dark`).
@immutable
class ChattyColors extends ThemeExtension<ChattyColors> {
  const ChattyColors({
    required this.bg,
    required this.surface,
    required this.sheet,
    required this.fill,
    required this.fill2,
    required this.sep,
    required this.text,
    required this.text2,
    required this.text3,
    required this.accent,
    required this.accentTint,
    required this.accentLine,
    required this.pink,
    required this.del,
    required this.delBg,
    required this.ins,
    required this.insBg,
    required this.hint,
    required this.hintBg,
    required this.hintIcon,
    required this.danger,
    required this.bar,
    required this.scrim,
    required this.isDark,
  });

  final Color bg, surface, sheet, fill, fill2, sep;
  final Color text, text2, text3;
  final Color accent, accentTint, accentLine, pink;
  final Color del, delBg, ins, insBg;
  final Color hint, hintBg, hintIcon, danger;
  final Color bar, scrim;
  final bool isDark;

  /// The selected segment of a segmented control. In dark mode `surface` is darker than the
  /// `fill` track, so the selection vanished; iOS uses a lighter thumb there too.
  Color get segmentThumb => isDark ? const Color(0xFF56555E) : surface;

  static const gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3F6AE8), Color(0xFF7A4FE0)],
  );

  static const light = ChattyColors(
    bg: Color(0xFFFBFAF8),
    surface: Color(0xFFFFFFFF),
    sheet: Color(0xFFF6F4F1),
    fill: Color(0xFFF0EDE9),
    fill2: Color(0xFFE6E2DC),
    sep: Color(0xFFE3DFD9),
    text: Color(0xFF17161A),
    text2: Color(0xFF5F5C66),
    text3: Color(0xFF75727A),
    accent: Color(0xFF4255DB),
    accentTint: Color(0xFFECEEFD),
    accentLine: Color(0xFFC5CBF7),
    pink: Color(0xFFF3D5EF),
    del: Color(0xFFB92B26),
    delBg: Color(0xFFFCE6E4),
    ins: Color(0xFF1B7337),
    insBg: Color(0xFFE2F3E6),
    hint: Color(0xFF8F5400),
    hintBg: Color(0xFFFCEFD3),
    hintIcon: Color(0xFFE39A0B),
    danger: Color(0xFFD92D20),
    bar: Color(0xE6FBFAF8),
    scrim: Color(0x5C14121C),
    isDark: false,
  );

  static const dark = ChattyColors(
    bg: Color(0xFF0E0E10),
    surface: Color(0xFF1F1E24),
    sheet: Color(0xFF17161B),
    fill: Color(0xFF2A292F),
    fill2: Color(0xFF35343B),
    sep: Color(0xFF36353C),
    text: Color(0xFFF4F3F7),
    text2: Color(0xFFABA9B3),
    text3: Color(0xFF8E8C96),
    accent: Color(0xFF8F9CFF),
    accentTint: Color(0xFF252949),
    accentLine: Color(0xFF3D4382),
    pink: Color(0xFF4A3550),
    del: Color(0xFFFF8F86),
    delBg: Color(0xFF3D1F1F),
    ins: Color(0xFF6EDB8F),
    insBg: Color(0xFF173322),
    hint: Color(0xFFF4C062),
    hintBg: Color(0xFF392C12),
    hintIcon: Color(0xFFF4B740),
    danger: Color(0xFFFF6B60),
    bar: Color(0xE00E0E10),
    scrim: Color(0x8F000000),
    isDark: true,
  );

  /// e1 — cards and rows. Dark mode swaps shadows for a 1px light edge.
  List<BoxShadow> get e1 => isDark
      ? const [BoxShadow(color: Color(0x0DFFFFFF), spreadRadius: 1)]
      : const [
          BoxShadow(color: Color(0x0D17161A), offset: Offset(0, 1), blurRadius: 2),
          BoxShadow(color: Color(0x0A17161A), offset: Offset(0, 2), blurRadius: 8),
        ];

  /// e2 — sheets, recording bar, floating buttons.
  List<BoxShadow> get e2 => isDark
      ? const [BoxShadow(color: Color(0x99000000), offset: Offset(0, 12), blurRadius: 32)]
      : const [
          BoxShadow(color: Color(0x2417161A), offset: Offset(0, 12), blurRadius: 32),
          BoxShadow(color: Color(0x0F17161A), offset: Offset(0, 2), blurRadius: 6),
        ];

  /// Glow for the mic and primary CTA only.
  List<BoxShadow> get glow => [
    BoxShadow(
      color: const Color(0xFF4A56E6).withValues(alpha: isDark ? 0.30 : 0.34),
      offset: const Offset(0, 8),
      blurRadius: 22,
    ),
  ];

  @override
  ChattyColors copyWith() => this;

  @override
  ChattyColors lerp(ThemeExtension<ChattyColors>? other, double t) => (other is ChattyColors && t > 0.5) ? other : this;
}

/// iOS text styles from the design system (size / line height / weight).
class T {
  static const largeTitle = TextStyle(fontSize: 34, height: 41 / 34, fontWeight: FontWeight.w700, letterSpacing: 0.37);
  static const title1 = TextStyle(fontSize: 28, height: 34 / 28, fontWeight: FontWeight.w700, letterSpacing: 0.36);
  static const title2 = TextStyle(fontSize: 22, height: 28 / 22, fontWeight: FontWeight.w700, letterSpacing: 0.35);
  static const title3 = TextStyle(fontSize: 20, height: 25 / 20, fontWeight: FontWeight.w600, letterSpacing: 0.38);
  static const headline = TextStyle(fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, letterSpacing: -0.41);
  static const body = TextStyle(fontSize: 17, height: 25 / 17, fontWeight: FontWeight.w400, letterSpacing: -0.41);
  static const callout = TextStyle(fontSize: 16, height: 21 / 16, fontWeight: FontWeight.w500, letterSpacing: -0.32);
  static const subhead = TextStyle(fontSize: 15, height: 20 / 15, fontWeight: FontWeight.w400, letterSpacing: -0.24);
  static const footnote = TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w400, letterSpacing: -0.08);
  static const caption = TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, letterSpacing: 0);
}

/// Radii (continuous corners in the design).
class R {
  static const tag = 8.0;
  static const input = 12.0;
  static const card = 16.0;
  static const bubble = 20.0;
  static const tail = 6.0;
  static const sheet = 28.0;
}

extension ChattyContext on BuildContext {
  ChattyColors get c => Theme.of(this).extension<ChattyColors>()!;
}

ThemeData buildTheme(ChattyColors c) {
  final base = c.isDark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    colorScheme: base.colorScheme.copyWith(
      primary: c.accent,
      secondary: c.accent,
      surface: c.surface,
      error: c.danger,
      onSurface: c.text,
    ),
    textTheme: base.textTheme.apply(bodyColor: c.text, displayColor: c.text),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accent.withValues(alpha: 0.25),
      selectionHandleColor: c.accent,
    ),
    cupertinoOverrideTheme: CupertinoThemeData(
      primaryColor: c.accent,
      brightness: c.isDark ? Brightness.dark : Brightness.light,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      },
    ),
    extensions: [c],
  );
}
