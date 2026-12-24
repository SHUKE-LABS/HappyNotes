import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/providers/app_state_provider.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:happy_notes/screens/trash_bin/trash_bin_page.dart';
import 'package:happy_notes/services/home_notes_cache.dart';
import 'package:happy_notes/services/note_update_coordinator.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/fake_notes_server.dart';
import '../test_helpers/seq_logger_setup.dart';

class _SignedInAuthProvider extends ChangeNotifier implements AuthProvider {
  @override
  bool get isAuthenticated => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final DateTime _day = DateTime(2023, 11, 15);
const String _dayKey = '20231115';

final Map<String, Widget Function()> _listScreens = {
  'Search': () => const SearchResultsPage(query: 'note'),
  'Tag': () => const TagNotes(tag: 'note', myNotesOnly: true),
  'Memories': () => MemoriesOnDay(date: _day),
};

void main() {
  late FakeNotesServer server;
  late NotesProvider home;
  late MemoriesProvider memories;
  late List<ChangeNotifier> providers;

  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  tearDown(() async {
    for (final provider in providers) {
      provider.dispose();
    }
    UserSession().id = null;
    UserSession().userSettings = null;
    AppConfig.clearConfigOverrides();
    await GetIt.instance.reset();
  });

  /// Home with [count] notes and only page 1 cached, behind [screen].
  Future<void> open(WidgetTester tester, Widget screen,
      {int count = 31, void Function(FakeNotesServer)? prepare}) async {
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

    server = FakeNotesServer(count);
    prepare?.call(server);
    final auth = _SignedInAuthProvider();
    home = NotesProvider(server);
    final search = SearchProvider(server);
    final tag = TagNotesProvider(server);
    memories = MemoriesProvider(server);
    final trash = TrashProvider(server);
    final appState = AppStateProvider(auth, home, search, tag, memories, trash);
    providers = [appState, auth, home, search, tag, memories, trash];
    GetIt.instance.registerSingleton<NoteUpdateCoordinator>(
        NoteUpdateCoordinator(appStateProvider: appState));

    await home.ensureInitialData();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NotesProvider>.value(value: home),
          ChangeNotifierProvider<SearchProvider>.value(value: search),
          ChangeNotifierProvider<TagNotesProvider>.value(value: tag),
          ChangeNotifierProvider<MemoriesProvider>.value(value: memories),
          ChangeNotifierProvider<TrashProvider>.value(value: trash),
        ],
        child: MaterialApp(home: screen),
      ),
    );
    await tester.pumpAndSettle();
    server.pageRequests.clear();
  }

  NoteList noteList(WidgetTester tester) =>
      tester.widget<NoteList>(find.byType(NoteList));

  Note listed(WidgetTester tester, int id) => noteList(tester)
      .groupedNotes
      .values
      .expand((notes) => notes)
      .firstWhere((note) => note.id == id);

  /// Run a row action the way a tap does, until its callback completes.
  Future<void> act(
    WidgetTester tester,
    int id,
    FutureOr<void> Function(Note)? Function(ListItemCallbacks<Note>) action,
  ) async {
    final callback = action(noteList(tester).callbacks)!;
    var done = false;
    unawaited(Future<void>.sync(() => callback(listed(tester, id)))
        .whenComplete(() => done = true));
    for (var i = 0; i < 20 && !done; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(done, isTrue);
  }

  /// A new provider on the stored data, as after an app restart.
  Future<NotesProvider> restart(WidgetTester tester) async {
    final restarted = NotesProvider(server);
    providers.add(restarted);
    await restarted.ensureInitialData();
    await tester.pump();
    return restarted;
  }

  Future<void> expectEveryPageMatches(WidgetTester tester) async {
    final restarted = await restart(tester);
    expect(await visitEveryHomePage(restarted), server.ids);
    expect(await visitEveryHomePage(home), server.ids);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  for (final screen in _listScreens.entries) {
    group('${screen.key} screen', () {
      for (final position in [4, 24]) {
        testWidgets('a delete of note ${position + 1} leaves Home',
            (tester) async {
          await open(tester, screen.value());
          final id = server.ids[position];

          await act(tester, id, (callbacks) => callbacks.onDelete);

          expect(server.ids, isNot(contains(id)));
          expect(home.notes.map((note) => note.id), isNot(contains(id)));
          await expectEveryPageMatches(tester);
          expect(server.deleteRequests, [id]);
          await finish(tester);
        });
      }

      testWidgets('a privacy change shows on Home without a request',
          (tester) async {
        await open(tester, screen.value());
        final id = server.ids[4];

        await act(tester, id, (callbacks) => callbacks.onTogglePrivacy);

        expect(home.notes[4].isPrivate, isTrue);
        final restarted = await restart(tester);
        expect(restarted.notes[4].id, id);
        expect(restarted.notes[4].isPrivate, isTrue);
        expect(server.pageRequests, isEmpty);
        await finish(tester);
      });

      testWidgets('a failed delete or privacy change leaves Home unchanged',
          (tester) async {
        await open(tester, screen.value());
        final before = List<Note>.of(home.notes);
        final savedBefore = (await HomeNotesCache().read(fakeUserId))!.toJson();
        server.rejectChanges = true;

        await act(tester, server.ids[4], (callbacks) => callbacks.onDelete);
        await act(
            tester, server.ids[4], (callbacks) => callbacks.onTogglePrivacy);

        expect(home.notes, before);
        expect(home.totalPages, 4);
        expect(
            (await HomeNotesCache().read(fakeUserId))!.toJson(), savedBefore);
        expect(server.pageRequests, isEmpty);
        await finish(tester);
      });

      testWidgets("a rejected delete of another user's note leaves Home",
          (tester) async {
        await open(tester, screen.value(),
            prepare: (server) =>
                server.foreignNotes.add(fakeNote(900, userId: fakeUserId + 1)));
        final savedBefore = (await HomeNotesCache().read(fakeUserId))!.toJson();

        await act(tester, 900, (callbacks) => callbacks.onDelete);

        expect(server.deleteRequests, [900]);
        expect(home.totalPages, 4);
        expect(
            (await HomeNotesCache().read(fakeUserId))!.toJson(), savedBefore);
        await expectEveryPageMatches(tester);
        await finish(tester);
      });
    });
  }

  group('a Memories day loaded before a change on Home', () {
    testWidgets('a repeated delete keeps every Home page', (tester) async {
      // 31 notes remain. Counting the delete twice would hide page 4.
      await open(tester, MemoriesOnDay(date: _day), count: 32);
      final id = server.ids[4];
      await home.deleteNote(id);
      await visitEveryHomePage(home);

      await act(tester, id, (callbacks) => callbacks.onDelete);

      expect(home.totalPages, 4);
      await expectEveryPageMatches(tester);
      await finish(tester);
    });

    testWidgets('a privacy change keeps the content on Home', (tester) async {
      await open(tester, MemoriesOnDay(date: _day));
      final id = server.ids[4];
      home.updateLocalCache(fakeNote(id, content: 'edited'));

      await act(tester, id, (callbacks) => callbacks.onTogglePrivacy);

      for (final provider in [home, await restart(tester)]) {
        expect(provider.notes[4].content, 'edited');
        expect(provider.notes[4].isPrivate, isTrue);
      }
      await finish(tester);
    });

    testWidgets('a failed delete keeps the note in the day', (tester) async {
      await open(tester, MemoriesOnDay(date: _day));
      final before = List<Note>.of(memories.memoriesOnDate(_dayKey));
      server.rejectChanges = true;

      await act(tester, server.ids[4], (callbacks) => callbacks.onDelete);

      expect(memories.memoriesOnDate(_dayKey), before);
      await finish(tester);
    });
  });

  group('Trash screen', () {
    void trashNote28(FakeNotesServer server) {
      server.trash.add(server.notes
          .firstWhere((note) => note.id == 28)
          .copyWith(deletedAt: fakeBaseTime + 1000));
      server.notes.removeWhere((note) => note.id == 28);
    }

    testWidgets('a restored note returns to Home', (tester) async {
      await open(tester, const TrashBinPage(), prepare: trashNote28);
      expect(home.notes.map((note) => note.id), isNot(contains(28)));

      await act(tester, 28, (callbacks) => callbacks.onRestore);

      expect(home.notes.map((note) => note.id), contains(28));
      await expectEveryPageMatches(tester);
      await finish(tester);
    });

    testWidgets('a failed restore leaves Home unchanged', (tester) async {
      await open(tester, const TrashBinPage(), prepare: trashNote28);
      final before = List<Note>.of(home.notes);
      final savedBefore = (await HomeNotesCache().read(fakeUserId))!.toJson();
      server.rejectChanges = true;

      await act(tester, 28, (callbacks) => callbacks.onRestore);

      expect(home.notes, before);
      expect((await HomeNotesCache().read(fakeUserId))!.toJson(), savedBefore);
      expect(server.pageRequests, isEmpty);
      await finish(tester);
    });
  });
}
