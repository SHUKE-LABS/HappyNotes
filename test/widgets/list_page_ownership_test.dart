import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/providers/app_state_provider.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/note_list_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/components/pagination_controls.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:happy_notes/services/note_update_coordinator.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/fake_list_server.dart';
import '../test_helpers/fake_notes_server.dart';
import '../test_helpers/seq_logger_setup.dart';

class _SignedInAuthProvider extends ChangeNotifier implements AuthProvider {
  @override
  bool get isAuthenticated => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final Map<String, Widget Function(String)> _pages = {
  'Tag': (name) => TagNotes(tag: name, myNotesOnly: true),
  'Search': (name) => SearchResultsPage(query: name),
};

List<int> _range(int first, int last) => [for (var id = first; id <= last; id++) id];

void main() {
  late FakeListServer server;
  late SearchProvider search;
  late TagNotesProvider tag;
  late List<ChangeNotifier> providers;
  late GlobalKey<NavigatorState> navigator;

  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  tearDown(() async {
    for (final provider in providers) {
      provider.dispose();
    }
    UserSession().id = null;
    AppConfig.clearConfigOverrides();
    await GetIt.instance.reset();
  });

  /// An app with 25 notes in `aaa` (three pages) and 5 in `bbb`.
  Future<void> start(WidgetTester tester) async {
    setupSeqLoggerForTesting();
    SharedPreferences.setMockInitialValues({});
    AppConfig.setConfigValue(AppConstants.pageSize, '10');
    UserSession().id = fakeUserId;

    server = FakeListServer({
      'aaa': [for (final id in _range(101, 125)) fakeNote(id)],
      'bbb': [for (final id in _range(201, 205)) fakeNote(id)],
    });
    final auth = _SignedInAuthProvider();
    final home = NotesProvider(server);
    search = SearchProvider(server);
    tag = TagNotesProvider(server);
    final memories = MemoriesProvider(server);
    final trash = TrashProvider(server);
    final appState = AppStateProvider(auth, home, search, tag, memories, trash);
    providers = [appState, auth, home, search, tag, memories, trash];
    GetIt.instance.registerSingleton<NoteUpdateCoordinator>(NoteUpdateCoordinator(appStateProvider: appState));

    navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NotesProvider>.value(value: home),
          ChangeNotifierProvider<SearchProvider>.value(value: search),
          ChangeNotifierProvider<TagNotesProvider>.value(value: tag),
          ChangeNotifierProvider<MemoriesProvider>.value(value: memories),
          ChangeNotifierProvider<TrashProvider>.value(value: trash),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [UserSession.routeObserver],
          home: const SizedBox(),
        ),
      ),
    );
  }

  /// Let a page transition end. A loading indicator never settles.
  Future<void> transition(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> push(WidgetTester tester, Widget page) async {
    unawaited(navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => page)));
    await transition(tester);
  }

  Future<void> pop(WidgetTester tester) async {
    navigator.currentState!.pop();
    await transition(tester);
  }

  NoteList noteList(WidgetTester tester) => tester.widget<NoteList>(find.byType(NoteList));

  List<int> shown(WidgetTester tester) =>
      noteList(tester).groupedNotes.values.expand((notes) => notes).map((note) => note.id).toList();

  void startDelete(WidgetTester tester, int id) {
    final Note note = noteList(tester).groupedNotes.values.expand((notes) => notes).firstWhere((note) => note.id == id);
    noteList(tester).callbacks.onDelete!(note);
  }

  void expectPages(WidgetTester tester, int page, int total) {
    final control = tester.widget<PaginationControls>(find.byType(PaginationControls));
    expect((control.currentPage, control.totalPages), (page, total));
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  for (final entry in _pages.entries) {
    final page = entry.value;
    NoteListProvider provider() => entry.key == 'Tag' ? tag : search;

    group('${entry.key} page', () {
      testWidgets('shows its own page again after another one closes', (tester) async {
        await start(tester);
        await push(tester, page('aaa'));
        await tester.tap(find.text('Next'));
        await transition(tester);
        await push(tester, page('bbb'));
        expect(shown(tester), _range(201, 205));

        await pop(tester);

        expect(shown(tester), _range(111, 120));
        expectPages(tester, 2, 3);

        startDelete(tester, 113);
        await transition(tester);

        expect(server.deleteRequests, [113]);
        expect(shown(tester), isNot(contains(113)));
        expect(shown(tester), containsAll(<int>[111, 112, 114]));
        expectPages(tester, 2, 3);
        await finish(tester);
      });

      testWidgets('returns to a page reached by pulling up', (tester) async {
        await start(tester);
        await push(tester, page('aaa'));
        await provider().autoLoadNext();
        await transition(tester);
        expectPages(tester, 2, 3);

        await push(tester, page('bbb'));
        await pop(tester);

        expect(shown(tester), _range(111, 120));
        expectPages(tester, 2, 3);
        await finish(tester);
      });

      testWidgets('returns to its page number from the same list', (tester) async {
        await start(tester);
        await push(tester, page('aaa'));
        await tester.tap(find.text('Next'));
        await transition(tester);
        await push(tester, page('aaa'));
        expect(shown(tester), _range(101, 110));

        await pop(tester);

        expect(shown(tester), _range(111, 120));
        expectPages(tester, 2, 3);
        await finish(tester);
      });

      for (final fails in [false, true]) {
        testWidgets('ignores a late ${fails ? 'error' : 'response'} for another list', (tester) async {
          await start(tester);
          final hold = server.holdLists['aaa'] = Completer<void>();
          if (fails) server.failingLists.add('aaa');
          await push(tester, page('aaa'));
          await pop(tester);
          await push(tester, page('bbb'));
          expect(shown(tester), _range(201, 205));

          hold.complete();
          await transition(tester);

          expect(shown(tester), _range(201, 205));
          expect(find.textContaining('Error'), findsNothing);
          expect(provider().isLoading, isFalse);
          await finish(tester);
        });
      }

      testWidgets('shows only the loading indicator until its list arrives', (tester) async {
        await start(tester);
        await push(tester, page('aaa'));
        final hold = server.holdLists['bbb'] = Completer<void>();
        await push(tester, page('bbb'));

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.byType(NoteList), findsNothing);
        expect(find.byType(PaginationControls), findsNothing);

        hold.complete();
        await transition(tester);
        expect(shown(tester), _range(201, 205));
        await finish(tester);
      });

      testWidgets('retries its own page after a failed return', (tester) async {
        await start(tester);
        await push(tester, page('aaa'));
        await tester.tap(find.text('Next'));
        await transition(tester);
        await push(tester, page('bbb'));
        server.failingLists.add('aaa');
        await pop(tester);

        expect(find.textContaining('aaa failed'), findsOneWidget);
        expect(find.byType(NoteList), findsNothing);

        server.failingLists.clear();
        await tester.tap(find.text('Retry'));
        await transition(tester);

        expect(server.listRequests.last, 'aaa/2');
        expect(shown(tester), _range(111, 120));
        expectPages(tester, 2, 3);
        await finish(tester);
      });

      for (final signedIn in [false, true]) {
        testWidgets(
            signedIn
                ? 'loads its list again when a new session cleared it'
                : 'requests nothing when it shows again after sign-out', (tester) async {
          await start(tester);
          await push(tester, page('aaa'));
          await push(tester, page('bbb'));
          server.listRequests.clear();
          if (!signedIn) UserSession().id = null;
          provider().clearNotesCache();

          await pop(tester);

          expect(server.listRequests, signedIn ? ['aaa/1'] : isEmpty);
          expect(provider().notes, hasLength(signedIn ? 10 : 0));
          expect(find.byType(NoteList), signedIn ? findsOneWidget : findsNothing);
          await finish(tester);
        });
      }

      for (final fails in [false, true]) {
        testWidgets(
            'keeps its notes when a covered page ${fails ? 'fails' : 'ends'} '
            'a delete', (tester) async {
          await start(tester);
          await push(tester, page('aaa'));
          final hold = server.holdDelete = Completer<void>();
          server.rejectChanges = fails;
          startDelete(tester, 103);
          await push(tester, page('bbb'));
          server.listRequests.clear();

          hold.complete();
          await transition(tester);

          expect(server.deleteRequests, [103]);
          expect(shown(tester), _range(201, 205));
          expect(server.listRequests, isEmpty);

          await pop(tester);
          expect(shown(tester).contains(103), fails);
          await finish(tester);
        });
      }
    });
  }
}
