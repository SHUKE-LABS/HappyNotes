import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../dependency_injection.dart';
import '../../providers/auth_provider.dart';
import '../../services/google_auth_service.dart';
import '../../utils/util.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_theme.dart';

enum _ConfirmationMethod { password, google }

class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key});

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final GoogleAuthService _googleAuthService = locator<GoogleAuthService>();

  _ConfirmationMethod _confirmationMethod = _ConfirmationMethod.password;
  String? _googleIdToken;
  bool _isGoogleSigningIn = false;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  void _selectConfirmationMethod(_ConfirmationMethod method) {
    setState(() {
      _confirmationMethod = method;
      if (method == _ConfirmationMethod.password) {
        _googleIdToken = null;
      } else {
        _passwordController.clear();
      }
    });
  }

  Future<void> _signInWithGoogle() async {
    if (!_googleAuthService.isAvailable) {
      Util.showError(
        ScaffoldMessenger.of(context),
        context.l10n.googleSignInUnavailable,
      );
      return;
    }

    setState(() {
      _isGoogleSigningIn = true;
    });

    try {
      final idToken = await _googleAuthService.signInWithButton();
      if (!mounted) return;

      if (idToken == null) {
        Util.showInfo(
            ScaffoldMessenger.of(context), context.l10n.googleSignInCanceled);
        return;
      }

      setState(() {
        _googleIdToken = idToken;
      });
    } catch (e) {
      if (mounted) {
        Util.showError(ScaffoldMessenger.of(context),
            context.l10n.authorizationFailed(e.toString()));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGoogleSigningIn = false;
        });
      }
    }
  }

  void _handleWebGoogleIdToken(String idToken) {
    if (!mounted) return;
    setState(() {
      _googleIdToken = idToken;
    });
  }

  Future<void> _requestDeletion() async {
    if (_confirmationMethod == _ConfirmationMethod.password &&
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_confirmationMethod == _ConfirmationMethod.google &&
        _googleIdToken == null) {
      Util.showError(
        ScaffoldMessenger.of(context),
        context.l10n.signInAgainBeforeDeleting,
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.deleteAccountPermanentlyQuestion),
        content: Text(context.l10n.deleteAccountDescription),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.l10n.deletePermanently),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final authProvider = context.read<AuthProvider>();
    final deleted = _confirmationMethod == _ConfirmationMethod.password
        ? await authProvider.deleteAccount(password: _passwordController.text)
        : await authProvider.deleteAccount(idToken: _googleIdToken);

    if (deleted && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }

    if (!deleted && mounted) {
      Util.showError(
        ScaffoldMessenger.of(context),
        authProvider.error?.toString() ?? context.l10n.accountDeletionFailed,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        final isBusy = authProvider.isLoading || _isGoogleSigningIn;

        return Scaffold(
          appBar: AppBar(title: Text(context.l10n.deleteAccount)),
          body: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.l10n.deleteAccountPageTitle,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const SizedBox(height: 12),
                            Text(context.l10n.deleteAccountPageDescription),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(context.l10n.confirmIdentity,
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 8),
                            RadioGroup<_ConfirmationMethod>(
                              groupValue: _confirmationMethod,
                              onChanged: (method) {
                                if (!isBusy && method != null) {
                                  _selectConfirmationMethod(method);
                                }
                              },
                              child: Column(
                                children: [
                                  RadioListTile<_ConfirmationMethod>(
                                    contentPadding: EdgeInsets.zero,
                                    title:
                                        Text(context.l10n.useAccountPassword),
                                    value: _ConfirmationMethod.password,
                                    enabled: !isBusy,
                                  ),
                                  if (_confirmationMethod ==
                                      _ConfirmationMethod.password)
                                    TextFormField(
                                      key: const ValueKey<String>(
                                          'delete-account-password'),
                                      controller: _passwordController,
                                      obscureText: true,
                                      enabled: !isBusy,
                                      decoration: InputDecoration(
                                        border: const OutlineInputBorder(
                                          borderRadius: HappyTheme.inputRadius,
                                        ),
                                        labelText: context.l10n.password,
                                      ),
                                      validator: (value) {
                                        if (value == null || value.isEmpty) {
                                          return context
                                              .l10n.pleaseEnterPassword;
                                        }
                                        return null;
                                      },
                                    ),
                                  RadioListTile<_ConfirmationMethod>(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(context.l10n.confirmWithGoogle),
                                    value: _ConfirmationMethod.google,
                                    enabled: !isBusy,
                                  ),
                                  if (_confirmationMethod ==
                                      _ConfirmationMethod.google) ...[
                                    Text(
                                        context.l10n.signInLinkedGoogleAccount),
                                    const SizedBox(height: 12),
                                    if (kIsWeb)
                                      _googleAuthService.isAvailable
                                          ? _googleAuthService
                                              .buildWebSignInButton(
                                              onIdToken:
                                                  _handleWebGoogleIdToken,
                                            )
                                          : Text(context
                                              .l10n.googleSignInUnavailable)
                                    else
                                      OutlinedButton(
                                        onPressed:
                                            isBusy ? null : _signInWithGoogle,
                                        child: _isGoogleSigningIn
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                        strokeWidth: 2),
                                              )
                                            : Text(
                                                context.l10n.signInGoogleAgain),
                                      ),
                                    if (_googleIdToken != null) ...[
                                      const SizedBox(height: 8),
                                      Text(context.l10n.googleSignInComplete),
                                    ],
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton(
                onPressed: isBusy ? null : _requestDeletion,
                child: Text(context.l10n.deleteAccountPermanently),
              ),
            ),
          ),
        );
      },
    );
  }
}
