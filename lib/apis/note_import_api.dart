import 'package:dio/dio.dart';

import '../dio_client.dart';
import '../models/note_import_progress.dart';

class NoteImportApi {
  final Dio? _injectedDio;

  NoteImportApi({Dio? dio}) : _injectedDio = dio;

  Dio get _dio => _injectedDio ?? DioClient.getInstance();

  Future<Response> start({
    required NoteImportSource source,
    required int accountId,
  }) async {
    return _dio.post(
      '/NoteImport/Start',
      data: <String, dynamic>{
        'source': source.value,
        'accountId': accountId,
      },
    );
  }

  Future<Response> progress({
    required NoteImportSource source,
    required int accountId,
  }) async {
    return _dio.get(
      '/NoteImport/Progress',
      queryParameters: <String, dynamic>{
        'source': source.value,
        'accountId': accountId,
      },
    );
  }
}
