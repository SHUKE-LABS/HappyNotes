import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/user.dart';

Map<String, dynamic> _userJson({Object? emailVerified}) {
  return {
    'username': 'shuke',
    'email': 'shuke@example.com',
    if (emailVerified != null) 'emailVerified': emailVerified,
    'gravatar': '',
    'createdAt': 0,
  };
}

void main() {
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
}
