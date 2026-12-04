import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../entities/entitlement_status.dart';
import '../l10n/localizations.dart';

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
    final l10n = context.l10n;
    final currentStatus = status;
    if (currentStatus == null) {
      final children = <Widget>[
        Text(
          isLoading ? l10n.loadingPlan : l10n.planUnavailable,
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
              label: Text(l10n.retry),
            ),
          ),
      ];
      return _card(children);
    }

    final children = <Widget>[
      Text(
        l10n.planStatus(_planName(currentStatus.plan, l10n)),
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      ..._details(context, currentStatus),
    ];

    if (currentStatus.syncPaused) {
      children
        ..add(const SizedBox(height: 8))
        ..add(Text(l10n.syncPaused));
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
              label: Text(l10n.retry),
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
    final l10n = context.l10n;
    switch (currentStatus.plan) {
      case EntitlementPlan.trial:
        return [
          Text(l10n.daysLeftTrial(currentStatus.daysLeft)),
          if (currentStatus.trialEndsAt != null) Text(l10n.trialEnds(_formatDate(context, currentStatus.trialEndsAt!))),
        ];
      case EntitlementPlan.free:
        return [Text(l10n.basicNotesFree)];
      case EntitlementPlan.premium:
        return [
          if (currentStatus.premiumExpiresAt != null)
            Text(l10n.premiumUntil(_formatDate(context, currentStatus.premiumExpiresAt!)))
          else
            Text(l10n.premiumActive),
        ];
      case EntitlementPlan.lifetime:
        return [Text(l10n.lifetimeAccess)];
    }
  }

  String _formatDate(BuildContext context, DateTime date) {
    return DateFormat.yMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(date.toLocal());
  }

  String _planName(EntitlementPlan plan, AppLocalizations l10n) {
    return switch (plan) {
      EntitlementPlan.trial => l10n.trialPlan,
      EntitlementPlan.free => l10n.freePlan,
      EntitlementPlan.premium => l10n.premiumPlan,
      EntitlementPlan.lifetime => l10n.lifetimePlan,
    };
  }
}
