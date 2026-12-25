import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/dio_interceptors/auth_interceptor.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/screens/account/forgot_password.dart';
import 'package:happy_notes/screens/account/login.dart';
import 'package:happy_notes/services/account_service.dart';
import 'package:happy_notes/services/google_auth_service.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider_test.mocks.dart';
import '../test_helpers/widget_test_harness.dart';

/// Records what would go over the network and answers with [respond].
class _RecordingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = <RequestOptions>[];
  late Future<ResponseBody> Function(RequestOptions options) respond;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Map<String, dynamic> body, {int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

const _requestedEn = 'If this address belongs to an account, an email is on '
    'its way. The link in it works for 1 hour.';
const _requestedZh = '如果该邮箱属于某个账号，邮件很快就会送达。邮件中的链接 1 小时内有效。';
const _invalidEmail = 'Please enter a valid email address';
const _requestFailed = 'Could not request a password reset. Please try again.';

final _username = find.byKey(const ValueKey('e2e-login-username'));
final _password = find.byKey(const ValueKey('e2e-login-password'));
final _page = find.byType(ForgotPassword);
final _email = find.descendant(of: _page, matching: find.byType(TextFormField));
final _submit =
    find.descendant(of: _page, matching: find.byType(ElevatedButton));

/// The real pages, AccountApi, Dio and AuthInterceptor; only the network and
/// the stored token are faked.
void main() {
  late _RecordingAdapter adapter;

  setUpAll(() => dotenv.load(fileName: '.env'));

  setUp(() {
    registerTestMocks();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    adapter = _RecordingAdapter()
      ..respond = (_) async => _json({'successful': true});
  });

  tearDown(() => GetIt.instance.reset());

  Future<Dio> pumpLogin(WidgetTester tester, {Locale? locale}) async {
    const login = Login(title: 'Login');
    final app = buildWidgetTestHarness(locale == null
        ? login
        : MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: login,
          ));
    final accountService = MockAccountService();
    when(accountService.getToken()).thenAnswer((_) async => 'stored-token');
    final googleAuthService = MockGoogleAuthService();
    when(googleAuthService.isAvailable).thenReturn(false);
    final getIt = GetIt.instance;
    getIt
      ..unregister<AccountService>()
      ..registerSingleton<AccountService>(accountService)
      ..unregister<GoogleAuthService>()
      ..registerSingleton<GoogleAuthService>(googleAuthService);
    final dio = Dio(BaseOptions(baseUrl: AppConfig.apiBaseUrl))
      ..httpClientAdapter = adapter
      ..interceptors.add(AuthInterceptor());
    getIt
      ..unregister<AccountApi>()
      ..registerSingleton<AccountApi>(AccountApi(dio: dio));
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    return dio;
  }

  Future<void> openPage(WidgetTester tester,
      {String text = 'Forgot password?'}) async {
    final button = find.widgetWithText(TextButton, text);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(_page, findsOneWidget);
  }

  String textIn(WidgetTester tester, Finder field) => tester
      .widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)))
      .controller
      .text;

  for (final (loginName, email) in <(String, String)>[
    (' shuke@example.com ', 'shuke@example.com'),
    ('shuke', ''),
    ('', ''),
  ]) {
    testWidgets('login name "$loginName" fills in "$email"', (tester) async {
      await pumpLogin(tester);
      await tester.enterText(_username, loginName);

      await openPage(tester);

      expect(textIn(tester, _email), email);
    });
  }

  testWidgets('an email without an @ is refused and sends nothing',
      (tester) async {
    await pumpLogin(tester);
    await openPage(tester);

    for (final email in ['', '   ', 'shuke']) {
      await tester.enterText(_email, email);
      await tester.tap(_submit);
      await tester.pumpAndSettle();

      expect(find.text(_invalidEmail), findsOneWidget, reason: '"$email"');
    }
    expect(adapter.requests, isEmpty);
  });

  testWidgets('a double tap sends one anonymous request with a trimmed email',
      (tester) async {
    final dio = await pumpLogin(tester);
    final pending = Completer<ResponseBody>();
    adapter.respond = (_) => pending.future;
    await openPage(tester);
    await tester.enterText(_email, '  shuke@example.com ');

    // No frame in between: the button is still enabled for the second tap.
    await tester.tap(_submit);
    await tester.tap(_submit);
    await tester.pump();
    await tester.tap(_submit);
    await tester.pump();
    expect(find.text(_requestedEn), findsNothing);
    pending.complete(_json({'successful': true}));
    await tester.pumpAndSettle();

    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.path, '/Account/RequestPasswordReset');
    expect(request.data, {'email': 'shuke@example.com'});
    expect(request.headers.keys.map((key) => key.toLowerCase()),
        isNot(contains('authorization')));
    expect(find.text(_requestedEn), findsOneWidget);
    expect(_email, findsNothing);

    // The same setup does add the token to a request that needs a sign-in.
    adapter.respond = (_) async => _json({});
    unawaited(dio.get<dynamic>('/signed-in'));
    await tester.pumpAndSettle();
    expect(
        adapter.requests.last.headers['Authorization'], 'Bearer stored-token');
  });

  for (final (name, fail, message)
      in <(String, Future<ResponseBody> Function(RequestOptions), String)>[
    (
      'without a connection',
      (options) async => throw DioException.connectionError(
          requestOptions: options, reason: 'offline'),
      "Can't reach the server. Check your connection and try again.",
    ),
    (
      'with status 500',
      (_) async => _json({'message': 'boom'}, status: 500),
      _requestFailed,
    ),
    (
      'with an unsuccessful answer',
      (_) async => _json({'successful': false, 'errorCode': 1}),
      _requestFailed,
    ),
  ]) {
    testWidgets('a request that fails $name keeps the email and can be resent',
        (tester) async {
      await pumpLogin(tester);
      adapter.respond = fail;
      await openPage(tester);
      await tester.enterText(_email, 'shuke@example.com');

      await tester.tap(_submit);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(SnackBar, message), findsOneWidget);
      expect(textIn(tester, _email), 'shuke@example.com');

      adapter.respond = (_) async => _json({'successful': true});
      await tester.tap(_submit);
      await tester.pumpAndSettle();

      expect(adapter.requests, hasLength(2));
      expect(find.text(_requestedEn), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  testWidgets('Back leaves the text on the login page in place',
      (tester) async {
    await pumpLogin(tester);
    await tester.enterText(_username, 'shuke');
    await tester.enterText(_password, 'secret');
    await openPage(tester);
    await tester.enterText(_email, 'other@example.com');

    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(_page, findsNothing);
    expect(textIn(tester, _username), 'shuke');
    expect(textIn(tester, _password), 'secret');
  });

  testWidgets('the texts are localized in Chinese', (tester) async {
    await pumpLogin(tester, locale: const Locale('zh'));
    await tester.enterText(_username, 'shuke@example.com');
    await openPage(tester, text: '忘记密码？');

    await tester.tap(_submit);
    await tester.pumpAndSettle();

    expect(find.text(_requestedZh), findsOneWidget);
  });
}
