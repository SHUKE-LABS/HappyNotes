import 'package:flutter/material.dart';
import '../../theme/happy_colors.dart';

/// Reusable Shared FAB component.
///
/// Intended to replace existing create_note_fab internal implementation.
/// Supports icon-only (default) and mini variants, privacy badge, busy state, and accessibility labels.
class SharedFab extends StatelessWidget {
  final IconData icon;
  final bool isPrivate;
  final bool busy;
  final bool mini;
  final String? label;
  final VoidCallback? onPressed;
  final String? heroTag;

  const SharedFab({
    Key? key,
    required this.icon,
    this.isPrivate = false,
    this.busy = false,
    this.mini = false,
    this.label,
    this.onPressed,
    this.heroTag,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = happyColors(context);
    const fabSize = 50.0;
    const badgeSize = 16.0;
    final actualFabSize = mini ? 40.0 : fabSize;

    final privacyBorderColor = isPrivate ? colors.privateAccent : colors.accent;
    final sizeConstraints = BoxConstraints.tightFor(
      width: actualFabSize,
      height: actualFabSize,
    );
    final fabTheme = theme.floatingActionButtonTheme.copyWith(
      sizeConstraints: sizeConstraints,
      smallSizeConstraints: sizeConstraints,
      foregroundColor: colors.surface,
      backgroundColor: colors.accent,
    );

    return SizedBox(
      width: actualFabSize,
      height: actualFabSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: colors.accent.withValues(alpha: 0.45),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Theme(
              data: theme.copyWith(
                floatingActionButtonTheme: fabTheme,
              ),
              child: FloatingActionButton(
                heroTag: heroTag,
                onPressed: busy ? null : onPressed,
                backgroundColor: colors.accent,
                foregroundColor: colors.surface,
                elevation: 0,
                disabledElevation: 0,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: busy
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: colors.surface,
                          strokeWidth: 2.0,
                        ),
                      )
                    : Icon(
                        icon,
                        size: 24,
                        color: colors.surface,
                      ),
              ),
            ),
          ),
          Positioned(
            right: 6,
            bottom: 6,
            child: IgnorePointer(
              ignoring: true, // let taps pass through to the FAB underneath
              child: Container(
                width: badgeSize,
                height: badgeSize,
                decoration: BoxDecoration(
                  color: colors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: privacyBorderColor, width: 1.0),
                ),
                child: Center(
                  child: Icon(
                    isPrivate ? Icons.lock : Icons.public,
                    size: 10,
                    color: privacyBorderColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
