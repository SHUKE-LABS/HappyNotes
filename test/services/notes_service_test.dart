import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/entities/public_note.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/exceptions/public_note_not_found_exception.dart';
import 'package:happy_notes/models/note_model.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:logging/logging.dart';

import '../test_helpers/fake_notes_dio.dart';
import '../test_helpers/seq_logger_setup.dart';

void main() {
  late FakeNotesDio fakeDio;
  late NotesService notesService;

  setUpAll(() {
    setupSeqLoggerForTesting();
    fakeDio = FakeNotesDio();
    GetIt.instance.registerSingleton<Dio>(fakeDio);
  });

  tearDownAll(() async {
    await GetIt.instance.reset();
  });

  setUp(() {
    notesService = NotesService();
    fakeDio.postResponse = null;
    fakeDio.postError = null;
    fakeDio.putResponse = null;
    fakeDio.putError = null;
    fakeDio.getResponse = null;
    fakeDio.getStatusCode = 200;
    fakeDio.getError = null;
    fakeDio.lastGetPath = null;
    fakeDio.lastGetOptions = null;
  });

  group('NotesService.update', () {
    test('sends the version that the edit started from', () async {
      fakeDio.putResponse = {
        'successful': false,
        'errorCode': AppConfig.quietErrorCode,
      };

      await notesService.update(42, 'content', true, false, baseVersion: 123);

      expect(fakeDio.lastPutData, {
        'id': 42,
        'content': 'content',
        'isPrivate': true,
        'isMarkdown': false,
        'baseVersion': 123,
      });
    });

    test('returns the parsed Note when the API call succeeds', () async {
      fakeDio.putResponse = {
        'successful': true,
        'data': {
          'id': 42,
          'userId': 7,
          'content': 'updated content',
          'isPrivate': false,
          'isLong': false,
          'isMarkdown': false,
          'createdAt': 1700000000,
          'deletedAt': null,
        },
      };

      final result = await notesService.update(42, 'updated content', false, false, baseVersion: 0);

      expect(result, isNotNull);
      expect(result!.id, 42);
      expect(result.content, 'updated content');
    });

    test('throws ApiException on a real API error', () async {
      fakeDio.putResponse = {
        'successful': false,
        'errorCode': AppConfig.quietErrorCode + 1,
        'errorMessage': 'Something went wrong',
      };

      expect(
        () => notesService.update(42, 'content', false, false, baseVersion: 0),
        throwsA(isA<ApiException>()),
      );
    });

    test('returns null on the quiet duplicate error code', () async {
      fakeDio.putResponse = {
        'successful': false,
        'errorCode': AppConfig.quietErrorCode,
      };

      final result = await notesService.update(42, 'content', false, false, baseVersion: 0);

      expect(result, isNull);
    });
  });

  group('NotesService log privacy', () {
    const secret = 'zebra-quartz-private-note-text';
    late List<LogRecord> records;
    late StreamSubscription<LogRecord> subscription;

    setUp(() {
      records = [];
      subscription = Logger.root.onRecord.listen(records.add);
    });

    tearDown(() => subscription.cancel());

    Map<String, dynamic> successResponse() => {
          'successful': true,
          'data': {
            'id': 42,
            'userId': 7,
            'content': secret,
            'isPrivate': true,
            'isLong': false,
            'isMarkdown': false,
            'createdAt': 1700000000,
            'deletedAt': null,
          },
        };

    // Worst case: the server echoes the submitted text in its error fields.
    Map<String, dynamic> failedResponse() => {
          'successful': false,
          'errorCode': AppConfig.quietErrorCode + 1,
          'message': 'Rejected: $secret',
          'errorMessage': 'Rejected: $secret',
        };

    DioException networkError(String method, String path) => DioException(
          requestOptions: RequestOptions(
            path: path,
            method: method,
            data: {'content': secret},
          ),
          type: DioExceptionType.connectionError,
        );

    Future<Note?> update() => notesService.update(42, secret, true, false, baseVersion: 0);

    Future<Note> post() => notesService.post(NoteModel()
      ..content = secret
      ..isPrivate = true);

    void expectNoSecretLogged() {
      for (final record in records) {
        expect(record.message, isNot(contains(secret)));
        expect(record.error.toString(), isNot(contains(secret)));
      }
    }

    // Proves the listener was live, so an empty record list cannot pass.
    void expectUpdateLogged() {
      expect(
        records.map((record) => record.message),
        contains(startsWith('NotesService.update called: noteId=42')),
      );
    }

    test('update keeps content out of the logs on success', () async {
      fakeDio.putResponse = successResponse();

      expect((await update())?.content, secret);

      expectUpdateLogged();
      expectNoSecretLogged();
    });

    test('update keeps content out of the logs on a failed result', () async {
      fakeDio.putResponse = failedResponse();

      await expectLater(update(), throwsA(isA<ApiException>()));

      expectUpdateLogged();
      expectNoSecretLogged();
    });

    test('update keeps content out of the logs on a DioException', () async {
      fakeDio.putError = networkError('PUT', '/api/notev2/42');

      await expectLater(update(), throwsA(isA<DioException>()));

      expectUpdateLogged();
      expectNoSecretLogged();
    });

    test('post keeps content out of the logs on success', () async {
      fakeDio.postResponse = successResponse();

      expect((await post()).content, secret);

      expectNoSecretLogged();
    });

    test('post keeps content out of the logs on a failed result', () async {
      fakeDio.postResponse = failedResponse();

      await expectLater(post(), throwsA(isA<ApiException>()));

      expectNoSecretLogged();
    });

    test('post keeps content out of the logs on a DioException', () async {
      fakeDio.postError = networkError('POST', '/api/notev2');

      await expectLater(post(), throwsA(isA<DioException>()));

      expectNoSecretLogged();
    });
  });

  group('NotesService.myChangedSince', () {
    test('fetches the authenticated changed-since feed', () async {
      fakeDio.getResponse = {
        'successful': true,
        'data': {
          'totalCount': 1,
          'dataList': [
            {
              'id': 42,
              'userId': 7,
              'content': 'changed content',
              'isPrivate': false,
              'isLong': false,
              'isMarkdown': false,
              'createdAt': 1700000000,
              'updatedAt': 1700000042,
              'deletedAt': null,
              'tags': '',
            },
          ],
        },
      };

      final result = await notesService.myChangedSince(1700000001, 1, 1);

      expect(result.totalNotes, 1);
      expect(result.notes.single.updatedAt, 1700000042);
      expect(fakeDio.lastGetPath, '/notes/myChangedSince/1700000001/1/1');
    });
  });

  group('NotesService.getPublic', () {
    test('fetches and parses the anonymous public note response', () async {
      fakeDio.getResponse = {
        'successful': true,
        'data': {
          'id': 42,
          'content': '# public note',
          'createdAt': 1700000000,
          'isMarkdown': true,
        },
      };

      final result = await notesService.getPublic(42);

      expect(result, isA<PublicNote>());
      expect(result.id, 42);
      expect(result.content, '# public note');
      expect(result.isMarkdown, isTrue);
      expect(fakeDio.lastGetPath, '/Note/GetPublic/42');
      expect(fakeDio.lastGetOptions?.headers?['AllowAnonymous'], isTrue);
    });

    test('maps a 404 response to the public not-found exception', () async {
      fakeDio.getStatusCode = 404;
      fakeDio.getResponse = {'successful': false, 'data': null};

      expect(
        () => notesService.getPublic(42),
        throwsA(isA<PublicNoteNotFoundException>()),
      );
    });

    test('keeps network failures retryable for the page layer', () async {
      fakeDio.getError = DioException(
        requestOptions: RequestOptions(path: '/Note/GetPublic/42'),
        type: DioExceptionType.connectionError,
      );

      expect(() => notesService.getPublic(42), throwsA(isA<DioException>()));
    });
  });
}
