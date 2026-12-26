import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../dio_client.dart';
import '../exceptions/api_exception.dart';

/// Confirms who asks for the export: the password, or a fresh Google or Apple
/// ID token for an account without one.
///
/// A class, not a map: the debug request log prints the body with [toString],
/// which must not show the password.
class ExportConfirmation {
  final String? _password;
  final String? _idToken;

  const ExportConfirmation.password(String password)
      : _password = password,
        _idToken = null;

  const ExportConfirmation.idToken(String idToken)
      : _password = null,
        _idToken = idToken;

  Map<String, dynamic> toJson() => {
        if (_password != null) 'password': _password,
        if (_idToken != null) 'idToken': _idToken,
      };
}

class NoteExportApi {
  /// On the web dio limits the whole transfer, not the wait for the next
  /// bytes, so a large export needs far more than the default.
  static const Duration _webReceiveTimeout = Duration(minutes: 10);

  final Dio? _injectedDio;

  NoteExportApi({Dio? dio}) : _injectedDio = dio;

  Dio get _dio => _injectedDio ?? DioClient.getInstance();

  /// Requests a ZIP of all the user's notes and returns its bytes as they
  /// arrive. The stream ends with an error when the export fails halfway.
  ///
  /// Throws [ApiException] when the API refuses the export, which it reports
  /// as JSON with HTTP 200.
  Future<Stream<Uint8List>> export(ExportConfirmation confirmation, {CancelToken? cancelToken}) async {
    final response = await _dio.post<ResponseBody>(
      '/Notes/Export',
      data: confirmation,
      cancelToken: cancelToken,
      options: Options(
        contentType: Headers.jsonContentType,
        responseType: ResponseType.stream,
        receiveTimeout: kIsWeb ? _webReceiveTimeout : null,
      ),
    );
    final body = response.data!;
    final contentType = response.headers.value(Headers.contentTypeHeader) ?? '';
    if (contentType.startsWith('application/zip')) return body.stream;

    throw ApiException(await _readError(body.stream));
  }

  Future<Map<String, dynamic>> _readError(Stream<Uint8List> stream) async {
    try {
      final result = jsonDecode(await utf8.decodeStream(stream));
      return result is Map<String, dynamic> ? result : <String, dynamic>{};
    } on FormatException {
      return <String, dynamic>{};
    }
  }
}
