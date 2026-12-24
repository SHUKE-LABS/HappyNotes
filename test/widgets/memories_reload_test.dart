import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/providers/app_state_provider.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/linked_notes_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/components/note_list/note_list.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/services/note_update_coordinator.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/widgets/state_message.dart';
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

const String _keyA = '20231115';
const String _keyB = '20231116';

Widget _dayA() => MemoriesOnDay(date: DateTime(2023, 11, 15));
Widget _dayB() => MemoriesOnDay(date: DateTime(2023, 11, 16));

void main() {
  late FakeListServer server;
  late NotesProvider home;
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
    await GetIt.instance.reset();
  });

  /// Let a page transition end. A loading indicator never settles.
  Future<void> transition(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> start(WidgetTester tester, Widget first) async {
    setupSeqLoggerForTesting();
    SharedPreferences.setMockInitialValues({});
    UserSession().id = fakeUserId;

    server = FakeListServer({
      'memories': [fakeNote(1), fakeNote(2)],
      _keyA: [fakeNote(1), fakeNote(2)],
      _keyB: [fakeNote(3)],
    });
    final auth = _SignedInAuthProvider();
    home = NotesProvider(server);
    final search = SearchProvider(server);
    final tag = TagNotesProvider(server);
    final memories = MemoriesProvider(server);
    final trash = TrashProvider(server);
    final linked = LinkedNotesProvider(server);
    final appState = AppStateProvider(auth, home, search, tag, memories, trash);
    providers = [appState, auth, home, search, tag, memories, trash, linked];
    di.init();
    GetIt.instance.unregister<NotesService>();
    GetIt.instance.registerSingleton<NotesService>(server);
    GetIt.instance.registerSingleton<NoteUpdateCoordinator>(NoteUpdateCoordinator(appStateProvider: appState));

    navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<NotesProvider>.value(value: home),
          ChangeNotifierProvider<SearchProvider>.value(value: search),
          ChangeNotifierProvider<TagNotesProvider>.value(value: tag),
          ChangeNotifierProvider<MemoriesProvider>.value(value: memories),
          ChangeNotifierProvider<TrashProvider>.value(value: trash),
          ChangeNotifierProvider<LinkedNotesProvider>.value(value: linked),
        ],
        child: MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [UserSession.routeObserver],
          home: first,
        ),
      ),
    );
    await transition(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  Future<void> push(WidgetTester tester, Widget page) async {
    unawaited(navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => page)));
    await transition(tester);
  }

  Future<void> pop(WidgetTester tester) async {
    navigator.currentState!.pop();
    await transition(tester);
  }

  Future<void> selectTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await transition(tester);
  }

  Future<void> pauseAndResume(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await transition(tester);
  }

  NoteList noteList(WidgetTester tester) => tester.widget<NoteList>(find.byType(NoteList));

  List<Note> shown(WidgetTester tester) => noteList(tester).groupedNotes.values.expand((notes) => notes).toList();

  List<int> shownIds(WidgetTester tester) => shown(tester).map((note) => note.id).toList();

  Note listed(WidgetTester tester, int id) => shown(tester).firstWhere((note) => note.id == id);

  void expectNoSpinnerOrError() {
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(StateMessage), findsNothing);
  }

  group('Memories tab', () {
    testWidgets('shows a new list when the user selects it again', (tester) async {
      await start(tester, const MainMenu());
      await selectTab(tester, 'Memories');
      expect(server.listRequests, ['memories/1']);
      expect(find.text('note 1'), findsOneWidget);

      await selectTab(tester, 'Notes');
      server.lists['memories'] = [fakeNote(8)];
      expect(server.listRequests, ['memories/1']);
      await selectTab(tester, 'Memories');

      expect(server.listRequests, ['memories/1', 'memories/1']);
      expect(find.text('note 8'), findsOneWidget);
      expect(find.text('note 1'), findsNothing);
      await finish(tester);
    });

    testWidgets('requests a new list once when the app resumes', (tester) async {
      await start(tester, const MainMenu());
      await selectTab(tester, 'Memories');
      server.lists['memories'] = [fakeNote(8)];
      server.listRequests.clear();

      await pauseAndResume(tester);

      expect(server.listRequests, ['memories/1']);
      expect(find.text('note 8'), findsOneWidget);
      expect(find.text('note 1'), findsNothing);
      await finish(tester);
    });

    testWidgets('requests nothing on resume while another tab is selected', (tester) async {
      await start(tester, const MainMenu());
      await selectTab(tester, 'Memories');
      await selectTab(tester, 'Notes');
      server.listRequests.clear();

      await pauseAndResume(tester);

      expect(server.listRequests, isEmpty);
      await finish(tester);
    });

    testWidgets('reloads when a page above it closes, only while selected', (tester) async {
      await start(tester, const MainMenu());
      await selectTab(tester, 'Memories');
      await push(tester, const Scaffold());
      server.lists['memories'] = [fakeNote(8)];
      await pop(tester);
      expect(find.text('note 8'), findsOneWidget);

      await selectTab(tester, 'Notes');
      await push(tester, const Scaffold());
      server.listRequests.clear();
      await pop(tester);
      expect(server.listRequests, isEmpty);
      await finish(tester);
    });

    testWidgets('requests nothing when it shows again after sign-out', (tester) async {
      await start(tester, const MainMenu());
      await selectTab(tester, 'Memories');
      await push(tester, const Scaffold());
      server.listRequests.clear();
      UserSession().id = null;

      await pop(tester);

      expect(server.listRequests, isEmpty);
      await finish(tester);
    });

    testWidgets('keeps its notes during a reload and after a failed one', (tester) async {
      await start(tester, const MainMenu());
      await selectTab(tester, 'Memories');
      await selectTab(tester, 'Notes');
      final hold = server.holdLists['memories'] = Completer<void>();
      server.failingLists.add('memories');
      server.listRequests.clear();

      await selectTab(tester, 'Memories');
      expect(server.listRequests, ['memories/1']);
      expect(find.text('note 1'), findsOneWidget);
      expectNoSpinnerOrError();

      hold.complete();
      await transition(tester);
      expect(find.text('note 1'), findsOneWidget);
      expectNoSpinnerOrError();
      await finish(tester);
    });

    testWidgets('shows the spinner, then the error, without notes', (tester) async {
      await start(tester, const MainMenu());
      final hold = server.holdLists['memories'] = Completer<void>();
      server.failingLists.add('memories');

      await selectTab(tester, 'Memories');
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      hold.complete();
      await transition(tester);
      expect(find.textContaining('memories failed'), findsOneWidget);
      await finish(tester);
    });
  });

  group('Day page', () {
    testWidgets('shows an edit made on the detail page', (tester) async {
      await start(tester, _dayA());
      noteList(tester).callbacks.onTap!(listed(tester, 1));
      await transition(tester);
      await tester.tap(find.byIcon(Icons.edit));
      await transition(tester);
      await tester.enterText(find.byKey(const ValueKey<String>('e2e-note-editor')), 'edited');
      await tester.tap(find.byKey(const ValueKey<String>('e2e-note-save')));
      await transition(tester);

      await tester.pageBack();
      await transition(tester);

      expect(listed(tester, 1).content, 'edited');
      await finish(tester);
    });

    testWidgets('drops a note deleted on the detail page', (tester) async {
      await start(tester, _dayA());
      noteList(tester).callbacks.onTap!(listed(tester, 1));
      await transition(tester);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await transition(tester);
      await tester.tap(find.text('Delete'));
      await transition(tester);
      await tester.tap(find.text('Yes'));
      await transition(tester);

      expect(server.deleteRequests, [1]);
      expect(shownIds(tester), [2]);
      await finish(tester);
    });

    testWidgets('drops a note deleted on Home when it opens again', (tester) async {
      await start(tester, const SizedBox());
      await push(tester, _dayA());
      expect(shownIds(tester), [1, 2]);
      await pop(tester);
      await home.deleteNote(1);

      await push(tester, _dayA());

      expect(shownIds(tester), [2]);
      await finish(tester);
    });

    testWidgets('keeps its notes during a reload and after a failed one', (tester) async {
      await start(tester, _dayA());
      await push(tester, const Scaffold());
      final hold = server.holdLists[_keyA] = Completer<void>();
      server.failingLists.add(_keyA);
      server.listRequests.clear();

      await pop(tester);
      expect(server.listRequests, ['$_keyA/1']);
      expect(shownIds(tester), [1, 2]);
      expectNoSpinnerOrError();

      hold.complete();
      await transition(tester);
      expect(shownIds(tester), [1, 2]);
      expectNoSpinnerOrError();
      await finish(tester);
    });

    testWidgets('acts on its own notes after another day closes', (tester) async {
      await start(tester, _dayA());
      await push(tester, _dayB());
      expect(shownIds(tester), [3]);
      // The day must work on its own notes even if it cannot reload them.
      server.failingLists.add(_keyA);
      await pop(tester);

      noteList(tester).callbacks.onDelete!(listed(tester, 1));
      await transition(tester);
      expect(server.deleteRequests, [1]);
      expect(shownIds(tester), [2]);

      noteList(tester).callbacks.onTogglePrivacy!(listed(tester, 2));
      await transition(tester);
      expect(server.lists[_keyA]!.single.isPrivate, isTrue);
      expect(listed(tester, 2).isPrivate, isTrue);
      expect(find.byType(SnackBar), findsNothing);
      await finish(tester);
    });

    testWidgets('requests nothing when it shows again after sign-out', (tester) async {
      await start(tester, _dayA());
      await push(tester, _dayB());
      server.listRequests.clear();
      UserSession().id = null;

      await pop(tester);

      expect(server.listRequests, isEmpty);
      await finish(tester);
    });
  });
}
