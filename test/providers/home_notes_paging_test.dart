import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/models/note_model.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/services/home_notes_cache.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/seq_logger_setup.dart';

const int _userId = 7;
const int _baseTime = 1700000000;

Note _note(int id, {int? createdAt, String? content}) => Note(
      id: id,
      userId: _userId,
      content: content ?? 'note $id',
      isPrivate: false,
      isLong: false,
      isMarkdown: false,
      createdAt: createdAt ?? _baseTime + id,
      tags: const [],
    );

/// A server that pages over its own list, so tests compare against the truth.
class _FakeServer extends NotesService {
  _FakeServer(int count) {
    for (var id = 1; id <= count; id++) {
      notes.add(_note(id));
    }
  }

  final List<Note> notes = [];
  final List<int> pageRequests = [];
  int? nextCreatedAt;
  bool offline = false;

  /// Holds page responses back after the server has computed them.
  Completer<void>? holdPages;
  Completer<void>? holdPrivacy;

  List<int> get ids => _sorted.map((note) => note.id).toList();

  List<Note> get _sorted => [...notes]..sort((a, b) {
      final created = b.createdAt.compareTo(a.createdAt);
      return created != 0 ? created : b.id.compareTo(a.id);
    });

  @override
  Future<NotesResult> myLatest(int pageSize, int pageNumber) async {
    pageRequests.add(pageNumber);
    if (offline) throw Exception('offline');
    final page =
        _sorted.skip((pageNumber - 1) * pageSize).take(pageSize).toList();
    final result = NotesResult(page, notes.length);
    await holdPages?.future;
    return result;
  }

  @override
  Future<NotesResult> myChangedSince(
          int since, int pageSize, int pageNumber) async =>
      NotesResult([], 0);

  @override
  Future<Note> post(NoteModel noteModel) async {
    final id = notes.fold(0, (max, note) => note.id > max ? note.id : max) + 1;
    final note =
        _note(id, createdAt: nextCreatedAt, content: noteModel.content);
    notes.add(note);
    return note;
  }

  @override
  Future<int> delete(int noteId) async {
    notes.removeWhere((note) => note.id == noteId);
    return noteId;
  }

  @override
  Future<int> undelete(int noteId) async {
    notes.add(_note(noteId));
    return noteId;
  }

  @override
  Future<int> setIsPrivate(int noteId, bool isPrivate) async {
    await holdPrivacy?.future;
    final index = notes.indexWhere((note) => note.id == noteId);
    notes[index] = notes[index].copyWith(isPrivate: isPrivate);
    return noteId;
  }
}

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 10));

Future<List<int>> _visitEveryPage(NotesProvider provider) async {
  final seen = <int>[];
  await provider.loadPage(1);
  for (var page = 1; page <= provider.totalPages; page++) {
    await provider.loadPage(page);
    expect(provider.currentPage, page);
    seen.addAll(provider.notes.map((note) => note.id));
  }
  return seen;
}

