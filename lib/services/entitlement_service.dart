import 'package:dio/dio.dart';

import '../apis/entitlement_api.dart';
import '../entities/entitlement_status.dart';
import '../exceptions/api_exception.dart';

class EntitlementService {
  final EntitlementApi _entitlementApi;

  EntitlementService({required EntitlementApi entitlementApi})
      : _entitlementApi = entitlementApi;

  Future<EntitlementStatus> getStatus() async {
    return _readStatus(await _entitlementApi.getStatus());
  }

  Future<EntitlementStatus> verifyApple(String transactionId) async {
    return _readStatus(await _entitlementApi.verifyApple(transactionId));
  }

  Future<EntitlementStatus> verifyGoogle(String purchaseToken) async {
    return _readStatus(await _entitlementApi.verifyGoogle(purchaseToken));
  }

  EntitlementStatus _readStatus(Response response) {
    final body = response.data;
    if (body is! Map) {
      throw ApiException({
        'successful': false,
        'message': 'Invalid entitlement response',
      });
    }

    final result = Map<String, dynamic>.from(body);
    if (result['successful'] != true) {
      throw ApiException(result);
    }

    final data = result['data'];
    if (data is! Map) {
      throw ApiException({
        'successful': false,
        'message': 'Invalid entitlement response data',
      });
    }

    try {
      return EntitlementStatus.fromJson(Map<String, dynamic>.from(data));
    } on FormatException catch (error) {
      throw ApiException({
        'successful': false,
        'message': error.message,
      });
    }
  }
}
