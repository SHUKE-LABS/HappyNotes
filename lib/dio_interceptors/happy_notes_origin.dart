import 'package:dio/dio.dart';

import '../app_config.dart';

/// Whether [options] goes to the HappyNotes API or uploader, the only servers
/// that may receive the session token and the client identity.
///
/// Returns false for a URI that does not parse. Throwing here would leave the
/// request pending: dio does not see errors from an async `onRequest`. Once
/// the interceptor passes the request on, dio reports the bad URI itself.
bool isHappyNotesRequest(RequestOptions options) {
  try {
    final uri = options.uri;
    return _hasSameOrigin(uri, AppConfig.apiBaseUrl) || _hasSameOrigin(uri, AppConfig.uploaderBaseUrl);
  } on FormatException {
    return false;
  }
}

bool _hasSameOrigin(Uri uri, String baseUrl) {
  final base = Uri.parse(baseUrl);
  return uri.scheme == base.scheme && uri.host == base.host && uri.port == base.port;
}
