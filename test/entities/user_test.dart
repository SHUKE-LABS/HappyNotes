import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/user.dart';

Map<String, dynamic> _userJson({
  Object? emailVerified,
  Object? hasPassword,
}) {
  return {
    'username': 'shuke',
    'email': 'shuke@example.com',
    if (emailVerified != null) 'emailVerified': emailVerified,
    if (hasPassword != null) 'hasPassword': hasPassword,
    'gravatar': '',
    'createdAt': 0,
  };
}

void main() {
  test('ignores the legacy gravatar field in account responses', () {
    final user = User.fromJson(_userJson());

    expect(user.username, 'shuke');
    expect(user.toJson().containsKey('gravatar'), isFalse);
  });

  test('parses email verification flags from the account API', () {
    expect(
      User.fromJson(_userJson(emailVerified: 0)).emailVerified,
      isFalse,
    );
    expect(
      User.fromJson(_userJson(emailVerified: 1)).emailVerified,
      isTrue,
    );
  });

  test('treats missing email verification flags as verified', () {
    expect(User.fromJson(_userJson()).emailVerified, isTrue);
  });

  test('parses the account password flag', () {
    expect(
      User.fromJson(_userJson(hasPassword: true)).hasPassword,
      isTrue,
    );
    expect(
      User.fromJson(_userJson(hasPassword: false)).hasPassword,
      isFalse,
    );
  });

  test('fails closed when the account password flag is missing', () {
    expect(User.fromJson(_userJson()).hasPassword, isTrue);
    expect(
      User.fromJson(_userJson(hasPassword: null)).hasPassword,
      isTrue,
    );
  });
}
