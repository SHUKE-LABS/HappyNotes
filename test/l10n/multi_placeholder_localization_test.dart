import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/generated/app_localizations_en.dart';
import 'package:happy_notes/generated/app_localizations_zh.dart';

final RegExp _simplePlaceholder = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

List<String> _simplePlaceholders(String template) {
  final placeholders = <String>[];
  var index = 0;
  while (index < template.length) {
    if (template.codeUnitAt(index) != 0x7B) {
      index++;
      continue;
    }

    var depth = 1;
    var end = index + 1;
    while (end < template.length && depth > 0) {
      final codeUnit = template.codeUnitAt(end);
      if (codeUnit == 0x7B) {
        depth++;
      } else if (codeUnit == 0x7D) {
        depth--;
      }
      end++;
    }
    if (depth != 0) {
      throw FormatException('Unclosed placeholder in "$template"');
    }

    final content = template.substring(index + 1, end - 1).trim();
    if (_simplePlaceholder.hasMatch(content) &&
        !placeholders.contains(content)) {
      placeholders.add(content);
    }
    index = end;
  }
  return placeholders;
}

List<String> _metadataErrors(Map<String, dynamic> arb) {
  final errors = <String>[];
  for (final entry in arb.entries) {
    if (entry.key.startsWith('@') || entry.value is! String) {
      continue;
    }

    final placeholders = _simplePlaceholders(entry.value as String);
    if (placeholders.length < 2) {
      continue;
    }

    final metadata = arb['@${entry.key}'];
    final declared =
        metadata is Map<String, dynamic> ? metadata['placeholders'] : null;
    if (declared is! Map<String, dynamic>) {
      errors.add('${entry.key}: missing placeholders metadata');
      continue;
    }

    final declaredNames = declared.keys.toList(growable: false);
    if (!_sameNames(declaredNames, placeholders)) {
      errors.add('${entry.key}: expected $placeholders, got $declaredNames');
    }
  }
  return errors;
}

bool _sameNames(List<String> left, List<String> right) {
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}

Map<String, dynamic> _readArb(String path) {
  return jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
}

void main() {
  test('all multi-placeholder messages have ordered metadata', () {
    final errors = _metadataErrors(_readArb('lib/l10n/app_en.arb'));
    expect(errors, isEmpty, reason: errors.join('\n'));
  });

  test('the metadata check rejects a fixture without metadata', () {
    final errors = _metadataErrors(
      _readArb('test/fixtures/l10n/missing_placeholder_metadata.arb'),
    );
    expect(errors, hasLength(1));
    expect(errors,
        contains('messageWithTwoPlaceholders: missing placeholders metadata'));
  });

  test('all nine messages preserve placeholder order in both locales', () {
    final en = AppLocalizationsEn();
    final zh = AppLocalizationsZh();

    expect(en.noteIdTitle('ID', 'VIS', 'MD'), 'ID - VISMD');
    expect(zh.noteIdTitle('ID', 'VIS', 'MD'), 'ID - VISMD');

    expect(en.privateNoteOnDate('VIS', 'MD', 'DATE'), 'VIS noteMD on DATE');
    expect(zh.privateNoteOnDate('VIS', 'MD', 'DATE'), 'DATE VIS笔记MD');

    expect(en.privateNoteTitle('VIS', 'MD'), 'VIS noteMD');
    expect(zh.privateNoteTitle('VIS', 'MD'), 'VIS笔记MD');
    expect(en.privateNoteTitle(en.private, en.withMarkdown),
        'Private note with M↓');
    expect(zh.privateNoteTitle(zh.private, zh.withMarkdown), '私密笔记，使用 M↓');

    expect(en.failedToLoadAccounts('SERVICE', 'ERROR'),
        'Failed to load SERVICE accounts: ERROR');
    expect(
        zh.failedToLoadAccounts('SERVICE', 'ERROR'), '加载 SERVICE 账号失败：ERROR');

    expect(en.failedToLoadAccountsWithError('SERVICE', 'ERROR'),
        'Failed to load SERVICE accounts: ERROR');
    expect(zh.failedToLoadAccountsWithError('SERVICE', 'ERROR'),
        '加载 SERVICE 账号失败：ERROR');

    expect(en.errorLaunchingService('SERVICE', 'ERROR'),
        'Could not launch SERVICE: ERROR');
    expect(zh.errorLaunchingService('SERVICE', 'ERROR'), '无法打开 SERVICE：ERROR');

    expect(en.errorLaunchingWithError('SERVICE', 'ERROR'),
        'Could not launch SERVICE: ERROR');
    expect(
        zh.errorLaunchingWithError('SERVICE', 'ERROR'), '无法打开 SERVICE：ERROR');

    expect(en.publishedOn('DATE', 'TIME'), 'Published on DATE at TIME');
    expect(zh.publishedOn('DATE', 'TIME'), '发布于 DATE TIME');

    expect(en.pageOf('CURRENT', 'TOTAL'), 'CURRENT of TOTAL');
    expect(zh.pageOf('CURRENT', 'TOTAL'), '第 CURRENT 页，共 TOTAL 页');
  });
}
