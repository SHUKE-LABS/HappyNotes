import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Set<String> _messageKeys(String path) {
  final messages =
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  return messages.keys.where((key) => !key.startsWith('@')).toSet();
}

void main() {
  test('English and Chinese ARB files have the same message keys', () {
    final english = _messageKeys('lib/l10n/app_en.arb');
    final chinese = _messageKeys('lib/l10n/app_zh.arb');

    expect(english.difference(chinese), isEmpty);
    expect(chinese.difference(english), isEmpty);
  });
}
