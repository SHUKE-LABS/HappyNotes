import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/services/dialog_services.dart';
import '../components/pagination_controls.dart';
import '../components/note_list/note_list.dart';
import '../components/note_list/note_list_callbacks.dart';
import '../components/floating_pagination.dart';
import '../../dependency_injection.dart';
import '../../providers/trash_provider.dart';
import '../../services/note_update_coordinator.dart';
import '../../utils/util.dart';
import '../../providers/note_list_provider.dart';
import '../../l10n/localizations.dart';
import '../../widgets/state_message.dart';

class TrashBinPage extends StatefulWidget {
  const TrashBinPage({super.key});

  @override
  TrashBinPageState createState() => TrashBinPageState();
}

class TrashBinPageState extends State<TrashBinPage> {
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_isInitialized) {
      _isInitialized = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigateToPage(1);
      });
    }
  }

  Future<void> _navigateToPage(int pageNumber) =>
      context.read<TrashProvider>().navigateToPage(pageNumber);

  /// The page shown, or the one that failed to load. Restores can leave fewer
  /// pages than that.
  int _pageNumber(TrashProvider trashProvider) =>
      min(trashProvider.requestedPage, trashProvider.totalPages);

  Future<void> _openNote(Note note) async {
    final trashProvider = context.read<TrashProvider>();
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => NoteDetail(
          note: note,
          onNoteRestored: () => trashProvider.applyNoteRestored(note.id),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 600;

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.trashBin),
        actions: [
          _buildPurgeDeletedButton(),
        ],
      ),
      body: isDesktop
          ? Column(
              children: [
                Expanded(
                  child: _buildBody(),
                ),
                Consumer<TrashProvider>(
                  builder: (context, trashProvider, child) {
                    if (trashProvider.totalPages > 1) {
                      return PaginationControls(
                        currentPage: _pageNumber(trashProvider),
                        totalPages: trashProvider.totalPages,
                        navigateToPage: _navigateToPage,
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ],
            )
          : Stack(
              children: [
                _buildBody(),
                Consumer<TrashProvider>(
                  builder: (context, trashProvider, child) {
                    if (trashProvider.totalPages > 1) {
                      return FloatingPagination(
                        currentPage: _pageNumber(trashProvider),
                        totalPages: trashProvider.totalPages,
                        navigateToPage: _navigateToPage,
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ],
            ),
    );
  }

  Widget _buildPurgeDeletedButton() {
    return Consumer<TrashProvider>(
      builder: (context, trashProvider, child) {
        final l10n = context.l10n;
        return IconButton(
          onPressed: trashProvider.isPurging
              ? null
              : () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final confirmed = await DialogService.showConfirmDialog(
                    context,
                    title: l10n.areYouSure,
                    text: l10n.deleteAllNotesWarning,
                  );
                  if (confirmed == true && mounted) {
                    final success = await trashProvider.purgeDeleted();
                    if (success) {
                      messenger.showSnackBar(
                        SnackBar(content: Text(l10n.allDeletedNotesPurged)),
                      );
                    } else {
                      Util.showError(messenger, l10n.failedToPurgeDeletedNotes);
                    }
                  }
                },
          icon: trashProvider.isPurging
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.delete_forever),
          tooltip: l10n.purgeAllDeletedNotes,
        );
      },
    );
  }

  Widget _buildBody() {
    return Consumer<TrashProvider>(
      builder: (context, trashProvider, child) {
        final l10n = context.l10n;
        final isQuiet = trashProvider.isReloadingVisibleNotes;
        if (trashProvider.isLoading && !isQuiet) {
          return const Center(child: CircularProgressIndicator());
        }

        if (trashProvider.error != null && !isQuiet) {
          return StateMessage(
            variant: StateMessageVariant.error,
            title: l10n.errorPrefix(trashProvider.error!),
            actionLabel: l10n.retry,
            onAction: () => _navigateToPage(_pageNumber(trashProvider)),
          );
        }

        if (trashProvider.notes.isEmpty) {
          return StateMessage(title: l10n.trashEmpty);
        }

        return ChangeNotifierProvider<NoteListProvider>.value(
          value: trashProvider,
          child: NoteList(
            groupedNotes: trashProvider.groupedNotes,
            showDateHeader: true,
            bottomClearance: 0,
            callbacks: ListItemCallbacks<Note>(
              onTap: _openNote,
              onDoubleTap: _openNote,
              onDelete: (note) async {
                final messenger = ScaffoldMessenger.of(context);
                final confirmed = await DialogService.showConfirmDialog(
                  context,
                  title: l10n.permanentlyDeleteNote,
                  text: l10n.permanentlyDeleteNoteWarning,
                );
                if (confirmed == true && mounted) {
                  // For now, we'll just show a message since permanent delete isn't implemented
                  messenger.showSnackBar(
                    SnackBar(content: Text(l10n.permanentDeleteNotImplemented)),
                  );
                }
              },
              onRestore: (note) async {
                final messenger = ScaffoldMessenger.of(context);
                final success = await trashProvider.undeleteNote(note.id);
                final homeUpdate = success
                    ? locator<NoteUpdateCoordinator>().notifyNoteRestored()
                    : null;
                if (success && mounted) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(l10n.noteRestored)),
                  );
                } else if (mounted) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(l10n.failedToRestoreNote)),
                  );
                }
                await homeUpdate;
              },
            ),
            noteCallbacks: NoteListCallbacks(
              onRefresh: () => _navigateToPage(_pageNumber(trashProvider)),
            ),
            config: const ListItemConfig(
              showDate: false,
              showAuthor: false,
              showRestoreButton: true,
              enableDismiss: false,
            ),
          ),
        );
      },
    );
  }
}
