import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/services/account_service.dart';
import 'package:happy_notes/services/draft_service.dart';
import 'package:happy_notes/services/google_auth_service.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_provider_test.mocks.dart';
import '../test_helpers/seq_logger_setup.dart';

class _FailingDraftService extends DraftService {
  @override
  Future<void> clearDraft({int? userId}) async =>
      throw Exception('storage unavailable');
}

@GenerateMocks([AccountService, GoogleAuthService])
void main() {
  group('AuthProvider', () {
    late AuthProvider authProvider;
    late MockAccountService mockAccountService;
    late MockGoogleAuthService mockGoogleAuthService;

    setUp(() {
      // Initialize SeqLogger for testing
      setupSeqLoggerForTesting();

      mockAccountService = MockAccountService();
      mockGoogleAuthService = MockGoogleAuthService();

      // Reset GetIt and register fresh mocks
      if (GetIt.instance.isRegistered<AccountService>()) {
        GetIt.instance.unregister<AccountService>();
      }
      GetIt.instance.registerSingleton<AccountService>(mockAccountService);

      if (GetIt.instance.isRegistered<GoogleAuthService>()) {
        GetIt.instance.unregister<GoogleAuthService>();
      }
      GetIt.instance
          .registerSingleton<GoogleAuthService>(mockGoogleAuthService);

      if (GetIt.instance.isRegistered<DraftService>()) {
        GetIt.instance.unregister<DraftService>();
      }
      GetIt.instance.registerSingleton<DraftService>(DraftService());
      SharedPreferences.setMockInitialValues(<String, Object>{});

      // Clear UserSession
      UserSession().id = null;
      UserSession().email = null;
      UserSession().userSettings = null;
    });

    tearDown(() {
      if (GetIt.instance.isRegistered<AccountService>()) {
        GetIt.instance.unregister<AccountService>();
      }
      if (GetIt.instance.isRegistered<GoogleAuthService>()) {
        GetIt.instance.unregister<GoogleAuthService>();
      }
      if (GetIt.instance.isRegistered<DraftService>()) {
        GetIt.instance.unregister<DraftService>();
      }
      UserSession().id = null;
    });

    test('initial state should be correct', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();

      expect(authProvider.token, null);
      expect(authProvider.isAuthenticated, false);
      expect(authProvider.isLoading, false); // Only for submitted actions
      expect(authProvider.sessionError, null);
      expect(authProvider.error, null);
      expect(authProvider.isInitialized, false);

      // Wait for initialization to complete
      await Future.delayed(Duration.zero);

      expect(authProvider.isLoading, false);
      expect(authProvider.isInitialized, true);
    });

    test('initAuth should handle valid token correctly', () async {
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'valid_token');
      when(mockAccountService.isValidToken()).thenAnswer((_) async => true);
      when(mockAccountService.restoreUserSession(token: 'valid_token'))
          .thenAnswer((_) async {});
      when(mockAccountService.refreshUserSettings(token: 'valid_token'))
          .thenAnswer((_) async => true);

      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      expect(authProvider.isAuthenticated, true);
      expect(authProvider.token, 'valid_token');
      expect(authProvider.isLoading, false);
      expect(authProvider.isInitialized, true);
      verify(mockAccountService.restoreUserSession(token: 'valid_token'))
          .called(1);
      verify(mockAccountService.refreshUserSettings(token: 'valid_token'))
          .called(1);
    });

    test('initAuth should handle invalid token correctly', () async {
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'invalid_token');
      when(mockAccountService.isValidToken()).thenAnswer((_) async => false);
      when(mockAccountService.logout()).thenAnswer((_) async {});

      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      expect(authProvider.isAuthenticated, false);
      expect(authProvider.token, null);
      expect(authProvider.isLoading, false);
      expect(authProvider.isInitialized, true);
      verify(mockAccountService.logout()).called(1);
    });

    test('initAuth should handle no stored token correctly', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);

      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      expect(authProvider.isAuthenticated, false);
      expect(authProvider.token, null);
      expect(authProvider.isLoading, false);
      expect(authProvider.isInitialized, true);
    });

    test('initAuth should fail when local session restoration fails', () async {
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'valid_token');
      when(mockAccountService.isValidToken()).thenAnswer((_) async => true);
      when(mockAccountService.restoreUserSession(token: 'valid_token'))
          .thenThrow(Exception('token decode failed'));

      authProvider = AuthProvider();
      await Future.delayed(Duration.zero);

      expect(authProvider.isAuthenticated, false);
      expect(authProvider.token, null);
      expect(authProvider.isInitialized, true);
      expect(authProvider.sessionError, contains('token decode failed'));
      expect(authProvider.error, isNull);
    });

    test('initAuth should not expose background settings failures', () async {
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'valid_token');
      when(mockAccountService.isValidToken()).thenAnswer((_) async => true);
      when(mockAccountService.restoreUserSession(token: 'valid_token'))
          .thenAnswer((_) async {});
      when(mockAccountService.refreshUserSettings(token: 'valid_token'))
          .thenThrow(Exception('settings fetch failed'));

      authProvider = AuthProvider();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      expect(authProvider.isAuthenticated, true);
      expect(authProvider.token, 'valid_token');
      expect(authProvider.error, null);
      expect(authProvider.isInitialized, true);
    });

    test('initAuth completes within two seconds while settings refresh hangs',
        () async {
      final refreshStarted = Completer<void>();
      final refreshNeverCompletes = Completer<bool>();
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'valid_token');
      when(mockAccountService.isValidToken()).thenAnswer((_) async => true);
      when(mockAccountService.restoreUserSession(token: 'valid_token'))
          .thenAnswer((_) async {});
      when(mockAccountService.refreshUserSettings(token: 'valid_token'))
          .thenAnswer((_) {
        refreshStarted.complete();
        return refreshNeverCompletes.future;
      });

      authProvider = AuthProvider();
      final initialized = Completer<void>();
      authProvider.addListener(() {
        if (authProvider.isInitialized && !initialized.isCompleted) {
          initialized.complete();
        }
      });
      if (authProvider.isInitialized && !initialized.isCompleted) {
        initialized.complete();
      }

      await initialized.future.timeout(const Duration(seconds: 2));
      await refreshStarted.future.timeout(const Duration(seconds: 2));

      expect(authProvider.isAuthenticated, true);
      expect(authProvider.error, isNull);
      verify(mockAccountService.restoreUserSession(token: 'valid_token'))
          .called(1);
    });

    test('a 401 from background settings refresh signs out', () async {
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'valid_token');
      when(mockAccountService.isValidToken()).thenAnswer((_) async => true);
      when(mockAccountService.restoreUserSession(token: 'valid_token'))
          .thenAnswer((_) async {});
      when(mockAccountService.refreshUserSettings(token: 'valid_token'))
          .thenThrow(
        DioException(
          requestOptions: RequestOptions(path: '/settings/getAll'),
          response: Response<dynamic>(
            requestOptions: RequestOptions(path: '/settings/getAll'),
            statusCode: 401,
          ),
        ),
      );
      when(mockAccountService.logout()).thenAnswer((_) async {});
      when(mockGoogleAuthService.signOut()).thenAnswer((_) async {});

      authProvider = AuthProvider();
      await Future.delayed(Duration.zero);
      await Future.delayed(Duration.zero);

      expect(authProvider.isAuthenticated, false);
      expect(authProvider.error, isNull);
      verify(mockAccountService.logout()).called(1);
      verify(mockGoogleAuthService.signOut()).called(1);
    });

    test('login should handle successful login correctly', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      when(mockAccountService.login('user', 'pass'))
          .thenAnswer((_) async => {});
      when(mockAccountService.getToken()).thenAnswer((_) async => 'new_token');

      final result = await authProvider.login('user', 'pass');

      expect(result, true);
      expect(authProvider.isAuthenticated, true);
      expect(authProvider.token, 'new_token');
      expect(authProvider.error, null);
      expect(authProvider.isLoading, false);
      verify(mockAccountService.login('user', 'pass')).called(1);
    });

    test('login should handle failed login correctly', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      when(mockAccountService.login('user', 'wrong_pass'))
          .thenThrow(Exception('Invalid credentials'));

      final result = await authProvider.login('user', 'wrong_pass');

      expect(result, false);
      expect(authProvider.error.toString(), contains('Invalid credentials'));
      expect(authProvider.isAuthenticated, false);
      expect(authProvider.token, null);
      expect(authProvider.error.toString(), contains('Invalid credentials'));
      expect(authProvider.isLoading, false);
    });

    test('signInWithGoogle should handle successful sign-in correctly',
        () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      when(mockAccountService.googleLogin('id_token'))
          .thenAnswer((_) async => {});
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'google_token');

      final result = await authProvider.signInWithGoogle('id_token');

      expect(result, true);
      expect(authProvider.isAuthenticated, true);
      expect(authProvider.token, 'google_token');
      expect(authProvider.error, null);
      expect(authProvider.isLoading, false);
      verify(mockAccountService.googleLogin('id_token')).called(1);
    });

    test('signInWithGoogle should handle failed sign-in correctly', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      when(mockAccountService.googleLogin('bad_token'))
          .thenThrow(Exception('Invalid idToken'));

      final result = await authProvider.signInWithGoogle('bad_token');

      expect(result, false);
      expect(authProvider.error.toString(), contains('Invalid idToken'));
      expect(authProvider.isAuthenticated, false);
      expect(authProvider.token, null);
      expect(authProvider.isLoading, false);
    });

    test('signInWithApple should handle successful sign-in correctly',
        () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      when(mockAccountService.appleLogin(
        identityToken: 'apple-identity-token',
        authorizationCode: 'apple-authorization-code',
      )).thenAnswer((_) async => {});
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'apple-token');

      final result = await authProvider.signInWithApple(
        identityToken: 'apple-identity-token',
        authorizationCode: 'apple-authorization-code',
      );

      expect(result, true);
      expect(authProvider.isAuthenticated, true);
      expect(authProvider.token, 'apple-token');
      expect(authProvider.error, null);
      expect(authProvider.isLoading, false);
      verify(mockAccountService.appleLogin(
        identityToken: 'apple-identity-token',
        authorizationCode: 'apple-authorization-code',
      )).called(1);
    });

    test('signInWithApple should handle failed sign-in correctly', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      when(mockAccountService.appleLogin(
        identityToken: 'bad-identity-token',
        authorizationCode: 'bad-authorization-code',
      )).thenThrow(Exception('Invalid Apple credential'));

      final result = await authProvider.signInWithApple(
        identityToken: 'bad-identity-token',
        authorizationCode: 'bad-authorization-code',
      );

      expect(result, false);
      expect(authProvider.error.toString(), contains('Invalid Apple credential'));
      expect(authProvider.isAuthenticated, false);
      expect(authProvider.token, null);
      expect(authProvider.isLoading, false);
    });

    test('register should handle successful registration correctly', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      when(mockAccountService.register('user', 'email@test.com', 'pass'))
          .thenAnswer((_) async => {});
      when(mockAccountService.getToken()).thenAnswer((_) async => 'reg_token');

      final result =
          await authProvider.register('user', 'email@test.com', 'pass');

      expect(result, true);
      expect(authProvider.isAuthenticated, true);
      expect(authProvider.token, 'reg_token');
      expect(authProvider.error, null);
      expect(authProvider.isLoading, false);
      verify(mockAccountService.register('user', 'email@test.com', 'pass'))
          .called(1);
    });

    test('register should handle failed registration correctly', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      when(mockAccountService.register('user', 'invalid_email', 'pass'))
          .thenThrow(Exception('Invalid email'));

      final result =
          await authProvider.register('user', 'invalid_email', 'pass');

      expect(result, false);
      expect(authProvider.error.toString(), contains('Invalid email'));
      expect(authProvider.isAuthenticated, false);
      expect(authProvider.token, null);
      expect(authProvider.error.toString(), contains('Invalid email'));
      expect(authProvider.isLoading, false);
    });

    test('logout should clear authentication state', () async {
      // Setup authenticated state
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'valid_token');
      when(mockAccountService.isValidToken()).thenAnswer((_) async => true);
      when(mockAccountService.restoreUserSession(token: 'valid_token'))
          .thenAnswer((_) async {});
      when(mockAccountService.refreshUserSettings(token: 'valid_token'))
          .thenAnswer((_) async => true);

      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      when(mockAccountService.logout()).thenAnswer((_) async {});
      when(mockGoogleAuthService.signOut()).thenAnswer((_) async {});

      await authProvider.logout();

      expect(authProvider.isAuthenticated, false);
      expect(authProvider.token, null);
      expect(authProvider.error, null);
      expect(authProvider.isLoading, false);
      verify(mockAccountService.logout()).called(1);
      verify(mockGoogleAuthService.signOut()).called(1);
    });

    test('deleteAccount logs out only after the API succeeds', () async {
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'valid_token');
      when(mockAccountService.isValidToken()).thenAnswer((_) async => true);
      when(mockAccountService.restoreUserSession(token: 'valid_token'))
          .thenAnswer((_) async {});
      when(mockAccountService.refreshUserSettings(token: 'valid_token'))
          .thenAnswer((_) async => true);

      authProvider = AuthProvider();
      await Future.delayed(Duration.zero);

      when(mockAccountService.deleteAccount(password: 'correct-password'))
          .thenAnswer((_) async => {});
      when(mockAccountService.logout()).thenAnswer((_) async {});
      when(mockGoogleAuthService.signOut()).thenAnswer((_) async {});

      final result =
          await authProvider.deleteAccount(password: 'correct-password');

      expect(result, isTrue);
      expect(authProvider.isAuthenticated, isFalse);
      verify(mockAccountService.deleteAccount(password: 'correct-password'))
          .called(1);
      verify(mockAccountService.logout()).called(1);
      verify(mockGoogleAuthService.signOut()).called(1);
    });

    test('deleteAccount stays successful when local logout fails', () async {
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'valid_token');
      when(mockAccountService.isValidToken()).thenAnswer((_) async => true);
      when(mockAccountService.restoreUserSession(token: 'valid_token'))
          .thenAnswer((_) async {});
      when(mockAccountService.refreshUserSettings(token: 'valid_token'))
          .thenAnswer((_) async => true);

      authProvider = AuthProvider();
      await Future.delayed(Duration.zero);

      when(mockAccountService.deleteAccount(password: 'correct-password'))
          .thenAnswer((_) async => {});
      when(mockAccountService.logout())
          .thenThrow(Exception('local logout failed'));

      final result =
          await authProvider.deleteAccount(password: 'correct-password');

      expect(result, isTrue);
      expect(authProvider.isAuthenticated, isFalse);
      expect(authProvider.error, isNull);
      expect(authProvider.isLoading, isFalse);
      verify(mockAccountService.deleteAccount(password: 'correct-password'))
          .called(1);
      verify(mockAccountService.logout()).called(1);
      verifyNever(mockGoogleAuthService.signOut());
    });

    test('deleteAccount keeps the session when the API rejects confirmation',
        () async {
      when(mockAccountService.getToken())
          .thenAnswer((_) async => 'valid_token');
      when(mockAccountService.isValidToken()).thenAnswer((_) async => true);
      when(mockAccountService.restoreUserSession(token: 'valid_token'))
          .thenAnswer((_) async {});
      when(mockAccountService.refreshUserSettings(token: 'valid_token'))
          .thenAnswer((_) async => true);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero);

      when(mockAccountService.deleteAccount(password: 'wrong-password'))
          .thenThrow(Exception('Wrong password'));

      final result =
          await authProvider.deleteAccount(password: 'wrong-password');

      expect(result, isFalse);
      expect(authProvider.isAuthenticated, isTrue);
      expect(authProvider.error.toString(), contains('Wrong password'));
      verifyNever(mockAccountService.logout());
      verifyNever(mockGoogleAuthService.signOut());
    });

    group('stored drafts', () {
      const otherDraft = 'draft of user 2';

      Future<void> signInAsUser1(Map<String, Object> storedValues) async {
        SharedPreferences.setMockInitialValues(storedValues);
        when(mockAccountService.getToken())
            .thenAnswer((_) async => 'valid_token');
        when(mockAccountService.isValidToken()).thenAnswer((_) async => true);
        when(mockAccountService.restoreUserSession(token: 'valid_token'))
            .thenAnswer((_) async => UserSession().id = 1);
        when(mockAccountService.refreshUserSettings(token: 'valid_token'))
            .thenAnswer((_) async => true);
        when(mockAccountService.logout())
            .thenAnswer((_) async => UserSession().id = null);
        when(mockGoogleAuthService.signOut()).thenAnswer((_) async {});
        authProvider = AuthProvider();
        await Future<void>.delayed(Duration.zero);
        expect(UserSession().id, 1);
      }

      Future<Map<String, String?>> readDrafts() async {
        final prefs = await SharedPreferences.getInstance();
        return <String, String?>{
          for (final key in prefs.getKeys()) key: prefs.getString(key),
        };
      }

      test('successful deletion removes only the draft of that user', () async {
        await signInAsUser1(<String, Object>{
          'happy_notes_draft_1': 'draft of user 1',
          'happy_notes_draft_2': otherDraft,
        });
        when(mockAccountService.deleteAccount(password: 'pw'))
            .thenAnswer((_) async => {});

        expect(await authProvider.deleteAccount(password: 'pw'), isTrue);

        expect(UserSession().id, isNull);
        expect(await readDrafts(),
            <String, String?>{'happy_notes_draft_2': otherDraft});
      });

      test('successful deletion removes only the unsaved edits of that user',
          () async {
        await signInAsUser1(<String, Object>{
          'happy_notes_edit_draft_1_42': 'edit of user 1',
          'happy_notes_edit_draft_1_43': 'edit of user 1',
          'happy_notes_edit_draft_2_42': 'edit of user 2',
          'happy_notes_edit_draft_11_42': 'edit of user 11',
        });
        when(mockAccountService.deleteAccount(password: 'pw'))
            .thenAnswer((_) async => {});

        expect(await authProvider.deleteAccount(password: 'pw'), isTrue);

        expect(await readDrafts(), <String, String?>{
          'happy_notes_edit_draft_2_42': 'edit of user 2',
          'happy_notes_edit_draft_11_42': 'edit of user 11',
        });
      });

      test('successful deletion uses the user who requested it', () async {
        await signInAsUser1(<String, Object>{
          'happy_notes_draft_1': 'draft of user 1',
          'happy_notes_draft_2': otherDraft,
        });
        when(mockAccountService.deleteAccount(password: 'pw'))
            .thenAnswer((_) async => UserSession().id = 2);

        expect(await authProvider.deleteAccount(password: 'pw'), isTrue);

        expect(await readDrafts(),
            <String, String?>{'happy_notes_draft_2': otherDraft});
      });

      test('successful deletion removes a draft still under the old key',
          () async {
        await signInAsUser1(<String, Object>{'happy_notes_draft': 'old draft'});
        when(mockAccountService.deleteAccount(password: 'pw'))
            .thenAnswer((_) async => {});

        expect(await authProvider.deleteAccount(password: 'pw'), isTrue);

        expect(await readDrafts(), isEmpty);
      });

      test('failed deletion keeps the draft', () async {
        const drafts = <String, Object>{
          'happy_notes_draft_1': 'draft of user 1',
        };
        await signInAsUser1(drafts);
        when(mockAccountService.deleteAccount(password: 'pw'))
            .thenThrow(Exception('Wrong password'));

        expect(await authProvider.deleteAccount(password: 'pw'), isFalse);

        expect(await readDrafts(), drafts);
      });

      test('logout keeps the draft and the unsaved edits', () async {
        const drafts = <String, Object>{
          'happy_notes_draft_1': 'draft of user 1',
          'happy_notes_edit_draft_1_42': 'edit of user 1',
        };
        await signInAsUser1(drafts);

        await authProvider.logout();

        expect(UserSession().id, isNull);
        expect(await readDrafts(), drafts);
      });

      test('deletion still logs out when removing the draft fails', () async {
        GetIt.instance.unregister<DraftService>();
        GetIt.instance.registerSingleton<DraftService>(_FailingDraftService());
        await signInAsUser1(<String, Object>{});
        when(mockAccountService.deleteAccount(password: 'pw'))
            .thenAnswer((_) async => {});

        expect(await authProvider.deleteAccount(password: 'pw'), isTrue);

        expect(authProvider.isAuthenticated, isFalse);
        expect(authProvider.error, isNull);
        verify(mockAccountService.logout()).called(1);
      });
    });

    test('a failed action does not touch the session restore state', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero);
      when(mockAccountService.login('user', 'wrong'))
          .thenThrow(Exception('Invalid credentials'));

      await authProvider.login('user', 'wrong');

      expect(authProvider.isInitialized, isTrue);
      expect(authProvider.sessionError, isNull);
    });

    group('after a failed session restore', () {
      setUp(() async {
        when(mockAccountService.getToken()).thenThrow(Exception('no storage'));
        authProvider = AuthProvider();
        await Future.delayed(Duration.zero);
        expect(authProvider.sessionError, contains('no storage'));
      });

      final signIns = <String, Future<bool> Function()>{
        'login': () => authProvider.login('user', 'pass'),
        'Google': () => authProvider.signInWithGoogle('id'),
        'Apple': () => authProvider.signInWithApple(
            identityToken: 'id', authorizationCode: 'code'),
        'registration': () => authProvider.register('user', 'a@b.c', 'pass'),
      };
      for (final MapEntry(key: name, value: signIn) in signIns.entries) {
        test('$name clears the session error', () async {
          when(mockAccountService.login(any, any)).thenAnswer((_) async => {});
          when(mockAccountService.googleLogin(any))
              .thenAnswer((_) async => {});
          when(mockAccountService.appleLogin(
            identityToken: anyNamed('identityToken'),
            authorizationCode: anyNamed('authorizationCode'),
          )).thenAnswer((_) async => {});
          when(mockAccountService.register(any, any, any))
              .thenAnswer((_) async => {});
          when(mockAccountService.getToken()).thenAnswer((_) async => 'token');

          expect(await signIn(), isTrue);

          expect(authProvider.isAuthenticated, isTrue);
          expect(authProvider.sessionError, isNull);
        });
      }
    });

    test('a logout that throws does not leave the provider loading', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero);
      when(mockAccountService.logout()).thenThrow(Exception('no storage'));

      await expectLater(authProvider.logout(), throwsException);

      expect(authProvider.isLoading, isFalse);
    });

    test('should notify listeners on state changes', () async {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();
      await Future.delayed(Duration.zero); // Let initAuth complete

      bool notified = false;
      authProvider.addListener(() {
        notified = true;
      });

      when(mockAccountService.login('user', 'pass'))
          .thenAnswer((_) async => {});
      when(mockAccountService.getToken()).thenAnswer((_) async => 'token');

      await authProvider.login('user', 'pass');
      expect(notified, true);
    });

    test('currentUserId should return UserSession id', () {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();

      UserSession().id = 123;
      expect(authProvider.currentUserId, 123);
    });

    test('currentUserEmail should return UserSession email', () {
      when(mockAccountService.getToken()).thenAnswer((_) async => null);
      authProvider = AuthProvider();

      UserSession().email = 'test@example.com';
      expect(authProvider.currentUserEmail, 'test@example.com');
    });
  });
}
