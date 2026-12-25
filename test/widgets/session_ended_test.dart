import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/client_version_policy_api.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/dio_client.dart';
import 'package:happy_notes/dio_interceptors/auth_interceptor.dart';
import 'package:happy_notes/dio_interceptors/client_identity_interceptor.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/main.dart';
import 'package:happy_notes/models/client_version_policy.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/screens/account/login.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:happy_notes/services/client_version_update_service.dart';
import 'package:happy_notes/widgets/client_version_update_dialog.dart';
import 'package:happy_notes/widgets/session_ended_dialog.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/widget_test_harness.dart';

const _apiUrl = 'https://api.happynotes.example';
const _uploaderUrl = 'https://uploader.happynotes.example';
const _claims = 'http://schemas.xmlsoap.org/ws/2005/05/identity/claims';

String _tokenFor(int userId, String id) => JWT(<String, dynamic>{
      '$_claims/nameidentifier': '$userId',
      '$_claims/emailaddress': 'user$userId@example.com',
      'jti': id,
      'exp': DateTime.now().add(const Duration(days: 300)).millisecondsSinceEpoch ~/ 1000,
    }).sign(SecretKey('test'));

ResponseBody _json(int status, Object body) =>
    ResponseBody.fromString(jsonEncode(body), status, headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>[Headers.jsonContentType],
    });

/// The HappyNotes servers behind the real DioClient.
class _FakeServer implements HttpClientAdapter {
  /// Tokens whose session has ended.
  final Set<String> endedTokens = <String>{};

  /// The token that the next sign-in returns.
  String? loginToken;

  /// Answers per path. A path without one gets the default answer.
  final Map<String, Future<ResponseBody> Function()> answers = <String, Future<ResponseBody> Function()>{};

  @override
  Future<ResponseBody> fetch(
      RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final answer = answers[options.uri.path];
    if (answer != null) return answer();

    final authorization = options.headers['Authorization'] as String?;
    if (authorization != null && endedTokens.contains(authorization.substring('Bearer '.length))) {
      return _json(401, <String, dynamic>{});
    }
    final Object data;
    if (options.uri.path == '/account/login') {
      data = <String, dynamic>{'token': loginToken};
    } else if (options.uri.path == '/settings/getAll') {
      data = <dynamic>[];
    } else {
      data = <String, dynamic>{'dataList': <dynamic>[], 'totalCount': 0};
    }
    return _json(200, <String, dynamic>{'successful': true, 'data': data});
  }

  @override
  void close({bool force = false}) {}
}

class _ForcedUpdateApi extends ClientVersionPolicyApi {
  _ForcedUpdateApi() : super(dio: Dio());

  @override
  Future<ClientVersionPolicy> getPolicy(String platform) async => const ClientVersionPolicy(
        minSupportedBuild: 200,
        latestVersion: '3.0.0',
        latestBuild: 200,
        storeUrl: 'https://store.example/app',
      );
}

