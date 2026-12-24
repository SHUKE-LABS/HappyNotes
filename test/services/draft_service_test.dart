import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/services/draft_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _storedDraft(String content) => jsonEncode(<String, Object>{
      'content': content,
      'isPrivate': true,
      'isMarkdown': false,
      'savedAt': DateTime(2026, 12, 1).toIso8601String(),
    });

void main() {
  late DraftService service;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    service = DraftService();
    UserSession().id = 1;
  });

  tearDown(() {
    service.dispose();
    UserSession().id = null;
  });

  Future<void> save(String content) => service.saveDraft(
        content: content,
        isPrivate: true,
        isMarkdown: false,
      );

  Future<String?> loadAs(int userId) async {
    UserSession().id = userId;
    return (await service.loadDraft())?.content;
  }

  Future<Set<String>> storedKeys() async =>
      (await SharedPreferences.getInstance()).getKeys();

  group('per-user drafts', () {
    test('returns a draft to its author only', () async {
      await save('from user 1');

      expect(await loadAs(2), isNull);
      expect(await loadAs(1), 'from user 1');
    });

    test('saving and clearing as user 2 keep the draft of user 1', () async {
      await save('from user 1');

      UserSession().id = 2;
      await save('from user 2');
      expect(await loadAs(1), 'from user 1');
      expect(await loadAs(2), 'from user 2');

      await service.clearDraft();
      expect(await loadAs(2), isNull);
      expect(await loadAs(1), 'from user 1');
    });

    test('a pending save reaches its author after an account switch', () async {
      final Future<void> pendingSave = save('from user 1');
      UserSession().id = 2;
      await Future.wait(<Future<void>>[
        pendingSave,
        save('from user 2'),
        service.clearDraft(),
      ]);

      expect(await loadAs(2), isNull);
      expect(await loadAs(1), 'from user 1');
    });

    test('clearing drops a pending save of the same user', () async {
      final Future<void> pendingSave = save('from user 1');
      await Future.wait(<Future<void>>[pendingSave, service.clearDraft()]);

      expect(await loadAs(1), isNull);
    });

    test('a corrupt draft is removed for the user who loaded it', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'happy_notes_draft_1': 'not json',
        'happy_notes_draft_2': _storedDraft('from user 2'),
      });

      final Future<Draft?> pendingLoad = service.loadDraft();
      UserSession().id = 2;

      expect(await pendingLoad, isNull);
      expect(await storedKeys(), <String>{'happy_notes_draft_2'});
    });
  });

  group('draft under the old key', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'happy_notes_draft': _storedDraft('old draft'),
      });
    });

    test('moves to the first user who loads drafts', () async {
      expect(await loadAs(1), 'old draft');
      expect(await storedKeys(), <String>{'happy_notes_draft_1'});

      expect(await loadAs(2), isNull);
      expect(await loadAs(1), 'old draft');
    });

    test('moves to the user who started loading, not the next one', () async {
      final Future<Draft?> pendingLoad = service.loadDraft();
      UserSession().id = 2;

      expect((await pendingLoad)?.content, 'old draft');
      expect(await storedKeys(), <String>{'happy_notes_draft_1'});
    });

    test('is left for a user who has no draft of their own', () async {
      await save('from user 1');

      expect(await loadAs(1), 'from user 1');
      expect(await loadAs(2), 'old draft');
      expect(await storedKeys(),
          <String>{'happy_notes_draft_1', 'happy_notes_draft_2'});
    });
  });

  test('without a user, nothing is read, written or removed', () async {
    final Map<String, Object> stored = <String, Object>{
      'happy_notes_draft': _storedDraft('old draft'),
      'happy_notes_draft_1': _storedDraft('from user 1'),
    };
    SharedPreferences.setMockInitialValues(stored);
    UserSession().id = null;

    expect(await service.loadDraft(), isNull);
    await save('from nobody');
    await service.clearDraft();

    final prefs = await SharedPreferences.getInstance();
    expect(<String, Object?>{
      for (final key in prefs.getKeys()) key: prefs.get(key),
    }, stored);
  });
}
