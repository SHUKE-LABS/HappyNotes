import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/screens/settings/change_password_page.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';
import 'package:happy_notes/screens/settings/profile_page.dart';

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

  testWidgets('hides the password action for passwordless users',
      (tester) async {
    final controller = _FakeProfileController()
      ..user = _user(hasPassword: false);
    await tester.pumpWidget(
      MaterialApp(home: ProfilePage(controller: controller)),
    );

    expect(find.text('shuke'), findsOneWidget);
    expect(find.text('shuke@example.com'), findsOneWidget);
    expect(find.text('Change Password'), findsNothing);
    expect(find.byType(Card), findsOneWidget);
  });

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
}
