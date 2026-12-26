import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:dio/dio.dart';
import 'package:intl/intl.dart';

import '../apis/note_export_api.dart';
import 'export_delivery_io.dart' if (dart.library.html) 'export_delivery_web.dart';

typedef ExportDelivery = Future<void> Function(Stream<Uint8List> bytes, String fileName, {Rect? shareOrigin});

/// Exports all the user's notes as a ZIP and hands the file to the person: a
/// browser download on the web, the system share sheet elsewhere.
class NoteExportService {
  final NoteExportApi _noteExportApi;
  final ExportDelivery _deliver;

  NoteExportService({required NoteExportApi noteExportApi, ExportDelivery deliver = deliverExport})
      : _noteExportApi = noteExportApi,
        _deliver = deliver;

  /// Throws, and delivers nothing, when the API refuses the export, the
  /// download breaks, or [cancelToken] is cancelled before it is complete.
  Future<void> export(ExportConfirmation confirmation, {CancelToken? cancelToken, Rect? shareOrigin}) async {
    final bytes = await _noteExportApi.export(confirmation, cancelToken: cancelToken);
    final date = DateFormat('yyyy-MM-dd').format(DateTime.now());
    await _deliver(bytes, 'happynotes-export-$date.zip', shareOrigin: shareOrigin);
  }
}
