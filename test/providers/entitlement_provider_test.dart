import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:happy_notes/apis/entitlement_api.dart';
import 'package:happy_notes/entities/entitlement_status.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/providers/entitlement_provider.dart';
import 'package:happy_notes/screens/subscription/subscription_paywall.dart';
import 'package:happy_notes/services/entitlement_service.dart';
import 'package:happy_notes/services/subscription_service.dart';
import 'package:happy_notes/widgets/entitlement_status_card.dart';

import '../test_helpers/seq_logger_setup.dart';

class _FakeEntitlementService extends EntitlementService {
  EntitlementStatus status;
  EntitlementStatus verifiedStatus;
  int statusCalls = 0;
  int appleCalls = 0;
  int googleCalls = 0;
  String? lastAppleTransaction;
  String? lastGoogleToken;
  Object? verificationError;
  Object? statusError;
  Completer<void>? statusGate;

  _FakeEntitlementService({
    required this.status,
    required this.verifiedStatus,
    this.verificationError,
  }) : super(entitlementApi: EntitlementApi(dio: Dio()));

  @override
  Future<EntitlementStatus> getStatus() async {
    statusCalls++;
    await statusGate?.future;
    if (statusError != null) throw statusError!;
    return status;
  }

  @override
  Future<EntitlementStatus> verifyApple(String transactionId) async {
    appleCalls++;
    lastAppleTransaction = transactionId;
    if (verificationError != null) throw verificationError!;
    return verifiedStatus;
  }

  @override
  Future<EntitlementStatus> verifyGoogle(String purchaseToken) async {
    googleCalls++;
    lastGoogleToken = purchaseToken;
    if (verificationError != null) throw verificationError!;
    return verifiedStatus;
  }
}

