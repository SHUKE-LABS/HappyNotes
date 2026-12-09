import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
import 'package:in_app_purchase_storekit/in_app_purchase_storekit.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart';
import 'package:in_app_purchase_storekit/store_kit_wrappers.dart';

import '../app_config.dart';
import '../services/seq_logger.dart';

enum SubscriptionStoreErrorKind {
  unsupportedPlatform,
  unavailable,
  productUnavailable,
  purchaseFailed,
}

class SubscriptionStoreException implements Exception {
  final SubscriptionStoreErrorKind kind;
  final String message;

  const SubscriptionStoreException(this.kind, this.message);

  @override
  String toString() => message;
}

/// Thin adapter around [in_app_purchase]. It never grants entitlement; the
/// provider sends each store token to the server before changing app state.
class SubscriptionService {
  final InAppPurchase _store;
  final TargetPlatform _platform;
  final bool _isWeb;
  final String _productId;
  final String _basePlanId;

  StreamSubscription<List<PurchaseDetails>>? _storeSubscription;
  final StreamController<PurchaseDetails> _purchaseController =
      StreamController<PurchaseDetails>.broadcast();
  bool _initialized = false;
  bool _disposed = false;

  SubscriptionService({
    InAppPurchase? store,
    TargetPlatform? platform,
    bool? isWeb,
    String? productId,
    String? basePlanId,
  })  : _store = store ?? InAppPurchase.instance,
        _platform = platform ?? defaultTargetPlatform,
        _isWeb = isWeb ?? kIsWeb,
        _productId = (productId ?? AppConfig.subscriptionProductId).trim(),
        _basePlanId = (basePlanId ?? AppConfig.subscriptionBasePlanId).trim();

  String get productId => _productId;

  bool get isMobilePlatform =>
      !_isWeb &&
      (_platform == TargetPlatform.android || _platform == TargetPlatform.iOS);

  Stream<PurchaseDetails> get purchaseStream => _purchaseController.stream;

  /// Returns the subscription's ISO-8601 billing period from the native store.
  ///
  /// StoreKit 2 is the normal iOS path on current devices; the StoreKit 1
  /// wrapper remains supported for older devices. Google Play can expose
  /// introductory and recurring phases, so the recurring phase is preferred.
  String? subscriptionPeriodFor(ProductDetails product) {
    if (_platform == TargetPlatform.iOS) {
      return _iosSubscriptionPeriod(product);
    }
    if (_platform == TargetPlatform.android) {
      return _androidSubscriptionPeriod(product);
    }
    return null;
  }

  String? _iosSubscriptionPeriod(ProductDetails product) {
    if (product is AppStoreProduct2Details) {
      final period = product.sk2Product.subscription?.subscriptionPeriod;
      if (period != null) {
        return _iso8601Period(
          period.value,
          _storeKit2PeriodUnitCode(period.unit),
        );
      }
    }

    if (product is AppStoreProductDetails) {
      final period = product.skProduct.subscriptionPeriod;
      if (period != null) {
        return _iso8601Period(
          period.numberOfUnits,
          _storeKit1PeriodUnitCode(period.unit),
        );
      }
    }
    return null;
  }

  String? _androidSubscriptionPeriod(ProductDetails product) {
    if (product is! GooglePlayProductDetails) return null;
    final offer = _subscriptionOffer(product);
    final phases = offer?.pricingPhases;
    if (phases == null || phases.isEmpty) return null;

    for (final phase in phases.reversed) {
      if (phase.recurrenceMode == RecurrenceMode.infiniteRecurring) {
        return phase.billingPeriod.trim().isEmpty ? null : phase.billingPeriod;
      }
    }

    final finalPhase = phases.last;
    return finalPhase.billingPeriod.trim().isEmpty
        ? null
        : finalPhase.billingPeriod;
  }

  String? _iso8601Period(int value, String unit) {
    if (value <= 0) return null;
    return 'P$value$unit';
  }

  String _storeKit1PeriodUnitCode(SKSubscriptionPeriodUnit unit) {
    return switch (unit) {
      SKSubscriptionPeriodUnit.day => 'D',
      SKSubscriptionPeriodUnit.week => 'W',
      SKSubscriptionPeriodUnit.month => 'M',
      SKSubscriptionPeriodUnit.year => 'Y',
    };
  }

  String _storeKit2PeriodUnitCode(SK2SubscriptionPeriodUnit unit) {
    return switch (unit) {
      SK2SubscriptionPeriodUnit.day => 'D',
      SK2SubscriptionPeriodUnit.week => 'W',
      SK2SubscriptionPeriodUnit.month => 'M',
      SK2SubscriptionPeriodUnit.year => 'Y',
    };
  }

  Future<void> initialize() async {
    if (_disposed || !isMobilePlatform || _initialized) return;

    try {
      if (!await _store.isAvailable()) {
        throw const SubscriptionStoreException(
          SubscriptionStoreErrorKind.unavailable,
          'In-app subscriptions are not available on this device.',
        );
      }

      _storeSubscription = _store.purchaseStream.listen(
        _onStoreUpdate,
        onError: (Object error, StackTrace stackTrace) {
          SeqLogger.warning(
            'SubscriptionService: purchase stream failed: $error',
            error,
            stackTrace,
          );
        },
      );
      _initialized = true;
    } on SubscriptionStoreException {
      rethrow;
    } catch (error, stackTrace) {
      SeqLogger.warning(
        'SubscriptionService: failed to initialize store: $error',
        error,
        stackTrace,
      );
      throw const SubscriptionStoreException(
        SubscriptionStoreErrorKind.unavailable,
        'Could not initialize in-app subscriptions.',
      );
    }
  }

