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
    expect(snapshot.newestServerTimestamp, 1700000000);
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
    );

    await cache.addNote(
      userId: userId,
      pageSize: 10,
      note: _note(2, createdAt: 1700000010, content: 'added'),
    );
    expect((await cache.read(userId))!.firstPage.map((note) => note.id),
        <int>[2, 1]);

    await cache.updateNote(
      userId: userId,
      note: _note(2, createdAt: 1700000010, content: 'edited'),
    );
    expect((await cache.read(userId))!.firstPage.first.content, 'edited');

    await cache.removeNote(userId: userId, pageSize: 10, noteId: 2);
    expect(
        (await cache.read(userId))!.firstPage.map((note) => note.id), <int>[1]);
  });
}
