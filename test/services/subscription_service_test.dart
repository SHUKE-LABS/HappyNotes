import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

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
}) {
  return SubscriptionOfferDetailsWrapper(
    basePlanId: basePlanId,
    offerId: offerId,
    offerTags: const [],
    offerIdToken: offerIdToken,
    pricingPhases: [
      PricingPhaseWrapper(
        billingCycleCount: 0,
        billingPeriod: 'P1M',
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
      ),
    ],
    title: 'Happy Notes Premium',
  );
  return GooglePlayProductDetails.fromProductDetails(wrapper).single;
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
}
