import 'package:flutter/material.dart';
import 'package:happy_notes/services/apple_auth_service.dart';
import 'package:happy_notes/services/google_auth_service.dart';

/// [signIn] decides how the native sign-in ends. The web button reports
/// 'web-token' on every tap.
class FakeGoogleAuthService extends GoogleAuthService {
  FakeGoogleAuthService({this.available = true});

  final bool available;
  Future<String?> Function() signIn = () async => 'google-token';

  @override
  bool get isAvailable => available;

  @override
  Future<String?> signInWithButton() => signIn();

  @override
  Widget buildWebSignInButton({required ValueChanged<String> onIdToken}) =>
      TextButton(onPressed: () => onIdToken('web-token'), child: const Text('web google'));
}

class FakeAppleAuthService extends AppleAuthService {
  FakeAppleAuthService({this.available = false});

  final bool available;

  @override
  bool get isAvailable => available;

  @override
  Future<AppleAuthCredential?> signInWithButton() async =>
      const AppleAuthCredential(identityToken: 'apple-token', authorizationCode: 'code');
}
