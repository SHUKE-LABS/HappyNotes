import 'package:dio/dio.dart';
import '../entities/user.dart';
import '../dio_client.dart';
import '../exceptions/api_exception.dart';

/// The body of [AccountApi.setPassword].
///
/// A class, not a map: the debug request log prints the body with [toString],
/// which must not show the password or the token.
class _SetPasswordRequest {
  final String _newPassword;
  final String _idToken;

  const _SetPasswordRequest(this._newPassword, this._idToken);

  Map<String, dynamic> toJson() =>
      {'newPassword': _newPassword, 'idToken': _idToken};
}

class AccountApi {
  final Dio? _injectedDio;

  AccountApi({Dio? dio}) : _injectedDio = dio;

  Dio get _dio => _injectedDio ?? DioClient.getInstance();

  Future<Response> login(Map<String, dynamic> params) async {
    final options = Options(
      headers: {'AllowAnonymous': true},
    );
    return await _dio.post('/account/login', data: params, options: options);
  }

  Future<Response> register(Map<String, dynamic> params) async {
    final options = Options(
      headers: {'AllowAnonymous': true},
    );
    return await _dio.post('/account/register', data: params, options: options);
  }

  Future<Response> googleLogin(String idToken) async {
    final options = Options(
      headers: {'AllowAnonymous': true},
    );
    return await _dio.post('/account/googleLogin',
        data: {'idToken': idToken}, options: options);
  }

  Future<Response> appleLogin({
    required String identityToken,
    required String authorizationCode,
  }) async {
    final options = Options(
      headers: {'AllowAnonymous': true},
    );
    return await _dio.post(
      '/Account/AppleLogin',
      data: {
        'idToken': identityToken,
        'authorizationCode': authorizationCode,
      },
      options: options,
    );
  }

  Future<Response> deleteAccount({String? password}) async {
    if (password == null) {
      return await _dio.delete('/Account/DeleteAccount');
    }

    return await _dio.delete(
      '/Account/DeleteAccount',
      data: {'password': password},
    );
  }

  Future<Response> refreshToken() async {
    return await _dio.post('/account/refreshToken', data: {});
  }

  Future<User> getMyInformation() async {
    final response = await _dio.get('/account/myInformation');
    // Assuming the API returns { "data": { ...user fields... }, ... }
    if (response.data != null && response.data['data'] != null) {
      return User.fromJson(response.data['data']);
    } else {
      // Consider throwing a more specific exception based on API response
      throw Exception('Failed to load user information');
    }
  }

  /// Changes the password and ends the user's other sessions. Returns the new
  /// token for this device, or null when the API is too old to end sessions.
  ///
  /// Throws [ApiException] when the API rejects the change, which it reports
  /// as HTTP 200 with `successful: false`.
  Future<String?> changePassword(
      String currentPassword, String newPassword) async {
    final response = await _dio.post('/account/changePassword', data: {
      'CurrentPassword': currentPassword,
      'NewPassword': newPassword,
      'EndOtherSessions': true,
    });
    _throwUnlessSuccessful(response.data);
    final data = response.data['data'];
    return data is Map ? data['token'] as String? : null;
  }

  /// Sets the first password of an account that has none, confirmed by a fresh
  /// Google or Apple [idToken] of that account. The session stays as it is.
  ///
  /// Throws [ApiException] when the API refuses, which it reports as HTTP 200
  /// with `successful: false`.
  Future<void> setPassword(String newPassword, String idToken) async {
    final response = await _dio.post('/Account/SetPassword',
        data: _SetPasswordRequest(newPassword, idToken));
    _throwUnlessSuccessful(response.data);
  }

  Future<void> sendVerificationEmail() async {
    final response = await _dio.post('/Account/SendVerificationEmail');
    _throwUnlessSuccessful(response.data);
  }

  /// Asks for a mail with a link that sets a new password. The API gives the
  /// same answer whether or not an account uses [email].
  Future<void> requestPasswordReset(String email) async {
    final options = Options(
      headers: {'AllowAnonymous': true},
    );
    final response = await _dio.post(
      '/Account/RequestPasswordReset',
      data: {'email': email},
      options: options,
    );
    _throwUnlessSuccessful(response.data);
  }

  void _throwUnlessSuccessful(dynamic result) {
    if (result is Map && result['successful'] == true) return;

    if (result is Map) {
      throw ApiException(Map<String, dynamic>.from(result));
    }

    throw ApiException(<String, dynamic>{});
  }
}
