import 'dart:async';

import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:happy_notes/services/seq_logger.dart';
import 'package:happy_notes/services/home_notes_cache.dart';
import 'package:happy_notes/models/note_model.dart';
import 'package:happy_notes/models/notes_result.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/providers/note_list_provider.dart';
import 'package:happy_notes/exceptions/api_exception.dart';
import 'package:happy_notes/utils/operation_result.dart';

class _FetchContext {
  final int? userId;
  final int pageSize;
  final bool usedCache;
  final int generation;
  final int? fullSyncCursor;
  final bool fullSyncCursorBackfillFailed;

  const _FetchContext({
    required this.userId,
    required this.pageSize,
    required this.usedCache,
    required this.generation,
    this.fullSyncCursor,
    this.fullSyncCursorBackfillFailed = false,
  });
}

class NotesProvider extends NoteListProvider {
  // HappyNotes.Api clamps paged note requests to Constants.MaxPageSize.
  static const int _maxChangedSincePageSize = 60;
  static const int _changedSinceProbePageSize = 20;
  static const Duration _minProbeInterval = Duration(minutes: 1);

  final NotesService _notesService;
  final HomeNotesCache _homeNotesCache;
  final DateTime Function() _now;

  NotesProvider(this._notesService,
      [HomeNotesCache? homeNotesCache, DateTime Function()? now])
      : _homeNotesCache = homeNotesCache ?? HomeNotesCache(),
        _now = now ?? DateTime.now;

  final Map<int, List<Note>> _cachedPages = {};
  final Map<NotesResult, _FetchContext> _fetchContexts = {};
  int? _cachedTotalNotes;
  int? _cachedPageSize;
  int? _cacheUserId;
  int? _syncCursor;
  DateTime? _lastSyncedAt;
  bool _hasRemoteChanges = false;
  bool _remoteChangeRefreshFailed = false;
  int _changeProbeGeneration = 0;

  /// Generation of the probe in flight, or null when none is.
  int? _activeProbeGeneration;
  DateTime? _lastProbeStartedAt;
  Future<void>? _remoteChangeRefreshFuture;
  bool _homeInitialized = false;
  Future<void>? _initializationFuture;
  bool _forceNetworkFetch = false;
  bool _resetCacheOnNextPage = false;
  int _loadGeneration = 0;
  int _localChangeCount = 0;

  bool get hasRemoteChanges => _hasRemoteChanges;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  bool get shouldShowRemoteChangeNotice =>
      _hasRemoteChanges && _remoteChangeRefreshFailed;
  bool get isHomeInitialized => _homeInitialized;

  /// True while [refreshFromServer] runs behind notes that are already shown,
  /// so the page can keep them visible instead of a full-page spinner.
  bool get isRefreshingVisibleNotes =>
      _remoteChangeRefreshFuture != null && notes.isNotEmpty;

  @override
  NotesService get notesService => _notesService;

  @override
  bool get shouldPersistLoadedPage => true;

  // Loading state for add operations
  bool _isLoadingAdd = false;
  bool get isLoadingAdd => _isLoadingAdd;

  String? _addError;
  String? get addError => _addError;

  // Compatibility getters for existing UI code
  bool get isLoadingList => isLoading;
  String? get listError => error;

