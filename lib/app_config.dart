import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:happy_notes/screens/account/user_session.dart';

import 'app_constants.dart';

// Platform-safe test detection. Uses conditional import to avoid importing
// dart:io on web builds.
import 'src/test_env_stub.dart' if (dart.library.io) 'src/test_env_io.dart';

class AppConfig {
  AppConfig._();

  // Safe accessor for dotenv environment map.
  // If flutter_dotenv wasn't initialized (tests or other contexts), access
  // to `dotenv.env` throws NotInitializedError. Return an empty map instead
  // so callers can gracefully fall back to defaults.
  static Map<String, String> get _env {
    try {
      return dotenv.env;
    } catch (e) {
      return const <String, String>{};
    }
  }

  // In-memory overrides for runtime or test-time configuration.
  // Keys should be the AppConstants.* names (e.g. AppConstants.pageSize).
  // When running under the Flutter test runner we default the page size to
  // 10 so existing tests that expect pageSize=10 continue to work without
  // modifying many test files. This default only applies when running tests
  // (FLUTTER_TEST environment variable) and does not affect production runs.
  static final Map<String, String> _overrides = (() {
    final m = <String, String>{};
    if (isRunningTests()) {
      m[AppConstants.pageSize] = '10';
    }
    return m;
  })();

  /// Set a single configuration override (useful for tests).
  static void setConfigValue(String name, String value) {
    _overrides[name] = value;
  }

  /// Set multiple configuration overrides at once.
  static void setConfigValues(Map<String, String> values) {
    _overrides.addAll(values);
  }

  /// Clear all configuration overrides.
  static void clearConfigOverrides() {
    _overrides.clear();
  }

  static String get apiBaseUrl {
    // Allow runtime/test override first
    final override = _overrides[AppConstants.apiBaseUrl];
    if (override != null) return override;
    return _env['API_BASE_URL'] ??
        'https://staging-happynotes-api.dev.shukebeta.com';
  }

  static String get imgBaseUrl {
    final override = _overrides[AppConstants.imgBaseUrl];
    if (override != null) return override;
    return _env['IMG_BASE_URL'] ??
        'https://staging-happynotes-img.dev.shukebeta.com';
  }

  static String get uploaderBaseUrl {
    final override = _overrides[AppConstants.uploaderBaseUrl];
    if (override != null) return override;
    return _env['UPLOADER_BASE_URL'] ??
        'https://staging-happynotes-img-uploader.dev.shukebeta.com';
  }

  /// Address of the web app, without a trailing slash. Native builds open its
  /// pages in the browser.
  static String get webBaseUrl {
    final url = _overrides[AppConstants.webBaseUrl] ??
        _env['WEB_BASE_URL'] ??
        'https://staging.happynotes.today';
    return url.trim().replaceFirst(RegExp(r'/+$'), '');
  }

  static String get seqServerUrl {
    final override = _overrides[AppConstants.seqApiUrl];
    if (override != null) return override;
    return _env['SEQ_SERVER_URL'] ?? 'http://seq.shukebeta.eu.org:5341';
  }

  static String get seqApiKey {
    final override = _overrides[AppConstants.seqApiKey];
    if (override != null) return override;
    return _env['SEQ_API_KEY'] ?? '';
  }

  /// Web Application OAuth Client ID (see HappyNotes.Api#29). Passed to
  /// `GoogleSignIn.initialize()` as `serverClientId` on Android and `clientId`
  /// on web. Defaults to empty when not configured, which keeps the Google
  /// sign-in button hidden (see GoogleAuthService.isAvailable).
  static String get googleServerClientId {
    final override = _overrides[AppConstants.googleServerClientId];
    if (override != null) return override;
    return _env['GOOGLE_SIGN_IN_SERVER_CLIENT_ID'] ?? '';
  }

  /// iOS OAuth Client ID for Google Sign-In. Empty until the iOS credential is
  /// supplied, which keeps the native iOS sign-in button hidden.
  static String get googleIosClientId {
    final override = _overrides[AppConstants.googleIosClientId];
    if (override != null) return override;
    return _env['GOOGLE_SIGN_IN_IOS_CLIENT_ID'] ?? '';
  }

  /// The single recurring subscription product queried from both mobile
  /// stores. The catalog owns the product title and price; an empty value
  /// leaves the paywall in its unavailable state until deployment supplies it.
  static String get subscriptionProductId {
    final override = _overrides[AppConstants.subscriptionProductId];
    if (override != null) return override;
    return _env['SUBSCRIPTION_PRODUCT_ID'] ?? '';
  }

  /// Optional Google Play base plan to sell when a product has multiple plans
  /// or offers. An empty value lets the subscription service select the
  /// regular base plan entry returned by Google Play.
  static String get subscriptionBasePlanId {
    final override = _overrides[AppConstants.subscriptionBasePlanId];
    if (override != null) return override;
    return _env['SUBSCRIPTION_BASE_PLAN_ID'] ?? '';
  }

  /// Optional public URL for the Happy Notes Google Play listing. An empty
  /// value keeps the web app's Google Play badge hidden.
  static String get googlePlayUrl {
    final override = _overrides[AppConstants.googlePlayUrl];
    if (override != null) return override.trim();
    return (_env['GOOGLE_PLAY_URL'] ?? '').trim();
  }

  /// Optional public URL for the Happy Notes App Store listing. An empty value
  /// keeps the web app's App Store badge hidden.
  static String get appStoreUrl {
    final override = _overrides[AppConstants.appStoreUrl];
    if (override != null) return override.trim();
    return (_env['APP_STORE_URL'] ?? '').trim();
  }

