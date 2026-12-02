import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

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
  })  : _store = store ?? InAppPurchase.instance,
        _platform = platform ?? defaultTargetPlatform,
        _isWeb = isWeb ?? kIsWeb,
        _productId = (productId ?? AppConfig.subscriptionProductId).trim();

  String get productId => _productId;

  bool get isMobilePlatform =>
      !_isWeb &&
      (_platform == TargetPlatform.android || _platform == TargetPlatform.iOS);

  Stream<PurchaseDetails> get purchaseStream => _purchaseController.stream;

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

  Future<void> purchaseSubscription() async {
    if (!isMobilePlatform) {
      throw const SubscriptionStoreException(
        SubscriptionStoreErrorKind.unsupportedPlatform,
        'Subscriptions are purchased in the Happy Notes app.',
      );
    }

    final products = await getAvailableProducts();
    try {
      final initiated = await _store.buyNonConsumable(
        purchaseParam: PurchaseParam(productDetails: products.single),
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
