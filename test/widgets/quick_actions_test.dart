import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/main.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/screens/account/registration.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:provider/provider.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/widget_test_harness.dart';

class _FakeQuickActions extends QuickActions {
  void Function(String)? _handler;

  @override
  Future<void> initialize(void Function(String) handler) async {
    _handler = handler;
  }

  @override
  Future<void> setShortcutItems(List<ShortcutItem> items) async {}

  Future<void> dispatch(String shortcutType) async {
    final handler = _handler;
    if (handler == null) {
      throw StateError('Quick actions have not been initialized');
    }
    handler(shortcutType);
  }
}

class _FakeAuthProvider extends ChangeNotifier implements AuthProvider {
  _FakeAuthProvider({
    required this.authenticated,
    this.initialized = true,
    this.loading = false,
  });

  bool authenticated;
  bool initialized;
  bool loading;
  String? errorText;

  void setSession({
    required bool authenticated,
    bool initialized = true,
    bool loading = false,
  }) {
    this.authenticated = authenticated;
    this.initialized = initialized;
    this.loading = loading;
    notifyListeners();
  }

  @override
  String? get token => authenticated ? 'test-token' : null;

  @override
  bool get isAuthenticated => authenticated;

  @override
  bool get isLoading => loading;

  @override
  String? get error => errorText;

  @override
  String? get sessionError => null;

  @override
  bool get isInitialized => initialized;

  @override
  int? get currentUserId => null;

  @override
  String? get currentUserEmail => null;

  @override
  Future<void> initAuth() async {}

  @override
  Future<bool> login(String username, String password) async => false;

  @override
  Future<bool> register(String username, String email, String password) async {
    setSession(authenticated: true);
    return true;
  }

  @override
  Future<bool> signInWithGoogle(String idToken) async => false;

  @override
  Future<bool> signInWithApple({
    required String identityToken,
    required String authorizationCode,
  }) async {
    return false;
  }

  @override
  Future<void> changePassword(
      String currentPassword, String newPassword) async {}

  @override
  Future<bool> deleteAccount({String? password}) async => false;

  @override
  Future<void> logout() async {
    setSession(authenticated: false);
  }

  @override
  Future<void> retryAuth() async {}
}

void main() {
  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  setUp(() {
    registerTestMocks();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    await GetIt.instance.reset();
  });

  Future<void> pumpApp(
    WidgetTester tester,
    _FakeAuthProvider authProvider,
    _FakeQuickActions quickActions,
  ) async {
    await tester.pumpWidget(
      buildWidgetTestHarness(
        ChangeNotifierProvider<AuthProvider>.value(
          value: authProvider,
          child: HappyNotesApp(quickActionsOverride: quickActions),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('opens one warm editor, preserves its draft, and returns home',
      (tester) async {
    final authProvider = _FakeAuthProvider(authenticated: true);
    final quickActions = _FakeQuickActions();
    await pumpApp(tester, authProvider, quickActions);
    await tester.pumpAndSettle();

    expect(find.byType(MainMenu), findsOneWidget);

    await quickActions.dispatch('takeNote');
    await tester.pumpAndSettle();
    expect(find.byType(NewNote), findsOneWidget);

    final editor = find.byKey(const ValueKey<String>('e2e-note-editor'));
    await tester.enterText(editor, 'draft text');
    await quickActions.dispatch('takeNote');
    await tester.pump();

    expect(find.byType(NewNote), findsOneWidget);
    expect(tester.widget<TextField>(editor).controller!.text, 'draft text');

    await tester.enterText(editor, '');
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(NewNote), findsNothing);
    expect(find.byType(MainMenu), findsOneWidget);
  });

  testWidgets('retains an early delivery until authentication is ready',
      (tester) async {
    final authProvider = _FakeAuthProvider(
      authenticated: false,
      initialized: false,
      loading: true,
    );
    final quickActions = _FakeQuickActions();
    await pumpApp(tester, authProvider, quickActions);

    await quickActions.dispatch('takeNote');
    await tester.pump();
    expect(find.byType(NewNote), findsNothing);

    authProvider.setSession(authenticated: true);
    await tester.pumpAndSettle();

    expect(find.byType(NewNote), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(MainMenu), findsOneWidget);

    await authProvider.logout();
    await tester.pumpAndSettle();
    expect(find.byType(NewNote), findsNothing);

    authProvider.setSession(authenticated: true);
    await tester.pumpAndSettle();
    expect(find.byType(NewNote), findsNothing);
    expect(find.byType(MainMenu), findsOneWidget);
  });

  testWidgets('does not bypass signed-out authentication', (tester) async {
    final authProvider = _FakeAuthProvider(authenticated: false);
    final quickActions = _FakeQuickActions();
    await pumpApp(tester, authProvider, quickActions);
    await tester.pumpAndSettle();

    await quickActions.dispatch('takeNote');
    await tester.pump();

    expect(find.byType(NewNote), findsNothing);
    expect(find.byType(MainMenu), findsNothing);
    expect(find.byType(TextFormField), findsWidgets);

    authProvider.setSession(authenticated: true);
    await tester.pumpAndSettle();
    expect(find.byType(NewNote), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(MainMenu), findsOneWidget);
  });

  testWidgets('registration returns to the keyed shell before warm delivery',
      (tester) async {
    final authProvider = _FakeAuthProvider(authenticated: false);
    final quickActions = _FakeQuickActions();
    await pumpApp(tester, authProvider, quickActions);
    await tester.pumpAndSettle();

    await tester.tap(find.text("Don't have an account? Register here"));
    await tester.pumpAndSettle();
    expect(find.byType(Registration), findsOneWidget);

    final registrationFields = find.descendant(
      of: find.byType(Registration),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(registrationFields.at(0), 'new-user');
    await tester.enterText(registrationFields.at(1), 'new@example.com');
    await tester.enterText(registrationFields.at(2), 'password');
    await tester.tap(
      find.descendant(
        of: find.byType(Registration),
        matching: find.byType(ElevatedButton),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Registration), findsNothing);
    expect(find.byType(MainMenu), findsOneWidget);

    await quickActions.dispatch('takeNote');
    await tester.pumpAndSettle();
    expect(find.byType(NewNote), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(MainMenu), findsOneWidget);
  });
}
