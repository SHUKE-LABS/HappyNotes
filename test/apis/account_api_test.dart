import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/exceptions/api_exception.dart';

class _RecordingDio implements Dio {
  String? requestedPath;
  dynamic postedData;
  Options? postedOptions;
  int postCalls = 0;
  dynamic responseData = {'successful': true};

  @override
  noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #post) {
      postCalls++;
      requestedPath = invocation.positionalArguments.single as String;
      postedData = invocation.namedArguments[#data];
      postedOptions = invocation.namedArguments[#options] as Options?;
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
  test('posts the exact Apple login contract', () async {
    final dio = _RecordingDio();

    await AccountApi(dio: dio).appleLogin(
      identityToken: 'identity-token',
      authorizationCode: 'authorization-code',
    );

    expect(dio.postCalls, 1);
    expect(dio.requestedPath, '/Account/AppleLogin');
    expect(dio.postedData, {
      'idToken': 'identity-token',
      'authorizationCode': 'authorization-code',
    });
    expect(dio.postedOptions?.headers, {'AllowAnonymous': true});
  });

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
