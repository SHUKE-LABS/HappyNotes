import 'package:dio/dio.dart';
import '../dependency_injection.dart';
import '../services/account_service.dart';
import 'happy_notes_origin.dart';

class AuthInterceptor extends Interceptor {
  static const String _bearerPrefix = 'Bearer ';

  final accountService = locator<AccountService>();
  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // Only HappyNotes requests that need a sign-in get the token. It must not
    // reach another server, such as a Mastodon instance.
    if (options.headers.containsKey('AllowAnonymous') || !isHappyNotesRequest(options)) {
      return handler.next(options);
    }

    final token = await accountService.getToken();
    if (token != null) {
      options.headers['Authorization'] = '$_bearerPrefix$token';
    }
    return handler.next(options);
  }

  /// Reports a token that the API rejects. The error still reaches the caller.
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final options = err.requestOptions;
    if (err.response?.statusCode == 401 &&
        !options.headers.containsKey('AllowAnonymous') &&
        isHappyNotesApiRequest(options)) {
      final authorization = options.headers['Authorization'];
      if (authorization is String && authorization.startsWith(_bearerPrefix)) {
        accountService.reportRejectedToken(authorization.substring(_bearerPrefix.length));
      }
    }
    handler.next(err);
  }
}
