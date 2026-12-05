import 'package:flutter/material.dart';
import '../l10n/localizations.dart';
import '../widgets/happy_dialog.dart';

class DialogService {
  static Future<bool?> showUnsavedChangesDialog(BuildContext context) {
    final l10n = context.l10n;
    return showConfirmDialog(
      context,
      title: l10n.unsavedChanges,
      text: l10n.unsavedChangesQuestion,
    );
  }

  static Future<bool?> showConfirmDialog(
    BuildContext context, {
    String? title,
    String? text,
    String? noText,
    String? yesText,
    Function? yesCallback,
    Function? noCallback,
  }) async {
    final l10n = context.l10n;
    var result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => HappyDialog(
        title: title ?? l10n.yesToConfirm,
        content: Text(text ?? l10n.areYouSure),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(noText ?? l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(yesText ?? l10n.yes),
          ),
        ],
      ),
    );
    if (result != null) {
      if (result && yesCallback != null) yesCallback();
      if (!result && noCallback != null) noCallback();
    }
    return result;
  }
}
