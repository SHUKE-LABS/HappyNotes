import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../apis/account_api.dart';
import '../../dependency_injection.dart';
import '../../entities/user.dart';
import '../../l10n/localizations.dart';
import '../../providers/auth_provider.dart';
import '../../utils/util.dart';

class DeleteAccountPage extends StatefulWidget {
  final AccountApi? accountApi;

  const DeleteAccountPage({super.key, this.accountApi});

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();

  late final AccountApi _accountApi;
  User? _user;
  Object? _profileError;
  bool _isLoadingProfile = true;

  @override
  void initState() {
    super.initState();
    _accountApi = widget.accountApi ?? locator<AccountApi>();
    _loadUser();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadUser() async {
    setState(() {
      _isLoadingProfile = true;
      _profileError = null;
      _user = null;
      _passwordController.clear();
    });

    try {
      final user = await _accountApi.getMyInformation();
      if (!mounted) return;
      setState(() {
        _user = user;
        _isLoadingProfile = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _profileError = error;
        _isLoadingProfile = false;
      });
    }
  }

  bool get _canDelete =>
      !_isLoadingProfile && _profileError == null && _user != null;

  Future<void> _requestDeletion() async {
    final user = _user;
    if (!_canDelete || user == null) return;

    if (user.hasPassword && !(_formKey.currentState?.validate() ?? false)) {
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
    final deleted = await authProvider.deleteAccount(
      password: user.hasPassword ? _passwordController.text : null,
    );

    if (deleted && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
      return;
    }

    if (!deleted && mounted) {
      // Keep the entered password so the user can correct it and retry.
      Util.showError(
        ScaffoldMessenger.of(context),
        Util.requestErrorMessage(authProvider.error, context.l10n,
            fallback: context.l10n.accountDeletionFailed),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        final canDelete = _canDelete && !authProvider.isLoading;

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
                            const SizedBox(height: 12),
                            Text(
                              context.l10n.deleteAccountSubscriptionWarning,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_isLoadingProfile)
                      const Card(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      )
                    else if (_profileError != null)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                context.l10n.failedToLoadProfile,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed:
                                    authProvider.isLoading ? null : _loadUser,
                                child: Text(context.l10n.retry),
                              ),
                            ],
                          ),
                        ),
                      )
                    else if (_user!.hasPassword)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: TextFormField(
                            key: const ValueKey<String>(
                                'delete-account-password'),
                            controller: _passwordController,
                            obscureText: true,
                            enabled: !authProvider.isLoading,
                            decoration: InputDecoration(
                              border: const OutlineInputBorder(),
                              labelText: context.l10n.password,
                            ),
                            validator: (value) {
                              if (value == null || value.isEmpty) {
                                return context.l10n.pleaseEnterPassword;
                              }
                              return null;
                            },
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
                onPressed: canDelete ? _requestDeletion : null,
                child: Text(context.l10n.deleteAccountPermanently),
              ),
            ),
          ),
        );
      },
    );
  }
}
