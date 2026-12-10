import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/services/google_auth_service.dart';

class FakeGoogleSignInPlatform extends GoogleSignInPlatform {
  GoogleSignInException? authenticateException;
  AuthenticationResults? authenticateResult;
  InitParameters? initParameters;

  @override
  Future<void> init(InitParameters params) async {
    initParameters = params;
  }

  @override
  Future<AuthenticationResults?>? attemptLightweightAuthentication(
    AttemptLightweightAuthenticationParameters params,
  ) =>
      null;

  @override
  bool supportsAuthenticate() => true;

  @override
  Future<AuthenticationResults> authenticate(
      AuthenticateParameters params) async {
    final exception = authenticateException;
    if (exception != null) {
      throw exception;
    }
    return authenticateResult!;
  }

  @override
  bool authorizationRequiresUserInteraction() => false;

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) async =>
      null;

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) async =>
      null;

  @override
  Future<void> signOut(SignOutParams params) async {}

  @override
  Future<void> disconnect(DisconnectParams params) async {}
}

void main() {
  group('GoogleAuthService.signInWithButton', () {
    late FakeGoogleSignInPlatform fakePlatform;
    late GoogleAuthService service;

    setUp(() {
      fakePlatform = FakeGoogleSignInPlatform();
      GoogleSignInPlatform.instance = fakePlatform;
      service = GoogleAuthService();
      AppConfig.setConfigValues({
        AppConstants.googleServerClientId: 'server-client-id',
        AppConstants.googleIosClientId: 'ios-client-id',
      });
    });

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      AppConfig.clearConfigOverrides();
    });

    test('is available on iOS when both client IDs are configured', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      expect(service.isAvailable, isTrue);

      fakePlatform.authenticateResult = const AuthenticationResults(
        user: GoogleSignInUserData(email: 'test@example.com', id: '123'),
        authenticationTokens: AuthenticationTokenData(idToken: 'iOS-token'),
      );
      await service.signInWithButton();

      expect(fakePlatform.initParameters?.clientId, 'ios-client-id');
      expect(fakePlatform.initParameters?.serverClientId, 'server-client-id');
    });

    test('is unavailable on iOS when the iOS client ID is empty', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      AppConfig.setConfigValue(AppConstants.googleIosClientId, '');

      expect(service.isAvailable, isFalse);
    });

    test('keeps the Android initialization contract', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;

      expect(service.isAvailable, isTrue);

      fakePlatform.authenticateResult = const AuthenticationResults(
        user: GoogleSignInUserData(email: 'test@example.com', id: '123'),
        authenticationTokens: AuthenticationTokenData(idToken: 'android-token'),
      );
      await service.signInWithButton();

      expect(fakePlatform.initParameters?.clientId, isNull);
      expect(fakePlatform.initParameters?.serverClientId, 'server-client-id');
    });

    test('is unavailable when the server client ID is empty', () {
      AppConfig.setConfigValue(AppConstants.googleServerClientId, '');

      for (final platform in TargetPlatform.values) {
        debugDefaultTargetPlatformOverride = platform;
        expect(service.isAvailable, isFalse);
      }
    });

    test('returns the idToken on successful authentication', () async {
      fakePlatform.authenticateResult = const AuthenticationResults(
        user: GoogleSignInUserData(email: 'test@example.com', id: '123'),
        authenticationTokens:
            AuthenticationTokenData(idToken: 'a-real-id-token'),
      );

      final idToken = await service.signInWithButton();

      expect(idToken, 'a-real-id-token');
    });

    test('returns null when the user cancels', () async {
      fakePlatform.authenticateException = const GoogleSignInException(
        code: GoogleSignInExceptionCode.canceled,
      );

      final idToken = await service.signInWithButton();

      expect(idToken, isNull);
    });

    test('rethrows for non-cancel exceptions', () async {
      fakePlatform.authenticateException = const GoogleSignInException(
        code: GoogleSignInExceptionCode.unknownError,
        description: 'boom',
      );

      expect(() => service.signInWithButton(),
          throwsA(isA<GoogleSignInException>()));
    });
  });
}
