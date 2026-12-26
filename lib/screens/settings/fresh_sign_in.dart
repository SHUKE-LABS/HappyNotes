import 'package:flutter/material.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../dependency_injection.dart';
import '../../l10n/localizations.dart';
import '../../services/apple_auth_service.dart';
import '../../services/google_auth_service.dart';
import '../../utils/util.dart';

/// API error codes for a refused confirmation.
const int invalidIdTokenErrorCode = 109;
const int identityNotConfirmedErrorCode = 121;

/// Lets a page of a signed-in account without a password ask for a new Google
/// or Apple sign-in, to confirm who is there before it acts.
mixin FreshSignIn<T extends StatefulWidget> on State<T> {
  final GoogleAuthService _googleAuthService = locator<GoogleAuthService>();
  final AppleAuthService _appleAuthService = locator<AppleAuthService>();
  bool _isBusy = false;

  /// Whether to show the button that Google draws on the web.
  bool get isWeb;

  /// Acts on the ID token of a completed sign-in. Not called when the person
  /// closes the sign-in or leaves the page.
  Future<void> onFreshSignIn(String idToken);

  /// Whether a sign-in or another [runBusy] action is running.
  bool get isBusy => _isBusy;

  bool get canSignIn => _googleAuthService.isAvailable || _appleAuthService.isAvailable;

  /// Runs [action] unless another one is running.
  Future<void> runBusy(Future<void> Function() action) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// [signIn] returns null when the person closed the sign-in.
  Future<void> _signIn(Future<String?> Function() signIn, String signInFailed) => runBusy(() async {
        final String? idToken;
        try {
          idToken = await signIn();
        } catch (_) {
          if (mounted) Util.showError(ScaffoldMessenger.of(context), signInFailed);
          return;
        }
        if (idToken == null || !mounted) return;
        await onFreshSignIn(idToken);
      });

  /// A button for each sign-in that the login page offers on this platform.
  List<Widget> signInButtons() {
    final l10n = context.l10n;
    return [
      if (_googleAuthService.isAvailable) ...[
        const SizedBox(height: 16),
        if (isWeb)
          _googleAuthService.buildWebSignInButton(
            onIdToken: (idToken) => _signIn(() async => idToken, l10n.googleSignInFailed),
          )
        else
          ElevatedButton(
            onPressed: () => _signIn(_googleAuthService.signInWithButton, l10n.googleSignInFailed),
            child: Text(l10n.signInWithGoogle),
          ),
      ],
      if (_appleAuthService.isAvailable) ...[
        const SizedBox(height: 16),
        SignInWithAppleButton(
          onPressed: () => _signIn(
            () async => (await _appleAuthService.signInWithButton())?.identityToken,
            l10n.appleSignInFailed,
          ),
          text: l10n.signInWithApple,
          iconAlignment: SignInWithAppleIconAlignment.left,
        ),
      ],
    ];
  }
}
