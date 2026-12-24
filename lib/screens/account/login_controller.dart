import 'package:flutter/material.dart';
import 'package:happy_notes/utils/token_utils.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import '../../dependency_injection.dart';
import '../../services/account_service.dart';
import '../../services/apple_auth_service.dart';
import '../../services/google_auth_service.dart';
import '../../utils/util.dart';
import '../../l10n/localizations.dart';

class LoginController {
  final tokenManager = locator<TokenUtils>();
  final accountService = locator<AccountService>();
  final appleAuthService = locator<AppleAuthService>();
  final googleAuthService = locator<GoogleAuthService>();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  void Function(bool)? onSubmittingStateChanged;
  bool _isSubmitting = false;

  bool get googleSignInAvailable => googleAuthService.isAvailable;
  bool get appleSignInAvailable => appleAuthService.isAvailable;

  String? validateUsername(String? value, AppLocalizations l10n) {
    if (value == null || value.isEmpty) {
      return l10n.pleaseEnterEmailOrUsername;
    }
    return null;
  }

  String? validatePassword(String? value, AppLocalizations l10n) {
    if (value == null || value.isEmpty) {
      return l10n.pleaseEnterPassword;
    }
    return null;
  }

  // Function to make API call
  Future<void> submitForm(BuildContext context) async {
    if (_isSubmitting) return;
    if (formKey.currentState!.validate()) {
      _isSubmitting = true;
      onSubmittingStateChanged?.call(true);
      final username = emailController.text;
      final password = passwordController.text;
      final l10n = context.l10n;

      // capture the context before entering await
      final scaffoldContext = ScaffoldMessenger.of(context);
      try {
        // Use AuthProvider for login following new_words pattern
        final authProvider = context.read<AuthProvider>();
        final success = await authProvider.login(username, password);

        if (success) {
          // Login successful - AuthProvider will notify UI automatically
          // No manual navigation needed, InitialPage will respond to state change
        } else {
          // Show error message if login fails
          if (context.mounted) {
            Util.showError(
              scaffoldContext,
              Util.requestErrorMessage(authProvider.error, l10n,
                  fallback: l10n.loginFailed),
            );
          }
        }
      } catch (e) {
        if (context.mounted) {
          Util.showError(scaffoldContext, l10n.unexpectedError(e.toString()));
        }
      } finally {
        _isSubmitting = false;
        onSubmittingStateChanged?.call(false);
      }
    }
  }

  // Android/iOS: launches the native account picker, then completes sign-in.
  Future<void> submitGoogleSignIn(BuildContext context) async {
    if (_isSubmitting) return;
    _isSubmitting = true;
    onSubmittingStateChanged?.call(true);
    try {
      final idToken = await googleAuthService.signInWithButton();
      if (idToken == null) return; // user canceled
      if (!context.mounted) return;
      await _completeGoogleSignIn(context, idToken);
    } catch (e) {
      if (context.mounted) {
        Util.showError(
          ScaffoldMessenger.of(context),
          context.l10n.googleSignInFailed,
        );
      }
    } finally {
      _isSubmitting = false;
      onSubmittingStateChanged?.call(false);
    }
  }

  Future<void> submitAppleSignIn(BuildContext context) async {
    if (_isSubmitting || !appleSignInAvailable) return;
    _isSubmitting = true;
    onSubmittingStateChanged?.call(true);
    try {
      final credential = await appleAuthService.signInWithButton();
      if (credential == null) return; // user canceled
      if (!context.mounted) return;
      await _completeAppleSignIn(context, credential);
    } catch (e) {
      if (context.mounted) {
        Util.showError(
          ScaffoldMessenger.of(context),
          context.l10n.appleSignInFailed,
        );
      }
    } finally {
      _isSubmitting = false;
      onSubmittingStateChanged?.call(false);
    }
  }

  // Web: the GIS-rendered button drives sign-in itself; it hands us the
  // resulting idToken via this callback once the user completes the flow.
  Future<void> handleGoogleIdToken(BuildContext context, String idToken) async {
    if (_isSubmitting) return;
    _isSubmitting = true;
    onSubmittingStateChanged?.call(true);
    try {
      await _completeGoogleSignIn(context, idToken);
    } finally {
      _isSubmitting = false;
      onSubmittingStateChanged?.call(false);
    }
  }

  Future<void> _completeGoogleSignIn(
      BuildContext context, String idToken) async {
    final scaffoldContext = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final authProvider = context.read<AuthProvider>();
    final success = await authProvider.signInWithGoogle(idToken);
    if (!success && context.mounted) {
      Util.showError(
        scaffoldContext,
        Util.requestErrorMessage(authProvider.error, l10n,
            fallback: l10n.googleSignInFailed),
      );
    }
  }

  Future<void> _completeAppleSignIn(
      BuildContext context, AppleAuthCredential credential) async {
    final scaffoldContext = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final authProvider = context.read<AuthProvider>();
    final success = await authProvider.signInWithApple(
      identityToken: credential.identityToken,
      authorizationCode: credential.authorizationCode,
    );
    if (!success && context.mounted) {
      Util.showError(
        scaffoldContext,
        Util.requestErrorMessage(authProvider.error, l10n,
            fallback: l10n.appleSignInFailed),
      );
    }
  }

  void dispose() {
    emailController.dispose();
    passwordController.dispose();
  }
}
