import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/entities/user_settings.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/services/home_notes_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notes_provider_test.mocks.dart';
import '../test_helpers/seq_logger_setup.dart';

Note _note(int id,
    {int createdAt = 1700000000,
    String content = 'note',
    int? updatedAt,
    int? deletedAt}) {
  return Note(
    id: id,
    userId: 7,
    content: content,
    isPrivate: false,
    isLong: false,
    isMarkdown: false,
    createdAt: createdAt,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    tags: const [],
  );
}

void main() {
  late MockNotesService notesService;
  late HomeNotesCache cache;
  late NotesProvider provider;

  setUp(() {
    setupSeqLoggerForTesting();
    SharedPreferences.setMockInitialValues({});
    AppConfig.setConfigValue(AppConstants.pageSize, '10');
    UserSession().id = 7;
    UserSession().userSettings = [
      UserSettings(
        id: 1,
        userId: 7,
        settingName: AppConstants.pageSize,
        settingValue: '10',
      ),
    ];
    notesService = MockNotesService();
    cache = HomeNotesCache();
    provider = NotesProvider(notesService, cache);
  });

  tearDown(() {
    UserSession().id = null;
    UserSession().userSettings = null;
    AppConfig.clearConfigOverrides();
  });

  Future<void> seedWarmCache(Note note) async {
    await cache.writePage(
      userId: 7,
      pageNumber: 1,
      pageSize: 10,
      totalNotes: 1,
      notes: [note],
      markSynced: true,
    );
  }

  test('hydrates warm cache and probes once without a full list request',
      () async {
    final cachedNote = _note(1);
    await seedWarmCache(cachedNote);
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([], 0));

    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(provider.notes.single.id, cachedNote.id);
    expect(provider.lastSyncedAt, isNotNull);
    expect(provider.hasRemoteChanges, isFalse);
    verify(notesService.myChangedSince(1700000001, 20, 1)).called(1);
    verifyNever(notesService.myLatest(any, any));
  });

  test('automatically refreshes a remote change exactly once', () async {
    await seedWarmCache(_note(1));
    final refreshedNote = _note(2, createdAt: 1700000010, content: 'new');
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([refreshedNote], 1));
    when(notesService.myChangedSince(1700000001, 60, 1))
        .thenAnswer((_) async => NotesResult([refreshedNote], 1));
    when(notesService.myLatest(10, 1))
        .thenAnswer((_) async => NotesResult([refreshedNote], 1));

    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(provider.hasRemoteChanges, isFalse);
    expect(provider.shouldShowRemoteChangeNotice, isFalse);
    expect(provider.notes.single.content, 'new');
    verify(notesService.myLatest(10, 1)).called(1);
  });

  test('advances the cursor past a remote deletion during refresh', () async {
    await seedWarmCache(_note(1));
    final deletedNote = _note(
      1,
      createdAt: 1700000000,
      deletedAt: 1700000010,
    );
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([deletedNote], 1));
    when(notesService.myChangedSince(1700000001, 60, 1))
        .thenAnswer((_) async => NotesResult([deletedNote], 1));
    when(notesService.myLatest(10, 1))
        .thenAnswer((_) async => NotesResult([_note(1)], 1));

    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect((await cache.read(7))!.syncCursor, 1700000010);
    expect(provider.hasRemoteChanges, isFalse);

    final reloadedProvider = NotesProvider(notesService, cache);
    when(notesService.myChangedSince(1700000011, 20, 1))
        .thenAnswer((_) async => NotesResult([], 0));
    await reloadedProvider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(reloadedProvider.hasRemoteChanges, isFalse);
    verify(notesService.myChangedSince(1700000011, 20, 1)).called(1);
  });

  test('keeps the cursor behind a change arriving during full refresh',
      () async {
    await seedWarmCache(_note(1));
    final lateNote = _note(2, createdAt: 1700000010, content: 'late');
    var lateChangeVisible = false;

    when(notesService.myChangedSince(1700000001, 20, 1)).thenAnswer((_) async =>
        lateChangeVisible ? NotesResult([lateNote], 1) : NotesResult([], 0));
    when(notesService.myChangedSince(1700000011, 20, 1))
        .thenAnswer((_) async => NotesResult([], 0));
    when(notesService.myChangedSince(1700000001, 60, 1)).thenAnswer((_) async =>
        lateChangeVisible ? NotesResult([lateNote], 1) : NotesResult([], 0));
    when(notesService.myLatest(10, 1)).thenAnswer((_) async {
      // Simulate a note committed after the prefetch but before page 1 returns.
      lateChangeVisible = true;
      return NotesResult([_note(1)], 1);
    });

    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await provider.refreshFromServer();

    final snapshot = await cache.read(7);
    expect(snapshot!.syncCursor, lessThan(lateNote.createdAt));

    final reloadedProvider = NotesProvider(notesService, cache);
    await reloadedProvider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(reloadedProvider.hasRemoteChanges, isFalse);
    expect(reloadedProvider.shouldShowRemoteChangeNotice, isFalse);
    expect(reloadedProvider.notes.single.id, 1);
    verifyInOrder([
      notesService.myChangedSince(1700000001, 20, 1),
      notesService.myChangedSince(1700000001, 60, 1),
      notesService.myLatest(10, 1),
      notesService.myChangedSince(1700000001, 20, 1),
      notesService.myChangedSince(1700000001, 60, 1),
      notesService.myLatest(10, 1),
    ]);
  });

  test('retains the previous cursor when full-sync backfill fails', () async {
    await seedWarmCache(_note(1));
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([], 0));
    when(notesService.myChangedSince(1700000001, 60, 1))
        .thenThrow(Exception('backfill unavailable'));
    when(notesService.myLatest(10, 1)).thenAnswer(
        (_) async => NotesResult([_note(2, createdAt: 1700000100)], 1));

    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await provider.refreshFromServer();

    expect((await cache.read(7))!.syncCursor, 1700000000);

    final reloadedProvider = NotesProvider(notesService, cache);
    await reloadedProvider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    verify(notesService.myChangedSince(1700000001, 20, 1)).called(2);
    verifyNever(notesService.myChangedSince(1700000101, 20, 1));
  });

  test('shows one retry notice after auto-refresh failure and clears on retry',
      () async {
    await seedWarmCache(_note(1));
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([_note(2)], 1));
    when(notesService.myChangedSince(1700000001, 60, 1))
        .thenAnswer((_) async => NotesResult([], 0));
    when(notesService.myLatest(10, 1)).thenThrow(Exception('still offline'));

    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(provider.hasRemoteChanges, isTrue);
    expect(provider.shouldShowRemoteChangeNotice, isTrue);
    verify(notesService.myLatest(10, 1)).called(1);

    await Future<void>.delayed(const Duration(milliseconds: 10));
    verifyNever(notesService.myLatest(10, 1));
    expect(provider.notes.single.id, 1);

    when(notesService.myLatest(10, 1))
        .thenAnswer((_) async => NotesResult([_note(2)], 1));
    await provider.refreshFromServer();

    expect(provider.hasRemoteChanges, isFalse);
    expect(provider.shouldShowRemoteChangeNotice, isFalse);
    expect(provider.notes.single.id, 2);
    verify(notesService.myLatest(10, 1)).called(1);
  });

  test('shows the retry notice when a probe races an active page load',
      () async {
    await cache.writePage(
      userId: 7,
      pageNumber: 1,
      pageSize: 10,
      totalNotes: 20,
      notes: [for (var id = 1; id <= 10; id++) _note(id)],
      markSynced: true,
    );
    final probeResponse = Completer<NotesResult>();
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) => probeResponse.future);
    final pageTwoResponse = Completer<NotesResult>();
    when(notesService.myLatest(10, 2))
        .thenAnswer((_) => pageTwoResponse.future);

    await provider.ensureInitialData();
    await Future<void>.delayed(Duration.zero);
    final pageTwoLoad = provider.loadPage(2);
    await Future<void>.delayed(Duration.zero);
    expect(provider.isLoadingList, isTrue);

    probeResponse.complete(NotesResult([_note(21)], 1));
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(provider.hasRemoteChanges, isTrue);
    expect(provider.shouldShowRemoteChangeNotice, isTrue);
    verifyNever(notesService.myLatest(10, 1));

    pageTwoResponse.complete(NotesResult([_note(3)], 20));
    await pageTwoLoad;
  });

  test('keeps cached notes visible when the probe is unavailable', () async {
    await seedWarmCache(_note(1));
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenThrow(Exception('offline'));

    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(provider.notes.single.id, 1);
    expect(provider.listError, isNull);
    verifyNever(notesService.myLatest(any, any));
  });

  test('treats an empty cache as cold and does not use a device-clock cursor',
      () async {
    when(notesService.myLatest(10, 1))
        .thenAnswer((_) async => NotesResult([], 0));

    await provider.ensureInitialData();

    verify(notesService.myLatest(10, 1)).called(1);
    verifyNever(notesService.myChangedSince(any, any, any));
  });

  test('login-transition memory clearing does not erase persisted cache',
      () async {
    await seedWarmCache(_note(1));
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([], 0));
    await provider.ensureInitialData();

    provider.clearNotesCache();
    expect(await cache.read(7), isNotNull);

    await provider.onLogout();
    expect(await cache.read(7), isNull);
  });

  test('auth logout clears storage even without a prior auth callback',
      () async {
    await seedWarmCache(_note(1));
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([], 0));
    await provider.ensureInitialData();

    await provider.onAuthStateChanged(false);

    expect(await cache.read(7), isNull);
  });

  test('page-size changes invalidate the old cache before loading', () async {
    await seedWarmCache(_note(1));
    UserSession().userSettings = [
      UserSettings(
        id: 1,
        userId: 7,
        settingName: AppConstants.pageSize,
        settingValue: '20',
      ),
    ];
    when(notesService.myLatest(20, 1))
        .thenAnswer((_) async => NotesResult([_note(2)], 1));

    await provider.ensureInitialData();

    verify(notesService.myLatest(20, 1)).called(1);
    verifyNever(notesService.myChangedSince(any, any, any));
    expect(provider.notes.single.id, 2);
  });

  test('advances the cursor past a local add when reloading', () async {
    await seedWarmCache(_note(1));
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([], 0));
    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final created = _note(2, createdAt: 1700000100, content: 'created');
    when(notesService.post(any)).thenAnswer((_) async => created);
    await provider.addNote('created');

    final snapshot = await cache.read(7);
    expect(snapshot!.syncCursor, 1700000000);

    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([created], 1));
    final reloadedProvider = NotesProvider(notesService, cache);
    await reloadedProvider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(reloadedProvider.hasRemoteChanges, isFalse);
    expect((await cache.read(7))!.syncCursor, 1700000100);
    verify(notesService.myChangedSince(1700000001, 20, 1)).called(2);
    verifyNever(notesService.myChangedSince(1700000101, 20, 1));
  });

  test('raises the banner when a local write is mixed with a remote change',
      () async {
    await seedWarmCache(_note(1));
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([], 0));
    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final created = _note(2, createdAt: 1700000100, content: 'created');
    when(notesService.post(any)).thenAnswer((_) async => created);
    await provider.addNote('created');

    final remote = _note(3, createdAt: 1700000200, content: 'remote');
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([created, remote], 2));
    final reloadedProvider = NotesProvider(notesService, cache);
    await reloadedProvider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(reloadedProvider.hasRemoteChanges, isTrue);
    expect((await cache.read(7))!.syncCursor, 1700000000);
  });

  test('matches a local edit and advances the cursor when reloading', () async {
    await seedWarmCache(_note(1));
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([], 0));
    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final edited = _note(
      1,
      createdAt: 1700000000,
      updatedAt: 1700000020,
      content: 'edited',
    );
    provider.updateLocalCache(edited);
    await Future<void>.delayed(const Duration(milliseconds: 10));

    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([edited], 1));
    final reloadedProvider = NotesProvider(notesService, cache);
    await reloadedProvider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(reloadedProvider.hasRemoteChanges, isFalse);
    expect((await cache.read(7))!.syncCursor, 1700000020);
  });

  test('matches a local deletion that is absent from the snapshot', () async {
    await cache.writePage(
      userId: 7,
      pageNumber: 1,
      pageSize: 10,
      totalNotes: 2,
      notes: [_note(1), _note(2, createdAt: 1699999990)],
      markSynced: true,
    );
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([], 0));
    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final deleted = _note(
      2,
      createdAt: 1699999990,
      deletedAt: 1700000030,
    );
    when(notesService.delete(2)).thenAnswer((_) async => 2);
    final deleteResult = await provider.deleteNote(2);
    expect(deleteResult.isSuccess, isTrue);

    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult([deleted], 1));
    final reloadedProvider = NotesProvider(notesService, cache);
    await reloadedProvider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(reloadedProvider.hasRemoteChanges, isFalse);
    expect((await cache.read(7))!.syncCursor, 1700000030);
  });

  test('raises the banner for probe overflow without requesting another page',
      () async {
    await seedWarmCache(_note(1));
    final changedNotes = List<Note>.generate(
        21, (index) => _note(index + 2, createdAt: 1700000100 + index));
    when(notesService.myChangedSince(1700000001, 20, 1))
        .thenAnswer((_) async => NotesResult(changedNotes, 21));

    await provider.ensureInitialData();
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(provider.hasRemoteChanges, isTrue);
    verify(notesService.myChangedSince(1700000001, 20, 1)).called(1);
    verifyNever(notesService.myChangedSince(1700000001, 20, 2));
  });

  test('discards a late page from the previous user', () async {
    final oldStarted = Completer<void>();
    final oldResponse = Completer<NotesResult>();
    when(notesService.myLatest(10, 1)).thenAnswer((_) {
      oldStarted.complete();
      return oldResponse.future;
    });

    final oldLoad = provider.ensureInitialData();
    await oldStarted.future;

    UserSession().id = 8;
    final newNote = _note(8, content: 'new user');
    when(notesService.myLatest(10, 1))
        .thenAnswer((_) async => NotesResult([newNote], 1));

    await provider.ensureInitialData();
    expect(provider.notes.single.id, 8);

    oldResponse.complete(NotesResult([_note(7, content: 'old user')], 1));
    await oldLoad;

    expect(provider.notes.single.id, 8);
    expect(await cache.read(7), isNull);
    expect((await cache.read(8))!.firstPage.single.id, 8);
  });

  test('persists successful add, edit, and delete operations', () async {
    await seedWarmCache(_note(1));
    final created = _note(3, createdAt: 1700000020, content: 'created');
    when(notesService.post(any)).thenAnswer((_) async => created);

    final result = await provider.addNote('created');

    expect(result, created);
    expect((await cache.read(7))!.firstPage.first.content, 'created');
    verify(notesService.post(any)).called(1);

    final edited = _note(3, createdAt: 1700000020, content: 'edited');
    provider.updateLocalCache(edited);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect((await cache.read(7))!.firstPage.first.content, 'edited');

    when(notesService.delete(3)).thenAnswer((_) async => 3);
    final deleteResult = await provider.deleteNote(3);

    expect(deleteResult.isSuccess, isTrue);
    expect((await cache.read(7))!.firstPage.single.id, 1);
    verify(notesService.delete(3)).called(1);
  });
}
