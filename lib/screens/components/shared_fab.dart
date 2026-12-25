import 'package:flutter/material.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';
import '../../utils/popup_route_observer.dart';
import '../../widgets/popup_visibility.dart';

/// Reusable Shared FAB component.
///
/// A pill with an icon and a [label], or a round button without one. It is
/// slightly transparent, so the text behind it stays readable.
class SharedFab extends StatelessWidget {
  static const double _opacity = 0.85;
  static const double _badgeSize = 16;

  /// How far the badge of a pill reaches past the right of the icon.
  static const double _badgeOverhang = 6;

  /// The space a list needs below its last item to scroll clear of the
  /// button: its height, its margin and some clear space.
  static const double listClearance = 80;

  final IconData icon;
  final bool isPrivate;
  final bool busy;
  final bool mini;
  final String? label;
  final VoidCallback? onPressed;
  final String? heroTag;
  final PopupRouteObserver? popupObserver;

  const SharedFab({
    Key? key,
    required this.icon,
    this.isPrivate = false,
    this.busy = false,
    this.mini = false,
    this.label,
    this.onPressed,
    this.heroTag,
    this.popupObserver,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = happyColors(context);
    const fabSize = 50.0;
    final actualFabSize = mini ? 40.0 : fabSize;

    final ShapeBorder shape = label == null
        ? const CircleBorder()
        : const RoundedRectangleBorder(borderRadius: HappyTheme.cardRadius);
    final sizeConstraints = BoxConstraints.tightFor(
      width: actualFabSize,
      height: actualFabSize,
    );
    final fabTheme = theme.floatingActionButtonTheme.copyWith(
      sizeConstraints: sizeConstraints,
      smallSizeConstraints: sizeConstraints,
    );

    final button = label == null
        ? FloatingActionButton(
            heroTag: heroTag,
            onPressed: busy ? null : onPressed,
            backgroundColor: colors.accent,
            foregroundColor: colors.surface,
            elevation: 0,
            disabledElevation: 0,
            shape: shape,
            clipBehavior: Clip.antiAlias,
            child: _buttonChild(colors),
          )
        : FloatingActionButton.extended(
            heroTag: heroTag,
            onPressed: busy ? null : onPressed,
            backgroundColor: colors.accent,
            foregroundColor: colors.surface,
            elevation: 0,
            disabledElevation: 0,
            shape: shape,
            // Keeps the label clear of the badge.
            extendedIconLabelSpacing: _badgeOverhang * 2,
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                _buttonChild(colors),
                Positioned(
                  right: -_badgeOverhang,
                  bottom: -4,
                  child: _privacyBadge(colors),
                ),
              ],
            ),
            label: Text(label!),
          );

    final themedButton = Theme(
      data: label == null
          ? theme.copyWith(floatingActionButtonTheme: fabTheme)
          : theme,
      child: button,
    );

    return PopupVisibility(
      observer: popupObserver,
      child: SizedBox(
        width: label == null ? actualFabSize : null,
        height: actualFabSize,
        child: Opacity(
          opacity: _opacity,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                decoration: ShapeDecoration(
                  shape: shape,
                  shadows: [
                    BoxShadow(
                      color: colors.accent.withValues(alpha: 0.45),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: themedButton,
              ),
              if (label == null)
                Positioned(
                  right: 6,
                  bottom: 6,
                  // Let taps pass through to the button underneath.
                  child: IgnorePointer(child: _privacyBadge(colors)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _privacyBadge(HappyColors colors) {
    final color = isPrivate ? colors.privateAccent : colors.accent;
    return Container(
      width: _badgeSize,
      height: _badgeSize,
      decoration: BoxDecoration(
        color: colors.surface,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 1.0),
      ),
      child: Center(
        child: Icon(
          isPrivate ? Icons.lock : Icons.public,
          size: 10,
          color: color,
        ),
      ),
    );
  }

  Widget _buttonChild(HappyColors colors) {
    if (busy) {
      return SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          color: colors.surface,
          strokeWidth: 2.0,
        ),
      );
    }
    return Icon(icon, size: 24, color: colors.surface);
  }
}