  /// Implement abstract method from NoteListProvider
  @override
  Future<NotesResult> fetchNotes(int pageSize, int pageNumber) async {
    final userId = UserSession().id;
    final generation = _loadGeneration;
    if (!_forceNetworkFetch &&
        _cacheUserId == userId &&
        _cachedPageSize == pageSize) {
      final cachedPage = _cachedPages[pageNumber];
      // Launch shows a saved page 1 even when it is incomplete;
      // _initializeHome then replaces it from the server.
      final isLaunch = pageNumber == 1 && !_homeInitialized;
      if (cachedPage != null &&
          (isLaunch || _isCompletePage(pageNumber, cachedPage))) {
        final result = NotesResult(List<Note>.from(cachedPage),
            _cachedTotalNotes ?? cachedPage.length);
        _fetchContexts[result] = _FetchContext(
          userId: userId,
          pageSize: pageSize,
          usedCache: true,
          generation: generation,
        );
        return result;
      }
    }

    // Take the changed-since snapshot before page 1. A change committed while
    // myLatest is in flight must remain visible to the next launch probe.
    int? fullSyncCursor;
    var fullSyncCursorBackfillFailed = false;
    final previousCursor = pageNumber == 1 ? _syncCursor : null;
    if (previousCursor != null) {
      try {
        final changedCursor = await _latestChangedSince(previousCursor + 1);
        fullSyncCursor = _maxServerTimestamp(previousCursor, changedCursor);
      } catch (error, stackTrace) {
        // The full list is still useful if the cursor backfill is unavailable.
        // Retaining the previous cursor makes the next launch probe again.
        SeqLogger.warning(
            'NotesProvider: full-sync cursor backfill failed: $error',
            error,
            stackTrace);
        fullSyncCursor = previousCursor;
        fullSyncCursorBackfillFailed = true;
      }
    }

    // A response that a local change overtook may predate that change. Showing
    // or caching it would bring back the pages the change just corrected.
    NotesResult result;
    int localChangeCount;
    do {
      localChangeCount = _localChangeCount;
      result = await _notesService.myLatest(pageSize, pageNumber);
    } while (localChangeCount != _localChangeCount);
    _fetchContexts[result] = _FetchContext(
      userId: userId,
      pageSize: pageSize,
      usedCache: false,
      generation: generation,
      fullSyncCursor: fullSyncCursor,
      fullSyncCursorBackfillFailed: fullSyncCursorBackfillFailed,
    );
    return result;
  }

  @override
  bool shouldApplyPageResult(int pageNumber, NotesResult result) {
    final context = _fetchContexts[result];
    return context != null &&
        context.generation == _loadGeneration &&
        context.userId == UserSession().id;
  }

  @override
  Future<void> onPageDiscarded(int pageNumber, NotesResult result) async {
    final context = _fetchContexts.remove(result);
    if (context == null) return;
    if (context.userId != null && context.userId != UserSession().id) {
      await _homeNotesCache.clear(context.userId!);
    }
  }

  @override
  Future<void> onPageLoaded(int pageNumber, NotesResult result) async {
    final context = _fetchContexts.remove(result);
    if (context == null) return;

    final fetchUserId = context.userId;
    final userChanged = UserSession().id != fetchUserId;
    if (userChanged || context.generation != _loadGeneration) {
      if (userChanged && fetchUserId != null) {
        await _homeNotesCache.clear(fetchUserId);
      }
      // The base provider applies the result before invoking this hook. Do
      // not clear a newer user's notes if they have already replaced it.
      if (identical(notes, result.notes)) {
        clearNotesCache();
      }
      return;
    }
    _homeInitialized = pageNumber == 1 || _homeInitialized;
    if (context.usedCache) return;

    // UserSession is cleared by AccountService.logout before auth listeners
    // run. Never write a late network response back under a remembered user.
    final userId = UserSession().id;
    if (userId == null) return;

    _cacheUserId = userId;
    final resetFollowingPages = _resetCacheOnNextPage && pageNumber == 1;
    final syncCursor = pageNumber == 1
        ? _resolveLoadedFullSyncCursor(context, result.notes)
        : null;
    if (UserSession().id != userId) return;
    await _homeNotesCache.writePage(
      userId: userId,
      pageNumber: pageNumber,
      pageSize: context.pageSize,
      totalNotes: result.totalNotes,
      notes: result.notes,
      resetFollowingPages: resetFollowingPages,
      markSynced: pageNumber == 1,
      syncCursor: syncCursor,
    );

    // Logout or account switching can happen while SharedPreferences is
    // writing. Remove a late write and avoid applying its in-memory state to a
    // newer session.
    if (UserSession().id != userId) {
      await _homeNotesCache.clear(userId);
      if (_cacheUserId == userId) {
        clearNotesCache();
      }
      return;
    }

    if (resetFollowingPages) {
      _cachedPages.removeWhere((key, _) => key > 1);
    }
    if (_cachedPageSize != context.pageSize) _cachedPages.clear();
    if (pageNumber <= HomeNotesCache.maxPages) {
      _cachedPages[pageNumber] = List<Note>.from(result.notes);
      _cachedPageSize = context.pageSize;
      _cachedTotalNotes = result.totalNotes;
    }
    if (pageNumber == 1) {
      _syncCursor = syncCursor;
      _lastSyncedAt = DateTime.now();
    }
    _resetCacheOnNextPage = false;
    notifyListeners();
  }

