import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../exceptions/api_exception.dart';
import '../../l10n/localizations.dart';
import '../../utils/util.dart';
import 'fresh_sign_in.dart';
import 'new_password_fields.dart';
import 'profile_controller.dart';

/// Sets the first password of an account made with Google or Apple. Pops with
/// true once it is set.
///
/// The sign-in buttons appear only after the entries pass the check: Google
/// draws its own button on the web, so a tap on it cannot be held back.
class SetPasswordPage extends StatefulWidget {
  /// Holds the loaded profile.
  final ProfileController controller;
  final bool isWeb;

  const SetPasswordPage({super.key, required this.controller, this.isWeb = kIsWeb});

  @override
  State<SetPasswordPage> createState() => _SetPasswordPageState();
}

class _SetPasswordPageState extends State<SetPasswordPage> with FreshSignIn {
  final _formKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _entriesChecked = false;

  @override
  bool get isWeb => widget.isWeb;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _checkEntries() {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _entriesChecked = true);
  }

  @override
  Future<void> onFreshSignIn(String idToken) async {
    try {
      await widget.controller.setPassword(_newPasswordController.text, idToken);
    } catch (error) {
      if (mounted) Util.showError(ScaffoldMessenger.of(context), _errorMessage(error));
      return;
    }
    if (mounted) Navigator.pop(context, true);
  }

  String _errorMessage(Object error) {
    final l10n = context.l10n;
    switch (ApiException.errorCodeOf(error)) {
      case invalidIdTokenErrorCode:
      case identityNotConfirmedErrorCode:
        return l10n.signInMismatch;
      case ProfileController.passwordAlreadySetErrorCode:
        return l10n.passwordAlreadySet;
    }
    if (error is DioException && error.response == null) return l10n.serverUnreachable;
    return l10n.failedToSetPassword;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.setPassword)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: canSignIn ? _form(l10n) : [Text(l10n.setPasswordSignInUnavailable)],
      ),
    );
  }

  List<Widget> _form(AppLocalizations l10n) => [
        Text(l10n.setPasswordDescription(widget.controller.currentUser!.email)),
        const SizedBox(height: 16),
        Form(
          key: _formKey,
          child: NewPasswordFields(
            newPasswordController: _newPasswordController,
            confirmPasswordController: _confirmPasswordController,
            enabled: !isBusy,
            onChanged: () {
              if (_entriesChecked) setState(() => _entriesChecked = false);
            },
          ),
        ),
        const SizedBox(height: 16),
        if (isBusy)
          const Center(child: CircularProgressIndicator())
        else if (_entriesChecked) ...[
          Text(l10n.setPasswordConfirmWithSignIn),
          ...signInButtons(),
        ] else
          FilledButton(onPressed: _checkEntries, child: Text(l10n.setPasswordContinue)),
      ];
}
