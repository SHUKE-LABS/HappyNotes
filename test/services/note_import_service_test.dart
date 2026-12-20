import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/apis/note_import_api.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/models/note_import_progress.dart';
import 'package:happy_notes/services/note_import_service.dart';

Response<dynamic> _response(Map<String, dynamic> data) {
  return Response<dynamic>(
    requestOptions: RequestOptions(path: '/'),
    data: data,
  );
}

Map<String, dynamic> _progress({int state = 2}) {
  return <String, dynamic>{
    'id': 10,
    'source': 1,
    'accountId': 42,
    'state': state,
    'cursor': 'cursor',
    'imported': 3,
    'skipped': 2,
    'failed': 1,
    'lastError': null,
    'createdAt': 100,
    'updatedAt': 200,
  };
}

class _FakeNoteImportApi extends NoteImportApi {
  _FakeNoteImportApi({
    required this.startResponse,
    required this.progressResponse,
  }) : super();

  final Response<dynamic> startResponse;
  final Response<dynamic> progressResponse;
  NoteImportSource? lastStartSource;
  int? lastStartAccountId;
  NoteImportSource? lastProgressSource;
  int? lastProgressAccountId;

  @override
  Future<Response> start({
    required NoteImportSource source,
    required int accountId,
  }) async {
    lastStartSource = source;
    lastStartAccountId = accountId;
    return startResponse;
  }

  @override
  Future<Response> progress({
    required NoteImportSource source,
    required int accountId,
  }) async {
    lastProgressSource = source;
    lastProgressAccountId = accountId;
    return progressResponse;
  }
}

void main() {
  test('starts an import and maps its progress', () async {
    final api = _FakeNoteImportApi(
      startResponse: _response(<String, dynamic>{
        'successful': true,
        'data': _progress(),
      }),
      progressResponse: _response(<String, dynamic>{'successful': true}),
    );
    final service = NoteImportService(noteImportApi: api);

    final result = await service.start(
      source: NoteImportSource.fanfou,
      accountId: 42,
    );

    expect(result.state, NoteImportJobState.running);
    expect(result.imported, 3);
    expect(api.lastStartSource, NoteImportSource.fanfou);
    expect(api.lastStartAccountId, 42);
  });

  test('treats a null progress data value as no existing job', () async {
    final api = _FakeNoteImportApi(
      startResponse: _response(<String, dynamic>{'successful': true}),
      progressResponse: _response(<String, dynamic>{
        'successful': true,
        'data': null,
      }),
    );
    final service = NoteImportService(noteImportApi: api);

    final result = await service.getProgress(
      source: NoteImportSource.mastodon,
      accountId: 9,
    );

    expect(result, isNull);
    expect(api.lastProgressSource, NoteImportSource.mastodon);
    expect(api.lastProgressAccountId, 9);
  });

  test('surfaces unsuccessful API results as ApiException', () async {
    final api = _FakeNoteImportApi(
      startResponse: _response(<String, dynamic>{
        'successful': false,
        'errorCode': 409,
        'message': 'already running',
      }),
      progressResponse: _response(<String, dynamic>{'successful': true}),
    );
    final service = NoteImportService(noteImportApi: api);

    expect(
      service.start(source: NoteImportSource.fanfou, accountId: 42),
      throwsA(isA<ApiException>()),
    );
  });
}