void main() {
  setUp(() {
    setupSeqLoggerForTesting();
    SharedPreferences.setMockInitialValues({});
    AppConfig.setConfigValue(AppConstants.pageSize, '10');
    UserSession().id = _userId;
    UserSession().userSettings = [
      UserSettings(
        id: 1,
        userId: _userId,
        settingName: AppConstants.pageSize,
        settingValue: '10',
      ),
    ];
  });

  tearDown(() {
    UserSession().id = null;
    UserSession().userSettings = null;
    AppConfig.clearConfigOverrides();
  });

  Future<NotesProvider> start(_FakeServer server,
      {List<int> pages = const [1]}) async {
    final provider = NotesProvider(server);
    await provider.ensureInitialData();
    await _settle();
    for (final page in pages) {
      await provider.loadPage(page);
    }
    await provider.loadPage(1);
    return provider;
  }

  group('edit and privacy change', () {
    for (final page in [1, 2]) {
      test('an edited note on page $page is current after returning', () async {
        final server = _FakeServer(30);
        final provider = await start(server, pages: [1, 2]);
        await provider.loadPage(page);
        final id = provider.notes[4].id;
        server.pageRequests.clear();

        provider.updateLocalCache(_note(id, content: 'edited'));
        await provider.loadPage(3 - page);
        await provider.loadPage(page);

        expect(provider.notes[4].content, 'edited');
        expect(server.pageRequests, isEmpty);
      });
    }

    test('a privacy change is current after returning', () async {
      final server = _FakeServer(30);
      final provider = await start(server, pages: [1, 2]);
      final id = provider.notes[4].id;
      server.pageRequests.clear();

      final result = await provider.setNotePrivacy(id, true);
      await provider.loadPage(2);
      await provider.loadPage(1);

      expect(result.isSuccess, isTrue);
      expect(provider.notes[4].isPrivate, isTrue);
      expect(server.pageRequests, isEmpty);
    });

    test('a privacy change that completes on another page is kept', () async {
      final server = _FakeServer(30);
      final provider = await start(server, pages: [1, 2]);
      final id = provider.notes[4].id;
      server.holdPrivacy = Completer<void>();

      final change = provider.setNotePrivacy(id, true);
      await provider.loadPage(2);
      server.holdPrivacy!.complete();
      await change;
      await provider.loadPage(1);

      expect(provider.notes[4].isPrivate, isTrue);
      final saved = await HomeNotesCache().read(_userId);
      expect(saved!.firstPage[4].isPrivate, isTrue);
    });
  });

  group('every page after a local change', () {
    final changes = <String, Future<void> Function(NotesProvider, _FakeServer)>{
      'an add': (provider, server) => provider.addNote('added'),
      'a back-dated add': (provider, server) {
        server.nextCreatedAt = _baseTime + 5;
        return provider.addNote('back-dated');
      },
      'a delete from page 1': (provider, server) =>
          provider.deleteNote(server.ids[4]),
      'a delete of an uncached note': (provider, server) =>
          provider.deleteNote(server.ids[14]),
      'a delete then an add': (provider, server) async {
        await provider.deleteNote(server.ids[4]);
        await provider.addNote('added');
      },
    };
    const cachedPages = <List<int>>[
      [1],
      [1, 2, 3],
      [1, 3],
    ];

    for (final change in changes.entries) {
      for (final pages in cachedPages) {
        for (final count in [25, 30, 40]) {
          test('${change.key}, pages $pages cached, $count notes', () async {
            final server = _FakeServer(count);
            final provider = await start(server, pages: pages);

            await change.value(provider, server);

            expect(await _visitEveryPage(provider), server.ids);
          });

          test(
              '${change.key}, pages $pages cached, $count notes, '
              'after a restart', () async {
            final server = _FakeServer(count);
            final provider = await start(server, pages: pages);
            await change.value(provider, server);

            final restarted = NotesProvider(server);
            await restarted.ensureInitialData();
            await _settle();

            expect(await _visitEveryPage(restarted), server.ids);
          });
        }
      }
    }

    test('the visible page and page count follow the change', () async {
      final server = _FakeServer(30);
      final provider = await start(server, pages: [1, 2, 3]);

      await provider.addNote('added');
      expect(provider.notes.map((note) => note.id), server.ids.take(10));
      expect(provider.totalPages, 4);

      await provider.deleteNote(server.ids[4]);
      expect(provider.notes.map((note) => note.id), server.ids.take(10));
      expect(provider.totalPages, 3);
    });

    test('an undelete from page 2 brings the note back to page 1', () async {
      final server = _FakeServer(30);
      final provider = await start(server, pages: [1, 2]);
      await provider.deleteNote(28);
      await provider.loadPage(1);
      await provider.loadPage(2);

      expect(await provider.undeleteNote(28), isTrue);

      expect(await _visitEveryPage(provider), server.ids);
    });

    test('a page response older than an add is not used', () async {
      final server = _FakeServer(30);
      final provider = await start(server);
      server.holdPages = Completer<void>();

      final load = provider.loadPage(2);
      await _settle();
      await provider.addNote('added');
      server.holdPages!.complete();
      await load;

      expect(
          provider.notes.map((note) => note.id), server.ids.skip(10).take(10));
      expect(await _visitEveryPage(provider), server.ids);
    });
  });

  group('launch with an incomplete page 1', () {
    late _FakeServer server;

    setUp(() async {
      server = _FakeServer(30);
      final provider = await start(server);
      await provider.deleteNote(server.ids[4]);
      server.pageRequests.clear();
    });

    test('shows it first, then replaces it with one refresh', () async {
      server.holdPages = Completer<void>();
      final restarted = NotesProvider(server);
      await restarted.ensureInitialData();
      await _settle();

      expect(restarted.notes, hasLength(9));
      expect(restarted.isRefreshingVisibleNotes, isTrue);

      server.holdPages!.complete();
      await _settle();

      expect(restarted.notes.map((note) => note.id), server.ids.take(10));
      expect(restarted.isRefreshingVisibleNotes, isFalse);
      expect(server.pageRequests, [1]);
    });

    test('keeps the cached notes when the refresh fails', () async {
      server.offline = true;
      final restarted = NotesProvider(server);
      await restarted.ensureInitialData();
      await _settle();

      expect(restarted.notes, hasLength(9));
      expect(restarted.listError, isNull);
      expect(server.pageRequests, [1]);
    });
  });
}
