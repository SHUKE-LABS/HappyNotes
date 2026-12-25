import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/apis/fanfou_user_account_api.dart';
import 'package:happy_notes/apis/mastodon_user_account_api.dart';
import 'package:happy_notes/entities/fanfou_user_account.dart';
import 'package:happy_notes/entities/mastodon_user_account.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/generated/app_localizations_en.dart';
import 'package:happy_notes/generated/app_localizations_zh.dart';
import 'package:happy_notes/screens/account/login.dart';
import 'package:happy_notes/screens/account/registration.dart';
import 'package:happy_notes/screens/import/import_page.dart';
import 'package:happy_notes/screens/initial_page.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/screens/settings/delete_account_page.dart';
import 'package:happy_notes/services/account_service.dart';
import 'package:happy_notes/services/apple_auth_service.dart';
import 'package:happy_notes/services/fanfou_user_account_service.dart';
import 'package:happy_notes/services/google_auth_service.dart';
import 'package:happy_notes/services/mastodon_user_account_service.dart';
import 'package:happy_notes/utils/util.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../providers/auth_provider_test.mocks.dart';
import '../test_helpers/widget_test_harness.dart';

class _FakeAppleAuthService extends AppleAuthService {
  @override
  bool get isAvailable => true;

  @override
  Future<AppleAuthCredential?> signInWithButton() async =>
      const AppleAuthCredential(
        identityToken: 'identity',
        authorizationCode: 'code',
      );
}

class _FakeAccountApi extends AccountApi {
  @override
  Future<User> getMyInformation() async => User(
        username: 'shuke',
        email: 'shuke@example.com',
        hasPassword: true,
        createdAt: 0,
      );
}

class _NoFanfouAccounts extends FanfouUserAccountService {
  _NoFanfouAccounts() : super(fanfouUserAccountApi: FanfouUserAccountApi());

  @override
  Future<List<FanfouUserAccount>> getAll() async => const [];
}

class _NoMastodonAccounts extends MastodonUserAccountService {
  _NoMastodonAccounts()
      : super(mastodonUserAccountApi: MastodonUserAccountApi());

  @override
  Future<List<MastodonUserAccount>> getAll() async => const [];
}

Widget _importPage() => ImportPage(
      fanfouUserAccountService: _NoFanfouAccounts(),
      mastodonUserAccountService: _NoMastodonAccounts(),
    );

final _username = find.byKey(const ValueKey('e2e-login-username'));
final _password = find.byKey(const ValueKey('e2e-login-password'));
final _submit = find.byKey(const ValueKey('e2e-login-submit'));

final _wrongPassword =
    ApiException({'errorCode': 101, 'message': 'Wrong password'});
const _registerText = "Don't have an account? Register here";
const _wrongPasswordText = 'Wrong password (101)';