  Future<List<ProductDetails>> getAvailableProducts() async {
    if (!isMobilePlatform) return const [];
    if (_productId.isEmpty) {
      throw const SubscriptionStoreException(
        SubscriptionStoreErrorKind.productUnavailable,
        'The subscription product is not configured.',
      );
    }

    await initialize();

    try {
      final response = await _store.queryProductDetails({_productId});
      if (response.error != null) {
        throw SubscriptionStoreException(
          SubscriptionStoreErrorKind.unavailable,
          response.error!.message,
        );
      }

      final products = response.productDetails
          .where((product) => product.id == _productId)
          .toList(growable: false);
      if (products.isEmpty) {
        throw const SubscriptionStoreException(
          SubscriptionStoreErrorKind.productUnavailable,
          'The subscription product is not available.',
        );
      }
      return products;
    } on SubscriptionStoreException {
      rethrow;
    } catch (error, stackTrace) {
      SeqLogger.warning(
        'SubscriptionService: failed to query product: $error',
        error,
        stackTrace,
      );
      throw const SubscriptionStoreException(
        SubscriptionStoreErrorKind.unavailable,
        'Could not load the subscription product.',
      );
    }
  }

  /// Selects the product entry that this app sells from the store response.
  ///
  /// Google Play returns one [GooglePlayProductDetails] for each base plan and
  /// offer. The regular base plan is identified by a null offer ID; its offer
  /// token is still non-null, so the token cannot be used as the discriminator.
  ProductDetails? selectProduct(List<ProductDetails> products) {
    if (products.isEmpty) return null;
    if (_platform != TargetPlatform.android) return products.first;

    final androidProducts =
        products.whereType<GooglePlayProductDetails>().toList(growable: false);
    if (androidProducts.isEmpty) return products.first;

    final productsWithOfferDetails = androidProducts
        .where((product) => _subscriptionOffer(product) != null)
        .toList(growable: false);
    if (productsWithOfferDetails.isEmpty) return products.first;

    if (_basePlanId.isNotEmpty) {
      for (final product in productsWithOfferDetails) {
        final offer = _subscriptionOffer(product)!;
        if (offer.basePlanId == _basePlanId && offer.offerId == null) {
          return product;
        }
      }

      SeqLogger.warning(
        'SubscriptionService: configured Google Play base plan is '
        'unavailable: $_basePlanId',
      );
      return null;
    }

    for (final product in productsWithOfferDetails) {
      if (_subscriptionOffer(product)!.offerId == null) return product;
    }
    return products.first;
  }

  SubscriptionOfferDetailsWrapper? _subscriptionOffer(
    GooglePlayProductDetails product,
  ) {
    final index = product.subscriptionIndex;
    final offers = product.productDetails.subscriptionOfferDetails;
    if (index == null ||
        offers == null ||
        index < 0 ||
        index >= offers.length) {
      return null;
    }
    return offers[index];
  }

  Future<void> purchaseSubscription() async {
    if (!isMobilePlatform) {
      throw const SubscriptionStoreException(
        SubscriptionStoreErrorKind.unsupportedPlatform,
        'Subscriptions are purchased in the Happy Notes app.',
      );
    }

    final product = selectProduct(await getAvailableProducts());
    if (product == null) {
      throw const SubscriptionStoreException(
        SubscriptionStoreErrorKind.productUnavailable,
        'The configured subscription base plan is not available.',
      );
    }
    try {
      final initiated = await _store.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: product),
      );
      if (!initiated) {
        throw const SubscriptionStoreException(
          SubscriptionStoreErrorKind.purchaseFailed,
          'Could not start the subscription purchase.',
        );
      }
    } on SubscriptionStoreException {
      rethrow;
    } catch (error, stackTrace) {
      SeqLogger.warning(
        'SubscriptionService: failed to start purchase: $error',
        error,
        stackTrace,
      );
      throw const SubscriptionStoreException(
        SubscriptionStoreErrorKind.purchaseFailed,
        'Could not start the subscription purchase.',
      );
    }
  }

  Future<void> restorePurchases() async {
    if (!isMobilePlatform) return;
    await initialize();
    try {
      await _store.restorePurchases();
    } catch (error, stackTrace) {
      SeqLogger.warning(
        'SubscriptionService: failed to restore purchases: $error',
        error,
        stackTrace,
      );
      throw const SubscriptionStoreException(
        SubscriptionStoreErrorKind.unavailable,
        'Could not restore purchases.',
      );
    }
  }

  Future<void> completePurchase(PurchaseDetails purchase) async {
    if (!purchase.pendingCompletePurchase) return;
    try {
      await _store.completePurchase(purchase);
    } catch (error, stackTrace) {
      SeqLogger.warning(
        'SubscriptionService: failed to complete purchase: $error',
        error,
        stackTrace,
      );
    }
  }

  void _onStoreUpdate(List<PurchaseDetails> purchases) {
    for (final purchase in purchases) {
      if (_productId.isNotEmpty && purchase.productID == _productId) {
        _purchaseController.add(purchase);
      }
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _storeSubscription?.cancel();
    _storeSubscription = null;
    await _purchaseController.close();
  }
}
