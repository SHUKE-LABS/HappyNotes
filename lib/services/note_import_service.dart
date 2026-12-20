import 'package:dio/dio.dart';

import '../apis/note_import_api.dart';
import '../exceptions/api_exception.dart';
import '../models/note_import_progress.dart';

class NoteImportService {
  NoteImportService({required NoteImportApi noteImportApi})
      : _noteImportApi = noteImportApi;

  final NoteImportApi _noteImportApi;

  Future<NoteImportProgress> start({
    required NoteImportSource source,
    required int accountId,
  }) async {
    final result = _successfulResult(
      await _noteImportApi.start(source: source, accountId: accountId),
    );
    return _parseProgress(result['data']);
  }

  Future<NoteImportProgress?> getProgress({
    required NoteImportSource source,
    required int accountId,
  }) async {
    final result = _successfulResult(
      await _noteImportApi.progress(source: source, accountId: accountId),
    );
    final data = result['data'];
    if (data == null) return null;
    return _parseProgress(data);
  }

  Map<String, dynamic> _successfulResult(Response response) {
    final raw = response.data;
    if (raw is! Map) {
      throw const FormatException('Note import API returned an invalid result');
    }

    final result = Map<String, dynamic>.from(raw);
    if (result['successful'] != true) {
      throw ApiException(result);
    }
    return result;
  }

  NoteImportProgress _parseProgress(dynamic data) {
    if (data is! Map) {
      throw const FormatException('Note import API returned invalid progress');
    }
    return NoteImportProgress.fromJson(Map<String, dynamic>.from(data));
  }
}
