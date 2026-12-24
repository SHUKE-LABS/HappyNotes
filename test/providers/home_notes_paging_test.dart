import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/services/home_notes_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/fake_notes_server.dart';
import '../test_helpers/seq_logger_setup.dart';

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  setUp(() {
    setupSeqLoggerForTesting();
    SharedPreferences.setMockInitialValues({});
    AppConfig.setConfigValue(AppConstants.pageSize, '10');
    UserSession().id = fakeUserId;
    UserSession().userSettings = [
      UserSettings(
        id: 1,
        userId: fakeUserId,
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

  Future<NotesProvider> start(FakeNotesServer server,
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
        final server = FakeNotesServer(30);
        final provider = await start(server, pages: [1, 2]);
        await provider.loadPage(page);
        final id = provider.notes[4].id;
        server.pageRequests.clear();

        provider.updateLocalCache(fakeNote(id, content: 'edited'));
        await provider.loadPage(3 - page);
        await provider.loadPage(page);

        expect(provider.notes[4].content, 'edited');
        expect(server.pageRequests, isEmpty);
      });
    }

    test('a privacy change is current after returning', () async {
      final server = FakeNotesServer(30);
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
      final server = FakeNotesServer(30);
      final provider = await start(server, pages: [1, 2]);
      final id = provider.notes[4].id;
      server.holdPrivacy = Completer<void>();

      final change = provider.setNotePrivacy(id, true);
      await provider.loadPage(2);
      server.holdPrivacy!.complete();
      await change;
      await provider.loadPage(1);

      expect(provider.notes[4].isPrivate, isTrue);
      final saved = await HomeNotesCache().read(fakeUserId);
      expect(saved!.firstPage[4].isPrivate, isTrue);
    });
  });

  group('every page after a local change', () {
    final changes =
        <String, Future<void> Function(NotesProvider, FakeNotesServer)>{
      'an add': (provider, server) => provider.addNote('added'),
      'a back-dated add': (provider, server) {
        server.nextCreatedAt = fakeBaseTime + 5;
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
            final server = FakeNotesServer(count);
            final provider = await start(server, pages: pages);

            await change.value(provider, server);

            expect(await visitEveryHomePage(provider), server.ids);
          });

          test(
              '${change.key}, pages $pages cached, $count notes, '
              'after a restart', () async {
            final server = FakeNotesServer(count);
            final provider = await start(server, pages: pages);
            await change.value(provider, server);

            final restarted = NotesProvider(server);
            await restarted.ensureInitialData();
            await _settle();

            expect(await visitEveryHomePage(restarted), server.ids);
          });
        }
      }
    }

    test('the visible page and page count follow the change', () async {
      final server = FakeNotesServer(30);
      final provider = await start(server, pages: [1, 2, 3]);

      await provider.addNote('added');
      expect(provider.notes.map((note) => note.id), server.ids.take(10));
      expect(provider.totalPages, 4);

      await provider.deleteNote(server.ids[4]);
      expect(provider.notes.map((note) => note.id), server.ids.take(10));
      expect(provider.totalPages, 3);
    });

    test('an undelete from page 2 brings the note back to page 1', () async {
      final server = FakeNotesServer(30);
      final provider = await start(server, pages: [1, 2]);
      await provider.deleteNote(28);
      await provider.loadPage(1);
      await provider.loadPage(2);

      expect(await provider.undeleteNote(28), isTrue);

      expect(await visitEveryHomePage(provider), server.ids);
    });

    test('a delete of an unknown, already deleted note keeps the total',
        () async {
      // 31 notes remain. Counting the delete twice would hide page 4.
      final server = FakeNotesServer(32);
      final provider = await start(server);
      await provider.deleteNote(server.ids[4]);
      final deleted = server.trash.single.id;
      await visitEveryHomePage(provider);

      await provider.deleteNote(deleted);

      expect(provider.totalPages, 4);
      expect(await visitEveryHomePage(provider), server.ids);
    });

    test('a page response older than an add is not used', () async {
      final server = FakeNotesServer(30);
      final provider = await start(server);
      server.holdPages = Completer<void>();

      final load = provider.loadPage(2);
      await _settle();
      await provider.addNote('added');
      server.holdPages!.complete();
      await load;

      expect(
          provider.notes.map((note) => note.id), server.ids.skip(10).take(10));
      expect(await visitEveryHomePage(provider), server.ids);
    });
  });

  group('launch with an incomplete page 1', () {
    late FakeNotesServer server;

    setUp(() async {
      server = FakeNotesServer(30);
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
