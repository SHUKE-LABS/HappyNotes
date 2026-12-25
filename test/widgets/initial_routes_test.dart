import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/entities/public_note.dart';
import 'package:happy_notes/main.dart';
import 'package:happy_notes/screens/account/login.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/screens/public_note/public_note_page.dart';
import 'package:happy_notes/services/account_service.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider_test.mocks.dart';
import '../test_helpers/widget_test_harness.dart';

class _FakeNotesService extends NotesService {
  @override
  Future<PublicNote> getPublic(int noteId) async => PublicNote(
        id: noteId,
        content: 'shared content',
        createdAt: 1700000000,
        isMarkdown: false,
      );
}

class _AccountService extends MockAccountService {
  @override
  Stream<void> get sessionEnded => const Stream<void>.empty();
}

/// Starts the real app at a link, as the browser does.
void main() {
  late MockAccountService accountService;

  setUpAll(() => dotenv.load(fileName: '.env'));

  setUp(() {
    registerTestMocks();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    accountService = _AccountService();
    when(accountService.getToken()).thenAnswer((_) async => null);
  });

  tearDown(() => GetIt.instance.reset());

  void stubStoredSession() {
    when(accountService.getToken()).thenAnswer((_) async => 'token');
    when(accountService.isValidToken()).thenAnswer((_) async => true);
    when(accountService.restoreUserSession(token: 'token')).thenAnswer((_) async {});
    when(accountService.refreshUserSettings(token: 'token')).thenAnswer((_) async => true);
  }

  Future<void> openAppAt(WidgetTester tester, String startRoute) async {
    tester.platformDispatcher.defaultRouteNameTestValue = startRoute;
    addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);

    final app = buildWidgetTestHarness(const HappyNotesApp(), wrapInMaterialApp: false);
    GetIt.instance
      ..unregister<AccountService>()
      ..registerSingleton<AccountService>(accountService)
      ..unregister<NotesService>()
      ..registerSingleton<NotesService>(_FakeNotesService());
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
  }

  bool canGoBack(WidgetTester tester) => tester.state<NavigatorState>(find.byType(Navigator).first).canPop();

  Future<void> tapBack(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  }

  for (final (name, signedIn, home) in <(String, bool, Type)>[
    ('the login page when signed out', false, Login),
    ('the main menu when signed in', true, MainMenu),
  ]) {
    testWidgets('one back from a shared note shows $name', (tester) async {
      if (signedIn) stubStoredSession();
      await openAppAt(tester, '/note/35816');
      expect(find.text('shared content'), findsOneWidget);

      await tapBack(tester);

      expect(find.byType(home), findsOneWidget);
      expect(find.byType(PublicNotePage, skipOffstage: false), findsNothing);
      expect(canGoBack(tester), isFalse);
    });
  }

  for (final startRoute in <String>['/note/abc', '/note']) {
    testWidgets('$startRoute shows not-found, and one back shows home', (tester) async {
      await openAppAt(tester, startRoute);
      expect(tester.widget<PublicNotePage>(find.byType(PublicNotePage)).noteId, isNull);

      await tapBack(tester);

      expect(find.byType(Login), findsOneWidget);
      expect(find.byType(PublicNotePage, skipOffstage: false), findsNothing);
      expect(canGoBack(tester), isFalse);
    });
  }

  for (final startRoute in <String>['/', '/unknown']) {
    testWidgets('$startRoute opens home only', (tester) async {
      await openAppAt(tester, startRoute);

      expect(find.byType(Login), findsOneWidget);
      expect(canGoBack(tester), isFalse);
    });
  }
}
