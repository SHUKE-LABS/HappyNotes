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

  group('unsaved edits', () {
    Future<void> saveEdit(String content, {int userId = 1, int noteId = 42}) =>
        service.saveEditDraft(
          userId: userId,
          noteId: noteId,
          content: content,
          isPrivate: true,
          isMarkdown: false,
          baseVersion: 100,
        );

    Future<String?> loadEdit({int userId = 1, int noteId = 42}) async =>
        (await service.loadEditDraft(userId: userId, noteId: noteId))?.content;

    test('keep every stored value', () async {
      await saveEdit('edit');

      final edit = await service.loadEditDraft(userId: 1, noteId: 42);
      expect(edit?.content, 'edit');
      expect(edit?.isPrivate, isTrue);
      expect(edit?.isMarkdown, isFalse);
      expect(edit?.baseVersion, 100);
      expect(DateTime.now().difference(edit!.savedAt).inMinutes, 0);
    });

    test('are kept apart by user, by note and from the new-note draft',
        () async {
      await save('new note');
      await saveEdit('user 1, note 42');
      await saveEdit('user 1, note 43', noteId: 43);
      await saveEdit('user 2, note 42', userId: 2);

      await service.clearEditDraft(userId: 1, noteId: 42);

      expect(await loadEdit(), isNull);
      expect(await loadEdit(noteId: 43), 'user 1, note 43');
      expect(await loadEdit(userId: 2), 'user 2, note 42');
      expect(await loadAs(1), 'new note');
    });

    test('only the latest pending save of a note is written', () async {
      await Future.wait(<Future<void>>[
        saveEdit('older'),
        saveEdit('other note', noteId: 43),
        saveEdit('newer'),
      ]);

      expect(await loadEdit(), 'newer');
      expect(await loadEdit(noteId: 43), 'other note');
    });

    test('clearing drops a pending save', () async {
      await Future.wait(<Future<void>>[
        saveEdit('edit'),
        service.clearEditDraft(userId: 1, noteId: 42),
      ]);

      expect(await storedKeys(), isEmpty);
    });

    test('an unreadable entry is removed', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'happy_notes_edit_draft_1_42': 'not json',
        // Readable as a draft, but without the version.
        'happy_notes_edit_draft_1_43': _storedDraft('no version'),
      });

      expect(await loadEdit(), isNull);
      expect(await loadEdit(noteId: 43), isNull);
      expect(await storedKeys(), isEmpty);
    });

    test('do not tell listeners, which would reset the new-note page',
        () async {
      int calls = 0;
      service.addListener(() => calls++);

      await saveEdit('edit');
      await loadEdit();
      await service.clearEditDraft(userId: 1, noteId: 42);

      expect(calls, 0);
    });

    test('clearing all drafts removes only those of that user', () async {
      await save('new note');
      await saveEdit('edit of 42');
      await saveEdit('edit of 43', noteId: 43);
      await saveEdit('from user 2', userId: 2);
      await saveEdit('from user 11', userId: 11);
      final Future<void> pendingSave = saveEdit('pending', noteId: 44);

      await Future.wait(<Future<void>>[pendingSave, service.clearAllDrafts(1)]);

      expect(await storedKeys(), <String>{
        'happy_notes_edit_draft_2_42',
        'happy_notes_edit_draft_11_42',
      });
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
