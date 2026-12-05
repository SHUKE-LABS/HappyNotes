import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/entitlement_provider.dart';
import '../../widgets/entitlement_status_card.dart';
import '../../l10n/localizations.dart';

class SubscriptionPaywall extends StatelessWidget {
  final bool isWeb;

  const SubscriptionPaywall({super.key, this.isWeb = kIsWeb});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = Provider.of<EntitlementProvider?>(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.subscription)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          EntitlementStatusCard(
            status: provider?.status,
            isLoading: provider?.isLoading ?? false,
            errorMessage: provider?.errorMessage,
            errorKind: provider?.errorKind,
            onRetry: provider == null
                ? null
                : () {
                    provider.refreshStatus();
                  },
          ),
          const SizedBox(height: 16),
          if (isWeb)
            Text(l10n.subscriptionsPurchasedInApp)
          else
            _MobilePurchaseContent(provider: provider),
        ],
      ),
    );
  }
}

class _MobilePurchaseContent extends StatelessWidget {
  final EntitlementProvider? provider;

  const _MobilePurchaseContent({required this.provider});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final currentProvider = provider;
    if (currentProvider == null) {
      return Text(l10n.subscriptionsUnavailable);
    }

    final product = currentProvider.product;
    final error = localizeEntitlementError(
      context,
      currentProvider.errorMessage,
      currentProvider.errorKind,
    );
    final hasActivePaidPlan =
        currentProvider.status?.hasActivePaidPlan(DateTime.now()) ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!hasActivePaidPlan) ...[
          if (product != null)
            Card(
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(product.description),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton(
                        onPressed: currentProvider.isPurchasing
                            ? null
                            : currentProvider.purchaseSubscription,
                        child: Text(product.price),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (currentProvider.isLoading)
            const Center(child: CircularProgressIndicator())
          else
            Text(l10n.subscriptionProductUnavailable),
        ],
        if (error != null && error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            error,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
          ),
        ],
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: currentProvider.isLoading
              ? null
              : currentProvider.restorePurchases,
          icon: const Icon(Icons.restore),
          label: Text(l10n.restorePurchases),
        ),
      ],
    );
  }
}
