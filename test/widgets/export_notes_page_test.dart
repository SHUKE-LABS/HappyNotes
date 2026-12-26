import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/apis/note_export_api.dart';
import 'package:happy_notes/dependency_injection.dart' show locator;
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/screens/settings/export_notes_page.dart';
import 'package:happy_notes/services/apple_auth_service.dart';
import 'package:happy_notes/services/google_auth_service.dart';
import 'package:happy_notes/services/note_export_service.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../test_helpers/seq_logger_setup.dart';

class _FakeAccountApi extends AccountApi {
  _FakeAccountApi({required this.hasPassword});

  final bool hasPassword;
  bool fail = false;

  @override
  Future<User> getMyInformation() async {
    if (fail) throw StateError('offline');
    return User(username: 'shuke', email: 'shuke@example.com', hasPassword: hasPassword, createdAt: 0);
  }
}

/// Records each request; [reply] decides how the API and the save step end.
class _FakeExportService implements NoteExportService {
  final List<Map<String, dynamic>> requests = [];
  final List<CancelToken?> cancelTokens = [];
  Future<void> Function() reply = () async {};

  @override
  Future<void> export(ExportConfirmation confirmation, {CancelToken? cancelToken, Rect? shareOrigin}) {
    requests.add(confirmation.toJson());
    cancelTokens.add(cancelToken);
    return reply();
  }
}

class _FakeGoogleAuthService extends GoogleAuthService {
  _FakeGoogleAuthService({this.available = true});

  final bool available;
  Future<String?> Function() signIn = () async => 'google-token';

  @override
  bool get isAvailable => available;

  @override
  Future<String?> signInWithButton() => signIn();

  @override
  Widget buildWebSignInButton({required ValueChanged<String> onIdToken}) =>
      TextButton(onPressed: () => onIdToken('web-token'), child: const Text('web google'));
}

class _FakeAppleAuthService extends AppleAuthService {
  _FakeAppleAuthService({this.available = false});

  final bool available;

  @override
  bool get isAvailable => available;

  @override
  Future<AppleAuthCredential?> signInWithButton() async =>
      const AppleAuthCredential(identityToken: 'apple-token', authorizationCode: 'code');
}

ApiException _apiError(int code) => ApiException({'successful': false, 'errorCode': code, 'message': 'raw $code'});

