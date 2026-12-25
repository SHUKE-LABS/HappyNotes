import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/entities/user.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/screens/settings/delete_account_page.dart';
import 'package:provider/provider.dart';

class FakeAuthProvider extends ChangeNotifier implements AuthProvider {
  bool authenticated = true;
  bool shouldDelete = true;
  String? errorMessage;
  String? lastPassword;
  int deleteCalls = 0;

  @override
  String? get token => authenticated ? 'token' : null;

  @override
  bool get isAuthenticated => authenticated;

  @override
  bool get isLoading => false;

  @override
  String? get error => errorMessage;

  @override
  String? get sessionError => null;

  @override
  bool get isInitialized => true;

  @override
  int? get currentUserId => 123;

  @override
  String? get currentUserEmail => 'test@example.com';

  @override
  Future<void> initAuth() async {}

  @override
  Future<bool> login(String username, String password) async => false;

  @override
  Future<bool> register(String username, String email, String password) async =>
      false;

  @override
  Future<bool> signInWithGoogle(String idToken) async => false;

  @override
  Future<bool> signInWithApple({
    required String identityToken,
    required String authorizationCode,
  }) async =>
      false;

  @override
  Future<void> changePassword(
      String currentPassword, String newPassword) async {}

  @override
  Future<bool> deleteAccount({String? password}) async {
    deleteCalls++;
    lastPassword = password;
    if (shouldDelete) {
      authenticated = false;
      notifyListeners();
      return true;
    }
    return false;
  }

  @override
  Future<void> logout() async {}

  @override
  Future<void> retryAuth() async {}
}

class FakeAccountApi extends AccountApi {
  FakeAccountApi({required this.user});

  User user;
  Object? error;
  int getMyInformationCalls = 0;

  @override
  Future<User> getMyInformation() async {
    getMyInformationCalls++;
    final error = this.error;
    if (error != null) throw error;
    return user;
  }
}

User testUser({bool hasPassword = true}) {
  return User(
    username: 'shuke',
    email: 'shuke@example.com',
    hasPassword: hasPassword,
    createdAt: 0,
  );
}

void main() {
  Future<void> pumpPage(
    WidgetTester tester,
    FakeAuthProvider authProvider,
    FakeAccountApi accountApi,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: authProvider,
        child: MaterialApp(
          home: DeleteAccountPage(accountApi: accountApi),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpNavigationPage(
    WidgetTester tester,
    FakeAuthProvider authProvider,
    FakeAccountApi accountApi,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: authProvider,
        child: MaterialApp(
          home: AuthSwitchHomeWithApi(accountApi: accountApi),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('open-delete-account')));
    await tester.pumpAndSettle();
  }

  Future<void> confirmDeletion(WidgetTester tester) async {
    await tester.tap(find.text('Delete account permanently'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete permanently'));
    await tester.pumpAndSettle();
  }

  testWidgets('password accounts submit the entered password', (tester) async {
    final authProvider = FakeAuthProvider();
    final accountApi = FakeAccountApi(user: testUser());
    await pumpPage(tester, authProvider, accountApi);

    expect(
      find.byKey(const ValueKey<String>('delete-account-password')),
      findsOneWidget,
    );
    expect(find.textContaining('Sign in with'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey<String>('delete-account-password')),
      'correct-password',
    );
    await confirmDeletion(tester);

    expect(authProvider.deleteCalls, 1);
    expect(authProvider.lastPassword, 'correct-password');
    expect(authProvider.isAuthenticated, isFalse);
  });

  testWidgets('an empty password blocks password-account deletion',
      (tester) async {
    final authProvider = FakeAuthProvider();
    await pumpPage(tester, authProvider, FakeAccountApi(user: testUser()));

    await tester.tap(find.text('Delete account permanently'));
    await tester.pumpAndSettle();

    expect(find.text('Please enter your password'), findsOneWidget);
    expect(authProvider.deleteCalls, 0);
  });

  testWidgets('passwordless accounts confirm without credentials',
      (tester) async {
    final authProvider = FakeAuthProvider();
    await pumpPage(
      tester,
      authProvider,
      FakeAccountApi(user: testUser(hasPassword: false)),
    );

    expect(
      find.byKey(const ValueKey<String>('delete-account-password')),
      findsNothing,
    );
    expect(find.textContaining('Sign in with'), findsNothing);

    await confirmDeletion(tester);

    expect(authProvider.deleteCalls, 1);
    expect(authProvider.lastPassword, isNull);
    expect(authProvider.isAuthenticated, isFalse);
  });

  testWidgets('profile failure disables deletion and supports retry',
      (tester) async {
    final authProvider = FakeAuthProvider();
    final accountApi = FakeAccountApi(user: testUser())
      ..error = StateError('profile unavailable');
    await pumpPage(tester, authProvider, accountApi);

    expect(find.text('Something went wrong.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await tester.tap(find.text('Delete account permanently'));
    await tester.pumpAndSettle();
    expect(authProvider.deleteCalls, 0);

    accountApi.error = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(accountApi.getMyInformationCalls, 2);
    expect(
      find.byKey(const ValueKey<String>('delete-account-password')),
      findsOneWidget,
    );
  });

  testWidgets('a rejected password keeps the user signed in', (tester) async {
    final authProvider = FakeAuthProvider()
      ..shouldDelete = false
      ..errorMessage = 'Wrong password (400)';
    await pumpPage(tester, authProvider, FakeAccountApi(user: testUser()));

    await tester.enterText(
      find.byKey(const ValueKey<String>('delete-account-password')),
      'wrong-password',
    );
    await confirmDeletion(tester);

    expect(authProvider.deleteCalls, 1);
    expect(authProvider.isAuthenticated, isTrue);
    expect(find.textContaining('Wrong password'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey<String>('delete-account-password')),
          )
          .controller
          ?.text,
      'wrong-password',
    );
  });

  testWidgets('successful deletion reaches the sign-in screen', (tester) async {
    final authProvider = FakeAuthProvider();
    final accountApi = FakeAccountApi(user: testUser(hasPassword: false));
    await pumpNavigationPage(tester, authProvider, accountApi);

    await confirmDeletion(tester);

    expect(find.byType(DeleteAccountPage), findsNothing);
    expect(find.text('Sign in'), findsOneWidget);
  });
}

class AuthSwitchHomeWithApi extends StatelessWidget {
  final AccountApi accountApi;

  const AuthSwitchHomeWithApi({
    super.key,
    required this.accountApi,
  });

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, child) {
        if (!authProvider.isAuthenticated) {
          return const Text('Sign in');
        }

        return ElevatedButton(
          key: const ValueKey<String>('open-delete-account'),
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => DeleteAccountPage(accountApi: accountApi),
              ),
            );
          },
          child: const Text('Open delete account'),
        );
      },
    );
  }
}
