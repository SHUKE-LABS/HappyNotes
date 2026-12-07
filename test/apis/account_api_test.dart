import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/exceptions/api_exception.dart';

class _RecordingDio implements Dio {
  String? requestedPath;
  int postCalls = 0;
  dynamic responseData = {'successful': true};

  @override
  noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #post) {
      postCalls++;
      requestedPath = invocation.positionalArguments.single as String;
      return Future.value(
        Response<dynamic>(
          requestOptions: RequestOptions(path: requestedPath!, method: 'POST'),
          data: responseData,
        ),
      );
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  test('posts to the email verification endpoint', () async {
    final dio = _RecordingDio();

    await AccountApi(dio: dio).sendVerificationEmail();

    expect(dio.postCalls, 1);
    expect(dio.requestedPath, '/Account/SendVerificationEmail');
  });

  test('turns an unsuccessful API result into an ApiException', () async {
    final dio = _RecordingDio()
      ..responseData = {
        'successful': false,
        'errorCode': 114,
        'message': 'Too many verification emails have been requested',
      };

    await expectLater(
      AccountApi(dio: dio).sendVerificationEmail(),
      throwsA(
        isA<ApiException>().having(
          (error) => error.apiResult['message'],
          'message',
          'Too many verification emails have been requested',
        ),
      ),
    );
  });
}
