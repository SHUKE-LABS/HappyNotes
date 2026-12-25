import 'package:flutter/material.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/screens/components/shared_fab.dart';
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:happy_notes/utils/util.dart';
import '../../utils/popup_route_observer.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';

/// Floating Action Button for creating notes.
class CreateNoteFAB extends StatelessWidget {
  final bool isPrivate;
  final String heroTag;
  final String? successMessage;
  final VoidCallback? onPressed;
  final PopupRouteObserver? popupObserver;

  const CreateNoteFAB({
    super.key,
    required this.isPrivate,
    required this.heroTag,
    this.successMessage,
    this.onPressed,
    this.popupObserver,
  });

  Future<void> _handleCreateNote(BuildContext context) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    final colors = happyColors(context);
    final message = successMessage ?? context.l10n.noteSavedSuccessfully;
    // NewNote pops with Note on successful save, and null on cancel/back.
    final Note? savedNote = await Navigator.push<Note>(
      context,
      MaterialPageRoute(
        builder: (context) => NewNote(isPrivate: isPrivate),
      ),
    );
    if (savedNote != null) {
      Util.showSaveSuccess(scaffoldMessenger, message, colors: colors);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SharedFab(
      icon: Icons.add,
      label: context.l10n.newNote,
      isPrivate: isPrivate,
      busy: false,
      mini: false,
      onPressed: onPressed ?? () => _handleCreateNote(context),
      heroTag: heroTag,
      popupObserver: popupObserver,
    );
  }
}
