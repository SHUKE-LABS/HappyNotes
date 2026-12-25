import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/mastodon_application_api.dart';
import 'package:happy_notes/apis/mastodon_user_account_api.dart';
import 'package:happy_notes/entities/mastodon_application.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/services/mastodon_application_service.dart';
import 'package:happy_notes/services/mastodon_service.dart';
import 'package:happy_notes/services/mastodon_user_account_service.dart';

import '../test_helpers/seq_logger_setup.dart';

class FakeMastodonUserAccountApi extends MastodonUserAccountApi {
  Map<String, dynamic> setStateResponse = {'successful': true};
  List<List<Map<String, dynamic>>> getAllResponses = [[]];
  final states = <String>[];
  var getAllCalls = 0;

  @override
  Future<Response<dynamic>> setState(String state) async {
    states.add(state);
    return _response(setStateResponse);
  }

  @override
  Future<Response<dynamic>> getAll() async {
    final index = getAllCalls < getAllResponses.length
        ? getAllCalls
        : getAllResponses.length - 1;
    getAllCalls++;
    return _response({
      'successful': true,
      'data': getAllResponses[index],
    });
  }

  Response<dynamic> _response(dynamic data) {
    return Response<dynamic>(
      requestOptions: RequestOptions(path: '/'),
      data: data,
    );
  }
}

class FakeMastodonApplicationService extends MastodonApplicationService {
  FakeMastodonApplicationService()
      : super(mastodonApplicationApi: MastodonApplicationApi());

  @override
  Future<MastodonApplication?> get(String instanceUrl) async {
    return MastodonApplication(
      instanceUrl: instanceUrl,
      applicationId: 1,
      clientId: 'client-id',
      clientSecret: 'client-secret',
      redirectUri: 'https://api.example/callback',
      scopes: 'read',
      name: 'Happy Notes',
      website: 'https://happynotes.example',
    );
  }
}

Map<String, dynamic> _accountJson(String instanceUrl) {
  return {
    'id': 1,
    'userId': 2,
    'instanceUrl': instanceUrl,
    'scope': 'read',
    'accessToken': 'access-token',
    'tokenType': 'Bearer',
    'syncType': 1,
    'status': 1,
    'statusText': 'Normal',
  };
}

void main() {
  const instanceUrl = 'https://mastodon.social';
  late FakeMastodonUserAccountApi api;
  late MastodonService service;

  setUpAll(setupSeqLoggerForTesting);

  setUp(() {
    api = FakeMastodonUserAccountApi();
    final userAccountService =
        MastodonUserAccountService(mastodonUserAccountApi: api);
    service = MastodonService(
      mastodonApplicationService: FakeMastodonApplicationService(),
      mastodonUserAccountService: userAccountService,
      pollInterval: Duration.zero,
      maxPollAttempts: 3,
    );
  });

  test('propagates a gated setState failure before opening OAuth', () async {
    api.setStateResponse = {
      'successful': false,
      'errorCode': 110,
      'message': 'Subscription required',
    };
    var opened = false;

    await expectLater(
      service.authorize(instanceUrl, (url) async => opened = true),
      throwsA(
        isA<ApiException>().having(
          (error) => error.errorCode,
          'errorCode',
          110,
        ),
      ),
    );

    expect(api.states, hasLength(1));
    expect(opened, isFalse);
  });

  test('returns once the authorized account appears', () async {
    api.getAllResponses = [
      [],
      [_accountJson(instanceUrl)],
    ];
    final opened = <Uri>[];

    final accounts = await service.authorize(
      instanceUrl,
      (url) async => opened.add(url),
    );

    expect(accounts.single.instanceUrl, instanceUrl);
    expect(opened, hasLength(1));
    expect(api.getAllCalls, 2);
  });

  group('OAuth state', () {
    late List<Uri> opened;

    Future<void> authorize() =>
        service.authorize(instanceUrl, (url) async => opened.add(url));

    setUp(() {
      opened = <Uri>[];
      api.getAllResponses = [
        [_accountJson(instanceUrl)],
      ];
    });

    test('carries at least 128 bits in URL-safe characters', () async {
      await authorize();

      final state = api.states.single;
      expect(state, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
      expect(
        base64Url.decode(base64Url.normalize(state)).length * 8,
        greaterThanOrEqualTo(128),
      );
    });

    test('is the same in setState and the authorize URL', () async {
      await authorize();

      expect(opened.single.queryParameters['state'], api.states.single);
    });

    test('differs between two authorize calls', () async {
      await authorize();
      await authorize();

      expect(api.states, hasLength(2));
      expect(api.states.first, isNot(api.states.last));
    });
  });

  test('stops polling and reports a timeout', () async {
    api.getAllResponses = [[]];

    await expectLater(
      service.authorize(instanceUrl, (url) async {}),
      throwsA(isA<TimeoutException>()),
    );

    expect(api.getAllCalls, 3);
  });
}
