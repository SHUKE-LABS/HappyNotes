import 'package:flutter/material.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';
import 'package:happy_notes/utils/util.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';

class ChangePasswordPage extends StatefulWidget {
  final ProfileController controller;

  const ChangePasswordPage(
      {super.key, required this.controller}); // Update constructor

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _isChangingPassword = false; // To show loading indicator on button

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submitChangePassword() async {
    if (_formKey.currentState!.validate()) {
      setState(() {
        _isChangingPassword = true;
      });

      // Use the controller passed via the constructor
      final success = await widget.controller.changePassword(
        _currentPasswordController.text,
        _newPasswordController.text,
      );

      if (!mounted) return; // Check if widget is still in the tree

      setState(() {
        _isChangingPassword = false;
      });

      if (success) {
        // Pop page on success, returning true
        Navigator.pop(context, true);
      } else {
        // Show error using Util.showError on failure
        Util.showError(
          ScaffoldMessenger.of(context),
          widget.controller.errorMessage ?? context.l10n.failedToChangePassword,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.changePassword),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: ListView(
            // Use ListView for potential scrolling on small screens
            children: [
              TextFormField(
                controller: _currentPasswordController,
                decoration: InputDecoration(
                  labelText: l10n.currentPassword,
                  border: const OutlineInputBorder(
                    borderRadius: HappyTheme.inputRadius,
                  ),
                ),
                obscureText: true,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return l10n.pleaseEnterCurrentPassword;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _newPasswordController,
                decoration: InputDecoration(
                  labelText: l10n.newPassword,
                  border: const OutlineInputBorder(
                    borderRadius: HappyTheme.inputRadius,
                  ),
                ),
                obscureText: true,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return l10n.pleaseEnterNewPassword;
                  }
                  // Add more complex password rules if needed
                  if (value.length < 6) {
                    return l10n.passwordMinLengthShort;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _confirmPasswordController,
                decoration: InputDecoration(
                  labelText: l10n.confirmNewPassword,
                  border: const OutlineInputBorder(
                    borderRadius: HappyTheme.inputRadius,
                  ),
                ),
                obscureText: true,
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return l10n.pleaseConfirmNewPassword;
                  }
                  if (value != _newPasswordController.text) {
                    return l10n.passwordsDoNotMatch;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Text(l10n.changePasswordSignsOutOtherDevices),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _isChangingPassword ? null : _submitChangePassword,
                child: _isChangingPassword
                    ? SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: happyColors(context).surface,
                        ),
                      )
                    : Text(l10n.updatePassword),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
