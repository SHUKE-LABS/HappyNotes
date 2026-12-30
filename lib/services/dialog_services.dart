import 'package:flutter/material.dart';
import '../l10n/localizations.dart';
import '../widgets/happy_dialog.dart';

/// What to do with an edit of a note that was changed on another device.
enum NoteConflictChoice { saveAsNewNote, overwrite, cancel }

class DialogService {
  /// Asks what to do with an edit of a note that has changed since it began.
  ///
  /// A note [inTrash] cannot be overwritten. [makesPublic] warns that
  /// overwriting publishes a note that is private now. Closing the dialog
  /// without an answer is [NoteConflictChoice.cancel].
  static Future<NoteConflictChoice> showNoteConflictDialog(
    BuildContext context, {
    required bool inTrash,
    required bool makesPublic,
  }) async {
    final l10n = context.l10n;
    final choice = await showDialog<NoteConflictChoice>(
      context: context,
      builder: (dialogContext) {
        TextButton button(String label, NoteConflictChoice choice) =>
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(choice),
              child: Text(label),
            );
        return HappyDialog(
          title: l10n.noteConflictTitle,
          content: Text([
            inTrash ? l10n.noteConflictInTrash : l10n.noteConflictChanged,
            if (makesPublic && !inTrash) l10n.noteConflictMakesPublic,
          ].join('\n\n')),
          actions: [
            button(l10n.cancel, NoteConflictChoice.cancel),
            if (!inTrash) button(l10n.overwrite, NoteConflictChoice.overwrite),
            button(l10n.saveAsNewNote, NoteConflictChoice.saveAsNewNote),
          ],
        );
      },
    );
    return choice ?? NoteConflictChoice.cancel;
  }

  static Future<bool?> showUnsavedChangesDialog(BuildContext context) {
    final l10n = context.l10n;
    return showConfirmDialog(
      context,
      title: l10n.unsavedChanges,
      text: l10n.unsavedChangesQuestion,
    );
  }

  /// Asks a yes/no question. Closing the dialog without an answer returns null.
  ///
  /// [emphasizeNo] makes "no" the filled button, for a "yes" that is risky.
  static Future<bool?> showConfirmDialog(
    BuildContext context, {
    String? title,
    String? text,
    String? noText,
    String? yesText,
    Function? yesCallback,
    Function? noCallback,
    bool emphasizeNo = false,
  }) async {
    final l10n = context.l10n;
    final noLabel = Text(noText ?? l10n.cancel);
    var result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        void answerNo() => Navigator.of(dialogContext).pop(false);
        return HappyDialog(
          title: title ?? l10n.yesToConfirm,
          content: Text(text ?? l10n.areYouSure),
          actions: [
            emphasizeNo
                ? FilledButton(onPressed: answerNo, child: noLabel)
                : TextButton(onPressed: answerNo, child: noLabel),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(yesText ?? l10n.yes),
            ),
          ],
        );
      },
    );
    if (result != null) {
      if (result && yesCallback != null) yesCallback();
      if (!result && noCallback != null) noCallback();
    }
    return result;
  }
}
