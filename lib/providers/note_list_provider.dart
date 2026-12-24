import 'package:happy_notes/app_config.dart';
import 'package:flutter/foundation.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/provider_base.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/utils/operation_result.dart';
import 'package:happy_notes/utils/timezone_helper.dart';
import '../screens/components/list_grouper.dart';

/// Abstract base class for providers that manage paginated note lists with date grouping
abstract class NoteListProvider extends AuthAwareProvider {
  NoteListProvider() {
    TimezoneHelper.readiness.addListener(_onTimezoneReady);
  }

  void _onTimezoneReady() {
    notifyListeners();
  }

  @override
  void dispose() {
    TimezoneHelper.readiness.removeListener(_onTimezoneReady);
    super.dispose();
  }

  // Note list state
  List<Note> _notes = [];
  List<Note> get notes => _notes;

  // Pagination state
  int _currentPage = 1;
  int get currentPage => _currentPage;

  /// The page last asked for. [currentPage] only follows once it has loaded.
  int _requestedPage = 1;
  int get requestedPage => _requestedPage;

  int _totalNotes = 0;

  /// Changes when the list is cleared or swapped, so that a request or change
  /// made for the old list leaves the new one alone.
  int _listGeneration = 0;

  // Read pageSize dynamically from AppConfig so setting changes take effect
  int get _pageSize => AppConfig.pageSize;

  // Computed properties
  int get totalPages => _totalNotes <= 0 ? 1 : (_totalNotes / _pageSize).ceil();

  // Loading state
  bool _isLoading = false;
  bool get isLoading => _isLoading;

  String? _error;
  String? get error => _error;

  // Auto-pagination state
  bool _autoPageEnabled = true;
  bool get autoPageEnabled => _autoPageEnabled;

  bool _isAutoLoading = false;
  bool get isAutoLoading => _isAutoLoading;

  // Date grouping - automatically computed from notes
  Map<String, List<Note>> get groupedNotes {
    return ListGrouper.groupByDate(_notes, (note) => note.createdDate);
  }

  /// Abstract method that subclasses must implement to fetch notes
  /// This should call the appropriate service method for the specific note type
  Future<NotesResult> fetchNotes(int pageSize, int pageNumber);

  /// Hook for concrete providers to persist a successfully loaded page.
  @protected
  Future<void> onPageLoaded(int pageNumber, NotesResult result) async {}

  /// Whether [onPageLoaded] has side effects that must be awaited.
  @protected
  bool get shouldPersistLoadedPage => false;

  /// Whether a completed request still belongs to the active provider state.
  @protected
  bool shouldApplyPageResult(int pageNumber, NotesResult result) => true;

  /// Clean up a completed request that was discarded as stale.
  @protected
  Future<void> onPageDiscarded(int pageNumber, NotesResult result) async {}

  /// Abstract getter that subclasses must implement to provide NotesService
  NotesService get notesService;

  /// Navigate to a specific page
  Future<void> navigateToPage(int pageNumber) async {
    if (pageNumber > totalPages) return;
    await requestPage(pageNumber);
  }

  /// Load a page that can be past [totalPages], which is unknown until the
  /// first page of a list has loaded.
  @protected
  Future<void> requestPage(int pageNumber) async {
    if (pageNumber < 1 || _isLoading) return;

    final generation = _listGeneration;
    _requestedPage = pageNumber;
    final result = await executeWithErrorHandling<NotesResult>(
      operation: () => fetchNotes(_pageSize, pageNumber),
      setLoading: (loading) {
        if (generation == _listGeneration) _isLoading = loading;
      },
      setError: (error) {
        if (generation == _listGeneration) _error = error;
      },
      operationName: 'load page $pageNumber',
    );

    if (result != null) {
      if (generation != _listGeneration ||
          !shouldApplyPageResult(pageNumber, result)) {
        await onPageDiscarded(pageNumber, result);
        return;
      }
      _currentPage = pageNumber;
      _notes = result.notes;
      _totalNotes = result.totalNotes;
      _error = null;
      notifyListeners();
      if (shouldPersistLoadedPage) {
        await onPageLoaded(pageNumber, result);
      }
    }
  }

  /// Refresh current page
  Future<void> refresh() async {
    await navigateToPage(_currentPage);
  }

  /// Check if can auto-load next page
  bool canAutoLoadNext() {
    return _autoPageEnabled &&
        !_isLoading &&
        !_isAutoLoading &&
        _currentPage < totalPages;
  }

  /// Auto-load next page (triggered by pull-up gesture)
  Future<void> autoLoadNext() async {
    if (!canAutoLoadNext()) return;
    _isAutoLoading = true;
    notifyListeners();

    try {
      await navigateToPage(_currentPage + 1);
    } finally {
      _isAutoLoading = false;
      notifyListeners();
    }
  }

