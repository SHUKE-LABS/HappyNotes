import 'package:flutter/material.dart';

import '../theme/happy_colors.dart';
import 'sparrow.dart';

enum StateMessageVariant { empty, error }

class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.title,
    this.subtitle,
    this.onAction,
    this.actionLabel,
    this.actionIcon,
    this.variant = StateMessageVariant.empty,
    this.pose = SparrowPose.idle,
  });

  final String title;
  final String? subtitle;
  final VoidCallback? onAction;
  final String? actionLabel;
  final IconData? actionIcon;
  final StateMessageVariant variant;
  final SparrowPose pose;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final titleStyle = Theme.of(context).textTheme.titleMedium?.copyWith(
          color:
              variant == StateMessageVariant.error ? colors.warn : colors.ink,
          fontWeight: FontWeight.w800,
        );

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Sparrow(pose: pose),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: titleStyle),
            if (subtitle != null) ...[
              const SizedBox(height: 8),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: colors.muted),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              if (actionIcon == null)
                ElevatedButton(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                )
              else
                ElevatedButton.icon(
                  onPressed: onAction,
                  icon: Icon(actionIcon),
                  label: Text(actionLabel!),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
