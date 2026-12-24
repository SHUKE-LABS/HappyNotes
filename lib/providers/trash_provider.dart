import 'dart:async';

import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/providers/note_list_provider.dart';

/// A reload after a restore.
class _Reload {
  late final Future<void> done;

  /// The page the user asked for meanwhile, to load once this is done.
  int? queuedPage;
}

/// Provider for managing trash bin functionality
/// Handles deleted notes with pagination, purge, and undelete operations
class TrashProvider extends NoteListProvider {
  final NotesService _notesService;

  bool _isPurging = false;

  /// The running reload, or null.
  _Reload? _reload;
  int _restoreCount = 0;

  TrashProvider(this._notesService);

  @override
  NotesService get notesService => _notesService;

  // Additional getters for trash-specific functionality
  List<Note> get trashedNotes => notes; // Alias for compatibility
  bool get isPurging => _isPurging;

  /// True while a reload after a restore runs behind notes that are already
  /// shown, so the page can keep them visible instead of a full-page spinner.
  bool get isReloadingVisibleNotes => _reload != null && notes.isNotEmpty;

  @override
  Future<NotesResult> fetchNotes(int pageSize, int pageNumber) async {
    // A response that a restore overtook may still list the restored note.
    NotesResult result;
    int restoreCount;
    do {
      restoreCount = _restoreCount;
      result = await _notesService.latestDeleted(pageSize, pageNumber);
    } while (restoreCount != _restoreCount);
    return result;
  }

  /// During a reload after a restore, this waits for its turn. The page asked
  /// for last is then the one that loads.
  @override
  Future<void> navigateToPage(int pageNumber) async {
    final reload = _reload;
    if (reload != null) {
      reload.queuedPage = pageNumber;
      await reload.done;
      if (reload.queuedPage != pageNumber) return;
      reload.queuedPage = null;
      return navigateToPage(pageNumber);
    }
    if (pageNumber > totalPages) return;
    await _loadPage(pageNumber);
  }

  /// Load a page, or the last one if that page no longer exists.
  Future<void> _loadPage(int pageNumber) async {
    await requestPage(pageNumber);
    while (!isLoading && error == null && currentPage > totalPages) {
      await requestPage(totalPages);
    }
  }

  @override
  void clearNotesCache() {
    _reload?.queuedPage = null;
    _reload = null;
    super.clearNotesCache();
  }

  /// Apply a restore that already succeeded on the server: remove the note and
  /// reload the page, which the next page's notes can now fill.
  ///
  /// The other notes stay visible during the reload, and also if it fails.
  Future<void> applyNoteRestored(int noteId) async {
    _restoreCount++;
    if (notes.any((note) => note.id == noteId)) removeVisibleNote(noteId);

    // A running load asks again, see [fetchNotes].
    final running = _reload;
    if (running != null) return running.done;
    if (isLoading) return;

    final reload = _reload = _Reload();
    reload.done = _runReload(reload);
    await reload.done;
  }

  Future<void> _runReload(_Reload reload) async {
    await _loadPage(currentPage);
    if (!identical(_reload, reload)) return;
    if (notes.isNotEmpty) clearListError();
    _reload = null;
    notifyListeners();
  }

  @override
  Future<void> performDelete(int noteId) async {
    // For trash, "delete" means permanently delete (not implemented here)
    // This shouldn't be called for trash items
    throw UnimplementedError('Use purgeDeleted or undeleteNote instead');
  }

  /// Purge all deleted notes permanently
  Future<bool> purgeDeleted() async {
    bool success = false;

    await executeWithErrorHandling<void>(
      operation: () async {
        await _notesService.purgeDeleted();
        success = true;
      },
      setLoading: (loading) => _isPurging = loading,
      setError: (error) => {}, // Error handling done by base class
      operationName: 'purge deleted notes',
      onSuccess: () => clearNotesCache(),
    );

    return success;
  }

  /// Undelete a note (restore from trash). Completes before the reload that
  /// follows it.
  Future<bool> undeleteNote(int noteId) async {
    bool success = false;

    await executeWithErrorHandling<int>(
      operation: () async {
        final restoredId = await _notesService.undelete(noteId);
        success = true;
        return restoredId;
      },
      setLoading: (loading) => {}, // Skip loading state for undelete
      setError: (error) => {}, // Error handling done by base class
      operationName: 'undelete note',
      onSuccess: () => unawaited(applyNoteRestored(noteId)),
    );

    return success;
  }

  /// Get a specific note (including deleted ones)
  Future<Note?> getNote(int noteId) async {
    try {
      return await _notesService.get(noteId);
    } catch (e) {
      handleServiceError(e, 'get deleted note');
      return null;
    }
  }
}