  /// Implement abstract method from NoteListProvider
  @override
  Future<void> performDelete(int noteId) async {
    await _notesService.delete(noteId);
  }

  /// Compatibility method for existing code
  Future<void> loadPage(int pageNumber) async {
    await navigateToPage(pageNumber);
  }

  /// Hydrate the home list once per authenticated session.
  Future<void> ensureInitialData() {
    final userId = UserSession().id;
    if (_homeInitialized && _cacheUserId == userId) {
      return Future<void>.value();
    }

    // A token can be replaced without an observable authenticated/anonymous
    // transition. Do not let the old user's in-memory pages survive that
    // switch, and remove the old persisted snapshot as a privacy safeguard.
    if (_cacheUserId != null && _cacheUserId != userId) {
      final previousUserId = _cacheUserId!;
      clearNotesCache();
      _cacheUserId = null;
      unawaited(_homeNotesCache.clear(previousUserId));
    }

    final inFlight = _initializationFuture;
    if (inFlight != null) return inFlight;

    final future = _initializeHome();
    _initializationFuture = future;
    return future.whenComplete(() {
      if (identical(_initializationFuture, future)) {
        _initializationFuture = null;
      }
    });
  }

  Future<void> _initializeHome() async {
    final userId = UserSession().id;
    if (userId == null) {
      await _loadColdStart();
      return;
    }

    _cacheUserId = userId;
    final pageSize = AppConfig.pageSize;
    final snapshot = await _homeNotesCache.read(
      userId,
      expectedPageSize: pageSize,
    );
    if (UserSession().id != userId) return;

    // An empty snapshot has no server-derived cursor. Treat it as cold rather
    // than inventing a device-clock cursor.
    if (snapshot == null ||
        snapshot.firstPage.isEmpty ||
        snapshot.syncCursor == null) {
      _cachedPages.clear();
      _cachedTotalNotes = null;
      _cachedPageSize = null;
      _syncCursor = null;
      await _loadColdStart();
      return;
    }

    _cachedPages
      ..clear()
      ..addAll(snapshot.pages
          .map((key, value) => MapEntry(key, List<Note>.from(value))));
    _cachedTotalNotes = snapshot.totalNotes;
    _cachedPageSize = snapshot.pageSize;
    _syncCursor = snapshot.syncCursor;
    _lastSyncedAt =
        DateTime.fromMillisecondsSinceEpoch(snapshot.syncedAtMillis);

    await loadPage(1);
    if (UserSession().id != userId) {
      clearNotesCache();
      return;
    }
    if (!_isCompletePage(1, snapshot.firstPage)) {
      // The probe only reports remote changes; it cannot fill the gap.
      unawaited(refreshFromServer());
      return;
    }
    unawaited(_probeForChanges(userId, snapshot.syncCursor! + 1));
  }

  bool _isCompletePage(int pageNumber, List<Note> pageNotes) {
    final totalNotes = _cachedTotalNotes;
    final pageSize = _cachedPageSize;
    return totalNotes != null &&
        pageSize != null &&
        HomeNotesCache.isPageComplete(
          pageNumber: pageNumber,
          noteCount: pageNotes.length,
          pageSize: pageSize,
          totalNotes: totalNotes,
        );
  }

  void _dropCachedPages() {
    _localChangeCount++;
    _cachedPages.clear();
    _cachedTotalNotes = null;
    _cachedPageSize = null;
  }

