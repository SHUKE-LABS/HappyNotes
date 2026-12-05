import 'package:flutter/material.dart';

import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

enum NoteNumberPillSize { compact, large }

/// The reusable note id treatment used by list rows, postcards, and detail.
class NoteNumberPill extends StatelessWidget {
  const NoteNumberPill({
    super.key,
    required this.noteId,
    this.pressed = false,
    this.size = NoteNumberPillSize.compact,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
  });

  final int noteId;
  final bool pressed;
  final NoteNumberPillSize size;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final textStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.accent,
          fontSize: size == NoteNumberPillSize.large ? 14 : null,
          fontWeight: size == NoteNumberPillSize.large ? FontWeight.w700 : null,
        );
    final effectivePadding = size == NoteNumberPillSize.large
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
        : padding;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: effectivePadding,
      decoration: BoxDecoration(
        color: colors.accentSoft,
        borderRadius: HappyTheme.pillRadius,
        border: pressed ? Border.all(color: colors.accent, width: 2) : null,
        boxShadow: pressed
            ? [
                BoxShadow(
                  color: colors.accent.withValues(alpha: 0.18),
                  blurRadius: 0,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: size == NoteNumberPillSize.large
          ? RichText(
              text: TextSpan(
                text: '#$noteId',
                style: textStyle,
              ),
            )
          : Text('#$noteId', style: textStyle),
    );
  }
}
