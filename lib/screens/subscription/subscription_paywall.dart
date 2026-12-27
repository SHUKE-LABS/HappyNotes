import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/localizations.dart';
import '../../providers/entitlement_provider.dart';
import '../../services/legal_link_launcher.dart';
import '../../widgets/download_qr.dart';
import '../../widgets/entitlement_status_card.dart';
import '../../widgets/store_badges.dart';

String _localizedSubscriptionPeriod(
  AppLocalizations l10n,
  String? rawPeriod,
) {
  final match =
      RegExp(r'^P([1-9]\d*)([DWMY])$').firstMatch(rawPeriod?.trim() ?? '');
  final count = int.tryParse(match?.group(1) ?? '');
  final unit = match?.group(2);
  if (count == null || unit == null) {
    return l10n.subscriptionPeriodYears(1);
  }

  return switch (unit) {
    'Y' => l10n.subscriptionPeriodYears(count),
    'M' => l10n.subscriptionPeriodMonths(count),
    'W' => l10n.subscriptionPeriodWeeks(count),
    'D' => l10n.subscriptionPeriodDays(count),
    _ => l10n.subscriptionPeriodYears(1),
  };
}

class SubscriptionPaywall extends StatelessWidget {
  final bool isWeb;
  final TargetPlatform? platform;
  final LegalLinkLauncher? legalLinkLauncher;

  const SubscriptionPaywall({
    super.key,
    this.isWeb = kIsWeb,
    this.platform,
    this.legalLinkLauncher,
  });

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
          if (isWeb) ...[
            Text(l10n.subscriptionsPurchasedInApp),
            StoreBadges(
              isWeb: isWeb,
              platform: platform ?? defaultTargetPlatform,
              urlLauncher: legalLinkLauncher,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: DownloadQr(isWeb: isWeb, platform: platform),
            ),
          ] else
            _MobilePurchaseContent(
              provider: provider,
              legalLinkLauncher: legalLinkLauncher,
            ),
        ],
      ),
    );
  }
}

class _MobilePurchaseContent extends StatelessWidget {
  final EntitlementProvider? provider;
  final LegalLinkLauncher? legalLinkLauncher;

  const _MobilePurchaseContent({
    required this.provider,
    required this.legalLinkLauncher,
  });

  void _openLegalLink(String url) {
    unawaited(launchLegalLink(url, launcher: legalLinkLauncher));
  }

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
    final period = _localizedSubscriptionPeriod(
      l10n,
      currentProvider.subscriptionPeriod,
    );
    final account = currentProvider.storePlatform == TargetPlatform.iOS
        ? l10n.appleId
        : l10n.googlePlayAccount;
    final termsUrl = termsOfUseUrlFor(currentProvider.storePlatform);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!hasActivePaidPlan) ...[
          if (product != null) ...[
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
                        child: Text(
                          l10n.subscriptionPricePeriod(product.price, period),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(l10n.subscriptionRenewalDisclosure(account)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => _openLegalLink(termsUrl),
                  child: Text(l10n.termsOfUse),
                ),
                TextButton(
                  onPressed: () => _openLegalLink(privacyPolicyUrl),
                  child: Text(l10n.privacyPolicy),
                ),
              ],
            ),
          ] else if (currentProvider.isLoading)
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
