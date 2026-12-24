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

    await cache.updateNote(
      userId: userId,
      note: _note(2, createdAt: 1700000010, content: 'edited'),
    );
    final afterUpdate = await cache.read(userId);
    expect(afterUpdate!.firstPage.first.content, 'edited');
    expect(afterUpdate.syncCursor, syncCursor);
    expect(afterUpdate.syncedAtMillis, syncedAtMillis);

    await cache.removeNote(userId: userId, pageSize: 10, noteId: 2);
    expect(
        (await cache.read(userId))!.firstPage.map((note) => note.id), <int>[1]);
  });

  test('keeps the sync metadata when a later page is written', () async {
    await cache.writePage(
      userId: userId,
      pageNumber: 1,
      pageSize: 1,
      totalNotes: 2,
      notes: [_note(2)],
      markSynced: true,
    );
    final initial = (await cache.read(userId))!;

    await cache.writePage(
      userId: userId,
      pageNumber: 2,
      pageSize: 1,
      totalNotes: 2,
      notes: [_note(1, createdAt: 1700000020)],
    );

    final afterSecondPage = (await cache.read(userId))!;
    expect(afterSecondPage.pages.keys, <int>[1, 2]);
    expect(afterSecondPage.syncCursor, initial.syncCursor);
    expect(afterSecondPage.syncedAtMillis, initial.syncedAtMillis);
  });

  group('saved page completeness', () {
    List<Note> notes(int newest, int count) => [
          for (var id = newest; id > newest - count; id--)
            _note(id, createdAt: 1700000000 + id),
        ];

    Future<List<int>> pagesAfterSaving(
        int totalNotes, Map<int, List<Note>> pages) async {
      final snapshot = HomeNotesCacheSnapshot(
        pageSize: 10,
        totalNotes: totalNotes,
        syncedAtMillis: 1,
        syncCursor: 1,
        pages: pages,
      );
      SharedPreferences.setMockInitialValues({
        HomeNotesCache.keyForUser(userId): jsonEncode(snapshot.toJson()),
      });
      return (await cache.read(userId))!.pages.keys.toList();
    }

    test('drops an incomplete page 2', () async {
      expect(await pagesAfterSaving(31, {1: notes(31, 10), 2: notes(21, 1)}),
          <int>[1]);
    });

    test('drops an incomplete page 3', () async {
      expect(
          await pagesAfterSaving(
              30, {1: notes(30, 10), 2: notes(20, 10), 3: notes(10, 9)}),
          <int>[1, 2]);
    });

    test('keeps a genuinely short last page', () async {
      expect(
          await pagesAfterSaving(
              25, {1: notes(25, 10), 2: notes(15, 10), 3: notes(5, 5)}),
          <int>[1, 2, 3]);
    });

    test('keeps an incomplete page 1 but nothing after it', () async {
      expect(await pagesAfterSaving(30, {1: notes(30, 9), 2: notes(20, 10)}),
          <int>[1]);
    });
  });

  group('repack', () {
    List<int> ids(List<Note>? page) => [for (final note in page!) note.id];

    test('orders equal timestamps by id, newest first', () {
      final result = HomeNotesCache.repack(
        pages: {
          1: [_note(5), _note(3)],
          2: [_note(2), _note(1)],
        },
        pageSize: 2,
        totalNotes: 4,
        added: _note(4),
      );

      expect(ids(result.pages[1]), <int>[5, 4]);
      expect(ids(result.pages[2]), <int>[3, 2]);
      expect(ids(result.pages[3]), <int>[1]);
      expect(result.totalNotes, 5);
    });

    test('does not place a back-dated note behind notes it cannot see', () {
      final result = HomeNotesCache.repack(
        pages: {
          1: [_note(9), _note(8), _note(7)],
        },
        pageSize: 4,
        totalNotes: 8,
        added: _note(10, createdAt: 1600000000),
      );

      expect(ids(result.pages[1]), <int>[9, 8, 7]);
      expect(result.totalNotes, 9);
    });

    test('never joins an incomplete page 1 to page 2', () {
      final result = HomeNotesCache.repack(
        pages: {
          1: [_note(9)],
          2: [_note(7), _note(6)],
        },
        pageSize: 2,
        totalNotes: 6,
        added: _note(10),
      );

      expect(result.pages.keys, <int>[1]);
      expect(ids(result.pages[1]), <int>[10, 9]);
    });

    test('lowers the total when the deleted note is not cached', () {
      final result = HomeNotesCache.repack(
        pages: {
          1: [_note(9), _note(8)],
        },
        pageSize: 2,
        totalNotes: 6,
        removedId: 1,
      );

      expect(ids(result.pages[1]), <int>[9, 8]);
      expect(result.totalNotes, 5);
    });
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
