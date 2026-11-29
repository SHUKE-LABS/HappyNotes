import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/services/home_notes_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

Note _note(int id, {int createdAt = 1700000000, String content = 'note'}) {
  return Note(
    id: id,
    userId: 7,
    content: content,
    isPrivate: false,
    isLong: false,
    isMarkdown: false,
    createdAt: createdAt,
    updatedAt: null,
    deletedAt: null,
    tags: const [],
  );
}

void main() {
  const userId = 7;
  late HomeNotesCache cache;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cache = HomeNotesCache();
  });

  test('round-trips user-scoped pages and metadata', () async {
    await cache.writePage(
      userId: userId,
      pageNumber: 1,
      pageSize: 2,
      totalNotes: 4,
      notes: [_note(1), _note(2, createdAt: 1699999990)],
      markSynced: true,
    );
    await cache.writePage(
      userId: userId,
      pageNumber: 2,
      pageSize: 2,
      totalNotes: 4,
      notes: [_note(3), _note(4)],
    );

    final snapshot = await cache.read(userId, expectedPageSize: 2);

    expect(snapshot, isNotNull);
    expect(snapshot!.pages.keys, containsAll(<int>[1, 2]));
    expect(snapshot.totalNotes, 4);
    expect(snapshot.syncCursor, 1700000000);
    expect(snapshot.firstPage.map((note) => note.id), <int>[1, 2]);
  });

  test('invalidates a snapshot when the page size changes', () async {
    await cache.writePage(
      userId: userId,
      pageNumber: 1,
      pageSize: 10,
      totalNotes: 1,
      notes: [_note(1)],
    );

    expect(await cache.read(userId, expectedPageSize: 20), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(HomeNotesCache.keyForUser(userId)), isNull);
  });

  test('keeps at most three pages and one megabyte', () async {
    final largeContent = List.filled(400000, 'x').join();
    for (var page = 1; page <= 5; page++) {
      await cache.writePage(
        userId: userId,
        pageNumber: page,
        pageSize: 1,
        totalNotes: 5,
        notes: [_note(page, content: largeContent)],
        markSynced: page == 1,
      );
    }

    final snapshot = await cache.read(userId);
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(HomeNotesCache.keyForUser(userId));

    expect(snapshot, isNotNull);
    expect(snapshot!.pages.length, lessThanOrEqualTo(HomeNotesCache.maxPages));
    expect(raw, isNotNull);
    expect(
        utf8.encode(raw!).length, lessThanOrEqualTo(HomeNotesCache.maxBytes));
  });

  test('does not mix users and clears only the requested key', () async {
    await cache.writePage(
      userId: 7,
      pageNumber: 1,
      pageSize: 10,
      totalNotes: 1,
      notes: [_note(1)],
    );
    await cache.writePage(
      userId: 8,
      pageNumber: 1,
      pageSize: 10,
      totalNotes: 1,
      notes: [_note(2)],
    );

    await cache.clear(7);

    expect(await cache.read(7), isNull);
    expect((await cache.read(8))!.firstPage.single.id, 2);
  });

  test('updates the persisted snapshot after add, edit, and delete', () async {
    await cache.writePage(
      userId: userId,
      pageNumber: 1,
      pageSize: 10,
      totalNotes: 1,
      notes: [_note(1)],
      markSynced: true,
    );
    final initial = await cache.read(userId);
    final syncCursor = initial!.syncCursor;
    final syncedAtMillis = initial.syncedAtMillis;

    await cache.addNote(
      userId: userId,
      pageSize: 10,
      note: _note(2, createdAt: 1700000010, content: 'added'),
    );
    final afterAdd = await cache.read(userId);
    expect(afterAdd!.firstPage.map((note) => note.id), <int>[2, 1]);
    expect(afterAdd.syncCursor, syncCursor);
    expect(afterAdd.syncedAtMillis, syncedAtMillis);

    await cache.writePage(
      userId: userId,
      pageNumber: 2,
      pageSize: 10,
      totalNotes: 2,
      notes: [_note(3, createdAt: 1700000020)],
    );
    final afterSecondPage = await cache.read(userId);
    expect(afterSecondPage!.syncCursor, syncCursor);
    expect(afterSecondPage.syncedAtMillis, syncedAtMillis);

    await cache.updateNote(
      userId: userId,
      note: _note(2, createdAt: 1700000010, content: 'edited'),
    );
    final afterUpdate = await cache.read(userId);
    expect(afterUpdate!.firstPage.first.content, 'edited');
    expect(afterUpdate.syncCursor, syncCursor);
    expect(afterUpdate.syncedAtMillis, syncedAtMillis);

    await cache.removeNote(userId: userId, pageSize: 10, noteId: 2);
    expect((await cache.read(userId))!.firstPage.map((note) => note.id),
        <int>[1, 3]);
  });

  test('advances the cursor without replacing pages or lowering it', () async {
    await cache.writePage(
      userId: userId,
      pageNumber: 1,
      pageSize: 2,
      totalNotes: 3,
      notes: [_note(1), _note(2, createdAt: 1699999990)],
      markSynced: true,
    );
    await cache.writePage(
      userId: userId,
      pageNumber: 2,
      pageSize: 2,
      totalNotes: 3,
      notes: [_note(3, createdAt: 1699999980)],
    );

    await cache.advanceSyncCursor(userId: userId, syncCursor: 1700000010);
    final advanced = await cache.read(userId);
    expect(advanced!.syncCursor, 1700000010);
    expect(advanced.pages.keys, containsAll(<int>[1, 2]));

    await cache.advanceSyncCursor(userId: userId, syncCursor: 1700000001);
    final unchanged = await cache.read(userId);
    expect(unchanged!.syncCursor, 1700000010);
    expect(unchanged.pages.keys, containsAll(<int>[1, 2]));
  });

  test('does not create a snapshot when adding without an existing cache',
      () async {
    await cache.addNote(
      userId: userId,
      pageSize: 10,
      note: _note(1, createdAt: 1700000010),
    );

    expect(await cache.read(userId), isNull);
  });
}
