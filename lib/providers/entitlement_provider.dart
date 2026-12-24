import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../entities/entitlement_status.dart';
import '../exceptions/api_exception.dart';
import '../services/entitlement_service.dart';
import '../services/seq_logger.dart';
import '../services/subscription_service.dart';
import 'auth_provider.dart';

enum EntitlementProviderErrorKind {
  generic,
  pending,
  verificationFailed,
  purchaseFailed,
  cancelled,
  platformUnavailable,
}

/// Coordinates backend entitlement state with the native store stream.
class EntitlementProvider extends ChangeNotifier {
  static const int verificationFailedErrorCode = 111;
  static const int trialReminderDays = 7;
  static const String _trialReminderKeyPrefix =
      'happy_notes_trial_reminder_shown_';

  final EntitlementService _entitlementService;
  final SubscriptionService _subscriptionService;
  final AuthProvider? _authProvider;
  final bool _isWeb;
  final TargetPlatform _platform;

  StreamSubscription<PurchaseDetails>? _purchaseSubscription;
  EntitlementStatus? _status;
  List<ProductDetails> _availableProducts = const [];
  String? _errorMessage;
  EntitlementProviderErrorKind? _errorKind;
  bool _isLoading = false;
  bool _isPurchasing = false;
  bool _initialized = false;
  bool _disposed = false;
  bool? _lastAuthenticated;

  /// Whether the user asked for a restore since login. Restored purchases reach
  /// the stream after the restore call returns, so this lasts until logout.
  bool _userRequestedRestore = false;

  EntitlementProvider({
    required EntitlementService entitlementService,
    required SubscriptionService subscriptionService,
    AuthProvider? authProvider,
    TargetPlatform? platform,
    bool? isWeb,
  })  : _entitlementService = entitlementService,
        _subscriptionService = subscriptionService,
        _authProvider = authProvider,
        _isWeb = isWeb ?? kIsWeb,
        _platform = platform ?? defaultTargetPlatform {
    _lastAuthenticated = _authProvider?.isAuthenticated;
    _authProvider?.addListener(_handleAuthChange);
    if (_authProvider?.isAuthenticated == true) {
      unawaited(onLogin());
    }
  }

  EntitlementStatus? get status => _status;

  ProductDetails? get product =>
      _availableProducts.isEmpty ? null : _availableProducts.first;

  TargetPlatform get storePlatform => _platform;

  String? get subscriptionPeriod {
    final currentProduct = product;
    return currentProduct == null
        ? null
        : _subscriptionService.subscriptionPeriodFor(currentProduct);
  }

  String? get errorMessage => _errorMessage;
  EntitlementProviderErrorKind? get errorKind => _errorKind;
  bool get isLoading => _isLoading;
  bool get isPurchasing => _isPurchasing;
  bool get isMobilePlatform =>
      !_isWeb &&
      (_platform == TargetPlatform.android || _platform == TargetPlatform.iOS);
  bool get shouldShowTrialReminder {
    final status = _status;
    return status != null &&
        status.isTrial &&
        status.daysLeft > 0 &&
        status.daysLeft <= trialReminderDays;
  }

  Future<void> onLogin() async {
    await initialize();
    await refreshStatus();
    if (isMobilePlatform) {
      await loadProducts();
      await _reverifyOwnedPurchases();
    }
  }

  /// Asks the store for owned purchases so that renewals and purchases whose
  /// verification never finished reach the server. The user did not ask for
  /// this, so failures are only logged.
  Future<void> _reverifyOwnedPurchases() async {
    if (_disposed || _status?.isLifetime == true) return;
    try {
      await _subscriptionService.restorePurchases();
    } catch (error) {
      SeqLogger.warning(
        'EntitlementProvider: automatic restore failed: $error',
      );
    }
  }

