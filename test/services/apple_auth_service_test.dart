import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/services/apple_auth_service.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

void main() {
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('is available only on iOS', () {
    final service = AppleAuthService();

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(service.isAvailable, isTrue);

    for (final platform in TargetPlatform.values) {
      if (platform == TargetPlatform.iOS) continue;
      debugDefaultTargetPlatformOverride = platform;
      expect(service.isAvailable, isFalse,
          reason: 'Apple sign-in must be hidden on $platform');
    }
  });

  test('maps a canceled authorization to null', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final service = AppleAuthService(
      requestCredential: () async {
        throw const SignInWithAppleAuthorizationException(
          code: AuthorizationErrorCode.canceled,
          message: 'user canceled',
        );
      },
    );

    expect(await service.signInWithButton(), isNull);
  });

  test('rethrows non-cancel authorization failures', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final service = AppleAuthService(
      requestCredential: () async {
        throw const SignInWithAppleAuthorizationException(
          code: AuthorizationErrorCode.failed,
          message: 'authorization failed',
        );
      },
    );

    await expectLater(
      service.signInWithButton(),
      throwsA(isA<SignInWithAppleAuthorizationException>()),
    );
  });
}
