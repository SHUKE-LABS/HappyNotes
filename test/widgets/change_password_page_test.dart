import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/screens/settings/change_password_page.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';

class _FakeProfileController extends ProfileController {
  bool shouldSucceed = true;
  String? failureMessage;
  String? currentPassword;
  String? newPassword;

  _FakeProfileController() : super();

  @override
  Future<void> fetchUserInfo() async {}

  @override
  Future<bool> changePassword(String current, String next) async {
    currentPassword = current;
    newPassword = next;
    return shouldSucceed;
  }

  @override
  String? get errorMessage => failureMessage;
}

void main() {
  Future<void> pumpPage(
    WidgetTester tester,
    _FakeProfileController controller,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ChangePasswordPage(controller: controller)),
    );
    await tester.pump();
  }

  testWidgets('validates password fields in order', (tester) async {
    final controller = _FakeProfileController();
    await pumpPage(tester, controller);

    Future<void> submit() async {
      await tester.tap(find.text('Update Password'));
      await tester.pump();
    }

    final fields = find.byType(TextFormField);
    await submit();
    expect(find.text('Please enter your current password'), findsOneWidget);

    await tester.enterText(fields.at(0), 'current');
    await submit();
    expect(find.text('Please enter a new password'), findsOneWidget);

    await tester.enterText(fields.at(1), 'short');
    await submit();
    expect(find.text('Password must be at least 6 characters'), findsOneWidget);

    await tester.enterText(fields.at(1), 'new-password');
    await submit();
    expect(find.text('Please confirm your new password'), findsOneWidget);

    await tester.enterText(fields.at(2), 'different-password');
    await submit();
    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  for (final (locale, text) in <(Locale, String)>[
    (
      const Locale('en'),
      'Changing your password signs out your other devices.'
    ),
    (const Locale('zh'), '修改密码后，其他设备将退出登录。'),
  ]) {
    testWidgets('warns about other devices in ${locale.languageCode}',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ChangePasswordPage(controller: _FakeProfileController()),
      ));

      expect(find.text(text), findsOneWidget);
    });
  }

  testWidgets('pops on success', (tester) async {
    final controller = _FakeProfileController();
    await pumpPage(tester, controller);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'current-password');
    await tester.enterText(fields.at(1), 'new-password');
    await tester.enterText(fields.at(2), 'new-password');
    await tester.tap(find.text('Update Password'));
    await tester.pumpAndSettle();

    expect(controller.currentPassword, 'current-password');
    expect(controller.newPassword, 'new-password');
    expect(find.byType(ChangePasswordPage), findsNothing);
  });

  testWidgets('shows a snackbar on failure', (tester) async {
    final failedController = _FakeProfileController()
      ..shouldSucceed = false
      ..failureMessage = 'server rejected password';
    await pumpPage(tester, failedController);
    final failedFields = find.byType(TextFormField);
    await tester.enterText(failedFields.at(0), 'current-password');
    await tester.enterText(failedFields.at(1), 'new-password');
    await tester.enterText(failedFields.at(2), 'new-password');
    await tester.tap(find.text('Update Password'));
    await tester.pump();

    expect(find.text('server rejected password'), findsOneWidget);
  });
}
