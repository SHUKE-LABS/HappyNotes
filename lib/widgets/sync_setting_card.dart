import 'package:flutter/material.dart';

import '../theme/happy_colors.dart';
import '../theme/happy_theme.dart';

/// The status colors used by the four external-sync settings pages.
enum SyncStatusPillVariant { success, warning, danger, neutral }

/// Shared card chrome for an external-sync account or setting.
class SyncSettingCard extends StatelessWidget {
  const SyncSettingCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      shape: const RoundedRectangleBorder(borderRadius: HappyTheme.cardRadius),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    );
  }
}

/// A token-coloured pill for a sync account status or warning.
class SyncStatusPill extends StatelessWidget {
  const SyncStatusPill({
    super.key,
    required this.label,
    required this.variant,
  });

  final String label;
  final SyncStatusPillVariant variant;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final (backgroundColor, foregroundColor) = switch (variant) {
      SyncStatusPillVariant.success => (colors.successBackground, colors.ink),
      SyncStatusPillVariant.warning => (colors.warnBackground, colors.warn),
      SyncStatusPillVariant.danger => (colors.danger.withValues(alpha: 0.12), colors.danger),
      SyncStatusPillVariant.neutral => (colors.tagBackground, colors.muted),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: HappyTheme.pillRadius,
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: foregroundColor,
              fontWeight: FontWeight.bold,
            ),
      ),
    );
  }
}

/// A pill-shaped action that collapses to an icon on narrow screens.
class SyncActionButton extends StatelessWidget {
  const SyncActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    required this.color,
    this.iconOnly = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color color;
  final bool iconOnly;

  @override
  Widget build(BuildContext context) {
    final button = TextButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, color: color, size: 20),
      label: Text(iconOnly ? '' : label),
      style: TextButton.styleFrom(
        padding: EdgeInsets.symmetric(
          horizontal: iconOnly ? 8 : 12,
          vertical: 8,
        ),
        minimumSize: Size(iconOnly ? 40 : 0, 40),
      ),
    );

    return iconOnly ? Tooltip(message: label, child: button) : button;
  }
}

/// A compact label/value row used inside sync setting cards.
class SyncInfoRow extends StatelessWidget {
  const SyncInfoRow({
    super.key,
    required this.label,
    required this.value,
    this.labelWidth = 100,
  });

  final String label;
  final String value;
  final double labelWidth;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final textStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(color: colors.ink);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(
            label,
            style: textStyle?.copyWith(fontWeight: FontWeight.bold),
          ),
        ),
        Expanded(child: Text(value, style: textStyle)),
      ],
    );
  }
}

/// Shared loading, empty, refreshable, and selectable list behavior.
class SyncSettingsListView extends StatelessWidget {
  const SyncSettingsListView({
    super.key,
    required this.isLoading,
    required this.isEmpty,
    required this.emptyState,
    required this.itemCount,
    required this.itemBuilder,
    required this.onRefresh,
  });

  final bool isLoading;
  final bool isEmpty;
  final Widget emptyState;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (isLoading) return const Center(child: CircularProgressIndicator());

    final list = isEmpty
        ? ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 280),
                child: emptyState,
              ),
            ],
          )
        : ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: itemCount,
            itemBuilder: itemBuilder,
          );

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: SelectionArea(child: list),
    );
  }
}
