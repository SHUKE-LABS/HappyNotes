import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/apis/user_settings_api.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/exceptions/custom_exception.dart';
import 'package:happy_notes/services/account_service.dart';
import 'package:happy_notes/services/user_settings_service.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/utils/token_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test_helpers/seq_logger_setup.dart';

class FakeAccountApi extends AccountApi {
  int refreshCalls = 0;
  bool googleLoginShouldFail = false;
  bool appleLoginShouldFail = false;
  Map<String, dynamic>? appleLoginRequest;
  String? deletePassword;
  bool deleteAccountShouldFail = false;

  /// The response of the next refresh. Without one it answers after 50 ms.
  Completer<Response>? refreshResponse;
  Completer<String?>? passwordResponse;

  @override
  Future<String?> changePassword(String currentPassword, String newPassword) =>
      passwordResponse!.future;

  @override
  Future<Response> login(Map<String, dynamic> params) async {
    return Response<dynamic>(
      requestOptions: RequestOptions(path: '/account/login'),
      data: {
        'successful': true,
        'data': {'token': 'fresh-login-token'},
      },
    );
  }

  @override
  Future<Response> register(Map<String, dynamic> params) async {
    return Response<dynamic>(
      requestOptions: RequestOptions(path: '/account/register'),
      data: {
        'successful': true,
        'data': {'token': 'fresh-register-token'},
      },
    );
  }

  @override
  Future<Response> googleLogin(String idToken) async {
    if (googleLoginShouldFail) {
      return Response<dynamic>(
        requestOptions: RequestOptions(path: '/account/googleLogin'),
        data: {
          'successful': false,
          'message': 'Invalid idToken',
        },
      );
    }
    return Response<dynamic>(
      requestOptions: RequestOptions(path: '/account/googleLogin'),
      data: {
        'successful': true,
        'data': {'token': 'fresh-google-token'},
      },
    );
  }

  @override
  Future<Response> appleLogin({
    required String identityToken,
    required String authorizationCode,
  }) async {
    appleLoginRequest = {
      'idToken': identityToken,
      'authorizationCode': authorizationCode,
    };
    return Response<dynamic>(
      requestOptions: RequestOptions(path: '/Account/AppleLogin'),
      data: appleLoginShouldFail
          ? {
              'successful': false,
              'message': 'Invalid Apple credential',
            }
          : {
              'successful': true,
              'data': {'token': 'fresh-apple-token'},
            },
    );
  }

  @override
  Future<Response> deleteAccount({String? password}) async {
    deletePassword = password;
    return Response<dynamic>(
      requestOptions: RequestOptions(path: '/Account/DeleteAccount'),
      data: deleteAccountShouldFail
          ? {
              'successful': false,
              'message': 'Account deletion confirmation failed',
              'errorCode': 400,
            }
          : {
              'successful': true,
              'message': 'Your account and all owned data have been deleted',
            },
    );
  }

  @override
  Future<Response> refreshToken() async {
    refreshCalls++;
    if (refreshResponse != null) return refreshResponse!.future;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return Response<dynamic>(
      requestOptions: RequestOptions(path: '/account/refreshToken'),
      data: {
        'successful': true,
        'data': {'token': 'refreshed-token'},
      },
    );
  }
}

class FakeUserSettingsService extends UserSettingsService {
  String? tokenSeenDuringGetAll;
  Completer<void>? getAllGate;

  FakeUserSettingsService() : super(userSettingsApi: FakeUserSettingsApi());

  @override
  Future<List<UserSettings>> getAll({bool Function()? shouldApply}) async {
    final prefs = await SharedPreferences.getInstance();
    tokenSeenDuringGetAll = prefs.getString('accessToken');
    await getAllGate?.future;
    final settings = <UserSettings>[];
    if (shouldApply == null || shouldApply()) {
      UserSession().userSettings = settings;
    }
    return settings;
  }
}

class FakeUserSettingsApi extends UserSettingsApi {
  Future<Response> Function()? onGetAll;

  @override
  Future<Response> getAll() => onGetAll!();
}

class FakeTokenUtils extends TokenUtils {
  bool decodeShouldFail = false;

  @override
  Future<Map<String, dynamic>> decodeToken(String token) async {
    if (decodeShouldFail) throw CustomException('Invalid token');
    return {
      'http://schemas.xmlsoap.org/ws/2005/05/identity/claims/nameidentifier':
          '123',
      'http://schemas.xmlsoap.org/ws/2005/05/identity/claims/emailaddress':
          'test@example.com',
      'exp':
          DateTime.now().add(const Duration(days: 10)).millisecondsSinceEpoch ~/
              1000,
    };
  }

