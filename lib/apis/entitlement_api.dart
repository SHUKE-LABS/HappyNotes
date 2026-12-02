import 'package:dio/dio.dart';

import '../dio_client.dart';

class EntitlementApi {
  final Dio _dio;

  EntitlementApi({Dio? dio}) : _dio = dio ?? DioClient.getInstance();

  Future<Response> getStatus() {
    return _dio.get('/Entitlement/Status');
  }

  Future<Response> verifyApple(String transactionId) {
    _validate(transactionId, 'transactionId');
    return _dio.post(
      '/Entitlement/VerifyApple',
      data: {'transactionId': transactionId},
    );
  }

  Future<Response> verifyGoogle(String purchaseToken) {
    _validate(purchaseToken, 'purchaseToken');
    return _dio.post(
      '/Entitlement/VerifyGoogle',
      data: {'purchaseToken': purchaseToken},
    );
  }

  static void _validate(String value, String field) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, field, 'must not be empty');
    }
  }
}