  /// Apply a successful local add or delete to the cached and visible pages.
  void _repackCachedPages({Note? added, int? removedId}) {
    final totalNotes = _cachedTotalNotes;
    final pageSize = AppConfig.pageSize;
    if (totalNotes == null || _cachedPageSize != pageSize) {
      _dropCachedPages();
      return;
    }

    _localChangeCount++;
    final repacked = HomeNotesCache.repack(
      pages: _cachedPages,
      pageSize: pageSize,
      totalNotes: totalNotes,
      added: added,
      removedId: removedId,
    );
    _cachedPages
      ..clear()
      ..addAll(repacked.pages);
    _cachedTotalNotes = repacked.totalNotes;

    final activePage = _cachedPages[currentPage];
    applyLocalChange(
      totalNotes: repacked.totalNotes,
      notes: activePage != null && _isCompletePage(currentPage, activePage)
          ? List<Note>.from(activePage)
          : null,
    );
  }

  void _replaceCachedNote(Note updated) {
    _localChangeCount++;
    for (final page in _cachedPages.values) {
      final index = page.indexWhere((note) => note.id == updated.id);
      if (index != -1) page[index] = updated;
    }
  }

  Future<void> _loadColdStart() async {
    _cachedPages.clear();
    _cachedTotalNotes = null;
    _cachedPageSize = null;
    _syncCursor = null;
    await _runNetwork(() => navigateToPage(1), resetFirstPage: true);
  }

  int? _resolveLoadedFullSyncCursor(
      _FetchContext context, List<Note> pageOneNotes) {
    if (context.fullSyncCursorBackfillFailed) {
      return context.fullSyncCursor;
    }
    return _maxServerTimestamp(
        context.fullSyncCursor, _latestServerTimestamp(pageOneNotes));
  }

  Future<int?> _latestChangedSince(int since) async {
    final firstPage =
        await _notesService.myChangedSince(since, _maxChangedSincePageSize, 1);
    var latest = _latestServerTimestamp(firstPage.notes);
    final totalPages = firstPage.totalNotes <= 0
        ? 0
        : (firstPage.totalNotes + _maxChangedSincePageSize - 1) ~/
            _maxChangedSincePageSize;
    for (var pageNumber = 2; pageNumber <= totalPages; pageNumber++) {
      final page = await _notesService.myChangedSince(
          since, _maxChangedSincePageSize, pageNumber);
      latest = _maxServerTimestamp(latest, _latestServerTimestamp(page.notes));
    }
    return latest;
  }

  int? _latestServerTimestamp(Iterable<Note> notes) {
    int? latest;
    for (final note in notes) {
      latest = _maxServerTimestamp(latest, note.latestServerTimestamp);
    }
    return latest;
  }

  int? _maxServerTimestamp(int? first, int? second) {
    if (first == null) return second;
    if (second == null) return first;
    return first > second ? first : second;
  }

  Future<void> _persistUpdatedNote(int userId, Note note) async {
    await _homeNotesCache.updateNote(userId: userId, note: note);
    if (UserSession().id != userId) {
      await _homeNotesCache.clear(userId);
    }
  }

  /// Look for changes from other devices when the app returns to the front.
  ///
  /// Window focus changes also count as a return on desktop and web, so probes
  /// start at least [_minProbeInterval] apart, counting the launch probe.
  Future<void> probeAfterResume() async {
    final userId = UserSession().id;
    final syncCursor = _syncCursor;
    if (userId == null || _cacheUserId != userId || syncCursor == null) return;
    if (_initializationFuture != null ||
        _remoteChangeRefreshFuture != null ||
        _activeProbeGeneration != null ||
        isLoadingList) {
      return;
    }
    final lastStart = _lastProbeStartedAt;
    if (lastStart != null && _now().difference(lastStart) < _minProbeInterval) {
      return;
    }
    await _probeForChanges(userId, syncCursor + 1);
  }