/// Runs the real app, providers, services and interceptors. Only the network
/// and the platform plugins are faked.
void main() {
  late _FakeServer server;
  late Dio dio;
  late String token;

  final dialog = find.byType(SessionEndedDialog);
  final editor = find.byKey(const ValueKey<String>('e2e-note-editor'));

  setUpAll(() async {
    await dotenv.load(fileName: '.env');
  });

  setUp(() {
    AppConfig.setConfigValues(<String, String>{
      AppConstants.apiBaseUrl: _apiUrl,
      AppConstants.uploaderBaseUrl: _uploaderUrl,
    });
    PackageInfo.setMockInitialValues(
      appName: 'HappyNotes',
      packageName: 'com.shukebeta.happynotes',
      version: '2.0.0',
      buildNumber: '101',
      buildSignature: '',
    );
    token = _tokenFor(7, 'first');
    SharedPreferences.setMockInitialValues(<String, Object>{'accessToken': token, 'baseUrl': _apiUrl});
    server = _FakeServer();
  });

  tearDown(() async {
    UserSession().id = null;
    UserSession().email = null;
    UserSession().userSettings = null;
    AppConfig.clearConfigOverrides();
    await GetIt.instance.reset();
  });

  /// DioClient keeps its Dio for the whole file, but these interceptors hold
  /// the services and futures of the test that created them.
  void connectDio() {
    dio = DioClient.getInstance()..httpClientAdapter = server;
    final interceptors = dio.interceptors;
    interceptors.removeWhere((interceptor) => interceptor is LogInterceptor);
    interceptors[interceptors.indexWhere((i) => i is ClientIdentityInterceptor)] = ClientIdentityInterceptor();
    interceptors[interceptors.indexWhere((i) => i is AuthInterceptor)] = AuthInterceptor();
  }

  Future<void> openApp(WidgetTester tester, {ClientVersionUpdateService? updates}) async {
    final app = buildWidgetTestHarness(
      HappyNotesApp(clientVersionUpdateService: updates, clientPlatformOverride: updates == null ? null : 'ios'),
    );
    connectDio();
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
  }

  /// Sends a request and returns the status it fails with, or null.
  Future<int?> send(String url, {Map<String, dynamic>? headers, String method = 'GET'}) async {
    try {
      await dio.request<dynamic>(url, options: Options(method: method, headers: headers));
      return null;
    } on DioException catch (error) {
      return error.response?.statusCode;
    }
  }

  Future<String?> storedToken() async => (await SharedPreferences.getInstance()).getString('accessToken');

  Future<void> endSession(WidgetTester tester) async {
    server.endedTokens.add(token);
    unawaited(send('/notes/myLatest/10/1'));
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
  }

  Future<void> openNewNote(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey<String>('e2e-new-note-entry')));
    await tester.pumpAndSettle();
    expect(find.byType(NewNote), findsOneWidget);
  }

  Future<void> signIn(WidgetTester tester, String newToken) async {
    server.loginToken = newToken;
    await tester.enterText(find.byKey(const ValueKey<String>('e2e-login-username')), 'user');
    await tester.enterText(find.byKey(const ValueKey<String>('e2e-login-password')), 'password');
    await tester.tap(find.byKey(const ValueKey<String>('e2e-login-submit')));
    await tester.pumpAndSettle();
  }

  AuthProvider auth(WidgetTester tester) =>
      Provider.of<AuthProvider>(tester.element(find.byType(HappyNotesApp)), listen: false);

  testWidgets('several 401 responses show one dialog and still reach their callers', (tester) async {
    await openApp(tester);
    expect(find.byType(MainMenu), findsOneWidget);
    expect(dialog, findsNothing);

    server.endedTokens.add(token);
    final statuses = Future.wait(<Future<int?>>[
      send('/notes/myLatest/10/1'),
      send('/api/notev2', method: 'POST'),
      send('/note/delete/1', method: 'DELETE'),
    ]);
    await tester.pumpAndSettle();

    expect(await statuses, <int>[401, 401, 401]);
    expect(dialog, findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
  });

  testWidgets('"Sign in" on Home leads to the login page and clears the token', (tester) async {
    await openApp(tester);
    await endSession(tester);

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.byType(Login), findsOneWidget);
    expect(find.byType(MainMenu), findsNothing);
    expect(dialog, findsNothing);
    expect(await storedToken(), isNull);
  });

  testWidgets('"Sign in" on a pushed page keeps the unsent note for the same user', (tester) async {
    await openApp(tester);
    await openNewNote(tester);
    await tester.enterText(editor, 'unsent text');
    await endSession(tester);

    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(find.byType(Login), findsOneWidget);
    expect(find.byType(NewNote), findsNothing);
    expect(await storedToken(), isNull);

    final newToken = _tokenFor(7, 'second');
    await signIn(tester, newToken);
    expect(await storedToken(), newToken);
    await openNewNote(tester);

    expect(tester.widget<TextField>(editor).controller!.text, 'unsent text');
    expect(dialog, findsNothing);
  });

  testWidgets('"Later" keeps the page, its text and the session until the next 401', (tester) async {
    await openApp(tester);
    await openNewNote(tester);
    await tester.enterText(editor, 'unsent text');
    await endSession(tester);

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    expect(find.byType(NewNote), findsOneWidget);
    expect(tester.widget<TextField>(editor).controller!.text, 'unsent text');
    expect(await storedToken(), token);
    expect(auth(tester).isAuthenticated, isTrue);

    await endSession(tester);
  });

  for (final (name, url, headers) in <(String, String, Map<String, dynamic>?)>[
    ('the uploader', '$_uploaderUrl/api/upload', null),
    ('another host', 'https://mastodon.example/api/upload', null),
    ('an AllowAnonymous request', '/api/upload', <String, dynamic>{'AllowAnonymous': true}),
    (
      'an AllowAnonymous request with a token',
      '/api/upload',
      <String, dynamic>{'AllowAnonymous': true, 'Authorization': 'current'}
    ),
  ]) {
    testWidgets('a 401 from $name shows no dialog', (tester) async {
      await openApp(tester);
      server.answers['/api/upload'] = () async => _json(401, <String, dynamic>{});
      final requestHeaders = headers == null
          ? null
          : <String, dynamic>{...headers, if (headers.containsKey('Authorization')) 'Authorization': 'Bearer $token'};

      final status = send(url, headers: requestHeaders);
      await tester.pumpAndSettle();

      expect(await status, 401);
      expect(dialog, findsNothing);
    });
  }

  testWidgets('a late 401 for an earlier token shows no dialog', (tester) async {
    await openApp(tester);
    final afterLogout = Completer<ResponseBody>();
    final afterSwitch = Completer<ResponseBody>();
    server.answers['/slow/1'] = () => afterLogout.future;
    server.answers['/slow/2'] = () => afterSwitch.future;
    final first = send('/slow/1');
    final second = send('/slow/2');
    await tester.pumpAndSettle();

    unawaited(auth(tester).logout());
    await tester.pumpAndSettle();
    afterLogout.complete(_json(401, <String, dynamic>{}));
    await tester.pumpAndSettle();
    expect(await first, 401);
    expect(find.byType(Login), findsOneWidget);
    expect(dialog, findsNothing);

    final otherToken = _tokenFor(8, 'other');
    await signIn(tester, otherToken);
    afterSwitch.complete(_json(401, <String, dynamic>{}));
    await tester.pumpAndSettle();
    expect(await second, 401);
    expect(find.byType(MainMenu), findsOneWidget);
    expect(dialog, findsNothing);
    expect(await storedToken(), otherToken);
  });

  for (final (name, answer) in <(String, Future<ResponseBody> Function())>[
    (
      'a timeout',
      () => throw DioException.connectionTimeout(
          timeout: const Duration(seconds: 30), requestOptions: RequestOptions(path: '/checked'))
    ),
    ('a 500', () async => _json(500, <String, dynamic>{})),
    ('HTTP 200 with successful: false', () async => _json(200, <String, dynamic>{'successful': false})),
  ]) {
    testWidgets('$name shows no dialog', (tester) async {
      await openApp(tester);
      server.answers['/checked'] = answer;

      final status = send('/checked');
      await tester.pumpAndSettle();

      expect(await status, isNot(401));
      expect(dialog, findsNothing);
      expect(find.byType(MainMenu), findsOneWidget);
    });
  }

  testWidgets('401 responses during startup sign out without a dialog', (tester) async {
    server.endedTokens.add(token);
    final settings = Completer<ResponseBody>();
    server.answers['/settings/getAll'] = () => settings.future;
    await openApp(tester);
    final status = send('/notes/myLatest/10/1');
    await tester.pumpAndSettle();
    expect(await status, 401);
    expect(find.byType(MainMenu), findsOneWidget);
    expect(dialog, findsNothing);

    settings.complete(_json(401, <String, dynamic>{}));
    await tester.pumpAndSettle();

    expect(find.byType(Login), findsOneWidget);
    expect(dialog, findsNothing);
    expect(await storedToken(), isNull);
  });

  testWidgets('a sign-in whose settings request gets a 401 shows no dialog', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await openApp(tester);
    server.endedTokens.add(token);

    await signIn(tester, token);

    expect(find.byType(Login), findsOneWidget);
    expect(dialog, findsNothing);
    expect(await storedToken(), isNull);
  });

  testWidgets('a forced update is not covered or closed', (tester) async {
    await openApp(
      tester,
      updates: ClientVersionUpdateService(policyApi: _ForcedUpdateApi(), platform: 'ios'),
    );
    expect(find.byType(ClientVersionUpdateDialog), findsOneWidget);

    server.endedTokens.add(token);
    final status = send('/notes/myLatest/10/1');
    await tester.pumpAndSettle();

    expect(await status, 401);
    expect(dialog, findsNothing);
    expect(find.byType(ClientVersionUpdateDialog), findsOneWidget);
  });

  for (final (locale, texts) in <(Locale, List<String>)>[
    (const Locale('en'), <String>['Your session has ended', 'Please sign in again to continue.', 'Later', 'Sign in']),
    (const Locale('zh'), <String>['会话已结束', '请重新登录后继续使用。', '稍后', '登录']),
  ]) {
    testWidgets('the dialog text exists in ${locale.languageCode}', (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const SessionEndedDialog(),
      ));

      for (final text in texts) {
        expect(find.text(text), findsOneWidget);
      }
    });
  }
}