  Future<void> initialize() async {
    if (_disposed || _initialized || !isMobilePlatform) return;

    // Subscribe before initializing the store. Some store implementations
    // replay pending purchases as soon as their stream is listened to.
    _purchaseSubscription ??=
        _subscriptionService.purchaseStream.listen(_handlePurchase);
    try {
      await _subscriptionService.initialize();
      _initialized = true;
    } catch (error) {
      _setErrorFrom(error);
    }
  }

  Future<void> refreshStatus() async {
    if (_disposed) return;
    _setLoading(true);
    try {
      _applyStatus(await _entitlementService.getStatus());
      _setError(null);
    } catch (error) {
      _setErrorFrom(error);
    } finally {
      _setLoading(false);
    }
  }

  Future<void> loadProducts() async {
    if (_disposed || !isMobilePlatform) return;
    try {
      await initialize();
      final products = await _subscriptionService.getAvailableProducts();
      final selected = _subscriptionService.selectProduct(products);
      if (selected == null) {
        throw const SubscriptionStoreException(
          SubscriptionStoreErrorKind.productUnavailable,
          'The configured subscription base plan is not available.',
        );
      }
      _availableProducts =
          List<ProductDetails>.unmodifiable(<ProductDetails>[selected]);
      notifyListeners();
    } catch (error) {
      _availableProducts = const [];
      _setErrorFrom(error);
    }
  }

  Future<void> purchaseSubscription() async {
    if (!isMobilePlatform) {
      _setError(
        'Subscriptions are purchased in the Happy Notes app.',
        kind: EntitlementProviderErrorKind.platformUnavailable,
      );
      return;
    }

    _setError(null);
    _isPurchasing = true;
    notifyListeners();
    try {
      await initialize();
      if (product == null) await loadProducts();
      if (product == null) {
        _setError(
          'The subscription product is not available.',
          kind: EntitlementProviderErrorKind.purchaseFailed,
        );
        return;
      }
      await _subscriptionService.purchaseSubscription();
    } catch (error) {
      _setErrorFrom(error);
    } finally {
      _isPurchasing = false;
      notifyListeners();
    }
  }

  Future<void> restorePurchases() async {
    if (!isMobilePlatform) {
      _setError(
        'Subscriptions are purchased in the Happy Notes app.',
        kind: EntitlementProviderErrorKind.platformUnavailable,
      );
      return;
    }

    _userRequestedRestore = true;
    _setError(null);
    _setLoading(true);
    try {
      await initialize();
      await _subscriptionService.restorePurchases();
      // Not refreshStatus(): it would clear a verification error that a
      // restored purchase has already reported.
      _applyStatus(await _entitlementService.getStatus());
    } catch (error) {
      _setErrorFrom(error);
    } finally {
      _setLoading(false);
    }
  }

  /// Marks the current seven-day trial reminder as shown. The key includes
  /// the trial end so a future trial cannot be suppressed by an old one.
  Future<bool> consumeTrialReminder() async {
    final status = _status;
    if (status == null || !shouldShowTrialReminder) return false;

    final preferences = await SharedPreferences.getInstance();
    final userId = _authProvider?.currentUserId?.toString() ?? 'anonymous';
    final trialEnd = status.trialEndsAt?.millisecondsSinceEpoch ?? 0;
    final key = '$_trialReminderKeyPrefix$userId-$trialEnd';
    if (preferences.getBool(key) == true) return false;

    await preferences.setBool(key, true);
    return true;
  }

  void clearAllData() {
    _status = null;
    _availableProducts = const [];
    _errorMessage = null;
    _errorKind = null;
    _isLoading = false;
    _isPurchasing = false;
    _userRequestedRestore = false;
    notifyListeners();
  }

  void _handleAuthChange() {
    final authenticated = _authProvider?.isAuthenticated ?? false;
    if (_lastAuthenticated == authenticated) return;
    _lastAuthenticated = authenticated;
    if (authenticated) {
      unawaited(onLogin());
    } else {
      clearAllData();
    }
  }

