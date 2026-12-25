import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'forgot_password.dart';
import 'login_controller.dart';
import 'package:happy_notes/screens/account/registration.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';
import '../../widgets/sparrow.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

class Login extends StatefulWidget {
  const Login({Key? key, required this.title}) : super(key: key);

  final String title;

  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final _formModel = LoginController();
  bool _isPasswordVisible = false;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _formModel.onSubmittingStateChanged = (isSubmitting) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = isSubmitting;
      });
    };
  }

  @override
  void dispose() {
    _formModel.onSubmittingStateChanged = null;
    _formModel.dispose();
    super.dispose();
  }

  void _openForgotPassword() {
    final String loginName = _formModel.emailController.text.trim();
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => ForgotPassword(
          initialEmail: loginName.contains('@') ? loginName : '',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = happyColors(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Form(
              key: _formModel.formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Center(child: Sparrow(size: 112)),
                  const SizedBox(height: 24),
                  TextFormField(
                    key: const ValueKey<String>('e2e-login-username'),
                    controller: _formModel.emailController,
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(
                        borderRadius: HappyTheme.inputRadius,
                      ),
                      labelText: l10n.username,
                    ),
                    validator: (value) =>
                        _formModel.validateUsername(value, l10n),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const ValueKey<String>('e2e-login-password'),
                    controller: _formModel.passwordController,
                    obscureText: !_isPasswordVisible,
                    decoration: InputDecoration(
                      border: const OutlineInputBorder(
                        borderRadius: HappyTheme.inputRadius,
                      ),
                      labelText: l10n.password,
                      suffixIcon: IconButton(
                        icon: Icon(_isPasswordVisible
                            ? Icons.visibility
                            : Icons.visibility_off),
                        onPressed: () {
                          setState(() {
                            _isPasswordVisible = !_isPasswordVisible;
                          });
                        },
                      ),
                    ),
                    validator: (value) =>
                        _formModel.validatePassword(value, l10n),
                    onFieldSubmitted: (_) => _formModel.submitForm(context),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    key: const ValueKey<String>('e2e-login-submit'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: const RoundedRectangleBorder(
                        borderRadius: HappyTheme.pillRadius,
                      ),
                    ),
                    onPressed: _isSubmitting
                        ? null
                        : () => _formModel.submitForm(context),
                    child: _isSubmitting
                        ? CircularProgressIndicator(color: colors.surface)
                        : Text(l10n.submit),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    style: TextButton.styleFrom(
                      shape: const RoundedRectangleBorder(
                        borderRadius: HappyTheme.pillRadius,
                      ),
                    ),
                    // Disabled during a sign-in for the same reason as the
                    // Registration link below.
                    onPressed: _isSubmitting ? null : _openForgotPassword,
                    child: Text(l10n.forgotPassword),
                  ),
                  if (_formModel.googleSignInAvailable ||
                      _formModel.appleSignInAvailable) ...[
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 8),
                    if (_formModel.googleSignInAvailable)
                      if (kIsWeb)
                        _formModel.googleAuthService.buildWebSignInButton(
                          onIdToken: (idToken) =>
                              _formModel.handleGoogleIdToken(context, idToken),
                        )
                      else
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            shape: const RoundedRectangleBorder(
                              borderRadius: HappyTheme.pillRadius,
                            ),
                          ),
                          onPressed: _isSubmitting
                              ? null
                              : () => _formModel.submitGoogleSignIn(context),
                          child: Text(l10n.signInWithGoogle),
                        ),
                    if (_formModel.appleSignInAvailable) ...[
                      if (_formModel.googleSignInAvailable)
                        const SizedBox(height: 12),
                      SignInWithAppleButton(
                        onPressed: _isSubmitting
                            ? null
                            : () => _formModel.submitAppleSignIn(context),
                        text: l10n.signInWithApple,
                        iconAlignment: SignInWithAppleIconAlignment.left,
                      ),
                    ],
                  ],
                  TextButton(
                    style: TextButton.styleFrom(
                      shape: const RoundedRectangleBorder(
                        borderRadius: HappyTheme.pillRadius,
                      ),
                    ),
                    // A sign-in that succeeds under Registration would leave
                    // the user on that page.
                    onPressed: _isSubmitting
                        ? null
                        : () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    Registration(title: l10n.registration),
                              ),
                            );
                          },
                    child: Text(l10n.dontHaveAccountRegister),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
