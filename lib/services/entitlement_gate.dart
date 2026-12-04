import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../exceptions/api_exception.dart';
import '../screens/subscription/subscription_paywall.dart';
import '../utils/util.dart';
import '../l10n/localizations.dart';

class EntitlementGate {
  static const int notEntitledErrorCode = 110;
  static const String webMessage = 'This feature requires a subscription purchased in the Happy Notes app.';

  EntitlementGate._();

  static bool isRequired(Object error) {
    return ApiException.errorCodeOf(error) == notEntitledErrorCode;
  }

  /// Presents the native paywall or the web explanation. Returns true when the
  /// error was an entitlement error and the caller should stop its normal
  /// error handling path. [web] is supplied only by platform-independent
  /// widget tests; production callers leave it null.
  static Future<bool> present(
    BuildContext context,
    Object error, {
    bool? web,
  }) async {
    if (!isRequired(error)) return false;
    if (!context.mounted) return true;

    if (web ?? kIsWeb) {
      Util.showError(ScaffoldMessenger.of(context), context.l10n.subscriptionRequired);
      return true;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const SubscriptionPaywall(),
      ),
    );
    return true;
  }
}
