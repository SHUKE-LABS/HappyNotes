import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../entities/note.dart';

/// The persisted snapshot used to render the authenticated user's home page.
class HomeNotesCacheSnapshot {
  final int pageSize;
  final int totalNotes;
  final int syncedAtMillis;
  final int? syncCursor;
  final Map<int, List<Note>> pages;

  HomeNotesCacheSnapshot({
    required this.pageSize,
    required this.totalNotes,
    required this.syncedAtMillis,
    required this.syncCursor,
    required Map<int, List<Note>> pages,
  }) : pages = {
          for (final entry in pages.entries)
            entry.key: List<Note>.unmodifiable(entry.value),
        };

  List<Note> get firstPage => pages[1] ?? const <Note>[];

  Map<String, dynamic> toJson() {
    return {
      'version': 1,
      'pageSize': pageSize,
      'totalNotes': totalNotes,
      'syncedAtMillis': syncedAtMillis,
      'syncCursor': syncCursor,
      'pages': {
        for (final entry in pages.entries)
          entry.key.toString():
              entry.value.map((note) => note.toCacheJson()).toList(),
      },
    };
  }

  factory HomeNotesCacheSnapshot.fromJson(Map<String, dynamic> json) {
    final rawPages = json['pages'];
    if (rawPages is! Map) {
      throw const FormatException('Home notes cache pages are missing');
    }

    final pages = <int, List<Note>>{};
    for (final entry in rawPages.entries) {
      final pageNumber = int.tryParse(entry.key.toString());
      final rawNotes = entry.value;
      if (pageNumber == null ||
          pageNumber < 1 ||
          pageNumber > 3 ||
          rawNotes is! List) {
        continue;
      }

      pages[pageNumber] = rawNotes
          .whereType<Map>()
          .map((note) => Note.fromJson(Map<String, dynamic>.from(note)))
          .toList();
    }

    final pageSize = json['pageSize'];
    final totalNotes = json['totalNotes'];
    final syncedAtMillis = json['syncedAtMillis'];
    final syncCursor = json['syncCursor'];
    if (pageSize is! int ||
        pageSize <= 0 ||
        totalNotes is! int ||
        totalNotes < 0 ||
        syncedAtMillis is! int ||
        (syncCursor != null && syncCursor is! int)) {
      throw const FormatException('Home notes cache metadata is invalid');
    }

    return HomeNotesCacheSnapshot(
      pageSize: pageSize,
      totalNotes: totalNotes,
      syncedAtMillis: syncedAtMillis,
      syncCursor: syncCursor as int?,
      pages: pages,
    );
  }

  HomeNotesCacheSnapshot copyWith({
    int? pageSize,
    int? totalNotes,
    int? syncedAtMillis,
    int? syncCursor,
    Map<int, List<Note>>? pages,
  }) {
    return HomeNotesCacheSnapshot(
      pageSize: pageSize ?? this.pageSize,
      totalNotes: totalNotes ?? this.totalNotes,
      syncedAtMillis: syncedAtMillis ?? this.syncedAtMillis,
      syncCursor: syncCursor ?? this.syncCursor,
      pages: pages ?? this.pages,
    );
  }
}

/// Small, user-scoped persistence layer for the home note pages.
class HomeNotesCache {
  static const int maxPages = 3;
  static const int maxBytes = 1024 * 1024;
  static const String _keyPrefix = 'homeNotesCache:';

  final Future<SharedPreferences> Function() _preferencesLoader;

  HomeNotesCache({Future<SharedPreferences> Function()? preferencesLoader})
      : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static String keyForUser(int userId) => '$_keyPrefix$userId';

  Future<HomeNotesCacheSnapshot?> read(
    int userId, {
    int? expectedPageSize,
  }) async {
    try {
      final prefs = await _preferencesLoader();
      final raw = prefs.getString(keyForUser(userId));
      if (raw == null || raw.isEmpty) return null;

      final snapshot = HomeNotesCacheSnapshot.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
      if (expectedPageSize != null && snapshot.pageSize != expectedPageSize) {
        await prefs.remove(keyForUser(userId));
        return null;
      }
      return snapshot;
    } catch (_) {
      // A malformed/unavailable local store must not block the network path.
      return null;
    }
  }

  Future<void> writePage({
    required int userId,
    required int pageNumber,
    required int pageSize,
    required int totalNotes,
    required List<Note> notes,
    bool resetFollowingPages = false,
    bool markSynced = false,
    int? syncCursor,
  }) async {
    if (pageNumber < 1 || pageNumber > maxPages || pageSize <= 0) return;
    if (pageNumber == 1 && notes.isEmpty && totalNotes <= 0) {
      await clear(userId);
      return;
    }

    final existing = await read(userId);
    final reusable =
        existing != null && existing.pageSize == pageSize ? existing : null;
    final isFullSync = markSynced && pageNumber == 1;
    final pages = <int, List<Note>>{};
    if (reusable != null) {
      pages.addAll(reusable.pages
          .map((key, value) => MapEntry(key, List<Note>.from(value))));
    }
    if (resetFollowingPages && pageNumber == 1) {
      pages.removeWhere((key, _) => key > 1);
    }
    pages[pageNumber] = List<Note>.from(notes);

    final snapshot = HomeNotesCacheSnapshot(
      pageSize: pageSize,
      totalNotes: totalNotes < 0 ? 0 : totalNotes,
      syncedAtMillis: isFullSync
          ? DateTime.now().millisecondsSinceEpoch
          : reusable?.syncedAtMillis ?? DateTime.now().millisecondsSinceEpoch,
      syncCursor: isFullSync
          ? syncCursor ?? _latestServerTimestamp(notes)
          : reusable?.syncCursor,
      pages: pages,
    );
    await _write(userId, snapshot);
  }

