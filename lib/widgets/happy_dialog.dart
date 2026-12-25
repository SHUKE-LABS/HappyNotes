import 'package:flutter/material.dart';

import 'sparrow.dart';

/// Shared dialog shell for the small, friendly navigation dialogs.
class HappyDialog extends StatelessWidget {
  const HappyDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    this.mascotSize = 64,
  });

  final String title;
  final Widget content;
  final List<Widget> actions;
  final double mascotSize;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Sparrow(size: mascotSize),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Flexible(child: content),
              const SizedBox(height: 18),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                children: actions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
