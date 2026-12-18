import 'package:flutter/material.dart';

/// Semantic colors for the HappyNotes light and dark themes.
///
/// Keeping these values separate from Material's color roles makes the
/// private/public distinction explicit across both palettes without changing
/// widget-level meaning.
@immutable
class HappyColors extends ThemeExtension<HappyColors> {
  const HappyColors({
    required this.background,
    required this.surface,
    required this.card,
    required this.ink,
    required this.muted,
    required this.line,
    required this.tagBackground,
    required this.accent,
    required this.accentSoft,
    required this.privateAccent,
    required this.privateSoft,
    required this.warn,
    required this.warnBackground,
    required this.danger,
    required this.successBackground,
    required this.codeBackground,
    required this.codeForeground,
    required this.disabled,
    required this.disabledBackground,
  });

  static const HappyColors light = HappyColors(
    background: Color(0xFFF6F7FB),
    surface: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF2A2D3A),
    muted: Color(0xFF8B90A0),
    line: Color(0xFFE7E9F0),
    tagBackground: Color(0xFFF1F2F7),
    accent: Color(0xFFFF7A45),
    accentSoft: Color(0xFFFFEBDF),
    privateAccent: Color(0xFF6C8CF5),
    privateSoft: Color(0xFFE9EEFE),
    warn: Color(0xFFC2610C),
    warnBackground: Color(0xFFFFF4E5),
    danger: Color(0xFFB42318),
    successBackground: Color(0xFFC9F0DA),
    codeBackground: Color(0xFFF1F2F7),
    codeForeground: Color(0xFF5D6271),
    disabled: Color(0xFF8B90A0),
    disabledBackground: Color(0xFFE7E9F0),
  );

  static const HappyColors dark = HappyColors(
    background: Color(0xFF15171E),
    surface: Color(0xFF1D2029),
    card: Color(0xFF222632),
    ink: Color(0xFFE9EAF0),
    muted: Color(0xFFA0A5B5),
    line: Color(0xFF323644),
    tagBackground: Color(0xFF292D38),
    accent: Color(0xFFFF8A5C),
    accentSoft: Color(0xFF3E2A22),
    privateAccent: Color(0xFF8EA7FF),
    privateSoft: Color(0xFF262D46),
    warn: Color(0xFFF0A050),
    warnBackground: Color(0xFF3A2D1B),
    danger: Color(0xFFFF8073),
    successBackground: Color(0xFF1F3B2D),
    codeBackground: Color(0xFF272B36),
    codeForeground: Color(0xFFC5C9D6),
    disabled: Color(0xFF737889),
    disabledBackground: Color(0xFF2B2F3A),
  );

  final Color background;
  final Color surface;
  final Color card;
  final Color ink;
  final Color muted;
  final Color line;
  final Color tagBackground;
  final Color accent;
  final Color accentSoft;
  final Color privateAccent;
  final Color privateSoft;
  final Color warn;
  final Color warnBackground;
  final Color danger;
  final Color successBackground;
  final Color codeBackground;
  final Color codeForeground;
  final Color disabled;
  final Color disabledBackground;

  static HappyColors of(BuildContext context) {
    return Theme.of(context).extension<HappyColors>() ?? HappyColors.light;
  }

  @override
  HappyColors copyWith({
    Color? background,
    Color? surface,
    Color? card,
    Color? ink,
    Color? muted,
    Color? line,
    Color? tagBackground,
    Color? accent,
    Color? accentSoft,
    Color? privateAccent,
    Color? privateSoft,
    Color? warn,
    Color? warnBackground,
    Color? danger,
    Color? successBackground,
    Color? codeBackground,
    Color? codeForeground,
    Color? disabled,
    Color? disabledBackground,
  }) {
    return HappyColors(
      background: background ?? this.background,
      surface: surface ?? this.surface,
      card: card ?? this.card,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      line: line ?? this.line,
      tagBackground: tagBackground ?? this.tagBackground,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      privateAccent: privateAccent ?? this.privateAccent,
      privateSoft: privateSoft ?? this.privateSoft,
      warn: warn ?? this.warn,
      warnBackground: warnBackground ?? this.warnBackground,
      danger: danger ?? this.danger,
      successBackground: successBackground ?? this.successBackground,
      codeBackground: codeBackground ?? this.codeBackground,
      codeForeground: codeForeground ?? this.codeForeground,
      disabled: disabled ?? this.disabled,
      disabledBackground: disabledBackground ?? this.disabledBackground,
    );
  }

  @override
  HappyColors lerp(covariant HappyColors? other, double t) {
    if (other == null) return this;
    return HappyColors(
      background: Color.lerp(background, other.background, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      card: Color.lerp(card, other.card, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      line: Color.lerp(line, other.line, t)!,
      tagBackground: Color.lerp(tagBackground, other.tagBackground, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      privateAccent: Color.lerp(privateAccent, other.privateAccent, t)!,
      privateSoft: Color.lerp(privateSoft, other.privateSoft, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      warnBackground: Color.lerp(warnBackground, other.warnBackground, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      successBackground:
          Color.lerp(successBackground, other.successBackground, t)!,
      codeBackground: Color.lerp(codeBackground, other.codeBackground, t)!,
      codeForeground: Color.lerp(codeForeground, other.codeForeground, t)!,
      disabled: Color.lerp(disabled, other.disabled, t)!,
      disabledBackground:
          Color.lerp(disabledBackground, other.disabledBackground, t)!,
    );
  }
}

HappyColors happyColors(BuildContext context) => HappyColors.of(context);