  Future<void> _probeForChanges(int userId, int since) async {
    final generation = ++_changeProbeGeneration;
    _activeProbeGeneration = generation;
    _lastProbeStartedAt = _now();
    try {
      final result = await _notesService.myChangedSince(
          since, _changedSinceProbePageSize, 1);
      if (UserSession().id != userId) return;

      var changed = result.totalNotes > _changedSinceProbePageSize;
      if (!changed) {
        final snapshot = await _homeNotesCache.read(userId);
        if (UserSession().id != userId) return;
        if (snapshot == null) {
          changed = result.totalNotes > 0;
        } else {
          final cachedNotes = <int, Note>{
            for (final page in snapshot.pages.values)
              for (final note in page) note.id: note,
          };
          changed = result.notes.any((note) {
            final cached = cachedNotes[note.id];
            if (cached == null) return !note.isDeleted;
            return cached.createdAt != note.createdAt ||
                cached.updatedAt != note.updatedAt ||
                cached.deletedAt != note.deletedAt;
          });
        }
      }

      if (!changed) {
        final latest = _latestServerTimestamp(result.notes);
        if (latest != null) {
          _syncCursor = _maxServerTimestamp(_syncCursor, latest);
          if (UserSession().id != userId) return;
          await _homeNotesCache.advanceSyncCursor(
              userId: userId, syncCursor: _syncCursor!);
          if (UserSession().id != userId) {
            await _homeNotesCache.clear(userId);
            return;
          }
        }
      }

      if (!changed) {
        final hadRemoteChangeState =
            _hasRemoteChanges || _remoteChangeRefreshFailed;
        _hasRemoteChanges = false;
        _remoteChangeRefreshFailed = false;
        if (hadRemoteChangeState) notifyListeners();
        return;
      }

      final remoteChangeStateChanged =
          !_hasRemoteChanges || _remoteChangeRefreshFailed;
      _hasRemoteChanges = true;
      _remoteChangeRefreshFailed = false;
      if (remoteChangeStateChanged) {
        notifyListeners();
      }

      // A refresh would jump a user back to page one. Leave a deliberate
      // retry affordance when the user is browsing another page or a load is
      // already active; the probe must never interrupt that work.
      if (_remoteChangeRefreshFuture != null ||
          currentPage != 1 ||
          isLoadingList) {
        _setRemoteChangeRefreshFailed();
        return;
      }

      // The provider owns the change transition, so this remains one attempt
      // per probe rather than one attempt per notification/rebuild.
      unawaited(refreshFromServer());
    } catch (error, stackTrace) {
      // The cache is the useful offline state; a failed probe must not replace
      // it with the blocking error view used by a cold full-list load.
      SeqLogger.warning('NotesProvider: changed-since probe failed: $error',
          error, stackTrace);
    } finally {
      // A probe from before a logout must not end a newer session's probe.
      if (_activeProbeGeneration == generation) _activeProbeGeneration = null;
    }
  }

  void _setRemoteChangeRefreshFailed() {
    if (_remoteChangeRefreshFailed) return;
    _remoteChangeRefreshFailed = true;
    notifyListeners();
  }

  Future<void> _runNetwork(
    Future<void> Function() operation, {
    bool resetFirstPage = false,
  }) async {
    final previousForce = _forceNetworkFetch;
    final previousReset = _resetCacheOnNextPage;
    _forceNetworkFetch = true;
    _resetCacheOnNextPage = resetFirstPage;
    try {
      await operation();
    } finally {
      _forceNetworkFetch = previousForce;
      if (!resetFirstPage) {
        _resetCacheOnNextPage = previousReset;
      } else if (_resetCacheOnNextPage) {
        _resetCacheOnNextPage = false;
      }
    }
  }

  @override
  Future<void> refresh() async {
    final hadNotes = notes.isNotEmpty;
    await _runNetwork(
      () => super.refresh(),
      resetFirstPage: currentPage == 1,
    );
    if (hadNotes && listError != null) clearListError();
  }

  /// Refresh page one after the changed-since notice is tapped.
  Future<void> refreshFromServer() async {
    final inFlight = _remoteChangeRefreshFuture;
    if (inFlight != null) {
      await inFlight;
      return;
    }

    final operation = _refreshFromServer();
    _remoteChangeRefreshFuture = operation;
    try {
      await operation;
    } finally {
      if (identical(_remoteChangeRefreshFuture, operation)) {
        _remoteChangeRefreshFuture = null;
      }
    }
  }

