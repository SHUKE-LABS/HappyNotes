import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:happy_notes/apis/file_uploader_api.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/generated/app_localizations.dart';
import 'package:happy_notes/generated/app_localizations_en.dart';
import 'package:happy_notes/generated/app_localizations_zh.dart';
import 'package:happy_notes/services/image_service.dart';
import '../test_helpers/seq_logger_setup.dart';

class _FakeUploader extends FileUploaderApi {
  _FakeUploader(this.handler);

  final Future<Response> Function() handler;

  @override
  Future<Response> upload(MultipartFile imageFile) => handler();
}

Response _response({required int statusCode, Object? data}) {
  return Response(
    requestOptions: RequestOptions(path: '/api/upload'),
    statusCode: statusCode,
    data: data,
  );
}

DioException _dioError(
  DioExceptionType type, {
  Response? response,
  Object? error,
}) {
  return DioException(
    requestOptions:
        response?.requestOptions ?? RequestOptions(path: '/api/upload'),
    response: response,
    type: type,
    error: error,
  );
}

Future<String?> _uploadMessage(
  Future<Response> Function() handler, {
  AppLocalizations? localizations,
}) async {
  final service = ImageService(fileUploaderApi: _FakeUploader(handler));
  String? message;
  await service.uploadImage(
    MultipartFile.fromString('image-bytes', filename: 'image.png'),
    (_) {},
    (error) => message = error,
    localizations: localizations,
  );
  return message;
}

void main() {
  setUpAll(setupSeqLoggerForTesting);

  test('maps a connection error to a plain message', () async {
    final message = await _uploadMessage(
      () async => throw _dioError(DioExceptionType.connectionError),
    );

    expect(
      message,
      AppLocalizationsEn().imageUploadConnectionFailed,
    );
  });

  test('maps a connection timeout to a plain message', () async {
    final message = await _uploadMessage(
      () async => throw _dioError(DioExceptionType.connectionTimeout),
    );

    expect(
      message,
      AppLocalizationsEn().imageUploadConnectionFailed,
    );
  });

  test('maps web XHR errors without a response to a plain message', () async {
    final message = await _uploadMessage(
      () async => throw _dioError(
        DioExceptionType.unknown,
        error: 'XMLHttpRequest onError',
      ),
    );

    expect(
      message,
      AppLocalizationsEn().imageUploadConnectionFailed,
    );
  });

  test('maps send and receive timeouts to a connectivity message', () async {
    for (final type in [
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    ]) {
      final message = await _uploadMessage(
        () async => throw _dioError(type),
      );

      expect(message, AppLocalizationsEn().imageUploadConnectionFailed);
    }
  });

  test('maps HTTP 413 to the oversized-image message', () async {
    final message = await _uploadMessage(
      () async => throw _dioError(
        DioExceptionType.badResponse,
        response: _response(
          statusCode: 413,
          data: {'msg': 'request entity too large'},
        ),
      ),
    );

    expect(message, AppLocalizationsEn().imageUploadTooLarge);
  });

  test('maps uploader error code 9113 to the oversized-image message',
      () async {
    final message = await _uploadMessage(
      () async => _response(
        statusCode: 200,
        data: {'errorCode': 9113, 'msg': 'request entity too large'},
      ),
    );

    expect(message, AppLocalizationsEn().imageUploadTooLarge);
  });

  test('maps HTTP 401 to the expired-session message', () async {
    final message = await _uploadMessage(
      () async => throw _dioError(
        DioExceptionType.badResponse,
        response: _response(statusCode: 401, data: {'msg': 'unauthorized'}),
      ),
      localizations: AppLocalizationsZh(),
    );

    expect(message, AppLocalizationsZh().imageUploadSessionExpired);
  });

  test('uses the msg field for uploader error code 9114', () async {
    final message = await _uploadMessage(
      () async => _response(
        statusCode: 200,
        data: {'errorCode': 9114, 'msg': 'storage unavailable'},
      ),
    );

    expect(
        message, AppLocalizationsEn().imageUploadFailed('storage unavailable'));
  });

  test('uses the message field for uploader error code 1001', () async {
    final message = await _uploadMessage(
      () async => _response(
        statusCode: 200,
        data: {'errorCode': 1001, 'message': 'invalid image'},
      ),
    );

    expect(message, AppLocalizationsEn().imageUploadFailed('invalid image'));
  });

  test('uses a localized generic for an unknown non-zero response', () async {
    final message = await _uploadMessage(
      () async => _response(statusCode: 500, data: {'errorCode': 42}),
    );

    expect(message, AppLocalizationsEn().imageUploadGenericFailure);
  });

  test('does not show an HTML error response to the user', () async {
    const htmlError = '<html><title>502 Bad Gateway</title></html>';
    final message = await _uploadMessage(
      () async => throw _dioError(
        DioExceptionType.badResponse,
        response: _response(statusCode: 502, data: htmlError),
      ),
    );

    expect(message, AppLocalizationsEn().imageUploadGenericFailure);
    expect(message, isNot(contains(htmlError)));
  });

  test('uses a localized generic for a non-Dio exception', () async {
    final message = await _uploadMessage(
      () async => throw StateError('malformed uploader response'),
    );

    expect(message, AppLocalizationsEn().imageUploadGenericFailure);
    expect(message, isNot(contains('malformed uploader response')));
  });

  test('maps the uploader HTTP 403 entitlement response to error 110',
      () async {
    final response = _response(
      statusCode: 403,
      data: {
        'successful': false,
        'errorCode': 110,
        'message': 'An active entitlement is required for this action.',
      },
    );
    final service = ImageService(
      fileUploaderApi: _FakeUploader(
        () async => throw _dioError(
          DioExceptionType.badResponse,
          response: response,
        ),
      ),
    );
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