  /// Name of the running environment ('staging' / 'beta' / 'production').
  /// Defaults to 'production' so local dev env files that predate this field
  /// (development/mbp15/zhw) don't show a non-production indicator.
  static String get envName {
    final override = _overrides[AppConstants.envName];
    if (override != null) return override;
    return _env['ENV_NAME'] ?? 'production';
  }

  /// Returns the maximum dimension (width or height) for image processing.
  ///
  /// This value is used to determine the size limit for the longer side of an image.
  /// It's retrieved from the environment variable 'IMG_MAX_DIMENSION' or defaults to 1600.
  static int get imageMaxDimension {
    final override = _overrides[AppConstants.imageMaxDimension];
    final val = override ?? _env['IMG_MAX_DIMENSION'] ?? '1600';
    return int.parse(val);
  }

  static int get pageSize {
    // Prefer explicit per-user settings (tests may set UserSession().userSettings)
    final userSetting = UserSession().settings(AppConstants.pageSize);
    if (userSetting != null) {
      try {
        return int.parse(userSetting);
      } catch (e) {
        return 20;
      }
    }

    // Check runtime/test overrides next
    final override = _overrides[AppConstants.pageSize];
    if (override != null) {
      try {
        return int.parse(override);
      } catch (e) {
        return 20;
      }
    }

    final pageSizeStr = _env['PAGE_SIZE'];
    if (pageSizeStr == null) return 20;
    try {
      return int.parse(pageSizeStr);
    } catch (e) {
      return 20;
    }
  }

  static bool get privateNoteOnlyIsEnabled {
    final override = _overrides[AppConstants.privateNoteOnlyIsEnabled];
    if (override != null) return override == '1';
    final privateNoteOnlyIsEnabledStr =
        UserSession().settings(AppConstants.privateNoteOnlyIsEnabled) ??
            _env['PRIVATE_NOTE_ONLY'];
    return privateNoteOnlyIsEnabledStr == null ||
        privateNoteOnlyIsEnabledStr == '1';
  }

  static bool get markdownIsEnabled {
    final override = _overrides[AppConstants.markdownIsEnabled];
    if (override != null) return override == '1';
    final markdownIsEnabledStr =
        UserSession().settings(AppConstants.markdownIsEnabled) ??
            _env['MARKDOWN_IS_ENABLED'];
    return markdownIsEnabledStr != null && markdownIsEnabledStr == '1';
  }

  static bool get isIOSWeb {
    return kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  }

  // duplicate request error, which shouldn't bother to show anything
  static int quietErrorCode = 105;

  /// The note has changed since the version that an update is based on.
  static const int noteChangedErrorCode = 118;

  static String get timezone {
    final override = _overrides[AppConstants.timezone];
    if (override != null) return override;
    final timezone = UserSession().settings(AppConstants.timezone);
    return timezone ?? 'Pacific/Auckland';
  }

  static String get fontFamily {
    final override = _overrides[AppConstants.fontFamily];
    if (override != null) return override;
    final fontFamily = UserSession().settings(AppConstants.fontFamily);
    return fontFamily ?? 'Nunito';
  }

  static String get version {
    final override = _overrides[AppConstants.version];
    if (override != null) return override;
    return _env['VERSION'] ?? 'version-place-holder';
  }

  static bool get debugging {
    final override = _overrides[AppConstants.debugging];
    if (override != null) return override == '1';
    return _env['DEBUGGING'] == '1';
  }

  // Map to store property access functions
  static const int defaultDisplayImageWidth = 1280;

  static final Map<String, dynamic Function()> _propertyAccessors = {
    AppConstants.apiBaseUrl: () => apiBaseUrl,
    AppConstants.imgBaseUrl: () => imgBaseUrl,
    AppConstants.uploaderBaseUrl: () => uploaderBaseUrl,
    AppConstants.webBaseUrl: () => webBaseUrl,
    AppConstants.pageSize: () => pageSize,
    AppConstants.markdownIsEnabled: () => markdownIsEnabled,
    AppConstants.privateNoteOnlyIsEnabled: () => privateNoteOnlyIsEnabled,
    AppConstants.quietErrorCode: () => quietErrorCode,
    AppConstants.timezone: () => timezone,
    AppConstants.fontFamily: () => fontFamily,
    AppConstants.isIOSWeb: () => isIOSWeb,
    AppConstants.version: () => version,
    AppConstants.debugging: () => debugging,
    AppConstants.imageMaxDimension: () => imageMaxDimension,
    AppConstants.googleServerClientId: () => googleServerClientId,
    AppConstants.googleIosClientId: () => googleIosClientId,
    AppConstants.subscriptionProductId: () => subscriptionProductId,
    AppConstants.subscriptionBasePlanId: () => subscriptionBasePlanId,
    AppConstants.googlePlayUrl: () => googlePlayUrl,
    AppConstants.appStoreUrl: () => appStoreUrl,
    AppConstants.envName: () => envName,
  };

  // Method to get property value by name
  static dynamic getProperty(String name) {
    final accessor = _propertyAccessors[name];
    if (accessor != null) {
      return accessor();
    } else {
      throw ArgumentError('No such property: $name');
    }
  }

  static String mastodonRedirectUri(String instanceUrl) {
    return '$apiBaseUrl/mastodonAuth/callback?instanceUrl=${Uri.encodeFull(instanceUrl)}';
  }
}
