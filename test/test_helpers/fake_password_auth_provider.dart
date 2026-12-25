import 'package:flutter/foundation.dart';
import 'package:happy_notes/apis/account_api.dart';
import 'package:happy_notes/providers/auth_provider.dart';

/// An AuthProvider that only changes the password, straight through
/// [AccountApi].
class FakePasswordAuthProvider extends ChangeNotifier implements AuthProvider {
  FakePasswordAuthProvider(this._accountApi);

  final AccountApi _accountApi;

  @override
  Future<void> changePassword(String currentPassword, String newPassword) =>
      _accountApi.changePassword(currentPassword, newPassword);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
