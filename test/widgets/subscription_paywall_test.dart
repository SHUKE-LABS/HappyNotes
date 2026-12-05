import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:happy_notes/apis/entitlement_api.dart';
import 'package:happy_notes/entities/entitlement_status.dart';
import 'package:happy_notes/providers/entitlement_provider.dart';
import 'package:happy_notes/screens/subscription/subscription_paywall.dart';
import 'package:happy_notes/services/entitlement_service.dart';
import 'package:happy_notes/services/subscription_service.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:provider/provider.dart';

class _NoopInAppPurchase implements InAppPurchase {
  @override
  noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _NoopEntitlementService extends EntitlementService {
  _NoopEntitlementService() : super(entitlementApi: EntitlementApi(dio: Dio()));

  @override
  Future<EntitlementStatus> getStatus() async =>
      const EntitlementStatus.empty();
}

class _NoopSubscriptionService extends SubscriptionService {
  _NoopSubscriptionService()
      : super(
          store: _NoopInAppPurchase(),
          platform: TargetPlatform.iOS,
          isWeb: false,
          productId: 'test.product',
        );
}

class _FakeEntitlementProvider extends EntitlementProvider {
  _FakeEntitlementProvider({
    this.currentStatus,
    this.currentProduct,
    this.loading = false,
    this.purchasing = false,
    this.currentError,
  }) : super(
          entitlementService: _NoopEntitlementService(),
          subscriptionService: _NoopSubscriptionService(),
          isWeb: false,
          platform: TargetPlatform.iOS,
        );

  EntitlementStatus? currentStatus;
  ProductDetails? currentProduct;
  bool loading;
  bool purchasing;
  String? currentError;
  int purchaseCalls = 0;
  int restoreCalls = 0;

  @override
  EntitlementStatus? get status => currentStatus;

  @override
  ProductDetails? get product => currentProduct;

  @override
  bool get isLoading => loading;

  @override
  bool get isPurchasing => purchasing;

  @override
  String? get errorMessage => currentError;

  @override
  Future<void> purchaseSubscription() async {
    purchaseCalls++;
  }

  @override
  Future<void> restorePurchases() async {
    restoreCalls++;
  }

  @override
  Future<void> refreshStatus() async {}
}

EntitlementStatus _status(EntitlementPlan plan) {
  return EntitlementStatus(
    plan: plan,
    trialEndsAt: null,
    premiumExpiresAt: null,
    daysLeft: 0,
    syncPaused: false,
  );
}

ProductDetails _product() {
  return ProductDetails(
    id: 'test.product',
    title: 'Happy Notes Premium',
    description: 'Annual subscription',
    price: r'NZ$9.99',
    rawPrice: 9.99,
    currencyCode: 'NZD',
  );
}

Future<void> _pumpMobilePaywall(
  WidgetTester tester,
  _FakeEntitlementProvider provider,
) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<EntitlementProvider>.value(
      value: provider,
      child: const MaterialApp(
        home: SubscriptionPaywall(isWeb: false),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('web paywall shows only the in-app purchase message',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SubscriptionPaywall(isWeb: true)),
    );

    expect(
      find.text('Subscriptions are purchased in the Happy Notes app.'),
      findsOneWidget,
    );
    expect(find.text('Restore purchases'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('mobile paywall reports unavailable stores without a provider',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SubscriptionPaywall(isWeb: false)),
    );

    expect(find.text('Subscriptions are not available right now.'),
        findsOneWidget);
    expect(
      find.text('Subscriptions are purchased in the Happy Notes app.'),
      findsNothing,
    );
  });

  testWidgets('shows the product and forwards a purchase', (tester) async {
    final provider = _FakeEntitlementProvider(
      currentStatus: _status(EntitlementPlan.free),
      currentProduct: _product(),
    );
    addTearDown(provider.dispose);
    await _pumpMobilePaywall(tester, provider);

    expect(find.text('Happy Notes Premium'), findsOneWidget);
    expect(find.text('Annual subscription'), findsOneWidget);
    final buyButton = find.widgetWithText(FilledButton, r'NZ$9.99');
    expect(buyButton, findsOneWidget);

    await tester.tap(buyButton);
    expect(provider.purchaseCalls, 1);
  });

  testWidgets('disables purchase while a purchase is in progress',
      (tester) async {
    final provider = _FakeEntitlementProvider(
      currentStatus: _status(EntitlementPlan.free),
      currentProduct: _product(),
      purchasing: true,
    );
    addTearDown(provider.dispose);
    await _pumpMobilePaywall(tester, provider);

    final buyButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, r'NZ$9.99'),
    );
    expect(buyButton.onPressed, isNull);
  });

  testWidgets('hides purchase for an active paid plan', (tester) async {
    final provider = _FakeEntitlementProvider(
      currentStatus: _status(EntitlementPlan.lifetime),
      currentProduct: _product(),
    );
    addTearDown(provider.dispose);
    await _pumpMobilePaywall(tester, provider);

    expect(find.byType(FilledButton), findsNothing);
    expect(find.text('Lifetime access.'), findsOneWidget);
  });

  testWidgets('shows unavailable product and store errors', (tester) async {
    final provider = _FakeEntitlementProvider(
      currentStatus: _status(EntitlementPlan.free),
      currentError: 'store exploded',
    );
    addTearDown(provider.dispose);
    await _pumpMobilePaywall(tester, provider);

    expect(find.text('The subscription product is not available.'),
        findsOneWidget);
    expect(find.text('store exploded'), findsNWidgets(2));
  });

  testWidgets('disables restore while loading and restores when ready',
      (tester) async {
    final provider = _FakeEntitlementProvider(
      currentStatus: _status(EntitlementPlan.free),
      loading: true,
    );
    addTearDown(provider.dispose);
    await _pumpMobilePaywall(tester, provider);

    final restoreButton = find.widgetWithText(
      OutlinedButton,
      'Restore purchases',
    );
    expect(tester.widget<OutlinedButton>(restoreButton).onPressed, isNull);

    provider.loading = false;
    provider.notifyListeners();
    await tester.pump();
    expect(tester.widget<OutlinedButton>(restoreButton).onPressed, isNotNull);

    await tester.tap(restoreButton);
    expect(provider.restoreCalls, 1);
  });
}
