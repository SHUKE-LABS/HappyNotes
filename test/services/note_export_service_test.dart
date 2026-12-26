import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/note_export_api.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/services/export_delivery_io.dart';
import 'package:happy_notes/services/note_export_service.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  late HttpServer server;
  late Directory temporaryDirectory;
  late bool fileStarted;
  late NoteExportService service;
  late List<(String name, List<int> bytes, String? mimeType)> shared;
  late Future<void> Function(HttpResponse response) answer;
  late List<(String method, String path, Object? body)> requests;

  final zip = List<int>.generate(200000, (i) => i % 251);

  setUp(() async {
    requests = [];
    shared = [];
    fileStarted = false;
    temporaryDirectory = await Directory.systemTemp.createTemp('note_export_test');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decodeStream(request);
      requests.add((request.method, request.uri.path, jsonDecode(body)));
      await answer(request.response);
    });
    service = NoteExportService(
      noteExportApi: NoteExportApi(dio: Dio(BaseOptions(baseUrl: 'http://127.0.0.1:${server.port}'))),
      deliver: (bytes, fileName, {shareOrigin}) => deliverExport(
        bytes,
        fileName,
        shareOrigin: shareOrigin,
        temporaryDirectory: () async {
          fileStarted = true;
          return temporaryDirectory;
        },
        share: (params) async {
          final file = params.files!.single;
          shared.add((file.name, await file.readAsBytes(), file.mimeType));
          return const ShareResult('', ShareResultStatus.success);
        },
      ),
    );
  });

  tearDown(() async {
    await server.close(force: true);
    await temporaryDirectory.delete(recursive: true);
  });

  Future<void> sendZip(HttpResponse response) async {
    response.headers.contentType = ContentType('application', 'zip');
    response.add(zip.sublist(0, 100000));
    await response.flush();
    response.add(zip.sublist(100000));
    await response.close();
  }

  void expectNothingShared() {
    expect(shared, isEmpty);
    expect(temporaryDirectory.listSync(), isEmpty);
  }

  test('shares the exact bytes under a dated name, then deletes the file', () async {
    answer = sendZip;
    final before = DateFormat('yyyy-MM-dd').format(DateTime.now());

    await service.export(const ExportConfirmation.password('secret'));

    final after = DateFormat('yyyy-MM-dd').format(DateTime.now());
    expect(requests.single.$1, 'POST');
    expect(requests.single.$2, '/Notes/Export');
    expect(requests.single.$3, {'password': 'secret'});
    final (name, bytes, mimeType) = shared.single;
    expect(name, anyOf('happynotes-export-$before.zip', 'happynotes-export-$after.zip'));
    expect(bytes, zip);
    expect(mimeType, 'application/zip');
    expect(temporaryDirectory.listSync(), isEmpty);
  });

  test('sends the ID token of a new sign-in', () async {
    answer = sendZip;

    await service.export(const ExportConfirmation.idToken('token'));

    expect(requests.single.$3, {'idToken': 'token'});
  });

  test('an API error with HTTP 200 becomes an ApiException', () async {
    answer = (response) async {
      response.headers.contentType = ContentType.json;
      response.write(jsonEncode({'successful': false, 'errorCode': 121, 'message': 'No'}));
      await response.close();
    };

    await expectLater(
      service.export(const ExportConfirmation.password('wrong')),
      throwsA(isA<ApiException>().having((e) => e.errorCode, 'errorCode', 121)),
    );
    expectNothingShared();
  });

  test('a download that breaks halfway shares nothing', () async {
    answer = (response) async {
      response.headers.contentType = ContentType('application', 'zip');
      final socket = await response.detachSocket();
      socket.write('2710\r\n');
      socket.add(zip.sublist(0, 5000));
      await socket.flush();
      socket.destroy();
    };

    await expectLater(service.export(const ExportConfirmation.password('secret')), throwsA(anything));
    expect(fileStarted, isTrue);
    expectNothingShared();
  });

  test('cancelling halfway shares nothing', () async {
    final firstPartSent = Completer<void>();
    answer = (response) async {
      response.headers.contentType = ContentType('application', 'zip');
      response.bufferOutput = false;
      response.add(zip.sublist(0, 5000));
      await response.flush();
      firstPartSent.complete();
    };
    final cancelToken = CancelToken();

    final export = service.export(const ExportConfirmation.password('secret'), cancelToken: cancelToken);
    final expectation = expectLater(
      export,
      throwsA(isA<DioException>().having((e) => e.type, 'type', DioExceptionType.cancel)),
    );
    await firstPartSent.future;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    cancelToken.cancel();

    await expectation;
    expect(fileStarted, isTrue);
    expectNothingShared();
  });

  test('the request log cannot show the password or the token', () async {
    expect(const ExportConfirmation.password('secret').toString(), isNot(contains('secret')));
    expect(const ExportConfirmation.idToken('secret').toString(), isNot(contains('secret')));
  });
}