void main() {
  late _FakeExportService exportService;
  late _FakeGoogleAuthService google;

  setUpAll(setupSeqLoggerForTesting);
  setUp(() => exportService = _FakeExportService());
  tearDown(locator.reset);

  Future<void> pumpPage(
    WidgetTester tester, {
    bool hasPassword = true,
    bool googleAvailable = true,
    bool appleAvailable = false,
    bool isWeb = false,
    Locale locale = const Locale('en'),
    _FakeAccountApi? accountApi,
  }) async {
    google = _FakeGoogleAuthService(available: googleAvailable);
    locator
      ..registerSingleton<NoteExportService>(exportService)
      ..registerSingleton<GoogleAuthService>(google)
      ..registerSingleton<AppleAuthService>(_FakeAppleAuthService(available: appleAvailable));
    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigatorKey,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const Text('page below'),
    ));
    navigatorKey.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => ExportNotesPage(
        accountApi: accountApi ?? _FakeAccountApi(hasPassword: hasPassword),
        isWeb: isWeb,
      ),
    ));
    await tester.pumpAndSettle();
  }

  final passwordField = find.byKey(const ValueKey<String>('export-notes-password'));
  final submit = find.byKey(const ValueKey<String>('export-notes-submit'));
  String passwordText(WidgetTester tester) => tester.widget<TextFormField>(passwordField).controller!.text;

  Future<void> submitPassword(WidgetTester tester, String password) async {
    await tester.enterText(passwordField, password);
    await tester.tap(submit);
    await tester.pump();
  }

  for (final (locale, progress, wrongPassword, failed) in const [
    (
      Locale('en'),
      'Exporting your notes. Stay on this page until it finishes.',
      'Wrong password. Try again.',
      'Could not export your notes. Try again.',
    ),
    (Locale('zh'), '正在导出笔记。完成前请停留在此页面。', '密码错误，请重试。', '无法导出笔记，请重试。'),
  ]) {
    group('in ${locale.languageCode}', () {
      testWidgets('a tap shows progress and blocks a second one', (tester) async {
        final running = Completer<void>();
        exportService.reply = () => running.future;
        await pumpPage(tester, locale: locale);
        await tester.enterText(passwordField, 'secret');

        await tester.tap(submit);
        await tester.tap(submit);
        await tester.pump();

        expect(find.text(progress), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(submit, findsNothing);
        expect(exportService.requests, [
          {'password': 'secret'}
        ]);

        running.complete();
        await tester.pumpAndSettle();
        expect(find.text(progress), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(passwordText(tester), isEmpty);
      });

      testWidgets('a wrong password shows a message, and a second try works', (tester) async {
        exportService.reply = () async => throw _apiError(121);
        await pumpPage(tester, locale: locale);

        await submitPassword(tester, 'wrong');
        await tester.pumpAndSettle();
        expect(find.text(wrongPassword), findsOneWidget);
        expect(passwordText(tester), isEmpty);

        exportService.reply = () async {};
        await submitPassword(tester, 'right');
        await tester.pumpAndSettle();
        expect(exportService.requests, [
          {'password': 'wrong'},
          {'password': 'right'},
        ]);
      });

      testWidgets('a failure shows a message and allows a retry', (tester) async {
        exportService.reply = () async => throw StateError('disk full');
        await pumpPage(tester, locale: locale);

        await submitPassword(tester, 'secret');
        await tester.pumpAndSettle();
        expect(find.text(failed), findsOneWidget);
        expect(passwordText(tester), isEmpty);

        exportService.reply = () async {};
        await submitPassword(tester, 'secret');
        await tester.pumpAndSettle();
        expect(exportService.requests, hasLength(2));
      });
    });
  }

  testWidgets('requests nothing without a password', (tester) async {
    await pumpPage(tester);
    expect(exportService.requests, isEmpty);

    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('Please enter your password'), findsOneWidget);
    expect(exportService.requests, isEmpty);
  });

  testWidgets('going back before the password exports nothing', (tester) async {
    await pumpPage(tester);
    await tester.enterText(passwordField, 'secret');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('page below'), findsOneWidget);
    expect(exportService.requests, isEmpty);
  });

  testWidgets('going back during the export cancels it without a message', (tester) async {
    final running = Completer<void>();
    exportService.reply = () => running.future;
    await pumpPage(tester);
    await submitPassword(tester, 'secret');
    expect(exportService.cancelTokens.single!.isCancelled, isFalse);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(exportService.cancelTokens.single!.isCancelled, isTrue);
    running.completeError(StateError('cancelled'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  for (final (error, message) in <(Object, String)>[
    (_apiError(120), 'Another export of your notes is still running. Try again when it finishes.'),
    (
      DioException.connectionError(requestOptions: RequestOptions(), reason: 'offline'),
      "Can't reach the server. Check your connection and try again."
    ),
  ]) {
    testWidgets('explains the failure: $message', (tester) async {
      exportService.reply = () async => throw error;
      await pumpPage(tester);

      await submitPassword(tester, 'secret');
      await tester.pumpAndSettle();

      expect(find.text(message), findsOneWidget);
    });
  }

  testWidgets('a profile that fails to load can be retried', (tester) async {
    final accountApi = _FakeAccountApi(hasPassword: true)..fail = true;
    await pumpPage(tester, accountApi: accountApi);
    expect(passwordField, findsNothing);

    accountApi.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(passwordField, findsOneWidget);
  });

  group('an account without a password', () {
    testWidgets('exports after a new Google sign-in', (tester) async {
      await pumpPage(tester, hasPassword: false);
      expect(passwordField, findsNothing);
      expect(find.byType(SignInWithAppleButton), findsNothing);
      expect(exportService.requests, isEmpty);

      await tester.tap(find.text('Sign in with Google'));
      await tester.pumpAndSettle();

      expect(exportService.requests, [
        {'idToken': 'google-token'}
      ]);
    });

    testWidgets('exports after a new Apple sign-in', (tester) async {
      await pumpPage(tester, hasPassword: false, googleAvailable: false, appleAvailable: true);

      await tester.tap(find.byType(SignInWithAppleButton));
      await tester.pumpAndSettle();

      expect(exportService.requests, [
        {'idToken': 'apple-token'}
      ]);
    });

    testWidgets('uses the Google button of the web, once per export', (tester) async {
      final running = Completer<void>();
      exportService.reply = () => running.future;
      await pumpPage(tester, hasPassword: false, isWeb: true);

      await tester.tap(find.text('web google'));
      await tester.tap(find.text('web google'));
      await tester.pump();

      expect(find.text('web google'), findsNothing);
      expect(exportService.requests, [
        {'idToken': 'web-token'}
      ]);
      running.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('closing the sign-in exports nothing', (tester) async {
      await pumpPage(tester, hasPassword: false);
      google.signIn = () async => null;

      await tester.tap(find.text('Sign in with Google'));
      await tester.pumpAndSettle();

      expect(exportService.requests, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Sign in with Google'), findsOneWidget);
    });

    testWidgets('leaving during the sign-in exports nothing', (tester) async {
      final signIn = Completer<String?>();
      await pumpPage(tester, hasPassword: false);
      google.signIn = () => signIn.future;
      await tester.tap(find.text('Sign in with Google'));
      await tester.pump();

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      signIn.complete('google-token');
      await tester.pumpAndSettle();

      expect(exportService.requests, isEmpty);
    });

    testWidgets('a failed sign-in shows a message and exports nothing', (tester) async {
      await pumpPage(tester, hasPassword: false);
      google.signIn = () async => throw StateError('no network');

      await tester.tap(find.text('Sign in with Google'));
      await tester.pumpAndSettle();

      expect(find.text('Google sign-in failed'), findsOneWidget);
      expect(exportService.requests, isEmpty);
    });

    for (final code in [109, 121]) {
      testWidgets('a refused sign-in ($code) shows a message and allows a retry', (tester) async {
        exportService.reply = () async => throw _apiError(code);
        await pumpPage(tester, hasPassword: false);

        await tester.tap(find.text('Sign in with Google'));
        await tester.pumpAndSettle();

        expect(find.textContaining('That sign-in does not match this account.'), findsOneWidget);
        expect(find.text('Sign in with Google'), findsOneWidget);
      });
    }

    testWidgets('says so when no sign-in is available', (tester) async {
      await pumpPage(tester, hasPassword: false, googleAvailable: false);

      expect(find.textContaining('Google or Apple sign-in is not available here'), findsOneWidget);
    });
  });
}
