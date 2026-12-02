import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../entities/entitlement_status.dart';

class EntitlementStatusCard extends StatelessWidget {
  final EntitlementStatus? status;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final VoidCallback? onTap;

  const EntitlementStatusCard({
    super.key,
    required this.status,
    this.isLoading = false,
    this.errorMessage,
    this.onRetry,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final currentStatus = status;
    if (currentStatus == null) {
      final children = <Widget>[
        Text(
          isLoading ? 'Loading plan…' : 'Plan unavailable',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (errorMessage != null && errorMessage!.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            errorMessage!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        if (!isLoading && onRetry != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ),
      ];
      return _card(children);
    }

    final children = <Widget>[
      Text(
        'Plan: ${_planName(currentStatus.plan)}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      ..._details(context, currentStatus),
    ];

    if (currentStatus.syncPaused) {
      children
        ..add(const SizedBox(height: 8))
        ..add(const Text('Sync is paused until a subscription is active.'));
    }
    if (isLoading) {
      children
        ..add(const SizedBox(height: 8))
        ..add(const LinearProgressIndicator());
    }
    if (errorMessage != null && errorMessage!.isNotEmpty) {
      children
        ..add(const SizedBox(height: 8))
        ..add(
          Text(
            errorMessage!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        );
      if (onRetry != null) {
        children.add(
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ),
        );
      }
    }

    return _card(children);
  }

  Widget _card(List<Widget> children) {
    final content = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
    return Card(
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }

  List<Widget> _details(BuildContext context, EntitlementStatus currentStatus) {
    switch (currentStatus.plan) {
      case EntitlementPlan.trial:
        return [
          Text('${currentStatus.daysLeft} days left in your free trial.'),
          if (currentStatus.trialEndsAt != null)
            Text(
                'Trial ends ${_formatDate(context, currentStatus.trialEndsAt!)}.'),
        ];
      case EntitlementPlan.free:
        return const [Text('Basic notes are free.')];
      case EntitlementPlan.premium:
        return [
          if (currentStatus.premiumExpiresAt != null)
            Text(
              'Premium until ${_formatDate(context, currentStatus.premiumExpiresAt!)}.',
            )
          else
            const Text('Premium is active.'),
        ];
      case EntitlementPlan.lifetime:
        return const [Text('Lifetime access.')];
    }
  }

  String _formatDate(BuildContext context, DateTime date) {
    return DateFormat.yMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(date.toLocal());
  }

  String _planName(EntitlementPlan plan) {
    return switch (plan) {
      EntitlementPlan.trial => 'Trial',
      EntitlementPlan.free => 'Free',
      EntitlementPlan.premium => 'Premium',
      EntitlementPlan.lifetime => 'Lifetime',
    };
  }
}
