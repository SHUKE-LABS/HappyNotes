import 'dart:async';

import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/notes_result.dart';

import 'fake_notes_server.dart';

/// A server with a separate list for each tag, query or day (`yyyyMMdd`). The
/// Memories tab shows the list `memories`.
class FakeListServer extends FakeNotesServer {
  FakeListServer(this.lists) : super(0);

  final Map<String, List<Note>> lists;

  /// Every list request, as `name/page`.
  final List<String> listRequests = [];

  /// Holds back the responses for a list.
  final Map<String, Completer<void>> holdLists = {};

  /// Lists whose requests fail.
  final Set<String> failingLists = {};

  Completer<void>? holdDelete;

  Future<NotesResult> _list(String name, int pageSize, int pageNumber) async {
    listRequests.add('$name/$pageNumber');
    final fails = failingLists.contains(name);
    final all = lists[name] ?? [];
    final result = NotesResult(all.skip((pageNumber - 1) * pageSize).take(pageSize).toList(), all.length);
    await holdLists[name]?.future;
    if (fails) throw Exception('$name failed');
    return result;
  }

  @override
  Future<NotesResult> searchNotes(String query, int pageSize, int pageNumber) => _list(query, pageSize, pageNumber);

  @override
  Future<NotesResult> tagNotes(String tag, int pageSize, int pageNumber) => _list(tag, pageSize, pageNumber);

  @override
  Future<NotesResult> memories() => _list('memories', 1000, 1);

  @override
  Future<NotesResult> memoriesOn(String yyyyMMdd) => _list(yyyyMMdd, 1000, 1);

  @override
  Future<Note> get(int noteId) async => lists.values.expand((list) => list).firstWhere((note) => note.id == noteId);

  Note _change(int noteId, Note Function(Note) change) {
    late Note changed;
    for (final list in lists.values) {
      final index = list.indexWhere((note) => note.id == noteId);
      if (index != -1) list[index] = changed = change(list[index]);
    }
    return changed;
  }

  @override
  Future<Note?> update(int noteId, String content, bool isPrivate, bool isMarkdown) async =>
      _change(noteId, (note) => note.copyWith(content: content, isPrivate: isPrivate, isMarkdown: isMarkdown));

  @override
  Future<int> setIsPrivate(int noteId, bool isPrivate) async {
    if (rejectChanges) throw Exception('rejected');
    _change(noteId, (note) => note.copyWith(isPrivate: isPrivate));
    return noteId;
  }

  @override
  Future<int> delete(int noteId) async {
    await holdDelete?.future;
    final id = await super.delete(noteId);
    for (final list in lists.values) {
      list.removeWhere((note) => note.id == noteId);
    }
    return id;
  }
}