  /// Auto-load previous page (triggered by pull-down gesture)
  Future<void> autoLoadPrevious() async {
    if (!canAutoLoadPrevious()) return;
    _isAutoLoading = true;
    notifyListeners();

    try {
      await navigateToPage(_currentPage - 1);
    } finally {
      _isAutoLoading = false;
      notifyListeners();
    }
  }

  /// Check if can auto-load previous page
  bool canAutoLoadPrevious() {
    return _autoPageEnabled &&
        !_isLoading &&
        !_isAutoLoading &&
        _currentPage > 1;
  }

  /// Enable or disable auto-pagination
  void setAutoPageEnabled(bool enabled) {
    _autoPageEnabled = enabled;
    notifyListeners();
  }

  /// Delete a note with optimistic updates and rollback on failure
  Future<OperationResult<void>> deleteNote(int noteId) async {
    // Store original state for rollback
    final visibleNotes = _notes;
    final originalNotes = List<Note>.from(_notes);
    final originalTotalNotes = _totalNotes;
    final generation = _listGeneration;

    // Optimistic update - remove note immediately
    removeVisibleNote(noteId);

    try {
      // Call the delete service (subclasses can override this if needed)
      await performDelete(noteId);
      return OperationResult.success(null);
    } catch (e) {
      if (generation == _listGeneration) {
        // Rollback optimistic updates on failure. Refill the same list: a
        // subclass can share it with a cache of its own.
        visibleNotes
          ..clear()
          ..addAll(originalNotes);
        _notes = visibleNotes;
        _totalNotes = originalTotalNotes;
        notifyListeners();
      }

      final errorMessage = handleServiceError(e, 'delete note');
      return OperationResult.error(errorMessage);
    }
  }

  /// Remove a deleted note from the visible page and the total.
  @protected
  void removeVisibleNote(int noteId) {
    _notes.removeWhere((note) => note.id == noteId);
    if (_totalNotes > 0) _totalNotes--;
    notifyListeners();
  }

  /// Toggle note privacy with optimistic update and rollback on failure
  Future<OperationResult<void>> setNotePrivacy(
      int noteId, bool isPrivate) async {
    // Store original state for rollback
    final noteIndex = _notes.indexWhere((note) => note.id == noteId);
    if (noteIndex == -1) return OperationResult.error('Note not found');

    final originalNote = _notes[noteIndex];
    final generation = _listGeneration;

    // Optimistic update
    _notes[noteIndex] = originalNote.copyWith(isPrivate: isPrivate);
    notifyListeners();

    try {
      await notesService.setIsPrivate(noteId, isPrivate);
      return OperationResult.success(null);
    } catch (e) {
      if (generation == _listGeneration) {
        // Rollback on failure. Another page can have loaded meanwhile.
        final currentIndex = _notes.indexWhere((note) => note.id == noteId);
        if (currentIndex != -1) _notes[currentIndex] = originalNote;
        notifyListeners();
      }
      final errorMessage = handleServiceError(e, 'set note privacy');
      return OperationResult.error(errorMessage);
    }
  }

  /// Abstract method for performing the actual delete operation
  /// Subclasses should implement this to call the appropriate service method
  Future<void> performDelete(int noteId);

  /// Update note in local cache - pure client-side operation
  void updateLocalCache(Note updatedNote) {
    final noteIndex = notes.indexWhere((note) => note.id == updatedNote.id);
    if (noteIndex != -1) {
      notes[noteIndex] = updatedNote;
      notifyListeners();
    }
  }

  @override
  void clearNotesCache() {
    _listGeneration++;
    _notes.clear();
    _currentPage = 1;
    _requestedPage = 1;
    _totalNotes = 0;
    _isLoading = false;
    _error = null;
    _isAutoLoading = false;
    notifyListeners();
  }

  /// Bring the visible page and total in line with a local add or delete.
  /// A null [notes] keeps the visible list as it is.
  @protected
  void applyLocalChange({required int totalNotes, List<Note>? notes}) {
    _totalNotes = totalNotes;
    if (notes != null) _notes = notes;
    notifyListeners();
  }

  /// Show [notes], a list that the subclass keeps itself. Undoing a change to
  /// the previous list then leaves this one alone.
  @protected
  void showList(List<Note> notes) {
    _listGeneration++;
    _notes = notes;
    _totalNotes = notes.length;
    notifyListeners();
  }

  /// Clear a transient load error while retaining successfully rendered notes.
  @protected
  void clearListError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  /// Load initial data - called by onLogin in AuthAwareProvider
  Future<void> loadInitialData() async {
    if (_notes.isEmpty) {
      await navigateToPage(1);
    }
  }
}
