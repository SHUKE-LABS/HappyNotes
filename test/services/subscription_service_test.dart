import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';
import 'package:in_app_purchase_storekit/store_kit_wrappers.dart';

import 'package:happy_notes/services/subscription_service.dart';

import '../test_helpers/seq_logger_setup.dart';

class _FakeInAppPurchase implements InAppPurchase {
  final List<ProductDetails> products;
  PurchaseParam? lastPurchaseParam;

  _FakeInAppPurchase(this.products);

  @override
  Future<bool> isAvailable() async => true;

  @override
  Stream<List<PurchaseDetails>> get purchaseStream => const Stream.empty();

  @override
  Future<ProductDetailsResponse> queryProductDetails(
    Set<String> identifiers,
  ) async {
    return ProductDetailsResponse(
      productDetails: products,
      notFoundIDs: const [],
    );
  }

  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    lastPurchaseParam = purchaseParam;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SubscriptionOfferDetailsWrapper _offer({
  required String basePlanId,
  required String? offerId,
  required String offerIdToken,
  required int priceAmountMicros,
  String billingPeriod = 'P1M',
  List<PricingPhaseWrapper>? pricingPhases,
}) {
  return SubscriptionOfferDetailsWrapper(
    basePlanId: basePlanId,
    offerId: offerId,
    offerTags: const [],
    offerIdToken: offerIdToken,
    pricingPhases: pricingPhases ??
        [
          PricingPhaseWrapper(
            billingCycleCount: 0,
            billingPeriod: billingPeriod,
            formattedPrice: r'NZ$9.99',
            priceAmountMicros: priceAmountMicros,
            priceCurrencyCode: 'NZD',
            recurrenceMode: RecurrenceMode.infiniteRecurring,
          ),
        ],
  );
}

GooglePlayProductDetails _googleProduct({
  required String basePlanId,
  required String? offerId,
  required String offerIdToken,
  required int priceAmountMicros,
  String billingPeriod = 'P1M',
  List<PricingPhaseWrapper>? pricingPhases,
}) {
  final wrapper = ProductDetailsWrapper(
    description: 'Subscription',
    name: 'Happy Notes Premium',
    productId: 'happynotes.premium',
    productType: ProductType.subs,
    subscriptionOfferDetails: [
      _offer(
        basePlanId: basePlanId,
        offerId: offerId,
        offerIdToken: offerIdToken,
        priceAmountMicros: priceAmountMicros,
        billingPeriod: billingPeriod,
        pricingPhases: pricingPhases,
      ),
    ],
    title: 'Happy Notes Premium',
  );
  return GooglePlayProductDetails.fromProductDetails(wrapper).single;
}

AppStoreProduct2Details _storeKit2Product({SK2SubscriptionInfo? subscription}) {
  return AppStoreProduct2Details.fromSK2Product(
    SK2Product(
      id: 'happynotes.premium',
      displayName: 'Happy Notes Premium',
      displayPrice: r'NZ$9.99',
      description: 'Annual subscription',
      price: 9.99,
      type: SK2ProductType.autoRenewable,
      priceLocale: SK2PriceLocale(
        currencyCode: 'NZD',
        currencySymbol: r'NZ$',
      ),
      subscription: subscription,
    ),
  );
}

SK2SubscriptionInfo _storeKit2Subscription({
  SK2SubscriptionPeriodUnit unit = SK2SubscriptionPeriodUnit.year,
  int value = 1,
}) {
  return SK2SubscriptionInfo(
    subscriptionGroupID: 'happy-notes-premium',
    promotionalOffers: const [],
    subscriptionPeriod: SK2SubscriptionPeriod(value: value, unit: unit),
  );
}

AppStoreProductDetails _storeKit1Product() {
  return AppStoreProductDetails(
    id: 'happynotes.premium',
    title: 'Happy Notes Premium',
    description: 'Annual subscription',
    price: r'NZ$9.99',
    rawPrice: 9.99,
    currencyCode: 'NZD',
    currencySymbol: r'NZ$',
    skProduct: SKProductWrapper(
      productIdentifier: 'happynotes.premium',
      localizedTitle: 'Happy Notes Premium',
      localizedDescription: 'Annual subscription',
      priceLocale: SKPriceLocaleWrapper(
        currencySymbol: r'NZ$',
        currencyCode: 'NZD',
        countryCode: 'NZ',
      ),
      price: '9.99',
      subscriptionPeriod: SKProductSubscriptionPeriodWrapper(
        numberOfUnits: 1,
        unit: SKSubscriptionPeriodUnit.month,
      ),
    ),
  );
}

void main() {
  setUpAll(setupSeqLoggerForTesting);

  test('purchases the regular base plan when an offer is listed first',
      () async {
    final offer = _googleProduct(
      basePlanId: 'monthly',
      offerId: 'intro',
      offerIdToken: 'offer-token',
      priceAmountMicros: 0,
    );
    final basePlan = _googleProduct(
      basePlanId: 'monthly',
      offerId: null,
      offerIdToken: 'base-plan-token',
      priceAmountMicros: 9990000,
    );
    final store = _FakeInAppPurchase([offer, basePlan]);
    final service = SubscriptionService(
      store: store,
      platform: TargetPlatform.android,
      isWeb: false,
      productId: 'happynotes.premium',
    );

    await service.purchaseSubscription();

    expect(store.lastPurchaseParam!.productDetails, same(basePlan));
    expect(
      (store.lastPurchaseParam!.productDetails as GooglePlayProductDetails)
          .productDetails
          .subscriptionOfferDetails![0]
          .offerId,
      isNull,
    );
    await service.dispose();
  });

  test('uses the configured regular base plan when multiple plans exist', () {
    final monthly = _googleProduct(
      basePlanId: 'monthly',
      offerId: null,
      offerIdToken: 'monthly-token',
      priceAmountMicros: 9990000,
    );
    final annualOffer = _googleProduct(
      basePlanId: 'annual',
      offerId: 'intro',
      offerIdToken: 'annual-offer-token',
      priceAmountMicros: 0,
    );
    final annual = _googleProduct(
      basePlanId: 'annual',
      offerId: null,
      offerIdToken: 'annual-token',
      priceAmountMicros: 99900000,
    );
    final service = SubscriptionService(
      store: _FakeInAppPurchase(const []),
      platform: TargetPlatform.android,
      isWeb: false,
      productId: 'happynotes.premium',
      basePlanId: 'annual',
    );

    expect(service.selectProduct([monthly, annualOffer, annual]), same(annual));
  });

  test('fails closed when the configured base plan is unavailable', () async {
    final basePlan = _googleProduct(
      basePlanId: 'monthly',
      offerId: null,
      offerIdToken: 'monthly-token',
      priceAmountMicros: 9990000,
    );
    final service = SubscriptionService(
      store: _FakeInAppPurchase([basePlan]),
      platform: TargetPlatform.android,
      isWeb: false,
      productId: 'happynotes.premium',
      basePlanId: 'annual',
    );

    await expectLater(
      service.purchaseSubscription(),
      throwsA(
        isA<SubscriptionStoreException>().having(
          (error) => error.kind,
          'kind',
          SubscriptionStoreErrorKind.productUnavailable,
        ),
      ),
    );
    await service.dispose();
  });

  test('keeps the single-product iOS purchase path unchanged', () async {
    final product = ProductDetails(
      id: 'happynotes.premium',
      title: 'Happy Notes Premium',
      description: 'Annual subscription',
      price: r'NZ$9.99',
      rawPrice: 9.99,
      currencyCode: 'NZD',
    );
    final store = _FakeInAppPurchase([product]);
    final service = SubscriptionService(
      store: store,
      platform: TargetPlatform.iOS,
      isWeb: false,
      productId: 'happynotes.premium',
    );

    await service.purchaseSubscription();

    expect(store.lastPurchaseParam!.productDetails, same(product));
    await service.dispose();
  });

  test('reads the StoreKit 2 subscription period', () async {
    final service = SubscriptionService(
      store: _FakeInAppPurchase(const []),
      platform: TargetPlatform.iOS,
      isWeb: false,
    );

    expect(
      service.subscriptionPeriodFor(
        _storeKit2Product(subscription: _storeKit2Subscription()),
      ),
      'P1Y',
    );
    await service.dispose();
  });

  test('falls back from a StoreKit 2 product without subscription info',
      () async {
    final service = SubscriptionService(
      store: _FakeInAppPurchase(const []),
      platform: TargetPlatform.iOS,
      isWeb: false,
    );

    expect(service.subscriptionPeriodFor(_storeKit2Product()), isNull);
    await service.dispose();
  });

  test('reads the StoreKit 1 subscription period', () async {
    final service = SubscriptionService(
      store: _FakeInAppPurchase(const []),
      platform: TargetPlatform.iOS,
      isWeb: false,
    );

    expect(service.subscriptionPeriodFor(_storeKit1Product()), 'P1M');
    await service.dispose();
  });

  test('reads the recurring Android billing phase after an intro phase',
      () async {
    final product = _googleProduct(
      basePlanId: 'annual',
      offerId: null,
      offerIdToken: 'annual-token',
      priceAmountMicros: 99900000,
      pricingPhases: [
        const PricingPhaseWrapper(
          billingCycleCount: 1,
          billingPeriod: 'P1W',
          formattedPrice: r'NZ$0.00',
          priceAmountMicros: 0,
          priceCurrencyCode: 'NZD',
          recurrenceMode: RecurrenceMode.finiteRecurring,
        ),
        const PricingPhaseWrapper(
          billingCycleCount: 0,
          billingPeriod: 'P1Y',
          formattedPrice: r'NZ$99.90',
          priceAmountMicros: 99900000,
          priceCurrencyCode: 'NZD',
          recurrenceMode: RecurrenceMode.infiniteRecurring,
        ),
      ],
    );
    final service = SubscriptionService(
      store: _FakeInAppPurchase(const []),
      platform: TargetPlatform.android,
      isWeb: false,
    );

    expect(service.subscriptionPeriodFor(product), 'P1Y');
    await service.dispose();
  });
}
