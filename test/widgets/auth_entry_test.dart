import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/screens/account/login.dart';
import 'package:happy_notes/screens/account/registration.dart';
import 'package:happy_notes/screens/initial_page.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/widgets/sparrow.dart';
import 'package:happy_notes/widgets/state_message.dart';
import 'package:provider/provider.dart';

import '../test_helpers/widget_test_harness.dart';

class _FakeAuthProvider extends ChangeNotifier implements AuthProvider {
  _FakeAuthProvider({
    this.initialized = true,
    this.loading = false,
    this.authenticated = false,
    this.errorText,
    this.registerResult = true,
    this.loginCompleter,
    this.registerCompleter,
  });

  final bool initialized;
  bool loading;
  bool authenticated;
  String? errorText;
  final bool registerResult;
  final Completer<bool>? loginCompleter;
  final Completer<bool>? registerCompleter;
  int loginCalls = 0;
  int registerCalls = 0;
  int retryCalls = 0;

  @override
  String? get token => authenticated ? 'test-token' : null;

  @override
  bool get isAuthenticated => authenticated;

  @override
  bool get isLoading => loading;

  @override
  String? get error => errorText;

  @override
  bool get isInitialized => initialized;

  @override
  int? get currentUserId => null;

  @override
  String? get currentUserEmail => null;

  @override
  Future<void> initAuth() async {}

  @override
  Future<bool> login(String username, String password) async {
    loginCalls++;
    loading = true;
    notifyListeners();
    try {
      final result =
          loginCompleter == null ? true : await loginCompleter!.future;
      if (!result && errorText == null) errorText = 'server message';
      authenticated = result;
      return result;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  @override
  Future<bool> register(String username, String email, String password) async {
    registerCalls++;
    loading = true;
    notifyListeners();
    try {
      final result = registerCompleter == null
          ? registerResult
          : await registerCompleter!.future;
      if (!result && errorText == null) errorText = 'server message';
      authenticated = result;
      return result;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  @override
  Future<bool> signInWithGoogle(String idToken) async => false;

  @override
  Future<bool> deleteAccount({String? password, String? idToken}) async =>
      false;

  @override
  Future<void> logout() async {}

  @override
  Future<void> retryAuth() async {
    retryCalls++;
  }
}

Widget _app(Widget child, _FakeAuthProvider authProvider) {
  return buildWidgetTestHarness(
    ChangeNotifierProvider<AuthProvider>.value(
      value: authProvider,
      child: child,
    ),
  );
}

void main() {
  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  setUp(registerTestMocks);

  tearDown(() async {
    await GetIt.instance.reset();
  });

  testWidgets('Login uses Sparrow, validates fields, and toggles password',
      (tester) async {
    final authProvider = _FakeAuthProvider();
    await tester.pumpWidget(_app(const Login(title: 'Login'), authProvider));
    await tester.pumpAndSettle();

    expect(find.byType(Sparrow), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    await tester.tap(find.byKey(const ValueKey('e2e-login-submit')));
    await tester.pump();
    expect(find.text('Please enter your email or username'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);

    final passwordField = find.descendant(
      of: find.byKey(const ValueKey('e2e-login-password')),
      matching: find.byType(EditableText),
    );
    expect(
      tester.widget<EditableText>(passwordField).obscureText,
      isTrue,
    );
    await tester.tap(find.byIcon(Icons.visibility_off));
    await tester.pump();
    expect(
      tester.widget<EditableText>(passwordField).obscureText,
      isFalse,
    );
  });

  testWidgets(
      'Login submits on Enter, shows progress, ignores duplicates, and reports failure',
      (tester) async {
    final loginCompleter = Completer<bool>();
    final authProvider = _FakeAuthProvider(loginCompleter: loginCompleter);
    await tester.pumpWidget(_app(const Login(title: 'Login'), authProvider));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('e2e-login-username')),
      'user@example.com',
    );
    await tester.enterText(
      find.byKey(const ValueKey('e2e-login-password')),
      'password',
    );
    await tester.tap(find.byKey(const ValueKey('e2e-login-password')));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(authProvider.loginCalls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('e2e-login-submit')));
    expect(authProvider.loginCalls, 1);

    loginCompleter.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('server message'), findsOneWidget);
  });

  testWidgets('Login Register link opens Registration', (tester) async {
    final authProvider = _FakeAuthProvider();
    await tester.pumpWidget(_app(const Login(title: 'Login'), authProvider));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextButton).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Registration'), findsOneWidget);
    expect(find.byType(Sparrow), findsOneWidget);
  });

  testWidgets(
      'InitialPage covers loading, retryable error, login, and MainMenu',
      (tester) async {
    final loadingProvider =
        _FakeAuthProvider(initialized: false, loading: true);
    var currentProvider = loadingProvider;
    void Function(_FakeAuthProvider)? replaceProvider;

    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) {
            replaceProvider = (provider) {
              setState(() => currentProvider = provider);
            };
            return ChangeNotifierProvider<AuthProvider>.value(
              value: currentProvider,
              child: const InitialPage(),
            );
          },
        ),
        loadingProvider,
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Validating session...'), findsOneWidget);

    final errorProvider = _FakeAuthProvider(errorText: 'session unavailable');
    replaceProvider!(errorProvider);
    await tester.pumpAndSettle();
    expect(find.byType(StateMessage), findsOneWidget);
    expect(find.text('session unavailable'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(errorProvider.retryCalls, 1);

    final loginProvider = _FakeAuthProvider();
    replaceProvider!(loginProvider);
    await tester.pumpAndSettle();
    expect(find.byType(Login), findsOneWidget);

    final authenticatedProvider = _FakeAuthProvider(authenticated: true);
    replaceProvider!(authenticatedProvider);
    await tester.pumpAndSettle();
    expect(find.byType(MainMenu), findsOneWidget);
  });

  testWidgets('Registration validates fields and submits on Enter',
      (tester) async {
    final registerCompleter = Completer<bool>();
    final authProvider =
        _FakeAuthProvider(registerCompleter: registerCompleter);
    await tester.pumpWidget(
      _app(const Registration(title: 'Registration'), authProvider),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Register'));
    await tester.pump();
    expect(find.text('Please enter your username'), findsOneWidget);
    expect(find.text('Please enter a valid email address'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'user');
    await tester.enterText(
        find.byType(TextFormField).at(1), 'user@example.com');
    await tester.enterText(find.byType(TextFormField).at(2), 'short');
    await tester.tap(find.text('Register'));
    await tester.pump();
    expect(find.text('Password must be at least 6 characters long'),
        findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(2), 'password');
    await tester.tap(find.byType(TextFormField).at(2));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(authProvider.registerCalls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byType(ElevatedButton));
    expect(authProvider.registerCalls, 1);

    registerCompleter.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('server message'), findsOneWidget);
  });

  testWidgets('Registration success shows feedback and clears the stack',
      (tester) async {
    final authProvider = _FakeAuthProvider(registerResult: true);
    await tester.pumpWidget(
      _app(const Registration(title: 'Registration'), authProvider),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'user');
    await tester.enterText(
        find.byType(TextFormField).at(1), 'user@example.com');
    await tester.enterText(find.byType(TextFormField).at(2), 'password');
    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();

    expect(find.byType(MainMenu), findsOneWidget);
    expect(find.text('Registration successful'), findsOneWidget);
    expect(
        Navigator.of(tester.element(find.byType(MainMenu))).canPop(), isFalse);
  });
}
