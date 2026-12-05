import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';
import 'package:happy_notes/screens/settings/profile_page.dart';

class _FakeProfileController extends ProfileController {
  User? user;
  bool loading = false;
  String? message;

  _FakeProfileController() : super();

  @override
  Future<void> fetchUserInfo() async {}

  @override
  User? get currentUser => user;

  @override
  bool get isLoading => loading;

  @override
  String? get errorMessage => message;
}

User _user() {
  return User(
    username: 'shuke',
    email: 'shuke@example.com',
    gravatar: 'https://example.com/avatar.png',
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

  testWidgets('renders account details and profile actions in cards',
      (tester) async {
    final controller = _FakeProfileController()..user = _user();
    await tester.pumpWidget(
      MaterialApp(home: ProfilePage(controller: controller)),
    );

    expect(find.text('shuke'), findsOneWidget);
    expect(find.text('shuke@example.com'), findsOneWidget);
    expect(find.text('Set up your avatar'), findsOneWidget);
    expect(find.text('Change Password'), findsOneWidget);
    expect(find.byType(Card), findsNWidgets(3));
  });

  testWidgets('shows an error when Gravatar cannot be launched',
      (tester) async {
    final controller = _FakeProfileController()..user = _user();
    await tester.pumpWidget(
      MaterialApp(
        home: ProfilePage(
          controller: controller,
          urlLauncher: (_, __) async => false,
        ),
      ),
    );

    await tester.tap(find.text('Set up your avatar'));
    await tester.pump();

    expect(find.textContaining('Could not launch Gravatar'), findsOneWidget);
  });
}
