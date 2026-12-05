// First add shared_preferences to pubspec.yaml dependencies:
// shared_preferences: ^2.2.0

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

class ImageWarningDialog extends StatefulWidget {
  const ImageWarningDialog({Key? key}) : super(key: key);

  @override
  State<ImageWarningDialog> createState() => _ImageWarningDialogState();
}

class _ImageWarningDialogState extends State<ImageWarningDialog> {
  bool _dontShowAgain = true;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    return AlertDialog(
      backgroundColor: colors.surface,
      surfaceTintColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: HappyTheme.dialogRadius,
      ),
      title: Text(context.l10n.privacyWarning),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l10n.publicImagesWarning,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  fontSize: 16,
                  color: colors.ink,
                ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Checkbox(
                value: _dontShowAgain,
                onChanged: (bool? value) {
                  setState(() {
                    _dontShowAgain = value ?? true;
                  });
                },
              ),
              Text(context.l10n.dontShowAgain),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () async {
            var navigator = Navigator.of(context);
            if (_dontShowAgain) {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool('hideImageWarning', true);
            }
            navigator.pop(true);
          },
          child: Text(context.l10n.iUnderstand),
        ),
      ],
    );
  }
}
