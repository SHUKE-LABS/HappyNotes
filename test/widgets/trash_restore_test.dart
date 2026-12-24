import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/models/notes_result.dart';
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
import 'package:happy_notes/screens/components/pagination_controls.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/screens/trash_bin/trash_bin_page.dart';
import 'package:happy_notes/services/note_update_coordinator.dart';
import 'package:happy_notes/services/notes_services.dart';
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

/// Answers a request past the last page with the last page.
class _ClampingServer extends FakeNotesServer {
  _ClampingServer() : super(0);

  @override
  Future<NotesResult> latestDeleted(int pageSize, int pageNumber) {
    final lastPage = trash.isEmpty ? 1 : (trash.length / pageSize).ceil();
    return super.latestDeleted(pageSize, pageNumber > lastPage ? lastPage : pageNumber);
  }
}

void main() {
  late FakeNotesServer server;
  late TrashProvider trash;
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
    UserSession().userSettings = null;
    AppConfig.clearConfigOverrides();
    await GetIt.instance.reset();
  });

  /// Let transitions and requests end. A loading indicator never settles.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Trash with the notes [count] to 1, newest first, on pages of 10.
  Future<void> open(WidgetTester tester, int count, {FakeNotesServer? on, Locale locale = const Locale('en')}) async {
    setupSeqLoggerForTesting();
    SharedPreferences.setMockInitialValues({});
    AppConfig.setConfigValue(AppConstants.pageSize, '10');
    UserSession().id = fakeUserId;
    UserSession().userSettings = [
      UserSettings(id: 1, userId: fakeUserId, settingName: AppConstants.pageSize, settingValue: '10'),
    ];

    server = on ?? FakeNotesServer(0);
    for (var id = 1; id <= count; id++) {
      server.trash.add(fakeNote(id).copyWith(deletedAt: fakeBaseTime + 1000));
    }
    final auth = _SignedInAuthProvider();
    final home = NotesProvider(server);
    final search = SearchProvider(server);
    final tag = TagNotesProvider(server);
    final memories = MemoriesProvider(server);
    trash = TrashProvider(server);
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
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: Text('below')),
        ),
      ),
    );
    unawaited(navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const TrashBinPage())));
    await settle(tester);
    server.trashRequests.clear();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  }

  NoteList noteList(WidgetTester tester) => tester.widget<NoteList>(find.byType(NoteList));

  List<int> shownIds(WidgetTester tester) =>
      noteList(tester).groupedNotes.values.expand((notes) => notes).map((note) => note.id).toList();

  Future<void> restore(WidgetTester tester, int id) async {
    final list = noteList(tester);
    list.callbacks.onRestore!(
        list.groupedNotes.values.expand((notes) => notes).firstWhere((note) => note.id == id));
    await settle(tester);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await settle(tester);
  }

  /// Open a note from its row and confirm the restore in its menu.
  Future<void> restoreOnDetailPage(WidgetTester tester, int id) async {
    final list = noteList(tester);
    list.callbacks.onTap!(list.groupedNotes.values.expand((notes) => notes).firstWhere((note) => note.id == id));
    await settle(tester);
    expect(find.byType(NoteDetail), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await settle(tester);
    await tapText(tester, 'Undelete note');
    await tapText(tester, 'Yes');
  }

  int shownPage(WidgetTester tester) =>
      tester.widget<PaginationControls>(find.byType(PaginationControls)).currentPage;

  List<int> idsDown(int from, int to) => [for (var id = from; id >= to; id--) id];

  group('a restore', () {
    testWidgets('of all of page 1, one by one, lists the notes of page 2', (tester) async {
      await open(tester, 12);
      expect(shownIds(tester), idsDown(12, 3));

      for (final id in idsDown(12, 3)) {
        await restore(tester, id);
        expect(shownIds(tester), server.trash.map((note) => note.id).toList().reversed.take(10));
      }

      expect(shownIds(tester), [2, 1]);
      expect(find.byType(PaginationControls), findsNothing);
      await finish(tester);
    });

    testWidgets('of the only note on page 2 shows page 1', (tester) async {
      await open(tester, 11);
      await tapText(tester, 'Next');
      expect(shownIds(tester), [1]);
      expect(shownPage(tester), 2);

      await restore(tester, 1);

      expect(shownIds(tester), idsDown(11, 2));
      expect(trash.currentPage, 1);
      expect(find.byType(PaginationControls), findsNothing);
      await finish(tester);
    });

    testWidgets('moves the page number to the last page', (tester) async {
      await open(tester, 21);
      await tapText(tester, 'Next');
      await tapText(tester, 'Next');
      expect(shownPage(tester), 3);

      await restore(tester, 1);

      expect(shownIds(tester), idsDown(11, 2));
      expect(shownPage(tester), 2);
      await finish(tester);
    });

    testWidgets('ends on the last page if the server clamps the page', (tester) async {
      await open(tester, 11, on: _ClampingServer());
      await tapText(tester, 'Next');

      await restore(tester, 1);

      expect(shownIds(tester), idsDown(11, 2));
      expect(trash.currentPage, 1);
      await finish(tester);
    });

    testWidgets('of the only note from its row empties the trash', (tester) async {
      await open(tester, 1);

      await tapText(tester, 'Restore');

      expect(find.text('Trash is empty'), findsOneWidget);
      expect(find.text('Note restored successfully'), findsOneWidget);
      expect(server.trash, isEmpty);
      await finish(tester);
    });

    testWidgets('of the only note on its detail page empties the trash', (tester) async {
      await open(tester, 1);

      await restoreOnDetailPage(tester, 1);

      expect(find.byType(NoteDetail), findsNothing);
      expect(find.text('Trash is empty'), findsOneWidget);
      expect(server.trash, isEmpty);
      await finish(tester);
    });

    testWidgets('keeps Trash open if the user leaves the detail page first', (tester) async {
      await open(tester, 2);
      server.holdUndelete = Completer<void>();
      await restoreOnDetailPage(tester, 2);
      expect(find.byType(NoteDetail), findsOneWidget);
      navigator.currentState!.pop();
      await settle(tester);
      expect(shownIds(tester), [2, 1]);

      server.holdUndelete!.complete();
      await settle(tester);

      expect(find.byType(TrashBinPage), findsOneWidget);
      expect(shownIds(tester), [1]);
      await finish(tester);
    });

    testWidgets('that fails keeps the list', (tester) async {
      await open(tester, 2);
      server.rejectChanges = true;

      await restore(tester, 2);

      expect(shownIds(tester), [2, 1]);
      expect(server.trashRequests, isEmpty);
      expect(find.text('Failed to restore note'), findsOneWidget);
      await finish(tester);
    });
  });

  group('a failed reload after a restore', () {
    testWidgets('keeps the other notes', (tester) async {
      await open(tester, 3);
      server.trashOffline = true;

      await restore(tester, 2);

      expect(server.trashRequests, [1]);
      expect(shownIds(tester), [3, 1]);
      await finish(tester);
    });

    testWidgets('shows the error with a working retry if no note is left', (tester) async {
      await open(tester, 11);
      await tapText(tester, 'Next');
      server.trashOffline = true;

      await restore(tester, 1);

      expect(find.byType(NoteList), findsNothing);
      expect(find.textContaining('offline'), findsOneWidget);

      server.trashOffline = false;
      await tapText(tester, 'Retry');

      expect(shownIds(tester), idsDown(11, 2));
      await finish(tester);
    });
  });

  group('while a reload after a restore runs', () {
    testWidgets('a second restore keeps the notes visible and both notes away', (tester) async {
      await open(tester, 12);
      final firstHold = server.holdTrash = Completer<void>();
      await restore(tester, 12);
      await restore(tester, 11);
      expect(shownIds(tester), idsDown(10, 3));

      // The first response still lists note 11, so one more request follows.
      final secondHold = server.holdTrash = Completer<void>();
      firstHold.complete();
      await settle(tester);
      expect(server.trashRequests, [1, 1]);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(shownIds(tester), idsDown(10, 3));

      secondHold.complete();
      await settle(tester);

      expect(server.trashRequests, [1, 1]);
      expect(shownIds(tester), idsDown(10, 1));
      await finish(tester);
    });

    testWidgets('a page change waits and then loads that page', (tester) async {
      await open(tester, 32);
      server.holdTrash = Completer<void>();
      await restore(tester, 32);
      // The snack bar covers the page controls until it closes.
      await tester.pump(const Duration(seconds: 5));
      await settle(tester);

      await tapText(tester, 'Next');
      expect(server.trashRequests, [1]);
      expect(shownIds(tester), idsDown(31, 23));
      server.holdTrash!.complete();
      await settle(tester);

      expect(server.trashRequests, [1, 2]);
      expect(shownPage(tester), 2);
      expect(shownIds(tester), idsDown(21, 12));
      await finish(tester);
    });

    testWidgets('the last of two page changes wins, also over the fallback', (tester) async {
      await open(tester, 31);
      await trash.navigateToPage(4);
      await settle(tester);
      server.trashRequests.clear();
      server.holdTrash = Completer<void>();
      await restore(tester, 1);

      unawaited(trash.navigateToPage(2));
      unawaited(trash.navigateToPage(1));
      server.holdTrash!.complete();
      await settle(tester);

      expect(server.trashRequests, [4, 3, 1]);
      expect(shownPage(tester), 1);
      expect(shownIds(tester), idsDown(31, 22));
      await finish(tester);
    });

    testWidgets('sign-out keeps the list empty and frees the next session', (tester) async {
      await open(tester, 32);
      final oldHold = server.holdTrash = Completer<void>();
      await restore(tester, 32);
      unawaited(trash.navigateToPage(2));

      trash.clearNotesCache();
      server.holdTrash = null;
      await trash.navigateToPage(1);
      expect(server.trashRequests, [1, 1]);

      // The next session has its own reload with the same page queued.
      final newHold = server.holdTrash = Completer<void>();
      unawaited(trash.applyNoteRestored(31));
      unawaited(trash.navigateToPage(2));
      oldHold.complete();
      await settle(tester);
      expect(server.trashRequests, isNot(contains(2)));
      expect(trash.isReloadingVisibleNotes, isTrue);

      newHold.complete();
      await settle(tester);
      expect(server.trashRequests.where((page) => page == 2), hasLength(1));
      expect(trash.currentPage, 2);

      server.holdTrash = Completer<void>();
      unawaited(trash.applyNoteRestored(21));
      trash.clearNotesCache();
      server.holdTrash!.complete();
      await settle(tester);
      expect(trash.notes, isEmpty);
      expect(trash.isLoading, isFalse);
      await finish(tester);
    });
  });

  group('a delete on a detail page above Trash', () {
    /// Confirm the delete of a note that is not in the trash.
    Future<void> deleteOnDetailPage(WidgetTester tester) async {
      await open(tester, 2);
      server.notes.add(fakeNote(50));
      server.holdDelete = Completer<void>();
      unawaited(navigator.currentState!
          .push(MaterialPageRoute<void>(builder: (_) => NoteDetail(note: fakeNote(50)))));
      await settle(tester);
      await tester.tap(find.byType(PopupMenuButton<String>));
      await settle(tester);
      await tapText(tester, 'Delete');
      await tapText(tester, 'Yes');
      expect(find.byType(NoteDetail), findsOneWidget);
    }

    testWidgets('closes the detail page only', (tester) async {
      await deleteOnDetailPage(tester);

      server.holdDelete!.complete();
      await settle(tester);

      expect(server.deleteRequests, [50]);
      expect(find.byType(NoteDetail), findsNothing);
      expect(find.byType(TrashBinPage), findsOneWidget);
      await finish(tester);
    });

    testWidgets('keeps Trash open if the user leaves the detail page first', (tester) async {
      await deleteOnDetailPage(tester);
      navigator.currentState!.pop();
      await settle(tester);
      expect(find.byType(NoteDetail), findsNothing);

      server.holdDelete!.complete();
      await settle(tester);

      expect(server.deleteRequests, [50]);
      expect(find.byType(TrashBinPage), findsOneWidget);
      await finish(tester);
    });
  });

  group('a purge', () {
    for (final (locale, yes, message) in [
      (const Locale('en'), 'Yes', 'Failed to purge deleted notes'),
      (const Locale('zh'), '是', '清空已删除笔记失败'),
    ]) {
      testWidgets('that fails shows the error and keeps the list ($locale)', (tester) async {
        await open(tester, 2, locale: locale);
        server.rejectChanges = true;

        await tester.tap(find.byIcon(Icons.delete_forever));
        await settle(tester);
        await tapText(tester, yes);

        expect(find.text(message), findsOneWidget);
        expect(shownIds(tester), [2, 1]);
        await finish(tester);
      });
    }

    testWidgets('that succeeds shows the message and empties the list', (tester) async {
      await open(tester, 2);

      await tester.tap(find.byIcon(Icons.delete_forever));
      await settle(tester);
      await tapText(tester, 'Yes');

      expect(find.text('All deleted notes have been purged.'), findsOneWidget);
      expect(find.text('Trash is empty'), findsOneWidget);
      await finish(tester);
    });
  });
}
