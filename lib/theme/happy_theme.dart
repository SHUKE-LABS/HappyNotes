import 'package:flutter/material.dart';

import 'happy_colors.dart';

/// Shared geometry and Material themes for HappyNotes.
class HappyTheme {
  HappyTheme._();

  static const cardRadius = BorderRadius.all(Radius.circular(18));
  static const dialogRadius = BorderRadius.all(Radius.circular(24));
  static const inputRadius = BorderRadius.all(Radius.circular(16));
  static const pillRadius = BorderRadius.all(Radius.circular(999));
  static const smallRadius = BorderRadius.all(Radius.circular(8));
  static const compactRadius = BorderRadius.all(Radius.circular(4));
  static const sheetRadius = BorderRadius.vertical(top: Radius.circular(24));

  static ThemeData light({String? bodyFontFamily}) {
    return _build(
      colors: HappyColors.light,
      brightness: Brightness.light,
      bodyFontFamily: bodyFontFamily,
    );
  }

  static ThemeData dark({String? bodyFontFamily}) {
    return _build(
      colors: HappyColors.dark,
      brightness: Brightness.dark,
      bodyFontFamily: bodyFontFamily,
    );
  }

  static ThemeData _build({
    required HappyColors colors,
    required Brightness brightness,
    String? bodyFontFamily,
  }) {
    final bodyFamily = bodyFontFamily == null || bodyFontFamily.isEmpty
        ? 'Nunito'
        : bodyFontFamily;
    final textTheme = _textTheme(bodyFamily, colors);
    final colorScheme = brightness == Brightness.dark
        ? ColorScheme.dark(
            primary: colors.accent,
            onPrimary: colors.surface,
            primaryContainer: colors.accentSoft,
            onPrimaryContainer: colors.ink,
            secondary: colors.privateAccent,
            onSecondary: colors.surface,
            secondaryContainer: colors.privateSoft,
            onSecondaryContainer: colors.ink,
            tertiary: colors.warn,
            onTertiary: colors.surface,
            tertiaryContainer: colors.warnBackground,
            onTertiaryContainer: colors.ink,
            error: colors.danger,
            onError: colors.surface,
            errorContainer: colors.warnBackground,
            onErrorContainer: colors.ink,
            surface: colors.surface,
            onSurface: colors.ink,
            onSurfaceVariant: colors.muted,
            outline: colors.line,
            outlineVariant: colors.line,
            surfaceTint: colors.accent,
            inverseSurface: colors.ink,
            onInverseSurface: colors.surface,
            inversePrimary: colors.accentSoft,
            scrim: colors.ink.withValues(alpha: 0.32),
            shadow: colors.ink.withValues(alpha: 0.05),
          )
        : ColorScheme.light(
            primary: colors.accent,
            onPrimary: colors.surface,
            primaryContainer: colors.accentSoft,
            onPrimaryContainer: colors.ink,
            secondary: colors.privateAccent,
            onSecondary: colors.surface,
            secondaryContainer: colors.privateSoft,
            onSecondaryContainer: colors.ink,
            tertiary: colors.warn,
            onTertiary: colors.surface,
            tertiaryContainer: colors.warnBackground,
            onTertiaryContainer: colors.ink,
            error: colors.danger,
            onError: colors.surface,
            errorContainer: colors.warnBackground,
            onErrorContainer: colors.ink,
            surface: colors.surface,
            onSurface: colors.ink,
            onSurfaceVariant: colors.muted,
            outline: colors.line,
            outlineVariant: colors.line,
            surfaceTint: colors.accent,
            inverseSurface: colors.ink,
            onInverseSurface: colors.surface,
            inversePrimary: colors.accentSoft,
            scrim: colors.ink.withValues(alpha: 0.32),
            shadow: colors.ink.withValues(alpha: 0.05),
          );

    return ThemeData(
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colors.background,
      canvasColor: colors.background,
      fontFamily: bodyFamily,
      textTheme: textTheme,
      extensions: <ThemeExtension<dynamic>>[colors],
      appBarTheme: AppBarTheme(
        backgroundColor: colors.background,
        foregroundColor: colors.ink,
        surfaceTintColor: colors.background,
        elevation: 0,
        titleTextStyle: textTheme.titleLarge?.copyWith(color: colors.ink),
      ),
      cardTheme: CardThemeData(
        color: colors.card,
        surfaceTintColor: colors.card,
        shadowColor: colors.ink.withValues(alpha: 0.05),
        elevation: 2,
        shape: const RoundedRectangleBorder(borderRadius: cardRadius),
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surface,
        surfaceTintColor: colors.surface,
        shape: const RoundedRectangleBorder(borderRadius: dialogRadius),
        titleTextStyle: textTheme.titleMedium,
        contentTextStyle: textTheme.bodyMedium,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.tagBackground,
        selectedColor: colors.accentSoft,
        disabledColor: colors.disabledBackground,
        side: BorderSide(color: colors.line),
        shape: const RoundedRectangleBorder(borderRadius: pillRadius),
        labelStyle: textTheme.bodySmall,
        secondaryLabelStyle: textTheme.bodySmall,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.accent,
        foregroundColor: colors.surface,
        disabledElevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: cardRadius),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: colors.ink,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: colors.surface),
        actionTextColor: colors.accentSoft,
        shape: const RoundedRectangleBorder(borderRadius: inputRadius),
        behavior: SnackBarBehavior.floating,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        border: const OutlineInputBorder(borderRadius: inputRadius),
        enabledBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: colors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: colors.accent, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: colors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: inputRadius,
          borderSide: BorderSide(color: colors.danger, width: 2),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colors.accent,
          foregroundColor: colors.surface,
          shape: const RoundedRectangleBorder(borderRadius: pillRadius),
          textStyle: textTheme.labelLarge,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: colors.accent,
          foregroundColor: colors.surface,
          shape: const RoundedRectangleBorder(borderRadius: pillRadius),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.accent,
          side: BorderSide(color: colors.accent),
          shape: const RoundedRectangleBorder(borderRadius: pillRadius),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: colors.accent,
          shape: const RoundedRectangleBorder(borderRadius: pillRadius),
          textStyle: textTheme.labelLarge,
        ),
      ),
      dividerTheme: DividerThemeData(color: colors.line),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: colors.accent),
      useMaterial3: true,
    );
  }

  static TextTheme _textTheme(String bodyFamily, HappyColors colors) {
    const titleFamily = 'Baloo 2';
    const codeFamily = 'Space Mono';
    return TextTheme(
      titleLarge: const TextStyle(
        fontFamily: titleFamily,
        fontSize: 24,
        height: 1.1,
        fontWeight: FontWeight.w800,
      ),
      titleMedium: const TextStyle(
        fontFamily: titleFamily,
        fontSize: 17,
        height: 1.3,
        fontWeight: FontWeight.w800,
      ),
      titleSmall: TextStyle(
        fontFamily: titleFamily,
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: colors.ink,
      ),
      bodyLarge: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 16,
        height: 1.55,
        color: colors.ink,
      ),
      bodyMedium: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 14,
        height: 1.55,
        color: colors.ink,
      ),
      bodySmall: TextStyle(
        fontFamily: bodyFamily,
        fontSize: 12,
        height: 1.55,
        color: colors.muted,
      ),
      labelLarge: TextStyle(
        fontFamily: bodyFamily,
        fontWeight: FontWeight.w700,
        color: colors.ink,
      ),
      labelSmall: const TextStyle(
        fontFamily: codeFamily,
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}
