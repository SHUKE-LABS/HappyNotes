import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:happy_notes/apis/entitlement_api.dart';
import 'package:happy_notes/entities/entitlement_status.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/services/entitlement_service.dart';

class _FakeEntitlementApi extends EntitlementApi {
  final Response statusResponse;
  final Response? appleResponse;

  _FakeEntitlementApi({
    required this.statusResponse,
    this.appleResponse,
  }) : super(dio: Dio());

  @override
  Future<Response> getStatus() async => statusResponse;

  @override
  Future<Response> verifyApple(String transactionId) async =>
      appleResponse ?? statusResponse;
}

Response _response(dynamic data) {
  return Response(
    requestOptions: RequestOptions(path: '/Entitlement/Status'),
    statusCode: 200,
    data: data,
  );
}

void main() {
  test('parses the server entitlement status contract', () async {
    final service = EntitlementService(
      entitlementApi: _FakeEntitlementApi(
        statusResponse: _response({
          'successful': true,
          'data': {
            'plan': 'premium',
            'trialEndsAt': null,
            'premiumExpiresAt': 1798761600,
            'daysLeft': 183,
            'syncPaused': false,
          },
        }),
      ),
    );

    final status = await service.getStatus();

    expect(status.plan, EntitlementPlan.premium);
    expect(status.premiumExpiresAt, DateTime.utc(2027, 1, 1));
    expect(status.daysLeft, 183);
    expect(status.syncPaused, isFalse);
  });

  test('keeps verification rejection error code 111 visible to callers',
      () async {
    final service = EntitlementService(
      entitlementApi: _FakeEntitlementApi(
        statusResponse: _response({
          'successful': true,
          'data': {
            'plan': 'free',
            'trialEndsAt': null,
            'premiumExpiresAt': null,
            'daysLeft': 0,
            'syncPaused': false,
          },
        }),
        appleResponse: _response({
          'successful': false,
          'data': null,
          'errorCode': 111,
          'message': 'The subscription purchase could not be verified.',
        }),
      ),
    );

    expect(
      () => service.verifyApple('transaction-1'),
      throwsA(
        isA<ApiException>().having(
          (error) => error.errorCode,
          'errorCode',
          111,
        ),
      ),
    );
  });
}
