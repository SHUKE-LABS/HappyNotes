import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/entitlement_provider.dart';
import '../../widgets/entitlement_status_card.dart';
import '../../widgets/get_the_app_entry.dart';

class SubscriptionPaywall extends StatelessWidget {
  const SubscriptionPaywall({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<EntitlementProvider?>(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Subscription')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          EntitlementStatusCard(
            status: provider?.status,
            isLoading: provider?.isLoading ?? false,
            errorMessage: provider?.errorMessage,
            onRetry: provider == null
                ? null
                : () {
                    provider.refreshStatus();
                  },
          ),
          const SizedBox(height: 16),
          if (kIsWeb)
            const Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Subscriptions are purchased in the Happy Notes app.'),
                SizedBox(height: 12),
                GetTheAppEntry(),
              ],
            )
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
    if (provider == null) {
      return const Text('Subscriptions are not available right now.');
    }

    final product = provider!.product;
    final error = provider!.errorMessage;
    final hasActivePaidPlan =
        provider!.status?.hasActivePaidPlan(DateTime.now()) ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!hasActivePaidPlan) ...[
          if (product != null)
            Card(
              child: ListTile(
                title: Text(product.title),
                subtitle: Text(product.description),
                trailing: FilledButton(
                  onPressed: provider!.isPurchasing
                      ? null
                      : provider!.purchaseSubscription,
                  child: Text(product.price),
                ),
              ),
            )
          else if (provider!.isLoading)
            const Center(child: CircularProgressIndicator())
          else
            const Text('The subscription product is not available.'),
        ],
        if (error != null && error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: provider!.isLoading ? null : provider!.restorePurchases,
          icon: const Icon(Icons.restore),
          label: const Text('Restore purchases'),
        ),
      ],
    );
  }
}