class _NoopInAppPurchase implements InAppPurchase {
  @override
  noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _FakeSubscriptionService extends SubscriptionService {
  final StreamController<PurchaseDetails> _updates =
      StreamController<PurchaseDetails>.broadcast();
  final List<ProductDetails> products;
  int completedPurchases = 0;
  int restoreCalls = 0;
  Object? productsError;
  Object? restoreError;

  /// Purchases the store owns; each restore replays them on the stream.
  List<PurchaseDetails> ownedPurchases = [];

  _FakeSubscriptionService({
    this.products = const [],
    TargetPlatform platform = TargetPlatform.iOS,
    String? basePlanId,
  }) : super(
          store: _NoopInAppPurchase(),
          platform: platform,
          isWeb: false,
          productId: 'happynotes.premium',
          basePlanId: basePlanId,
        );

  @override
  Stream<PurchaseDetails> get purchaseStream => _updates.stream;

  @override
  Future<void> initialize() async {}

  @override
  Future<List<ProductDetails>> getAvailableProducts() async {
    if (productsError != null) throw productsError!;
    return products;
  }

  @override
  Future<void> purchaseSubscription() async {}

  @override
  Future<void> restorePurchases() async {
    restoreCalls++;
    if (restoreError != null) throw restoreError!;
    ownedPurchases.forEach(emit);
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async {
    completedPurchases++;
    purchase.pendingCompletePurchase = false;
  }

  void emit(PurchaseDetails purchase) => _updates.add(purchase);

  @override
  Future<void> dispose() async {
    await _updates.close();
  }
}

EntitlementStatus _status(
  EntitlementPlan plan, {
  int daysLeft = 0,
  DateTime? trialEndsAt,
  DateTime? premiumExpiresAt,
}) {
  return EntitlementStatus(
    plan: plan,
    trialEndsAt: trialEndsAt,
    premiumExpiresAt: premiumExpiresAt,
    daysLeft: daysLeft,
    syncPaused: false,
  );
}

PurchaseDetails _purchase({
  required PurchaseStatus status,
  String? purchaseId,
  String serverVerificationData = 'server-token',
}) {
  return PurchaseDetails(
    purchaseID: purchaseId,
    productID: 'happynotes.premium',
    verificationData: PurchaseVerificationData(
      localVerificationData: 'local-data',
      serverVerificationData: serverVerificationData,
      source: 'test',
    ),
    transactionDate: '1700000000000',
    status: status,
  )..pendingCompletePurchase = true;
}

GooglePlayProductDetails _googleProduct({
  required String basePlanId,
  required String? offerId,
  required String offerIdToken,
  required String formattedPrice,
  required int priceAmountMicros,
}) {
  final wrapper = ProductDetailsWrapper(
    description: 'Subscription',
    name: 'Happy Notes Premium',
    productId: 'happynotes.premium',
    productType: ProductType.subs,
    subscriptionOfferDetails: [
      SubscriptionOfferDetailsWrapper(
        basePlanId: basePlanId,
        offerId: offerId,
        offerTags: const [],
        offerIdToken: offerIdToken,
        pricingPhases: [
          PricingPhaseWrapper(
            billingCycleCount: 0,
            billingPeriod: 'P1M',
            formattedPrice: formattedPrice,
            priceAmountMicros: priceAmountMicros,
            priceCurrencyCode: 'NZD',
            recurrenceMode: RecurrenceMode.infiniteRecurring,
          ),
        ],
      ),
    ],
    title: 'Happy Notes Premium',
  );
  return GooglePlayProductDetails.fromProductDetails(wrapper).single;
}

Future<void> _settle() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  setUpAll(setupSeqLoggerForTesting);

  testWidgets('renders every entitlement plan in settings-style cards',
      (tester) async {
    final statuses = [
      _status(EntitlementPlan.trial, daysLeft: 7),
      _status(EntitlementPlan.free),
      _status(EntitlementPlan.premium,
          premiumExpiresAt: DateTime.utc(2027, 1, 2)),
      _status(EntitlementPlan.lifetime),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: ListView(
          children: [
            for (final status in statuses)
              EntitlementStatusCard(status: status),
          ],
        ),
      ),
    );

    expect(find.text('Plan: Trial'), findsOneWidget);
    expect(find.text('Plan: Free'), findsOneWidget);
    expect(find.text('Plan: Premium'), findsOneWidget);
    expect(find.text('Plan: Lifetime'), findsOneWidget);
  });

