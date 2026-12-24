import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/note_model.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/services/notes_services.dart';

const int fakeUserId = 7;
const int fakeBaseTime = 1700000000;

Note fakeNote(int id, {int? createdAt, String? content, int? userId}) => Note(
      id: id,
      userId: userId ?? fakeUserId,
      content: content ?? 'note $id',
      isPrivate: false,
      isLong: false,
      isMarkdown: false,
      createdAt: createdAt ?? fakeBaseTime + id,
      tags: const [],
    );

/// A server that pages over its own list, so tests compare against the truth.
class FakeNotesServer extends NotesService {
  FakeNotesServer(int count) {
    for (var id = 1; id <= count; id++) {
      notes.add(fakeNote(id));
    }
  }

  final List<Note> notes = [];
  final List<Note> trash = [];

  /// Another user's notes. Only search, tag and memories lists show them.
  final List<Note> foreignNotes = [];

  /// Page numbers requested by Home.
  final List<int> pageRequests = [];
  final List<int> deleteRequests = [];
  int? nextCreatedAt;
  bool offline = false;

  /// Makes every delete, restore and privacy change fail.
  bool rejectChanges = false;

  /// Holds page responses back after the server has computed them.
  Completer<void>? holdPages;

  /// Page numbers requested by Trash.
  final List<int> trashRequests = [];
  bool trashOffline = false;

  /// Holds Trash responses back after the server has computed them.
  Completer<void>? holdTrash;
  Completer<void>? holdUndelete;
  Completer<void>? holdDelete;
  Completer<void>? holdPrivacy;

  List<int> get ids => _sorted.map((note) => note.id).toList();

  List<Note> get _sorted => _newestFirst(notes);

  List<Note> _newestFirst(List<Note> source) => [...source]..sort((a, b) {
      final created = b.createdAt.compareTo(a.createdAt);
      return created != 0 ? created : b.id.compareTo(a.id);
    });

  void _checkChange(int noteId) {
    if (rejectChanges) throw Exception('rejected');
    if (foreignNotes.any((note) => note.id == noteId)) {
      throw Exception('not your note');
    }
  }

  NotesResult _page(List<Note> source, int pageSize, int pageNumber) =>
      NotesResult(
          source.skip((pageNumber - 1) * pageSize).take(pageSize).toList(),
          source.length);

  @override
  Future<NotesResult> myLatest(int pageSize, int pageNumber) async {
    pageRequests.add(pageNumber);
    if (offline) throw Exception('offline');
    final result = _page(_sorted, pageSize, pageNumber);
    await holdPages?.future;
    return result;
  }

  @override
  Future<NotesResult> myChangedSince(
          int since, int pageSize, int pageNumber) async =>
      NotesResult([], 0);

  /// Search, tag and memories show every note on one page.
  NotesResult _allNotes() {
    final all = [...foreignNotes, ..._sorted];
    return NotesResult(all, all.length);
  }

  @override
  Future<NotesResult> searchNotes(
          String query, int pageSize, int pageNumber) async =>
      _allNotes();

  @override
  Future<NotesResult> tagNotes(
          String tag, int pageSize, int pageNumber) async =>
      _allNotes();

  @override
  Future<NotesResult> memoriesOn(String yyyyMMdd) async => _allNotes();

  @override
  Future<NotesResult> latestDeleted(int pageSize, int pageNumber) async {
    trashRequests.add(pageNumber);
    final fails = trashOffline;
    final result = _page(_newestFirst(trash), pageSize, pageNumber);
    await holdTrash?.future;
    if (fails) throw Exception('offline');
    return result;
  }

  @override
  Future<void> purgeDeleted() async {
    if (rejectChanges) throw Exception('rejected');
    trash.clear();
  }

  @override
  Future<Note> get(int noteId) async =>
      [...notes, ...trash].firstWhere((note) => note.id == noteId);

  @override
  Future<Note> post(NoteModel noteModel) async {
    final id = notes.fold(0, (max, note) => note.id > max ? note.id : max) + 1;
    final note =
        fakeNote(id, createdAt: nextCreatedAt, content: noteModel.content);
    notes.add(note);
    return note;
  }

  /// Like the real server, a repeated delete succeeds.
  @override
  Future<int> delete(int noteId) async {
    await holdDelete?.future;
    deleteRequests.add(noteId);
    _checkChange(noteId);
    trash.addAll(notes
        .where((note) => note.id == noteId)
        .map((note) => note.copyWith(deletedAt: fakeBaseTime + 1000)));
    notes.removeWhere((note) => note.id == noteId);
    return noteId;
  }

  @override
  Future<int> undelete(int noteId) async {
    await holdUndelete?.future;
    _checkChange(noteId);
    trash.removeWhere((note) => note.id == noteId);
    notes.add(fakeNote(noteId));
    return noteId;
  }

  @override
  Future<int> setIsPrivate(int noteId, bool isPrivate) async {
    await holdPrivacy?.future;
    _checkChange(noteId);
    final index = notes.indexWhere((note) => note.id == noteId);
    notes[index] = notes[index].copyWith(isPrivate: isPrivate);
    return noteId;
  }
}

/// The note ids on every Home page, visited in order from page 1.
Future<List<int>> visitEveryHomePage(NotesProvider provider) async {
  final seen = <int>[];
  await provider.loadPage(1);
  for (var page = 1; page <= provider.totalPages; page++) {
    await provider.loadPage(page);
    expect(provider.currentPage, page);
    seen.addAll(provider.notes.map((note) => note.id));
  }
  return seen;
}
