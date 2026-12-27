import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/apis/entitlement_api.dart';
import 'package:happy_notes/entities/entitlement_status.dart';
import 'package:happy_notes/providers/entitlement_provider.dart';
import 'package:happy_notes/screens/subscription/subscription_paywall.dart';
import 'package:happy_notes/widgets/download_qr.dart';
import 'package:happy_notes/services/legal_link_launcher.dart';
import 'package:happy_notes/services/entitlement_service.dart';
import 'package:happy_notes/services/subscription_service.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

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
    this.currentPeriod = 'P1Y',
    TargetPlatform platform = TargetPlatform.iOS,
  }) : super(
          entitlementService: _NoopEntitlementService(),
          subscriptionService: _NoopSubscriptionService(),
          isWeb: false,
          platform: platform,
        );

  EntitlementStatus? currentStatus;
  ProductDetails? currentProduct;
  bool loading;
  bool purchasing;
  String? currentError;
  String? currentPeriod;
  int purchaseCalls = 0;
  int restoreCalls = 0;

  @override
  EntitlementStatus? get status => currentStatus;

  @override
  ProductDetails? get product => currentProduct;

  @override
  String? get subscriptionPeriod => currentPeriod;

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

class _FakeLegalLinkLauncher {
  String? url;
  LaunchMode? mode;

  Future<bool> call(String url, LaunchMode mode) async {
    this.url = url;
    this.mode = mode;
    return true;
  }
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
  _FakeEntitlementProvider provider, {
  LegalLinkLauncher? legalLinkLauncher,
}) async {
  await tester.pumpWidget(
    ChangeNotifierProvider<EntitlementProvider>.value(
      value: provider,
      child: MaterialApp(
        home: SubscriptionPaywall(
          isWeb: false,
          legalLinkLauncher: legalLinkLauncher,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(AppConfig.clearConfigOverrides);
  tearDown(AppConfig.clearConfigOverrides);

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
    expect(find.textContaining('Renews automatically'), findsNothing);
    expect(find.text('Terms of Use'), findsNothing);
    expect(find.text('Privacy Policy'), findsNothing);
    expect(find.text('Store links are not available yet.'), findsNothing);
  });

  for (final (platform, matcher) in [
    (TargetPlatform.windows, findsOneWidget),
    (TargetPlatform.android, findsNothing),
    (TargetPlatform.iOS, findsNothing),
  ]) {
    testWidgets('web paywall QR code in a ${platform.name} browser',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SubscriptionPaywall(isWeb: true, platform: platform),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('QR code for the HappyNotes download page'),
        matcher,
      );
    });
  }

  testWidgets('mobile paywall has no QR code', (tester) async {
    await _pumpMobilePaywall(tester, _FakeEntitlementProvider());

    expect(find.byType(DownloadQr), findsNothing);
  });

  testWidgets('web paywall selects the platform store badge', (tester) async {
    AppConfig.setConfigValues({
      AppConstants.googlePlayUrl: 'https://play.example/happynotes',
      AppConstants.appStoreUrl: 'https://apps.example/happynotes',
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: SubscriptionPaywall(
          isWeb: true,
          platform: TargetPlatform.android,
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Google Play'), findsOneWidget);
    expect(find.bySemanticsLabel('App Store'), findsNothing);
    expect(
      find.text('Subscriptions are purchased in the Happy Notes app.'),
      findsOneWidget,
    );
  });

  testWidgets('web paywall selects App Store for iOS web visitors',
      (tester) async {
    AppConfig.setConfigValues({
      AppConstants.googlePlayUrl: 'https://play.example/happynotes',
      AppConstants.appStoreUrl: 'https://apps.example/happynotes',
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: SubscriptionPaywall(
          isWeb: true,
          platform: TargetPlatform.iOS,
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Google Play'), findsNothing);
    expect(find.bySemanticsLabel('App Store'), findsOneWidget);
  });

  testWidgets('desktop web paywall shows both configured store badges',
      (tester) async {
    AppConfig.setConfigValues({
      AppConstants.googlePlayUrl: 'https://play.example/happynotes',
      AppConstants.appStoreUrl: 'https://apps.example/happynotes',
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: SubscriptionPaywall(
          isWeb: true,
          platform: TargetPlatform.macOS,
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Google Play'), findsOneWidget);
    expect(find.bySemanticsLabel('App Store'), findsOneWidget);
  });

  testWidgets('native paywall suppresses store badges', (tester) async {
    AppConfig.setConfigValues({
      AppConstants.googlePlayUrl: 'https://play.example/happynotes',
      AppConstants.appStoreUrl: 'https://apps.example/happynotes',
    });

    await tester.pumpWidget(
      const MaterialApp(home: SubscriptionPaywall(isWeb: false)),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Google Play'), findsNothing);
    expect(find.bySemanticsLabel('App Store'), findsNothing);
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
    final buyButton = find.widgetWithText(
      FilledButton,
      r'NZ$9.99 per year',
    );
    expect(buyButton, findsOneWidget);

    await tester.tap(buyButton);
    expect(provider.purchaseCalls, 1);
  });

  testWidgets('shows iOS renewal disclosure and launches legal links',
      (tester) async {
    final provider = _FakeEntitlementProvider(
      currentStatus: _status(EntitlementPlan.free),
      currentProduct: _product(),
      currentPeriod: 'P1Y',
      platform: TargetPlatform.iOS,
    );
    final launcher = _FakeLegalLinkLauncher();
    addTearDown(provider.dispose);
    await _pumpMobilePaywall(
      tester,
      provider,
      legalLinkLauncher: launcher.call,
    );

    expect(find.textContaining('Apple ID'), findsOneWidget);
    expect(find.text('Terms of Use'), findsOneWidget);
    expect(find.text('Privacy Policy'), findsOneWidget);

    await tester.tap(find.text('Terms of Use'));
    expect(
      launcher.url,
      'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/',
    );
    expect(launcher.mode, LaunchMode.externalApplication);

    await tester.tap(find.text('Privacy Policy'));
    expect(launcher.url, 'https://shukelabs.com/happynotes/privacy/');
    expect(launcher.mode, LaunchMode.externalApplication);
  });

  testWidgets('uses Google Play disclosure and Terms URL on Android',
      (tester) async {
    final provider = _FakeEntitlementProvider(
      currentStatus: _status(EntitlementPlan.free),
      currentProduct: _product(),
      currentPeriod: 'P1Y',
      platform: TargetPlatform.android,
    );
    final launcher = _FakeLegalLinkLauncher();
    addTearDown(provider.dispose);
    await _pumpMobilePaywall(
      tester,
      provider,
      legalLinkLauncher: launcher.call,
    );

    expect(find.textContaining('Google Play account'), findsOneWidget);
    await tester.tap(find.text('Terms of Use'));
    expect(launcher.url, 'https://shukelabs.com/happynotes/terms/');
    expect(launcher.mode, LaunchMode.externalApplication);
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
      find.widgetWithText(FilledButton, r'NZ$9.99 per year'),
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
