import 'package:dio/dio.dart';

import '../app_config.dart';

/// Whether [options] goes to the HappyNotes API or uploader, the only servers
/// that may receive the session token and the client identity.
///
/// Returns false for a URI that does not parse. Throwing here would leave the
/// request pending: dio does not see errors from an async `onRequest`. Once
/// the interceptor passes the request on, dio reports the bad URI itself.
bool isHappyNotesRequest(RequestOptions options) =>
    isHappyNotesApiRequest(options) || _goesTo(options, AppConfig.uploaderBaseUrl);

/// Whether [options] goes to the HappyNotes API, which decides whether a
/// session is valid. Returns false for a URI that does not parse.
bool isHappyNotesApiRequest(RequestOptions options) => _goesTo(options, AppConfig.apiBaseUrl);

bool _goesTo(RequestOptions options, String baseUrl) {
  try {
    return _hasSameOrigin(options.uri, baseUrl);
  } on FormatException {
    return false;
  }
}

bool _hasSameOrigin(Uri uri, String baseUrl) {
  final base = Uri.parse(baseUrl);
  return uri.scheme == base.scheme && uri.host == base.host && uri.port == base.port;
}
