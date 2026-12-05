import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../utils/util.dart';
import '../main_menu.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';

class Registration extends StatefulWidget {
  const Registration({Key? key, required this.title}) : super(key: key);

  final String title;

  @override
  State<Registration> createState() => _RegistrationState();
}

class _RegistrationState extends State<Registration> {
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  String? _validateUsername(String? value, AppLocalizations l10n) {
    if (value == null || value.isEmpty) {
      return l10n.pleaseEnterUsername;
    }
    return null;
  }

  String? _validateEmail(String? value, AppLocalizations l10n) {
    if (value == null || value.isEmpty) {
      return l10n.pleaseEnterEmailOrUsername;
    }
    if (!value.contains('@')) {
      return l10n.pleaseEnterValidEmail;
    }
    return null;
  }

  String? _validatePassword(String? value, AppLocalizations l10n) {
    if (value == null || value.isEmpty) {
      return l10n.pleaseEnterPassword;
    }
    if (value.length < 6) {
      return l10n.passwordMinLength;
    }
    return null;
  }

  Future<void> _registerUser(
      BuildContext context, AuthProvider authProvider) async {
    if (!_formKey.currentState!.validate()) return;

    final username = _usernameController.text;
    final email = _emailController.text;
    final password = _passwordController.text;

    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final success = await authProvider.register(username, email, password);

    if (success && mounted) {
      Util.showInfo(scaffoldMessenger, context.l10n.registrationSuccessful);
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const MainMenu()),
        (route) => false,
      );
    } else if (mounted) {
      // Error is stored in authProvider.error
      final errorMessage =
          authProvider.error ?? context.l10n.registrationFailed;
      Util.showError(scaffoldMessenger, errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
      ),
      body: Form(
        key: _formKey,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Image.asset(
                'assets/icon/app_icon.png',
                width: 120,
                height: 120,
              ),
              const SizedBox(height: 32),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
                child: TextFormField(
                  controller: _usernameController,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: l10n.username,
                  ),
                  validator: (value) => _validateUsername(value, l10n),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
                child: TextFormField(
                  controller: _emailController,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: l10n.email,
                  ),
                  validator: (value) => _validateEmail(value, l10n),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
                child: Consumer<AuthProvider>(
                  builder: (context, authProvider, child) {
                    return TextFormField(
                      controller: _passwordController,
                      obscureText: true,
                      decoration: InputDecoration(
                        border: const OutlineInputBorder(),
                        labelText: l10n.password,
                      ),
                      validator: (value) => _validatePassword(value, l10n),
                      onFieldSubmitted: (_) =>
                          _registerUser(context, authProvider),
                    );
                  },
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 16.0),
                child: Consumer<AuthProvider>(
                  builder: (context, authProvider, child) {
                    return Center(
                      child: ElevatedButton(
                        onPressed: authProvider.isLoading
                            ? null
                            : () => _registerUser(context, authProvider),
                        child: authProvider.isLoading
                            ? CircularProgressIndicator(
                                color: happyColors(context).surface)
                            : Text(l10n.register),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
