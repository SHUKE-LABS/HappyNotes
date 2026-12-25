import 'package:flutter/material.dart';

import '../l10n/localizations.dart';
import 'happy_dialog.dart';

/// Asks the user to sign in again. Pops true for "Sign in", false for "Later".
class SessionEndedDialog extends StatelessWidget {
  const SessionEndedDialog({super.key});

  @override
  Widget build(BuildContext context) {
    return HappyDialog(
      title: context.l10n.sessionEnded,
      content: Text(context.l10n.sessionEndedMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(context.l10n.later),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(context.l10n.signIn),
        ),
      ],
    );
  }
}