  Future<void> _handlePurchase(PurchaseDetails purchase) async {
    if (_disposed) return;

    switch (purchase.status) {
      case PurchaseStatus.pending:
        _setError(
          'Purchase pending.',
          kind: EntitlementProviderErrorKind.pending,
        );
        return;
      case PurchaseStatus.error:
        _setError(
          purchase.error?.message ?? 'Purchase failed.',
          kind: EntitlementProviderErrorKind.purchaseFailed,
        );
        await _subscriptionService.completePurchase(purchase);
        return;
      case PurchaseStatus.canceled:
        _setError(
          'Purchase cancelled by user.',
          kind: EntitlementProviderErrorKind.cancelled,
        );
        await _subscriptionService.completePurchase(purchase);
        return;
      case PurchaseStatus.purchased:
      case PurchaseStatus.restored:
        break;
    }

    final isAutomaticRestore =
        purchase.status == PurchaseStatus.restored && !_userRequestedRestore;
    final verificationValue = _verificationValue(purchase);
    if (verificationValue == null || verificationValue.isEmpty) {
      if (isAutomaticRestore) {
        SeqLogger.warning(
          'EntitlementProvider: restored purchase has no verification value',
        );
        return;
      }
      _setError(
        'This purchase could not be verified.',
        kind: EntitlementProviderErrorKind.verificationFailed,
      );
      return;
    }

    try {
      final refreshed = _platform == TargetPlatform.android
          ? await _entitlementService.verifyGoogle(verificationValue)
          : await _entitlementService.verifyApple(verificationValue);
      _applyStatus(refreshed);
      _setError(null);
      await _subscriptionService.completePurchase(purchase);
    } catch (error) {
      final isDefinitiveRejection =
          ApiException.errorCodeOf(error) == verificationFailedErrorCode;
      if (isAutomaticRestore) {
        SeqLogger.warning(
          'EntitlementProvider: automatic verification failed: $error',
        );
      } else {
        _setErrorFrom(
          error,
          kind: isDefinitiveRejection
              ? EntitlementProviderErrorKind.verificationFailed
              : null,
        );
      }
      // Finish a definitive server rejection; transport and other verification
      // failures stay unfinished so the next login's restore retries them.
      if (isDefinitiveRejection) {
        await _subscriptionService.completePurchase(purchase);
      }
    }
  }

  String? _verificationValue(PurchaseDetails purchase) {
    if (_platform == TargetPlatform.android) {
      return purchase.verificationData.serverVerificationData.trim();
    }
    return purchase.purchaseID?.trim();
  }

  void _applyStatus(EntitlementStatus status) {
    _status = status;
    notifyListeners();
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(
    String? message, {
    EntitlementProviderErrorKind? kind,
  }) {
    _errorMessage = message;
    _errorKind = kind;
    notifyListeners();
  }

  void _setErrorFrom(
    Object error, {
    EntitlementProviderErrorKind? kind,
  }) {
    if (error is SubscriptionStoreException) {
      final mappedKind = switch (error.kind) {
        SubscriptionStoreErrorKind.unsupportedPlatform =>
          EntitlementProviderErrorKind.platformUnavailable,
        SubscriptionStoreErrorKind.purchaseFailed ||
        SubscriptionStoreErrorKind.productUnavailable =>
          EntitlementProviderErrorKind.purchaseFailed,
        SubscriptionStoreErrorKind.unavailable =>
          EntitlementProviderErrorKind.generic,
      };
      _setError(error.message, kind: kind ?? mappedKind);
      return;
    }

    final code = ApiException.errorCodeOf(error);
    _setError(
      error.toString(),
      kind: kind ??
          (code == verificationFailedErrorCode
              ? EntitlementProviderErrorKind.verificationFailed
              : EntitlementProviderErrorKind.generic),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _authProvider?.removeListener(_handleAuthChange);
    unawaited(_purchaseSubscription?.cancel());
    _purchaseSubscription = null;
    unawaited(_subscriptionService.dispose());
    super.dispose();
  }
}
