import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/dependency_injection.dart' show locator;
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';
import 'package:happy_notes/screens/settings/profile_page.dart';
import 'package:happy_notes/screens/settings/set_password_page.dart';
import 'package:happy_notes/services/apple_auth_service.dart';
import 'package:happy_notes/services/google_auth_service.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../test_helpers/fake_sign_in_services.dart';
import '../test_helpers/seq_logger_setup.dart';

/// Records each request; [reply] decides how the API answers.
class _FakeAccountApi extends AccountApi {
  int profileRequests = 0;
  final List<(String, String)> requests = [];
  Future<void> Function() reply = () async {};

  @override
  Future<User> getMyInformation() async {
    profileRequests++;
    return User(username: 'shuke', email: 'shuke@example.com', hasPassword: false, createdAt: 0);
  }

  @override
  Future<void> setPassword(String newPassword, String idToken) {
    requests.add((newPassword, idToken));
    return reply();
  }
}

ApiException _apiError(int code) => ApiException({'successful': false, 'errorCode': code, 'message': 'raw $code'});

void main() {
  late _FakeAccountApi api;
  late FakeGoogleAuthService google;

  setUpAll(setupSeqLoggerForTesting);
  setUp(() => api = _FakeAccountApi());
  tearDown(locator.reset);

  void registerSignIn({bool googleAvailable = true, bool appleAvailable = false}) {
    google = FakeGoogleAuthService(available: googleAvailable);
    locator
      ..registerSingleton<GoogleAuthService>(google)
      ..registerSingleton<AppleAuthService>(FakeAppleAuthService(available: appleAvailable));
  }

  Widget app(Widget home, Locale locale) => MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      );

  /// Opens the page from the profile, as the person does.
  Future<void> openFromProfile(WidgetTester tester, {Locale locale = const Locale('en')}) async {
    registerSignIn();
    await tester.pumpWidget(app(ProfilePage(controller: ProfileController(accountApi: api)), locale));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.password));
    await tester.pumpAndSettle();
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    bool googleAvailable = true,
    bool appleAvailable = false,
    bool isWeb = false,
  }) async {
    registerSignIn(googleAvailable: googleAvailable, appleAvailable: appleAvailable);
    final controller = ProfileController(accountApi: api);
    addTearDown(controller.dispose);
    await tester.pump();
    await tester.pumpWidget(app(SetPasswordPage(controller: controller, isWeb: isWeb), const Locale('en')));
  }

  final fields = find.byType(TextFormField);
  final signIn = find.text('Sign in with Google');
  String textOf(WidgetTester tester, int index) => tester.widget<TextFormField>(fields.at(index)).controller!.text;

  Future<void> enter(WidgetTester tester, String password, [String? confirmation]) async {
    await tester.enterText(fields.at(0), password);
    await tester.enterText(fields.at(1), confirmation ?? password);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
  }

  for (final (locale, title, description, signInText, change, done, mismatch) in const [
    (
      Locale('en'),
      'Set Password',
      'you can also sign in with shuke@example.com and that password',
      'Sign in with Google',
      'Change Password',
      'Password set successfully!',
      'That sign-in does not match this account.',
    ),
    (
      Locale('zh'),
      '设置密码',
      '也可以用 shuke@example.com 和该密码登录',
      '使用 Google 登录',
      '修改密码',
      '密码设置成功！',
      '此次登录与当前账号不符。',
    ),
  ]) {
    testWidgets('in ${locale.languageCode}: a refusal allows a retry, and success updates the profile', (tester) async {
      await openFromProfile(tester, locale: locale);
      expect(find.widgetWithText(AppBar, title), findsOneWidget);
      expect(find.textContaining(description), findsOneWidget);

      await enter(tester, 'secret1');
      expect(api.requests, isEmpty);

      api.reply = () async => throw _apiError(121);
      await tester.tap(find.text(signInText));
      await tester.pumpAndSettle();
      expect(find.textContaining(mismatch), findsOneWidget);
      expect(textOf(tester, 0), 'secret1');
      expect(textOf(tester, 1), 'secret1');

      api.reply = () async {};
      await tester.tap(find.text(signInText));
      // Not pumpAndSettle: it would outlast the message.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }

      expect(api.requests, [('secret1', 'google-token'), ('secret1', 'google-token')]);
      expect(find.byType(SetPasswordPage), findsNothing);
      expect(find.text(done), findsOneWidget);
      expect(find.text(change), findsOneWidget);
      expect(find.text(title), findsNothing);
      expect(api.profileRequests, 1);
    });
  }

  testWidgets('unchecked entries never reach the sign-in', (tester) async {
    await pumpPage(tester);
    expect(signIn, findsNothing);

    for (final (password, confirmation, message) in const [
      ('', '', 'Please enter a new password'),
      ('short', 'short', 'Password must be at least 6 characters'),
      ('secret1', '', 'Please confirm your new password'),
      ('secret1', 'secret2', 'Passwords do not match'),
    ]) {
      await enter(tester, password, confirmation);
      expect(find.text(message), findsOneWidget);
      expect(signIn, findsNothing);
    }

    await enter(tester, 'secret1');
    expect(signIn, findsOneWidget);

    await tester.enterText(fields.at(0), 'secret2');
    await tester.pump();
    expect(signIn, findsNothing);
    expect(api.requests, isEmpty);
  });

  testWidgets('nothing is sent while the sign-in is open, and closing it keeps the input', (tester) async {
    final open = Completer<String?>();
    await pumpPage(tester);
    google.signIn = () => open.future;
    await enter(tester, 'secret1');

    await tester.tap(signIn);
    await tester.pump();
    expect(api.requests, isEmpty);
    expect(signIn, findsNothing);
    expect(tester.widget<TextFormField>(fields.at(0)).enabled, isFalse);

    open.complete(null);
    await tester.pumpAndSettle();
    expect(api.requests, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
    expect(textOf(tester, 0), 'secret1');
    expect(textOf(tester, 1), 'secret1');
    expect(signIn, findsOneWidget);
  });

  testWidgets('a failed sign-in shows a message and sends nothing', (tester) async {
    await pumpPage(tester);
    google.signIn = () async => throw StateError('no network');
    await enter(tester, 'secret1');

    await tester.tap(signIn);
    await tester.pumpAndSettle();

    expect(find.text('Google sign-in failed'), findsOneWidget);
    expect(api.requests, isEmpty);
  });

  testWidgets('leaving during the sign-in sends nothing', (tester) async {
    final open = Completer<String?>();
    await openFromProfile(tester);
    google.signIn = () => open.future;
    await enter(tester, 'secret1');
    await tester.tap(signIn);
    await tester.pump();

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    open.complete('google-token');
    await tester.pumpAndSettle();

    expect(api.requests, isEmpty);
    expect(find.text('Set Password'), findsOneWidget);
  });

  testWidgets('the web button sends once', (tester) async {
    final running = Completer<void>();
    api.reply = () => running.future;
    await pumpPage(tester, isWeb: true);
    await enter(tester, 'secret1');

    await tester.tap(find.text('web google'));
    await tester.tap(find.text('web google'));
    await tester.pump();

    expect(api.requests, [('secret1', 'web-token')]);
    running.completeError(_apiError(109));
    await tester.pumpAndSettle();
  });

  testWidgets('Apple sign-in confirms too', (tester) async {
    await pumpPage(tester, googleAvailable: false, appleAvailable: true);
    api.reply = () async => throw _apiError(109);
    await enter(tester, 'secret1');

    await tester.tap(find.byType(SignInWithAppleButton));
    await tester.pumpAndSettle();

    expect(api.requests, [('secret1', 'apple-token')]);
  });

  testWidgets('says so when no sign-in is available', (tester) async {
    await pumpPage(tester, googleAvailable: false);

    expect(find.textContaining('Google or Apple sign-in is not available here'), findsOneWidget);
    expect(fields, findsNothing);
  });

  testWidgets('a password set elsewhere shows a message, and the profile offers to change it', (tester) async {
    await openFromProfile(tester);
    api.reply = () async => throw _apiError(122);
    await enter(tester, 'secret1');

    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(find.text('This account already has a password.'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Change Password'), findsOneWidget);
  });

  for (final (error, message) in <(Object, String)>[
    (_apiError(109), 'That sign-in does not match this account.'),
    (_apiError(1), 'Could not set the password. Try again.'),
    (
      DioException.connectionError(requestOptions: RequestOptions(), reason: 'offline'),
      "Can't reach the server. Check your connection and try again."
    ),
  ]) {
    testWidgets('explains the failure: $message', (tester) async {
      await pumpPage(tester);
      api.reply = () async => throw error;
      await enter(tester, 'secret1');

      await tester.tap(signIn);
      await tester.pumpAndSettle();

      expect(find.textContaining(message), findsOneWidget);
      expect(signIn, findsOneWidget);
    });
  }
}