  Future<void> _refreshFromServer() async {
    final hadNotes = notes.isNotEmpty;
    final hadRemoteChanges = _hasRemoteChanges;
    final probeGeneration = _changeProbeGeneration;
    if (isLoadingList) {
      if (hadRemoteChanges) _setRemoteChangeRefreshFailed();
      return;
    }

    await _runNetwork(
      () => navigateToPage(1),
      resetFirstPage: true,
    );
    final failed = listError != null;
    if (failed) {
      if (hadNotes || hadRemoteChanges) clearListError();
      if (hadRemoteChanges) _setRemoteChangeRefreshFailed();
      return;
    }
    if (_changeProbeGeneration != probeGeneration && _hasRemoteChanges) {
      // A probe that completed while this request was in flight found a
      // newer change. Keep its retry state instead of hiding it as resolved.
      return;
    }
    _hasRemoteChanges = false;
    _remoteChangeRefreshFailed = false;
    notifyListeners();
  }

  /// Compatibility method for existing code (no parameters)
  Future<void> fetchNotesLegacy() async {
    await refresh();
  }

  /// Compatibility method for existing code
  Future<void> refreshCurrentPage() async {
    await refresh();
  }

  /// Compatibility method for existing code
  Future<void> refreshNotes() async {
    await refresh();
  }

  /// Add a new note with optimistic updates
  Future<Note?> addNote(String content,
      {bool isPrivate = false,
      bool isMarkdown = false,
      String publishDateTime = ''}) async {
    if (_isLoadingAdd) return null;

    _isLoadingAdd = true;
    _addError = null;
    notifyListeners();

    try {
      final addRequest = NoteModel(
        content: content,
        isPrivate: isPrivate,
        isMarkdown: isMarkdown,
        publishDateTime: publishDateTime,
      );

      final createdNote = await _notesService.post(addRequest);

      final noteToList = createdNote.content.length > 1024
          ? createdNote.copyWith(
              content: createdNote.content.substring(0, 1024),
              isLong: true,
            )
          : createdNote;
      // Optimistically add note to the beginning if on page 1
      if (currentPage == 1) {
        notes.insert(0, noteToList);
        notifyListeners();
      }

      final userId = UserSession().id;
      if (userId != null) {
        _cacheUserId = userId;
        _repackCachedPages(added: noteToList);
        await _homeNotesCache.addNote(
          userId: userId,
          pageSize: AppConfig.pageSize,
          note: noteToList,
        );
        if (UserSession().id != userId) {
          await _homeNotesCache.clear(userId);
          return createdNote;
        }
      }

      return createdNote;
    } on ApiException catch (e) {
      _addError = e.toString();
      return null;
    } catch (e) {
      _addError = e.toString();
      return null;
    } finally {
      _isLoadingAdd = false;
      notifyListeners();
    }
  }

