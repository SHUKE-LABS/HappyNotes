import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../apis/account_api.dart';
import '../../dependency_injection.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';
import '../../utils/util.dart';
import '../../widgets/sparrow.dart';

/// Requests a mail with a link that sets a new password.
class ForgotPassword extends StatefulWidget {
  const ForgotPassword({super.key, this.initialEmail = '', this.accountApi});

  final String initialEmail;
  final AccountApi? accountApi;

  @override
  State<ForgotPassword> createState() => _ForgotPasswordState();
}

class _ForgotPasswordState extends State<ForgotPassword> {
  late final AccountApi _accountApi =
      widget.accountApi ?? locator<AccountApi>();
  late final TextEditingController _emailController =
      TextEditingController(text: widget.initialEmail);
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  bool _isSubmitting = false;
  bool _isRequested = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || !_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await _accountApi.requestPasswordReset(_emailController.text.trim());
      if (!mounted) return;
      messenger.hideCurrentSnackBar();
      setState(() => _isRequested = true);
    } catch (e) {
      if (!mounted) return;
      final AppLocalizations l10n = context.l10n;
      Util.showError(
        messenger,
        e is DioException && e.response == null
            ? l10n.serverUnreachable
            : l10n.passwordResetRequestFailed,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.forgotPassword)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: Sparrow(size: 112)),
                const SizedBox(height: 24),
                if (_isRequested)
                  Text(
                    context.l10n.passwordResetRequested,
                    textAlign: TextAlign.center,
                  )
                else
                  _buildForm(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final AppLocalizations l10n = context.l10n;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              border: const OutlineInputBorder(
                borderRadius: HappyTheme.inputRadius,
              ),
              labelText: l10n.email,
            ),
            validator: (String? value) =>
                (value ?? '').contains('@') ? null : l10n.pleaseEnterValidEmail,
            onFieldSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: const RoundedRectangleBorder(
                borderRadius: HappyTheme.pillRadius,
              ),
            ),
            onPressed: _isSubmitting ? null : _submit,
            child: _isSubmitting
                ? CircularProgressIndicator(color: happyColors(context).surface)
                : Text(l10n.submit),
          ),
        ],
      ),
    );
  }
}
