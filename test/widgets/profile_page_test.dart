import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/screens/settings/change_password_page.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';
import 'package:happy_notes/screens/settings/profile_page.dart';

import '../test_helpers/fake_notes_dio.dart';
import '../test_helpers/fake_password_auth_provider.dart';
import '../test_helpers/seq_logger_setup.dart';

class _FakeProfileController extends ProfileController {
  User? user;
  bool loading = false;
  String? message;
  bool changePasswordSucceeds = true;

  _FakeProfileController() : super();

  @override
  Future<void> fetchUserInfo() async {}

  @override
  Future<bool> changePassword(String current, String next) async {
    return changePasswordSucceeds;
  }

  @override
  User? get currentUser => user;

  @override
  bool get isLoading => loading;

  @override
  String? get errorMessage => message;
}

User _user({bool hasPassword = true}) {
  return User(
    username: 'shuke',
    email: 'shuke@example.com',
    hasPassword: hasPassword,
    createdAt: 0,
  );
}

void main() {
  setUpAll(setupSeqLoggerForTesting);

  testWidgets('shows the profile loading state', (tester) async {
    final loadingController = _FakeProfileController()..loading = true;
    await tester.pumpWidget(
      MaterialApp(home: ProfilePage(controller: loadingController)),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('shows the profile error state', (tester) async {
    final errorController = _FakeProfileController()
      ..message = 'Failed to load profile information.';
    await tester.pumpWidget(
      MaterialApp(home: ProfilePage(controller: errorController)),
    );
    await tester.pump();
    expect(find.text('Something went wrong.'), findsOneWidget);
  });

  testWidgets('renders account details and password action without an avatar',
      (tester) async {
    final controller = _FakeProfileController()..user = _user();
    await tester.pumpWidget(
      MaterialApp(home: ProfilePage(controller: controller)),
    );

    expect(find.text('shuke'), findsOneWidget);
    expect(find.text('shuke@example.com'), findsOneWidget);
    expect(find.byIcon(Icons.person), findsOneWidget);
    expect(find.text('Set up your avatar'), findsNothing);
    expect(find.text('Change Password'), findsOneWidget);
    expect(find.byType(Card), findsNWidgets(2));
  });

  for (final (locale, setPassword, changePassword) in const [
    (Locale('en'), 'Set Password', 'Change Password'),
    (Locale('zh'), '设置密码', '修改密码'),
  ]) {
    for (final hasPassword in [true, false]) {
      testWidgets(
          'offers the right password action in ${locale.languageCode}, '
          'hasPassword: $hasPassword', (tester) async {
        final controller = _FakeProfileController()
          ..user = _user(hasPassword: hasPassword);
        await tester.pumpWidget(MaterialApp(
          locale: locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ProfilePage(controller: controller),
        ));

        expect(find.text(changePassword),
            hasPassword ? findsOneWidget : findsNothing);
        expect(
            find.text(setPassword), hasPassword ? findsNothing : findsOneWidget);
      });
    }
  }

  testWidgets('shows success feedback after changing the password',
      (tester) async {
    final controller = _FakeProfileController()..user = _user();
    await tester.pumpWidget(
      MaterialApp(home: ProfilePage(controller: controller)),
    );

    await tester.tap(find.text('Change Password'));
    await tester.pumpAndSettle();
    expect(find.byType(ChangePasswordPage), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'current-password');
    await tester.enterText(fields.at(1), 'new-password');
    await tester.enterText(fields.at(2), 'new-password');
    await tester.tap(find.text('Update Password'));
    await tester.pumpAndSettle();

    expect(find.text('Password changed successfully!'), findsOneWidget);
  });

  testWidgets('keeps the password page open when the API rejects the change',
      (tester) async {
    final dio = FakeNotesDio()
      ..getResponse = {'successful': true, 'data': _user().toJson()}
      ..postResponse = {
        'successful': false,
        'errorCode': 108,
        'message': 'Old password is incorrect',
      };
    final accountApi = AccountApi(dio: dio);
    final controller = ProfileController(
      accountApi: accountApi,
      authProvider: FakePasswordAuthProvider(accountApi),
    );
    await tester.pumpWidget(
      MaterialApp(home: ProfilePage(controller: controller)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Change Password'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'wrong-password');
    await tester.enterText(fields.at(1), 'new-password');
    await tester.enterText(fields.at(2), 'new-password');
    await tester.tap(find.text('Update Password'));
    // Past the route and snackbar animations, before the snackbar times out.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(ChangePasswordPage), findsOneWidget);
    expect(find.text('Password changed successfully!'), findsNothing);
    expect(
      find.text('Failed to change password. Please check current password.'),
      findsOneWidget,
    );
    String textOf(int index) =>
        tester.widget<TextFormField>(fields.at(index)).controller!.text;
    expect(textOf(0), 'wrong-password');
    expect(textOf(1), 'new-password');
    expect(textOf(2), 'new-password');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('shuke@example.com'), findsOneWidget);
    expect(find.text('Change Password'), findsOneWidget);
  });
}
