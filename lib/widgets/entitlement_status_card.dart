import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../entities/entitlement_status.dart';

class EntitlementStatusCard extends StatelessWidget {
  final EntitlementStatus status;
  final bool isLoading;
  final String? errorMessage;

  const EntitlementStatusCard({
    super.key,
    required this.status,
    this.isLoading = false,
    this.errorMessage,
  });

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      Text(
        'Plan: ${_planName(status.plan)}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      ..._details(context),
    ];

    if (status.syncPaused) {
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
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }

  List<Widget> _details(BuildContext context) {
    switch (status.plan) {
      case EntitlementPlan.trial:
        return [
          Text('${status.daysLeft} days left in your free trial.'),
          if (status.trialEndsAt != null)
            Text('Trial ends ${_formatDate(context, status.trialEndsAt!)}.'),
        ];
      case EntitlementPlan.free:
        return const [Text('Basic notes are free.')];
      case EntitlementPlan.premium:
        return [
          if (status.premiumExpiresAt != null)
            Text(
              'Premium until ${_formatDate(context, status.premiumExpiresAt!)}.',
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