/// Real pages and a real AuthProvider; only the services below it are mocked.
void main() {
  late MockAccountService accountService;
  late MockGoogleAuthService googleAuthService;

  setUpAll(() => dotenv.load(fileName: '.env'));

  setUp(() {
    registerTestMocks();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    accountService = MockAccountService();
    googleAuthService = MockGoogleAuthService();
    when(accountService.getToken()).thenAnswer((_) async => null);
    when(googleAuthService.isAvailable).thenReturn(true);
  });

  tearDown(() => GetIt.instance.reset());

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    final app = buildWidgetTestHarness(
      page,
      appleAuthService: _FakeAppleAuthService(),
    );
    GetIt.instance
      ..unregister<AccountService>()
      ..registerSingleton<AccountService>(accountService)
      ..unregister<GoogleAuthService>()
      ..registerSingleton<GoogleAuthService>(googleAuthService);
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
  }

  void stubStoredSession() {
    when(accountService.getToken()).thenAnswer((_) async => 'token');
    when(accountService.isValidToken()).thenAnswer((_) async => true);
    when(accountService.restoreUserSession(token: 'token'))
        .thenAnswer((_) async {});
    when(accountService.refreshUserSettings(token: 'token'))
        .thenAnswer((_) async => true);
  }

  void push(WidgetTester tester, Widget page) {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => page));
  }

  /// Taps [button] and fails the [pending] request only after a frame in which
  /// it was still running.
  Future<void> tapAndFail(
    WidgetTester tester,
    Finder button,
    Completer<dynamic> pending,
    Object error,
  ) async {
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump();
    pending.completeError(error);
    await tester.pumpAndSettle();
  }

  String textIn(WidgetTester tester, Finder field) => tester
      .widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)))
      .controller
      .text;

  Future<void> failLogin(WidgetTester tester, Object error) async {
    final pending = Completer<dynamic>();
    when(accountService.login('shuke', 'wrong'))
        .thenAnswer((_) => pending.future);
    await tester.enterText(_username, 'shuke');
    await tester.enterText(_password, 'wrong');
    await tapAndFail(tester, _submit, pending, error);
  }

  for (final (name, page, signedInPage)
      in <(String, Widget Function(), Finder)>[
    ('InitialPage', () => const InitialPage(), find.byType(MainMenu)),
    ('/import', _importPage, find.text('Import history')),
  ]) {
    testWidgets('a failed login on $name keeps the form, and a retry signs in',
        (tester) async {
      await pumpPage(tester, page());

      await failLogin(tester, _wrongPassword);

      expect(find.byType(Login), findsOneWidget);
      expect(textIn(tester, _username), 'shuke');
      expect(textIn(tester, _password), 'wrong');
      expect(find.widgetWithText(SnackBar, _wrongPasswordText), findsOneWidget);
      expect(find.text('Authentication Error'), findsNothing);

      when(accountService.login('shuke', 'right')).thenAnswer((_) async => {});
      when(accountService.getToken()).thenAnswer((_) async => 'token');
      await tester.enterText(_password, 'right');
      await tester.ensureVisible(_submit);
      await tester.tap(_submit);
      await tester.pumpAndSettle();

      expect(find.byType(Login), findsNothing);
      expect(signedInPage, findsOneWidget);
    });
  }

  testWidgets('a failed Google sign-in keeps the form', (tester) async {
    final pending = Completer<dynamic>();
    when(googleAuthService.signInWithButton()).thenAnswer((_) async => 'id');
    when(accountService.googleLogin('id')).thenAnswer((_) => pending.future);
    await pumpPage(tester, const InitialPage());
    await tester.enterText(_username, 'shuke');

    await tapAndFail(
        tester, find.text('Sign in with Google'), pending, _wrongPassword);

    expect(textIn(tester, _username), 'shuke');
    expect(find.widgetWithText(SnackBar, _wrongPasswordText), findsOneWidget);
    expect(find.text('Authentication Error'), findsNothing);
  });

  testWidgets('a failed Apple sign-in keeps the form', (tester) async {
    final pending = Completer<dynamic>();
    when(accountService.appleLogin(
      identityToken: 'identity',
      authorizationCode: 'code',
    )).thenAnswer((_) => pending.future);
    await pumpPage(tester, const InitialPage());
    await tester.enterText(_username, 'shuke');

    await tapAndFail(
        tester, find.byType(SignInWithAppleButton), pending, _wrongPassword);

    expect(textIn(tester, _username), 'shuke');
    expect(find.widgetWithText(SnackBar, _wrongPasswordText), findsOneWidget);
    expect(find.text('Authentication Error'), findsNothing);
  });

  testWidgets('Back after a failed registration leads to the login form',
      (tester) async {
    final pending = Completer<dynamic>();
    when(accountService.register('new', 'new@example.com', 'password'))
        .thenAnswer((_) => pending.future);
    await pumpPage(tester, const InitialPage());
    await tester.enterText(_username, 'shuke');
    await tester.ensureVisible(find.text(_registerText));
    await tester.tap(find.text(_registerText));
    await tester.pumpAndSettle();

    final fields = find.descendant(
        of: find.byType(Registration), matching: find.byType(TextFormField));
    await tester.enterText(fields.at(0), 'new');
    await tester.enterText(fields.at(1), 'new@example.com');
    await tester.enterText(fields.at(2), 'password');
    await tapAndFail(tester, find.widgetWithText(ElevatedButton, 'Register'),
        pending, ApiException({'errorCode': 102, 'message': 'Name taken'}));
    expect(find.text('Name taken (102)'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.byType(Login), findsOneWidget);
    expect(textIn(tester, _username), 'shuke');
    expect(find.text('Authentication Error'), findsNothing);
  });

  testWidgets('a failed account deletion keeps the MainMenu state',
      (tester) async {
    final pending = Completer<dynamic>();
    stubStoredSession();
    when(accountService.deleteAccount(password: 'wrong'))
        .thenAnswer((_) => pending.future);
    await pumpPage(tester, const InitialPage());
    final mainMenu = find.byType(MainMenu, skipOffstage: false);
    final stateBefore = tester.state(mainMenu);

    push(tester, DeleteAccountPage(accountApi: _FakeAccountApi()));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('delete-account-password')), 'wrong');
    await tester.tap(find.text('Delete account permanently'));
    await tester.pumpAndSettle();
    await tapAndFail(
        tester, find.text('Delete permanently'), pending, _wrongPassword);

    expect(find.byType(DeleteAccountPage), findsOneWidget);
    expect(find.text(_wrongPasswordText), findsOneWidget);
    expect(tester.state(mainMenu), same(stateBefore));
  });

  testWidgets('a failed session restore shows the error page, and Retry works',
      (tester) async {
    when(accountService.getToken()).thenThrow(Exception('no storage'));
    await pumpPage(tester, const InitialPage());
    expect(find.text('Authentication Error'), findsOneWidget);

    stubStoredSession();
    final storedToken = Completer<String?>();
    when(accountService.getToken()).thenAnswer((_) => storedToken.future);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Validating session...'), findsOneWidget);

    storedToken.complete('token');
    await tester.pumpAndSettle();
    expect(find.byType(MainMenu), findsOneWidget);
  });

  testWidgets(
      'signing in on /import after a failed restore clears the error page',
      (tester) async {
    when(accountService.getToken()).thenThrow(Exception('no storage'));
    await pumpPage(tester, const InitialPage());
    push(tester, _importPage());
    await tester.pumpAndSettle();

    when(accountService.login('shuke', 'right')).thenAnswer((_) async => {});
    when(accountService.getToken()).thenAnswer((_) async => 'token');
    await tester.enterText(_username, 'shuke');
    await tester.enterText(_password, 'right');
    await tester.tap(_submit);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Authentication Error'), findsNothing);
    expect(find.byType(MainMenu), findsOneWidget);
  });

  testWidgets('a login that times out shows the localized message',
      (tester) async {
    await pumpPage(tester, const InitialPage());

    await failLogin(
      tester,
      DioException.connectionTimeout(
        timeout: const Duration(seconds: 30),
        requestOptions: RequestOptions(path: '/account/login'),
      ),
    );

    expect(
      find.widgetWithText(SnackBar, AppLocalizationsEn().serverUnreachable),
      findsOneWidget,
    );
    expect(find.textContaining('DioException'), findsNothing);
  });

  testWidgets('Registration cannot be opened while a login runs',
      (tester) async {
    final pending = Completer<dynamic>();
    when(accountService.login('shuke', 'pass'))
        .thenAnswer((_) => pending.future);
    await pumpPage(tester, const InitialPage());
    TextButton registerLink() =>
        tester.widget(find.widgetWithText(TextButton, _registerText));
    expect(registerLink().onPressed, isNotNull);

    await tester.enterText(_username, 'shuke');
    await tester.enterText(_password, 'pass');
    await tester.ensureVisible(_submit);
    await tester.tap(_submit);
    await tester.pump();
    expect(registerLink().onPressed, isNull);

    pending.completeError(_wrongPassword);
    await tester.pumpAndSettle();
    expect(registerLink().onPressed, isNotNull);
  });

  test('requestErrorMessage localizes only a request without a response', () {
    final l10n = AppLocalizationsZh();
    final request = RequestOptions(path: '/');
    String message(Object? error) =>
        Util.requestErrorMessage(error, l10n, fallback: 'fallback');

    expect(
        message(DioException(requestOptions: request)), l10n.serverUnreachable);
    expect(
      message(DioException(
        requestOptions: request,
        response: Response<dynamic>(requestOptions: request, statusCode: 500),
      )),
      isNot(l10n.serverUnreachable),
    );
    expect(message(_wrongPassword), _wrongPasswordText);
    expect(message(null), 'fallback');
  });
}