  @override
  Future<Duration> getTokenRemainingTime(String token) async {
    return const Duration(days: 10);
  }
}

void main() {
  group('AccountService', () {
    late FakeAccountApi fakeAccountApi;
    late FakeUserSettingsService fakeUserSettingsService;
    late AccountService accountService;

    setUp(() {
      setupSeqLoggerForTesting();
      SharedPreferences.setMockInitialValues({'accessToken': 'stored-token'});
      fakeAccountApi = FakeAccountApi();
      fakeUserSettingsService = FakeUserSettingsService();
      accountService = AccountService(
        accountApi: fakeAccountApi,
        userSettingsService: fakeUserSettingsService,
        tokenUtils: FakeTokenUtils(),
      );
    });

    test(
        'getToken only triggers one refresh while a refresh is already in flight',
        () async {
      await Future.wait([
        accountService.getToken(),
        accountService.getToken(),
        accountService.getToken(),
      ]);

      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(fakeAccountApi.refreshCalls, 1);
      expect(fakeUserSettingsService.tokenSeenDuringGetAll, isNull);
    });

    test('restoreUserSession loads persisted settings without fetching them',
        () async {
      SharedPreferences.setMockInitialValues({
        'accessToken': 'stored-token',
        'baseUrl': AppConfig.apiBaseUrl,
        'userSettings':
            '[{"id":1,"userId":123,"settingName":"pageSize","settingValue":"30"}]',
      });

      await accountService.restoreUserSession(token: 'stored-token');

      expect(UserSession().id, 123);
      expect(UserSession().email, 'test@example.com');
      expect(UserSession().settings('pageSize'), '30');
      expect(fakeUserSettingsService.tokenSeenDuringGetAll, isNull);
    });

    test('restoreUserSession uses an empty settings list when cache is absent',
        () async {
      SharedPreferences.setMockInitialValues({
        'accessToken': 'stored-token',
        'baseUrl': AppConfig.apiBaseUrl,
      });

      await accountService.restoreUserSession(token: 'stored-token');

      expect(UserSession().userSettings, isEmpty);
      expect(fakeUserSettingsService.tokenSeenDuringGetAll, isNull);
    });

    test('refreshUserSettings drops results after logout', () async {
      await accountService.restoreUserSession(token: 'stored-token');
      fakeUserSettingsService.getAllGate = Completer<void>();

      final refresh = accountService.refreshUserSettings(token: 'stored-token');
      await Future<void>.delayed(Duration.zero);
      await accountService.logout();
      fakeUserSettingsService.getAllGate!.complete();

      expect(await refresh, false);
      expect(UserSession().userSettings, isNull);
    });

    test('login stores token before loading user settings', () async {
      SharedPreferences.setMockInitialValues({});

      await accountService.login('user', 'pass');

      expect(
          fakeUserSettingsService.tokenSeenDuringGetAll, 'fresh-login-token');
    });

    test('googleLogin stores token before loading user settings', () async {
      SharedPreferences.setMockInitialValues({});

      await accountService.googleLogin('good-id-token');

      expect(
          fakeUserSettingsService.tokenSeenDuringGetAll, 'fresh-google-token');
    });

    test('googleLogin throws ApiException on failure', () async {
      fakeAccountApi.googleLoginShouldFail = true;

      expect(() => accountService.googleLogin('bad-id-token'),
          throwsA(isA<ApiException>()));
    });

    test('appleLogin sends both credentials and stores the returned token',
        () async {
      SharedPreferences.setMockInitialValues({});

      await accountService.appleLogin(
        identityToken: 'apple-identity-token',
        authorizationCode: 'apple-authorization-code',
      );

      expect(fakeAccountApi.appleLoginRequest, {
        'idToken': 'apple-identity-token',
        'authorizationCode': 'apple-authorization-code',
      });
      expect(
        fakeUserSettingsService.tokenSeenDuringGetAll,
        'fresh-apple-token',
      );
    });

    test('appleLogin throws ApiException on failure', () async {
      fakeAccountApi.appleLoginShouldFail = true;

      await expectLater(
        accountService.appleLogin(
          identityToken: 'bad-identity-token',
          authorizationCode: 'bad-authorization-code',
        ),
        throwsA(isA<ApiException>()),
      );
    });

    test(
        'deleteAccount sends only a password and leaves token cleanup to AuthProvider',
        () async {
      await accountService.deleteAccount(password: 'correct-password');

      expect(fakeAccountApi.deletePassword, 'correct-password');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('accessToken'), 'stored-token');
    });

    test('deleteAccount sends no credentials for a passwordless account',
        () async {
      await accountService.deleteAccount();

      expect(fakeAccountApi.deletePassword, isNull);
    });

    test('deleteAccount preserves the token when the API rejects confirmation',
        () async {
      fakeAccountApi.deleteAccountShouldFail = true;

      await expectLater(
        accountService.deleteAccount(password: 'wrong-password'),
        throwsA(isA<ApiException>()),
      );

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('accessToken'), 'stored-token');
    });

    test('logout clears persisted user settings', () async {
      SharedPreferences.setMockInitialValues({
        'accessToken': 'stored-token',
        'baseUrl': 'https://example.test',
        'userSettings': '[{"settingName":"pageSize","settingValue":"20"}]',
      });

      await accountService.logout();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('accessToken'), isNull);
      expect(prefs.getString('userSettings'), isNull);
      expect(UserSession().userSettings, isNull);
    });
  });
  group('AccountService token replacement', () {
    late FakeAccountApi accountApi;
    late AccountService accountService;

    Future<String?> storedToken() async =>
        (await SharedPreferences.getInstance()).getString('accessToken');

    Response refreshed() => Response<dynamic>(
          requestOptions: RequestOptions(path: '/account/refreshToken'),
          data: {
            'successful': true,
            'data': {'token': 'refreshed-token'},
          },
        );

    setUp(() async {
      setupSeqLoggerForTesting();
      SharedPreferences.setMockInitialValues({'accessToken': 'stored-token'});
      accountApi = FakeAccountApi()
        ..refreshResponse = Completer<Response>()
        ..passwordResponse = Completer<String?>();
      accountService = AccountService(
        accountApi: accountApi,
        userSettingsService: FakeUserSettingsService(),
        tokenUtils: FakeTokenUtils(),
      );
      // Starts the refresh.
      await accountService.restoreUserSession(
          token: await accountService.getToken());
      expect(accountApi.refreshCalls, 1);
    });

    tearDown(() {
      UserSession().id = null;
      UserSession().email = null;
      UserSession().userSettings = null;
    });

    test('a refresh stores its token while the session is unchanged', () async {
      accountApi.refreshResponse!.complete(refreshed());
      await pumpEventQueue();

      expect(await storedToken(), 'refreshed-token');
    });

    test('a refresh answered after a password change is discarded', () async {
      final change = accountService.changePassword('current', 'new-password');
      accountApi.passwordResponse!.complete('password-token');
      expect(await change, 'password-token');

      accountApi.refreshResponse!.complete(refreshed());
      await pumpEventQueue();

      expect(await storedToken(), 'password-token');
    });

    test('a password change wins over a refresh answered before it', () async {
      final change = accountService.changePassword('current', 'new-password');
      accountApi.refreshResponse!.complete(refreshed());
      await pumpEventQueue();
      expect(await storedToken(), 'refreshed-token');

      accountApi.passwordResponse!.complete('password-token');

      expect(await change, 'password-token');
      expect(await storedToken(), 'password-token');
    });

    test('a refresh answered after a logout stores no token', () async {
      await accountService.logout();

      accountApi.refreshResponse!.complete(refreshed());
      await pumpEventQueue();

      expect(await storedToken(), isNull);
      expect(UserSession().id, isNull);
    });

    test('a password change answered after a logout stores no token', () async {
      final change = accountService.changePassword('current', 'new-password');
      await accountService.logout();

      accountApi.passwordResponse!.complete('password-token');

      expect(await change, isNull);
      expect(await storedToken(), isNull);
    });
  });
  group('AccountService sign-in with the settings request', () {
    late FakeUserSettingsApi settingsApi;
    late FakeTokenUtils tokenUtils;
    late AccountService accountService;

    final signIns = <String, Future<dynamic> Function()>{
      'register': () => accountService.register('user', 'user@example.com', 'pass'),
      'login': () => accountService.login('user', 'pass'),
      'google': () => accountService.googleLogin('id-token'),
      'apple': () => accountService.appleLogin(identityToken: 'identity', authorizationCode: 'code'),
    };

    final request = RequestOptions(path: '/settings/getAll');

    DioException badResponse(int statusCode) => DioException.badResponse(
          statusCode: statusCode,
          requestOptions: request,
          response: Response<dynamic>(requestOptions: request, statusCode: statusCode),
        );

    final failures = <String, Future<Response> Function()>{
      'times out': () async =>
          throw DioException.connectionTimeout(timeout: const Duration(seconds: 30), requestOptions: request),
      'returns status 500': () async => throw badResponse(500),
      'is unsuccessful': () async => Response<dynamic>(
            requestOptions: request,
            data: {'successful': false, 'message': 'Settings unavailable', 'data': null},
          ),
    };

    Future<String?> storedToken() async => (await SharedPreferences.getInstance()).getString('accessToken');

    setUp(() {
      setupSeqLoggerForTesting();
      SharedPreferences.setMockInitialValues({});
      UserSession().id = null;
      UserSession().email = null;
      UserSession().userSettings = null;
      settingsApi = FakeUserSettingsApi();
      tokenUtils = FakeTokenUtils();
      accountService = AccountService(
        accountApi: FakeAccountApi(),
        userSettingsService: UserSettingsService(userSettingsApi: settingsApi),
        tokenUtils: tokenUtils,
      );
    });

    tearDown(() {
      UserSession().id = null;
      UserSession().email = null;
      UserSession().userSettings = null;
    });

    signIns.forEach((name, signIn) {
      failures.forEach((failure, respond) {
        test('$name keeps the session when it $failure', () async {
          settingsApi.onGetAll = respond;

          await signIn();

          expect(await storedToken(), 'fresh-$name-token');
          expect(UserSession().id, 123);
          expect(UserSession().userSettings, isEmpty);
        });
      });

      test('$name fails and stores no token when it returns 401', () async {
        settingsApi.onGetAll = () async => throw badResponse(401);

        await expectLater(signIn(), throwsA(isA<DioException>()));

        expect(await storedToken(), isNull);
        expect(UserSession().id, isNull);
      });

      test('$name completes only after the settings are applied', () async {
        final requested = Completer<void>();
        final response = Completer<Response>();
        settingsApi.onGetAll = () {
          requested.complete();
          return response.future;
        };
        var completed = false;

        final pending = signIn().then((_) {
          completed = true;
          return UserSession().settings('pageSize');
        });
        await requested.future;
        await pumpEventQueue();
        expect(completed, isFalse);

        response.complete(Response<dynamic>(
          requestOptions: request,
          data: {
            'successful': true,
            'data': [
              {'id': 1, 'userId': 123, 'settingName': 'pageSize', 'settingValue': '30'},
            ],
          },
        ));
        expect(await pending, '30');
      });

      test('$name drops the settings of a previous account when it fails', () async {
        SharedPreferences.setMockInitialValues({
          'userSettings': '[{"id":1,"userId":7,"settingName":"pageSize","settingValue":"50"}]',
        });
        UserSession().userSettings = [
          UserSettings(id: 1, userId: 7, settingName: 'pageSize', settingValue: '50'),
        ];
        settingsApi.onGetAll = failures['times out'];

        await signIn();

        expect(UserSession().settings('pageSize'), isNull);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('userSettings'), isNull);
      });
    });

    group('a rejected token', () {
      late int announcements;
      late Completer<Response> settingsResponse;

      setUp(() async {
        announcements = 0;
        settingsResponse = Completer<Response>();
        settingsApi.onGetAll = () => settingsResponse.future;
        final subscription = accountService.sessionEnded.listen((_) => announcements++);
        addTearDown(subscription.cancel);
        await accountService.restoreUserSession(token: 'current-token');
      });

      test('is announced only when it belongs to the current session', () async {
        accountService.reportRejectedToken('earlier-token');
        await pumpEventQueue();
        expect(announcements, 0);

        accountService.reportRejectedToken('current-token');
        await pumpEventQueue();
        expect(announcements, 1);

        await accountService.logout();
        accountService.reportRejectedToken('current-token');
        await pumpEventQueue();
        expect(announcements, 1);
      });

      test('is not announced when the running settings request gets a 401 too', () async {
        final refresh = expectLater(
            accountService.refreshUserSettings(token: 'current-token'), throwsA(isA<DioException>()));
        accountService.reportRejectedToken('current-token');
        await pumpEventQueue();

        settingsResponse.completeError(badResponse(401));
        await refresh;
        await pumpEventQueue();

        expect(announcements, 0);
      });

      test('is announced once the running settings request fails otherwise', () async {
        final refresh = expectLater(
            accountService.refreshUserSettings(token: 'current-token'), throwsA(isA<DioException>()));
        accountService.reportRejectedToken('current-token');
        await pumpEventQueue();
        expect(announcements, 0);

        settingsResponse.completeError(badResponse(500));
        await refresh;
        await pumpEventQueue();

        expect(announcements, 1);
      });
    });

    test('a token that cannot be decoded still fails the sign-in', () async {
      tokenUtils.decodeShouldFail = true;

      await expectLater(accountService.login('user', 'pass'), throwsA(isA<CustomException>()));

      expect(await storedToken(), isNull);
    });
  });
}
