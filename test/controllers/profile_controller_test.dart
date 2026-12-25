import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/screens/settings/profile_controller.dart';

import '../test_helpers/fake_notes_dio.dart';
import '../test_helpers/fake_password_auth_provider.dart';
import '../test_helpers/seq_logger_setup.dart';

/// The real ProfileController and AccountApi on a fake Dio, past the profile
/// request that the constructor starts.
Future<ProfileController> _loadedController(
    Map<String, dynamic> changePasswordResponse) async {
  final dio = FakeNotesDio()
    ..getResponse = {
      'successful': true,
      'data': {
        'username': 'shuke',
        'email': 'shuke@example.com',
        'hasPassword': true,
        'createdAt': 0,
      },
    }
    ..postResponse = changePasswordResponse;
  final accountApi = AccountApi(dio: dio);
  final controller = ProfileController(
    accountApi: accountApi,
    authProvider: FakePasswordAuthProvider(accountApi),
  );
  await pumpEventQueue();

  expect(controller.currentUser?.username, 'shuke');
  expect(controller.errorMessage, isNull);
  return controller;
}

void main() {
  setUpAll(setupSeqLoggerForTesting);

  group('changePassword', () {
    test('fails when the API answers 200 with successful: false', () async {
      final controller = await _loadedController({
        'successful': false,
        'errorCode': 108,
        'message': 'Old password is incorrect',
      });

      expect(await controller.changePassword('wrong', 'new-password'), isFalse);
      expect(controller.errorMessage, isNotNull);
      expect(controller.isLoading, isFalse);
    });

    test('succeeds when the API answers successful: true', () async {
      final controller = await _loadedController({'successful': true});

      expect(
          await controller.changePassword('current', 'new-password'), isTrue);
      expect(controller.errorMessage, isNull);
      expect(controller.isLoading, isFalse);
    });
  });
}
