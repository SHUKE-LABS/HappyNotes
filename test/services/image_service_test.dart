import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:happy_notes/apis/file_uploader_api.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/services/image_service.dart';

class _ForbiddenUploader extends FileUploaderApi {
  @override
  Future<Response> upload(MultipartFile imageFile) async {
    final response = Response(
      requestOptions: RequestOptions(path: '/api/upload'),
      statusCode: 403,
      data: {
        'successful': false,
        'errorCode': 110,
        'message': 'An active entitlement is required for this action.',
      },
    );
    throw DioException(
      requestOptions: response.requestOptions,
      response: response,
      type: DioExceptionType.badResponse,
    );
  }
}

void main() {
  test('maps the uploader HTTP 403 entitlement response to error 110',
      () async {
    final service = ImageService(fileUploaderApi: _ForbiddenUploader());
    var errorCallbackCalled = false;

    expect(
      () => service.uploadImage(
        MultipartFile.fromString('image-bytes', filename: 'image.png'),
        (_) {},
        (_) => errorCallbackCalled = true,
      ),
      throwsA(
        isA<ApiException>().having(
          (error) => error.errorCode,
          'errorCode',
          110,
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(errorCallbackCalled, isFalse);
  });
}
