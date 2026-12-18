import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';

void main() {
  test('dark palette matches the approved design tokens', () {
    const colors = HappyColors.dark;

    expect(colors.background, const Color(0xFF15171E));
    expect(colors.surface, const Color(0xFF1D2029));
    expect(colors.card, const Color(0xFF222632));
    expect(colors.ink, const Color(0xFFE9EAF0));
    expect(colors.muted, const Color(0xFFA0A5B5));
    expect(colors.line, const Color(0xFF323644));
    expect(colors.tagBackground, const Color(0xFF292D38));
    expect(colors.accent, const Color(0xFFFF8A5C));
    expect(colors.accentSoft, const Color(0xFF3E2A22));
    expect(colors.privateAccent, const Color(0xFF8EA7FF));
    expect(colors.privateSoft, const Color(0xFF262D46));
    expect(colors.warn, const Color(0xFFF0A050));
    expect(colors.warnBackground, const Color(0xFF3A2D1B));
    expect(colors.danger, const Color(0xFFFF8073));
    expect(colors.successBackground, const Color(0xFF1F3B2D));
    expect(colors.codeBackground, const Color(0xFF272B36));
    expect(colors.codeForeground, const Color(0xFFC5C9D6));
    expect(colors.disabled, const Color(0xFF737889));
    expect(colors.disabledBackground, const Color(0xFF2B2F3A));

    final theme = HappyTheme.dark();
    expect(theme.brightness, Brightness.dark);
    expect(theme.extension<HappyColors>(), same(colors));
  });

  test('light theme keeps its existing color scheme mapping', () {
    const colors = HappyColors.light;
    final theme = HappyTheme.light();
    final scheme = theme.colorScheme;

    expect(theme.brightness, Brightness.light);
    expect(scheme.brightness, Brightness.light);
    expect(scheme.primary, colors.accent);
    expect(scheme.onPrimary, colors.surface);
    expect(scheme.primaryContainer, colors.accentSoft);
    expect(scheme.onPrimaryContainer, colors.ink);
    expect(scheme.secondary, colors.privateAccent);
    expect(scheme.onSecondary, colors.surface);
    expect(scheme.secondaryContainer, colors.privateSoft);
    expect(scheme.onSecondaryContainer, colors.ink);
    expect(scheme.tertiary, colors.warn);
    expect(scheme.onTertiary, colors.surface);
    expect(scheme.tertiaryContainer, colors.warnBackground);
    expect(scheme.onTertiaryContainer, colors.ink);
    expect(scheme.error, colors.danger);
    expect(scheme.onError, colors.surface);
    expect(scheme.errorContainer, colors.warnBackground);
    expect(scheme.onErrorContainer, colors.ink);
    expect(scheme.surface, colors.surface);
    expect(scheme.onSurface, colors.ink);
    expect(scheme.onSurfaceVariant, colors.muted);
    expect(scheme.outline, colors.line);
    expect(scheme.outlineVariant, colors.line);
    expect(scheme.surfaceTint, colors.accent);
    expect(scheme.inverseSurface, colors.ink);
    expect(scheme.onInverseSurface, colors.surface);
    expect(scheme.inversePrimary, colors.accentSoft);
  });
}