  Future<void> addNote({
    required int userId,
    required int pageSize,
    required Note note,
  }) async {
    final existing = await read(userId, expectedPageSize: pageSize);
    if (existing == null) return;
    final allNotes = _flatten(existing.pages);
    allNotes.removeWhere((item) => item.id == note.id);
    allNotes.add(note);
    _sortNotes(allNotes);

    final snapshot = _buildPackedSnapshot(
      existing: existing,
      pageSize: pageSize,
      totalNotes: existing.totalNotes + 1,
      notes: allNotes,
    );
    await _write(userId, snapshot);
  }

  Future<void> updateNote({
    required int userId,
    required Note note,
  }) async {
    final existing = await read(userId);
    if (existing == null) return;

    final pages = <int, List<Note>>{};
    var found = false;
    for (final entry in existing.pages.entries) {
      final page = entry.value.map((item) {
        if (item.id != note.id) return item;
        found = true;
        return note;
      }).toList();
      pages[entry.key] = page;
    }
    if (!found) return;

    await _write(
      userId,
      existing.copyWith(
        pages: pages,
      ),
    );
  }

  /// Advance the changed-since cursor without replacing any cached pages.
  Future<void> advanceSyncCursor({
    required int userId,
    required int syncCursor,
  }) async {
    final existing = await read(userId);
    if (existing == null) return;

    final currentCursor = existing.syncCursor;
    final nextCursor = currentCursor == null || syncCursor > currentCursor
        ? syncCursor
        : currentCursor;
    if (nextCursor == currentCursor) return;

    await _write(
      userId,
      existing.copyWith(syncCursor: nextCursor),
    );
  }

  Future<void> removeNote({
    required int userId,
    required int pageSize,
    required int noteId,
  }) async {
    final existing = await read(userId, expectedPageSize: pageSize);
    if (existing == null) return;

    final allNotes = _flatten(existing.pages);
    final oldLength = allNotes.length;
    allNotes.removeWhere((note) => note.id == noteId);
    if (allNotes.length == oldLength) return;

    if (allNotes.isEmpty) {
      await clear(userId);
      return;
    }

    final snapshot = _buildPackedSnapshot(
      existing: existing,
      pageSize: pageSize,
      totalNotes: existing.totalNotes > 0 ? existing.totalNotes - 1 : 0,
      notes: allNotes,
    );
    await _write(userId, snapshot);
  }

  Future<void> clear(int userId) async {
    try {
      final prefs = await _preferencesLoader();
      await prefs.remove(keyForUser(userId));
    } catch (_) {
      // Storage cleanup is best effort; the auth state is still cleared.
    }
  }

  HomeNotesCacheSnapshot _buildPackedSnapshot({
    required HomeNotesCacheSnapshot existing,
    required int pageSize,
    required int totalNotes,
    required List<Note> notes,
  }) {
    final pages = <int, List<Note>>{};
    for (var offset = 0, page = 1;
        offset < notes.length && page <= maxPages;
        offset += pageSize, page++) {
      final end = (offset + pageSize).clamp(0, notes.length);
      pages[page] = notes.sublist(offset, end);
    }
    return HomeNotesCacheSnapshot(
      pageSize: pageSize,
      totalNotes: totalNotes,
      syncedAtMillis: existing.syncedAtMillis,
      syncCursor: existing.syncCursor,
      pages: pages,
    );
  }

  int? _latestServerTimestamp(Iterable<Note> notes) {
    int? latest;
    for (final note in notes) {
      final timestamp = note.latestServerTimestamp;
      if (latest == null || timestamp > latest) latest = timestamp;
    }
    return latest;
  }

  List<Note> _flatten(Map<int, List<Note>>? pages) {
    if (pages == null) return <Note>[];
    final pageNumbers = pages.keys.toList()..sort();
    return [for (final page in pageNumbers) ...pages[page]!];
  }

  void _sortNotes(List<Note> notes) {
    notes.sort((a, b) {
      final created = b.createdAt.compareTo(a.createdAt);
      return created != 0 ? created : b.id.compareTo(a.id);
    });
  }

  Future<void> _write(int userId, HomeNotesCacheSnapshot snapshot) async {
    final pages = <int, List<Note>>{
      for (final entry in snapshot.pages.entries)
        if (entry.key >= 1 && entry.key <= maxPages)
          entry.key: List<Note>.from(entry.value),
    };
    var candidate = snapshot.copyWith(pages: pages);

    while (_encodedBytes(candidate) > maxBytes && candidate.pages.length > 1) {
      final lastPage = candidate.pages.keys.reduce((a, b) => a > b ? a : b);
      final remaining = <int, List<Note>>{...candidate.pages}..remove(lastPage);
      candidate = candidate.copyWith(pages: remaining);
    }

    try {
      final prefs = await _preferencesLoader();
      if (_encodedBytes(candidate) > maxBytes) {
        // Never retain an older, now-invalid snapshot when page 1 alone is too large.
        await prefs.remove(keyForUser(userId));
        return;
      }
      await prefs.setString(keyForUser(userId), jsonEncode(candidate.toJson()));
    } catch (_) {
      // Local persistence is an enhancement; callers retain the in-memory state.
    }
  }

  int _encodedBytes(HomeNotesCacheSnapshot snapshot) {
    return utf8.encode(jsonEncode(snapshot.toJson())).length;
  }
}