  test('shows the seven-day trial reminder once per trial end', () async {
    SharedPreferences.setMockInitialValues({});
    final trialEnd = DateTime.utc(2027, 1, 2);
    final service = _FakeEntitlementService(
      status: _status(
        EntitlementPlan.trial,
        daysLeft: 7,
        trialEndsAt: trialEnd,
      ),
      verifiedStatus: _status(EntitlementPlan.trial, daysLeft: 7),
    );
    final provider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: _FakeSubscriptionService(),
      isWeb: true,
      platform: TargetPlatform.android,
    );

    await provider.refreshStatus();
    expect(await provider.consumeTrialReminder(), isTrue);
    expect(await provider.consumeTrialReminder(), isFalse);
    provider.dispose();
  });

  test('verifies a completed Apple purchase before changing status', () async {
    final service = _FakeEntitlementService(
      status: _status(EntitlementPlan.trial, daysLeft: 30),
      verifiedStatus: _status(
        EntitlementPlan.premium,
        premiumExpiresAt: DateTime.utc(2027, 12, 31),
      ),
    );
    final store = _FakeSubscriptionService();
    final provider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: store,
      isWeb: false,
      platform: TargetPlatform.iOS,
    );

    await provider.refreshStatus();
    await provider.initialize();
    final purchase = _purchase(
      status: PurchaseStatus.purchased,
      purchaseId: 'apple-transaction-1',
    );
    store.emit(purchase);
    await _settle();

    expect(service.appleCalls, 1);
    expect(service.lastAppleTransaction, 'apple-transaction-1');
    expect(provider.status!.plan, EntitlementPlan.premium);
    expect(store.completedPurchases, 1);
    provider.dispose();
  });

  test('uses the Google purchase token for Android verification', () async {
    final service = _FakeEntitlementService(
      status: _status(EntitlementPlan.free),
      verifiedStatus: _status(EntitlementPlan.premium),
    );
    final store = _FakeSubscriptionService();
    final provider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: store,
      isWeb: false,
      platform: TargetPlatform.android,
    );

    await provider.refreshStatus();
    await provider.initialize();
    store.emit(
      _purchase(
        status: PurchaseStatus.purchased,
        purchaseId: 'android-order-id',
        serverVerificationData: 'google-purchase-token',
      ),
    );
    await _settle();

    expect(service.googleCalls, 1);
    expect(service.lastGoogleToken, 'google-purchase-token');
    expect(provider.status!.plan, EntitlementPlan.premium);
    provider.dispose();
  });

  test('completes a definitive rejection without changing entitlement status',
      () async {
    final initial = _status(EntitlementPlan.free);
    final service = _FakeEntitlementService(
      status: initial,
      verifiedStatus: _status(EntitlementPlan.premium),
      verificationError: ApiException({
        'errorCode': EntitlementProvider.verificationFailedErrorCode,
        'message': 'This transaction is no longer valid',
      }),
    );
    final store = _FakeSubscriptionService();
    final provider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: store,
      isWeb: false,
      platform: TargetPlatform.iOS,
    );

    await provider.refreshStatus();
    await provider.initialize();
    store.emit(
      _purchase(
        status: PurchaseStatus.purchased,
        purchaseId: 'rejected-transaction-1',
      ),
    );
    await _settle();

    expect(provider.status, same(initial));
    expect(
      provider.errorKind,
      EntitlementProviderErrorKind.verificationFailed,
    );
    expect(provider.errorMessage, 'This transaction is no longer valid (111)');
    expect(store.completedPurchases, 1);

    provider.dispose();

    final nextStore = _FakeSubscriptionService();
    final nextProvider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: nextStore,
      isWeb: false,
      platform: TargetPlatform.iOS,
    );
    await nextProvider.initialize();
    expect(nextProvider.errorMessage, isNull);
    expect(nextProvider.errorKind, isNull);
    nextProvider.dispose();
  });

  test('leaves a network verification failure unfinished', () async {
    final initial = _status(EntitlementPlan.free);
    final service = _FakeEntitlementService(
      status: initial,
      verifiedStatus: _status(EntitlementPlan.premium),
      verificationError: DioException(
        requestOptions: RequestOptions(path: '/entitlements/verify'),
      ),
    );
    final store = _FakeSubscriptionService();
    final provider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: store,
      isWeb: false,
      platform: TargetPlatform.iOS,
    );

    await provider.refreshStatus();
    await provider.initialize();
    store.emit(
      _purchase(
        status: PurchaseStatus.purchased,
        purchaseId: 'network-failure-transaction-1',
      ),
    );
    await _settle();

    expect(provider.status, same(initial));
    expect(store.completedPurchases, 0);
    provider.dispose();
  });

  test('failed and cancelled purchases keep the previous status', () async {
    final initial = _status(EntitlementPlan.free);
    final service = _FakeEntitlementService(
      status: initial,
      verifiedStatus: _status(EntitlementPlan.premium),
    );
    final store = _FakeSubscriptionService();
    final provider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: store,
      isWeb: false,
      platform: TargetPlatform.iOS,
    );

    await provider.refreshStatus();
    await provider.initialize();
    store.emit(_purchase(status: PurchaseStatus.canceled));
    await _settle();
    expect(provider.status, initial);
    expect(provider.errorMessage, 'Purchase cancelled by user.');

    store.emit(_purchase(status: PurchaseStatus.error));
    await _settle();
    expect(provider.status, initial);
    expect(provider.errorKind, EntitlementProviderErrorKind.purchaseFailed);
    provider.dispose();
  });

  testWidgets('shows the store-provided price on the paywall', (tester) async {
    final service = _FakeEntitlementService(
      status: _status(EntitlementPlan.trial, daysLeft: 30),
      verifiedStatus: _status(EntitlementPlan.premium),
    );
    final store = _FakeSubscriptionService(
      products: [
        ProductDetails(
          id: 'happynotes.premium',
          title: 'Happy Notes Premium',
          description: 'Annual subscription',
          price: r'NZ$9.99',
          rawPrice: 9.99,
          currencyCode: 'NZD',
        ),
      ],
    );
    final provider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: store,
      isWeb: false,
      platform: TargetPlatform.iOS,
    );
    await provider.refreshStatus();
    await provider.loadProducts();

    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<EntitlementProvider>.value(
          value: provider,
          child: const SubscriptionPaywall(),
        ),
      ),
    );

    expect(find.text('Happy Notes Premium'), findsOneWidget);
    expect(find.text(r'NZ$9.99 per year'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);

    service.status = _status(EntitlementPlan.free);
    await provider.refreshStatus();
    await tester.pump();
    expect(find.text('Plan: Free'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);

    provider.dispose();
  });

  testWidgets('hides the buy button for active paid plans', (tester) async {
    final futureExpiry = DateTime.now().add(const Duration(days: 365));
    final service = _FakeEntitlementService(
      status: _status(EntitlementPlan.lifetime),
      verifiedStatus: _status(EntitlementPlan.premium),
    );
    final store = _FakeSubscriptionService(
      products: [
        ProductDetails(
          id: 'happynotes.premium',
          title: 'Happy Notes Premium',
          description: 'Annual subscription',
          price: r'NZ$9.99',
          rawPrice: 9.99,
          currencyCode: 'NZD',
        ),
      ],
    );
    final provider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: store,
      isWeb: false,
      platform: TargetPlatform.iOS,
    );
    await provider.refreshStatus();
    await provider.loadProducts();

    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<EntitlementProvider>.value(
          value: provider,
          child: const SubscriptionPaywall(),
        ),
      ),
    );

    expect(find.text('Plan: Lifetime'), findsOneWidget);
    expect(find.text('Lifetime access.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);

    service.status = _status(
      EntitlementPlan.premium,
      premiumExpiresAt: futureExpiry,
    );
    await provider.refreshStatus();
    await tester.pump();
    expect(find.text('Plan: Premium'), findsOneWidget);
    expect(find.textContaining('Premium until'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);

    service.status = _status(
      EntitlementPlan.premium,
      premiumExpiresAt: DateTime.now().subtract(const Duration(days: 1)),
    );
    await provider.refreshStatus();
    await tester.pump();
    expect(find.byType(FilledButton), findsOneWidget);

    service.status = _status(EntitlementPlan.premium);
    await provider.refreshStatus();
    await tester.pump();
    expect(find.text('Premium is active.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);

    provider.dispose();
  });

  testWidgets('shows the regular Android base plan price before an offer',
      (tester) async {
    final service = _FakeEntitlementService(
      status: _status(EntitlementPlan.trial, daysLeft: 30),
      verifiedStatus: _status(EntitlementPlan.premium),
    );
    final store = _FakeSubscriptionService(
      platform: TargetPlatform.android,
      products: [
        _googleProduct(
          basePlanId: 'monthly',
          offerId: 'intro',
          offerIdToken: 'offer-token',
          formattedPrice: r'NZ$0.00',
          priceAmountMicros: 0,
        ),
        _googleProduct(
          basePlanId: 'monthly',
          offerId: null,
          offerIdToken: 'base-plan-token',
          formattedPrice: r'NZ$9.99',
          priceAmountMicros: 9990000,
        ),
      ],
    );
    final provider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: store,
      isWeb: false,
      platform: TargetPlatform.android,
    );
    await provider.refreshStatus();
    await provider.loadProducts();

    expect(provider.product!.price, r'NZ$9.99');
    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<EntitlementProvider>.value(
          value: provider,
          child: const SubscriptionPaywall(),
        ),
      ),
    );

    expect(find.text(r'NZ$9.99 per month'), findsOneWidget);
    expect(find.text(r'NZ$0.00'), findsNothing);
    provider.dispose();
  });

  test('hides products when the configured Android base plan is unavailable',
      () async {
    final service = _FakeEntitlementService(
      status: _status(EntitlementPlan.trial, daysLeft: 30),
      verifiedStatus: _status(EntitlementPlan.premium),
    );
    final store = _FakeSubscriptionService(
      platform: TargetPlatform.android,
      basePlanId: 'annual',
      products: [
        _googleProduct(
          basePlanId: 'monthly',
          offerId: null,
          offerIdToken: 'monthly-token',
          formattedPrice: r'NZ$9.99',
          priceAmountMicros: 9990000,
        ),
      ],
    );
    final provider = EntitlementProvider(
      entitlementService: service,
      subscriptionService: store,
      isWeb: false,
      platform: TargetPlatform.android,
    );

    await provider.loadProducts();

    expect(provider.product, isNull);
    expect(
      provider.errorMessage,
      'The configured subscription base plan is not available.',
    );
    provider.dispose();
  });

  group('store re-verification on login', () {
    final product = ProductDetails(
      id: 'happynotes.premium',
      title: 'Happy Notes Premium',
      description: 'Annual subscription',
      price: r'NZ$9.99',
      rawPrice: 9.99,
      currencyCode: 'NZD',
    );
    const storeError = SubscriptionStoreException(
      SubscriptionStoreErrorKind.unavailable,
      'Could not restore purchases.',
    );

    DioException networkError() => DioException(
          requestOptions: RequestOptions(path: '/Entitlement/VerifyGoogle'),
          message: 'connection lost',
        );
    ApiException rejection() => ApiException({
          'errorCode': EntitlementProvider.verificationFailedErrorCode,
          'message': 'Rejected',
        });
    PurchaseDetails restored() => _purchase(
          status: PurchaseStatus.restored,
          purchaseId: 'transaction-1',
        );

    late _FakeEntitlementService service;
    late _FakeSubscriptionService store;

    EntitlementProvider build({
      TargetPlatform platform = TargetPlatform.android,
      bool isWeb = false,
    }) {
      final provider = EntitlementProvider(
        entitlementService: service,
        subscriptionService: store,
        isWeb: isWeb,
        platform: platform,
      );
      addTearDown(provider.dispose);
      return provider;
    }

    setUp(() {
      service = _FakeEntitlementService(
        status: _status(EntitlementPlan.free),
        verifiedStatus: _status(EntitlementPlan.premium),
      );
      store = _FakeSubscriptionService(products: [product]);
    });

    for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
      test('restores once on ${platform.name}', () async {
        await build(platform: platform).onLogin();
        expect(store.restoreCalls, 1);
      });

      test('restores once on ${platform.name} when the status fails to load',
          () async {
        service.statusError = networkError();
        await build(platform: platform).onLogin();
        expect(store.restoreCalls, 1);
      });

      test('restores once on ${platform.name} when products fail to load',
          () async {
        store.productsError = storeError;
        await build(platform: platform).onLogin();
        expect(store.restoreCalls, 1);
      });
    }

    test('does not restore on web, desktop or a lifetime plan', () async {
      await build(isWeb: true).onLogin();
      for (final platform in [
        TargetPlatform.linux,
        TargetPlatform.macOS,
        TargetPlatform.windows,
      ]) {
        await build(platform: platform).onLogin();
      }
      service.status = _status(EntitlementPlan.lifetime);
      await build().onLogin();
      expect(store.restoreCalls, 0);
    });

    test('recovers a purchase whose first verification failed', () async {
      final firstLaunch = build();
      await firstLaunch.onLogin();
      service.verificationError = networkError();
      store.emit(_purchase(
        status: PurchaseStatus.purchased,
        purchaseId: 'transaction-1',
      ));
      await _settle();
      expect(service.googleCalls, 1);
      expect(store.completedPurchases, 0);

      service.verificationError = null;
      store = _FakeSubscriptionService(products: [product])
        ..ownedPurchases = [restored()];
      final nextLaunch = build();
      await nextLaunch.onLogin();
      await _settle();

      expect(service.googleCalls, 2);
      expect(store.completedPurchases, 1);
      expect(nextLaunch.status!.plan, EntitlementPlan.premium);
      expect(nextLaunch.errorMessage, isNull);
    });

    final failures = <String, ({void Function() arrange, int completed})>{
      'store error': (
        arrange: () => store.restoreError = storeError,
        completed: 0,
      ),
      'network failure': (
        arrange: () => service.verificationError = networkError(),
        completed: 0,
      ),
      '111 rejection': (
        arrange: () => service.verificationError = rejection(),
        completed: 1,
      ),
    };

    for (final MapEntry(key: name, value: failure) in failures.entries) {
      test('automatic restore keeps a $name silent', () async {
        store.ownedPurchases = [restored()];
        failure.arrange();
        final provider = build();
        await provider.onLogin();
        await _settle();

        expect(store.restoreCalls, 1);
        expect(service.googleCalls, name == 'store error' ? 0 : 1);
        expect(provider.status, same(service.status));
        expect(provider.errorMessage, isNull);
        expect(provider.errorKind, isNull);
        expect(store.completedPurchases, failure.completed);
      });

      test('automatic restore keeps the error shown before a $name', () async {
        store
          ..ownedPurchases = [restored()]
          ..productsError = const SubscriptionStoreException(
            SubscriptionStoreErrorKind.productUnavailable,
            'The subscription product is not available.',
          );
        failure.arrange();
        final provider = build();
        await provider.onLogin();
        await _settle();

        expect(
          provider.errorMessage,
          'The subscription product is not available.',
        );
        expect(
          provider.errorKind,
          EntitlementProviderErrorKind.purchaseFailed,
        );
      });

      test('user restore shows a $name', () async {
        final provider = build();
        await provider.onLogin();
        store.ownedPurchases = [restored()];
        failure.arrange();
        await provider.restorePurchases();
        await _settle();

        expect(provider.errorMessage, isNotNull);
        expect(store.completedPurchases, failure.completed);
      });
    }

    test('user restore shows a failure that arrives after the call returns',
        () async {
      final provider = build();
      await provider.onLogin();
      service.verificationError = rejection();
      await provider.restorePurchases();
      expect(provider.errorMessage, isNull);

      store.emit(restored());
      await _settle();
      expect(provider.errorMessage, 'Rejected (111)');
    });

    test('user restore keeps a failure that lands before the status refresh',
        () async {
      final provider = build();
      await provider.onLogin();
      store.ownedPurchases = [restored()];
      service
        ..verificationError = rejection()
        ..statusGate = Completer<void>();
      final restore = provider.restorePurchases();
      await _settle();
      expect(provider.errorMessage, 'Rejected (111)');

      service.statusGate!.complete();
      await restore;
      expect(provider.errorMessage, 'Rejected (111)');
    });

    test('logout makes the next automatic restore silent again', () async {
      final provider = build();
      await provider.onLogin();
      await provider.restorePurchases();
      provider.clearAllData();

      store.ownedPurchases = [restored()];
      service.verificationError = networkError();
      await provider.onLogin();
      await _settle();
      expect(service.googleCalls, 1);
      expect(provider.errorMessage, isNull);
    });
  });
}
