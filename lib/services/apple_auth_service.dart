import 'package:flutter/foundation.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

typedef AppleCredentialRequest = Future<AuthorizationCredentialAppleID>
    Function();

Future<AuthorizationCredentialAppleID> _requestAppleCredential() {
  return SignInWithApple.getAppleIDCredential(
    scopes: const [
      AppleIDAuthorizationScopes.email,
      AppleIDAuthorizationScopes.fullName,
    ],
  );
}

class AppleAuthCredential {
  final String identityToken;
  final String authorizationCode;

  const AppleAuthCredential({
    required this.identityToken,
    required this.authorizationCode,
  });
}

/// Keeps the native Apple plugin behind a mockable service boundary.
class AppleAuthService {
  AppleAuthService({AppleCredentialRequest? requestCredential})
      : _requestCredential = requestCredential ?? _requestAppleCredential;

  final AppleCredentialRequest _requestCredential;

  bool get isAvailable =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  Future<AppleAuthCredential?> signInWithButton() async {
    if (!isAvailable) return null;

    try {
      final credential = await _requestCredential();
      final identityToken = credential.identityToken;
      if (identityToken == null || identityToken.isEmpty) {
        throw StateError('Apple sign-in did not return an identity token');
      }
      if (credential.authorizationCode.isEmpty) {
        throw StateError('Apple sign-in did not return an authorization code');
      }

      return AppleAuthCredential(
        identityToken: identityToken,
        authorizationCode: credential.authorizationCode,
      );
    } on SignInWithAppleAuthorizationException catch (error) {
      if (error.code == AuthorizationErrorCode.canceled) {
        return null;
      }
      rethrow;
    }
  }
}
