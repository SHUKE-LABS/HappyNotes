import 'package:flutter/material.dart';

import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

/// The compact note id treatment used by list rows and note detail.
class NoteNumberPill extends StatelessWidget {
  const NoteNumberPill({
    super.key,
    required this.noteId,
    this.pressed = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
  });

  final int noteId;
  final bool pressed;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final textStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.accent,
        );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: padding,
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
      child: Text('#$noteId', style: textStyle),
    );
  }
}
