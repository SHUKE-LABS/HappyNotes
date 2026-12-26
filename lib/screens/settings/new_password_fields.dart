import 'package:flutter/material.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/theme/happy_theme.dart';

/// Asks for a new password twice, inside a [Form] that checks both entries.
class NewPasswordFields extends StatelessWidget {
  final TextEditingController newPasswordController;
  final TextEditingController confirmPasswordController;
  final bool enabled;

  /// Called when the person edits either entry.
  final VoidCallback? onChanged;

  const NewPasswordFields({
    super.key,
    required this.newPasswordController,
    required this.confirmPasswordController,
    this.enabled = true,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field(newPasswordController, l10n.newPassword, (value) {
          if (value == null || value.isEmpty) return l10n.pleaseEnterNewPassword;
          if (value.length < 6) return l10n.passwordMinLengthShort;
          return null;
        }),
        const SizedBox(height: 16),
        _field(confirmPasswordController, l10n.confirmNewPassword, (value) {
          if (value == null || value.isEmpty) return l10n.pleaseConfirmNewPassword;
          if (value != newPasswordController.text) return l10n.passwordsDoNotMatch;
          return null;
        }),
      ],
    );
  }

  Widget _field(TextEditingController controller, String label, FormFieldValidator<String> validator) => TextFormField(
        controller: controller,
        enabled: enabled,
        obscureText: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(borderRadius: HappyTheme.inputRadius),
        ),
        onChanged: (_) => onChanged?.call(),
        validator: validator,
      );
}