  /// Undelete a note
  Future<bool> undeleteNote(int noteId) async {
    try {
      await _notesService.undelete(noteId);
      await applyNoteRestored();
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Apply a restore that already succeeded on the server.
  ///
  /// The note returns to its old position, which can shift every page.
  Future<void> applyNoteRestored() => _reloadFromServer();

  /// Discard every cached page, in memory and on disk, and load the current
  /// page again, or the last one if a delete emptied the current page.
  Future<void> _reloadFromServer() async {
    _dropCachedPages();
    final userId = UserSession().id;
    if (userId != null) await _homeNotesCache.clear(userId);
    await (currentPage > totalPages ? loadPage(totalPages) : refresh());
  }

  /// This list's own copy of a note, from the visible or the cached pages.
  Note? _findNote(int noteId) {
    for (final page in [notes, ..._cachedPages.values]) {
      for (final note in page) {
        if (note.id == noteId) return note;
      }
    }
    return null;
  }

  @override
  Future<OperationResult<void>> deleteNote(int noteId) async {
    final isKnown = _findNote(noteId) != null;
    final result = await super.deleteNote(noteId);
    if (result.isSuccess && UserSession().id != null) {
      await (isKnown ? _removeCachedNote(noteId) : _reloadFromServer());
    }
    return result;
  }

  /// Apply a delete that already succeeded on the server.
  Future<void> applyNoteDeleted(int noteId) async {
    if (UserSession().id == null) return;
    if (_findNote(noteId) == null) {
      // The note is on a page that is not cached, or it was deleted before:
      // the server accepts a repeated delete. Only the server knows the total.
      await _reloadFromServer();
      return;
    }
    removeVisibleNote(noteId);
    await _removeCachedNote(noteId);
  }

  Future<void> _removeCachedNote(int noteId) async {
    final userId = UserSession().id;
    if (userId == null) return;
    _cacheUserId = userId;
    _repackCachedPages(removedId: noteId);
    await _homeNotesCache.removeNote(
      userId: userId,
      pageSize: AppConfig.pageSize,
      noteId: noteId,
    );
    if (UserSession().id != userId) await _homeNotesCache.clear(userId);
  }

  @override
  Future<OperationResult<void>> setNotePrivacy(
      int noteId, bool isPrivate) async {
    final result = await super.setNotePrivacy(noteId, isPrivate);
    if (result.isSuccess) await applyNotePrivacy(noteId, isPrivate);
    return result;
  }

  /// Apply a privacy change that already succeeded on the server.
  ///
  /// Changes this list's own copy: the caller's can have older content.
  Future<void> applyNotePrivacy(int noteId, bool isPrivate) async {
    final userId = UserSession().id;
    if (userId == null) return;
    final current = _findNote(noteId);
    if (current == null) {
      // A page still loading can hold the old value.
      _localChangeCount++;
      return;
    }
    final updated = current.copyWith(isPrivate: isPrivate);
    _cacheUserId = userId;
    super.updateLocalCache(updated);
    _replaceCachedNote(updated);
    await _persistUpdatedNote(userId, updated);
  }

  /// Get a specific note by ID
  Future<Note?> getNote(int noteId) async {
    try {
      return await _notesService.get(noteId);
    } catch (e) {
      return null;
    }
  }

  /// Search notes by keyword
  Future<void> searchNotes(String query) async {
    // For now, search will reset to show search results on current system
    // This can be enhanced later to support search pagination
    await refresh();
  }

  /// Get notes by tag
  Future<void> fetchTagNotes(String tag) async {
    // For now, tag filtering will reset to show current system
    // This can be enhanced later to support tag-based pagination
    await refresh();
  }

  @override
  void clearNotesCache() {
    SeqLogger.info('NotesProvider: Clearing all data');
    _loadGeneration++;
    _isLoadingAdd = false;
    _addError = null;
    super.clearNotesCache();
    _cachedPages.clear();
    _cachedTotalNotes = null;
    _cachedPageSize = null;
    _syncCursor = null;
    _lastSyncedAt = null;
    _hasRemoteChanges = false;
    _remoteChangeRefreshFailed = false;
    _changeProbeGeneration++;
    _activeProbeGeneration = null;
    _lastProbeStartedAt = null;
    _homeInitialized = false;
    _initializationFuture = null;
    SeqLogger.info('NotesProvider: Data cleared');
  }

  @override
  Future<void> onLogout() async {
    final userId = _cacheUserId;
    _cacheUserId = null;
    _syncCursor = null;
    if (userId != null) {
      await _homeNotesCache.clear(userId);
    }
  }

  @override
  Future<void> onAuthStateChanged(bool isAuthenticated) async {
    if (isAuthenticated) {
      await super.onAuthStateChanged(true);
      return;
    }

    // AuthAwareProvider only invokes onLogout after it has observed a login.
    // The explicit fallback also covers a logout that races initial auth
    // restoration, while keeping the persistent wipe out of login clears.
    final rememberedUserId = _cacheUserId;
    await super.onAuthStateChanged(false);
    if (rememberedUserId != null && _cacheUserId == rememberedUserId) {
      await onLogout();
    }
  }

  @override
  void updateLocalCache(Note updatedNote) {
    super.updateLocalCache(updatedNote);
    final userId = UserSession().id;
    if (userId != null) {
      _cacheUserId = userId;
      _replaceCachedNote(updatedNote);
      unawaited(_persistUpdatedNote(userId, updatedNote));
    }
  }

  /// Load initial data when user logs in
  @override
  Future<void> onLogin() async {
    SeqLogger.info('NotesProvider: Loading initial data after login');
    await ensureInitialData();
  }

  @override
  Future<void> loadInitialData() async {
    await ensureInitialData();
  }
}
