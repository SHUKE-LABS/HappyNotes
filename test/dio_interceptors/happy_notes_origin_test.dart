import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/apis/mastodon_application_api.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/dio_client.dart';
import 'package:happy_notes/services/account_service.dart';
import 'package:mockito/mockito.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../providers/auth_provider_test.mocks.dart';

/// Records the requests that would go over the network.
class _RecordingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
      RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString('{}', 200, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

const _apiUrl = 'https://api.happynotes.example';
const _uploaderUrl = 'https://uploader.happynotes.example:8443';
const _clientHeaders = <String>[
  'x-client-platform',
  'x-client-version',
  'x-client-build',
];

/// The real DioClient with its interceptors; only the network, the stored
/// token and the package info are faked.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _RecordingAdapter adapter;
  late Dio dio;

  // DioClient keeps its Dio, so it is set up once for this file.
  setUpAll(() {
    AppConfig.setConfigValues(<String, String>{
      AppConstants.apiBaseUrl: _apiUrl,
      AppConstants.uploaderBaseUrl: _uploaderUrl,
    });
    PackageInfo.setMockInitialValues(
      appName: 'HappyNotes',
      packageName: 'com.shukebeta.happynotes',
      version: '2.0.0',
      buildNumber: '101',
      buildSignature: '',
    );
    final accountService = MockAccountService();
    when(accountService.getToken()).thenAnswer((_) async => 'stored-token');
    GetIt.instance.registerSingleton<AccountService>(accountService);
    dio = DioClient.getInstance();
  });

  setUp(() => dio.httpClientAdapter = adapter = _RecordingAdapter());

  tearDownAll(() async {
    AppConfig.clearConfigOverrides();
    await GetIt.instance.reset();
  });

  /// The headers of the only request sent, with lower-case names.
  Map<String, dynamic> sentHeaders() =>
      adapter.requests.single.headers.map<String, dynamic>((name, value) => MapEntry(name.toLowerCase(), value));

  void expectNoHappyNotesHeaders() {
    expect(
        sentHeaders()
            .keys
            .where((name) => name == 'authorization' || name == 'allowanonymous' || name.startsWith('x-client-')),
        isEmpty);
  }

  test('registering with a Mastodon instance sends no HappyNotes header', () async {
    await MastodonApplicationApi().createApplication('https://mastodon.example');

    expect(adapter.requests.single.uri.toString(), 'https://mastodon.example/api/v1/apps');
    expectNoHappyNotesHeaders();
  });

  for (final (name, url) in <(String, String)>[
    ('a relative API path', '/notes/latest'),
    ('an absolute API URL', '$_apiUrl/notes/latest'),
    ('an API URL with the default port', '$_apiUrl:443/notes/latest'),
    ('an uploader URL', '$_uploaderUrl/api/upload'),
  ]) {
    test('$name carries the token and the client headers', () async {
      await dio.get<dynamic>(url);

      final headers = sentHeaders();
      expect(headers['authorization'], 'Bearer stored-token');
      expect(headers.keys, containsAll(_clientHeaders));
      expect(headers['x-client-version'], '2.0.0');
    });
  }

  for (final (name, url) in <(String, String)>[
    ('a host that starts with the API host', '$_apiUrl.evil.example/'),
    ('the API host as user info', '$_apiUrl@evil.example/'),
    ('the API host on another scheme', 'http://api.happynotes.example:443/'),
    ('the API host on another port', '$_apiUrl:8443/'),
  ]) {
    test('$name gets no HappyNotes header', () async {
      await dio.get<dynamic>(url);

      expectNoHappyNotesHeaders();
    });
  }

  test('an AllowAnonymous API request carries no token', () async {
    await dio.get<dynamic>('/account/login', options: Options(headers: <String, dynamic>{'AllowAnonymous': true}));

    final headers = sentHeaders();
    expect(headers.keys, isNot(contains('authorization')));
    expect(headers.keys, containsAll(_clientHeaders));
  });

  test('an instance address that does not parse fails instead of hanging', () async {
    await expectLater(
        MastodonApplicationApi().createApplication('https://bad host:abc').timeout(const Duration(seconds: 5)),
        throwsA(isA<DioException>().having((e) => e.error, 'error', isA<FormatException>())));

    expect(adapter.requests, isEmpty);
  });
}
