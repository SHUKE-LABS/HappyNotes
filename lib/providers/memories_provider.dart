import 'dart:async';

import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/providers/note_list_provider.dart';
import 'package:happy_notes/utils/operation_result.dart';

/// A list of memories and the state of the request that loads it.
class _MemoryList {
  List<Note> notes = [];
  String? error;

  /// The running load, or null.
  Future<void>? loading;

  /// Whether the running request may miss a newer change, so that its response
  /// must be dropped and one more request must follow.
  bool isOutdated = false;
}

/// Holds the list of the Memories tab and one list for each day.
///
/// Day pages can lie on top of each other. The current date is the day of the
/// topmost one, and [deleteNote] and [setNotePrivacy] act on its list.
class MemoriesProvider extends NoteListProvider {
  final NotesService _notesService;

  String _currentDateString = '';

  // Clearing replaces these lists, so that a late response from an earlier
  // session only reaches a list that nobody shows.
  _MemoryList _tab = _MemoryList();
  final Map<String, _MemoryList> _days = {};

  MemoriesProvider(this._notesService) {
    setAutoPageEnabled(false); // Disable pagination for memories
  }

  @override
  NotesService get notesService => _notesService;

  /// Ignores the pagination parameters, since the memoriesOn API has no pages.
  @override
  Future<NotesResult> fetchNotes(int pageSize, int pageNumber) async {
    if (_currentDateString.isEmpty) return NotesResult([], 0);
    return await _notesService.memoriesOn(_currentDateString);
  }

  @override
  Future<void> performDelete(int noteId) async {
    await _notesService.delete(noteId);
    _tab.notes.removeWhere((note) => note.id == noteId);
  }

  List<Note> get memories => _tab.notes;

  @override
  bool get isLoading => _tab.loading != null;

  @override
  String? get error => _tab.error;

  @override
  void clearNotesCache() {
    _tab = _MemoryList();
    _days.clear();
    _currentDateString = '';
    super.clearNotesCache();
  }

  /// Load the list of the Memories tab. Its notes stay until the new ones
  /// arrive.
  Future<void> loadMemories() => _load(_tab, _notesService.memories);

  /// Load the list of a day. Its notes stay until the new ones arrive.
  Future<void> loadMemoriesForDate(String dateString) => _load(
        _days.putIfAbsent(dateString, _MemoryList.new),
        () => _notesService.memoriesOn(dateString),
      );

  /// Completes once [list] holds data requested after this call, or once that
  /// request has failed.
  Future<void> _load(_MemoryList list, Future<NotesResult> Function() request) {
    final running = list.loading;
    if (running != null) {
      list.isOutdated = true;
      return running;
    }

    final loading = _fetch(list, request).whenComplete(() {
      list.loading = null;
      notifyListeners();
    });
    list.loading = loading;
    notifyListeners();
    return loading;
  }

  Future<void> _fetch(
      _MemoryList list, Future<NotesResult> Function() request) async {
    do {
      list.isOutdated = false;
      try {
        final result = await request();
        if (list.isOutdated) continue;
        list.notes = result.notes;
        list.error = null;
        if (identical(list, _days[_currentDateString])) showList(list.notes);
      } catch (e) {
        list.error = handleServiceError(e, 'load memories');
      }
    } while (list.isOutdated);
  }

  @override
  Future<OperationResult<void>> deleteNote(int noteId) =>
      _changeCurrentDay(() => super.deleteNote(noteId));

  @override
  Future<OperationResult<void>> setNotePrivacy(int noteId, bool isPrivate) =>
      _changeCurrentDay(() => super.setNotePrivacy(noteId, isPrivate));

  /// Run a change on the current day. A load that overlaps it can bring back
  /// the state before the change, and a failed change is not undone once
  /// another list is shown. Either way the day must be loaded again.
  Future<OperationResult<void>> _changeCurrentDay(
      Future<OperationResult<void>> Function() change) async {
    final dateString = _currentDateString;
    final day = _days[dateString];
    final notesBefore = notes;

    final result = await change();

    final isCleared = !identical(day, _days[dateString]);
    if (day != null &&
        !isCleared &&
        (day.loading != null || !identical(notes, notesBefore))) {
      unawaited(loadMemoriesForDate(dateString));
    }
    return result;
  }

  /// Get memories for a specific date
  Future<NotesResult?> memoriesOn(String dateString) async {
    try {
      return await _notesService.memoriesOn(dateString);
    } catch (e) {
      handleServiceError(e, 'load memories for date');
      return null;
    }
  }

  /// Get cached memories for a specific date
  List<Note> memoriesOnDate(String dateString) =>
      _days[dateString]?.notes ?? [];

  /// Check if memories are currently loading for a specific date
  bool isLoadingForDate(String dateString) =>
      _days[dateString]?.loading != null;

  /// Get error message for a specific date, if any
  String? getErrorForDate(String dateString) => _days[dateString]?.error;

  /// Add a new memory to a specific date cache
  void addMemoryToDate(String dateString, Note newNote) {
    final notes = _days.putIfAbsent(dateString, _MemoryList.new).notes;
    if (notes.any((note) => note.id == newNote.id)) return;

    // Newest first
    notes.add(newNote);
    notes.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    notifyListeners();
  }

  /// Update a memory in a specific date cache
  void updateMemoryForDate(String dateString, Note updatedNote) {
    final day = _days[dateString];
    if (day == null) return;

    // A running request can have read the note before this update.
    if (day.loading != null) day.isOutdated = true;

    final index = day.notes.indexWhere((note) => note.id == updatedNote.id);
    if (index != -1) {
      day.notes[index] = updatedNote;
      notifyListeners();
    }
  }

  /// Remove a memory from a specific date cache
  void removeMemoryFromDate(String dateString, int noteId) {
    final notes = _days[dateString]?.notes;
    if (notes == null) return;

    final originalLength = notes.length;
    notes.removeWhere((note) => note.id == noteId);
    if (notes.length < originalLength) {
      notifyListeners();
    }
  }

  /// Make [dateString] the day that [deleteNote] and [setNotePrivacy] act on.
  void setCurrentDate(String dateString) {
    _currentDateString = dateString;
    showList(_days.putIfAbsent(dateString, _MemoryList.new).notes);
  }
}
