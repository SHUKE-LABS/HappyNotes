import 'package:flutter/foundation.dart';
import 'package:happy_notes/services/seq_logger.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/providers/auth_provider.dart';
import 'package:happy_notes/providers/notes_provider.dart';
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/providers/tag_notes_provider.dart';
import 'package:happy_notes/providers/memories_provider.dart';
import 'package:happy_notes/providers/trash_provider.dart';
import 'package:happy_notes/providers/provider_base.dart';

/// Central application state coordinator
/// Orchestrates all provider states and handles auth state propagation
/// Following new_words AppStateProvider pattern for proven architecture
class AppStateProvider with ChangeNotifier {
  final AuthProvider _authProvider;
  final NotesProvider _notesProvider;
  final SearchProvider _searchProvider;
  final TagNotesProvider _tagNotesProvider;
  final MemoriesProvider _memoriesProvider;
  final TrashProvider _trashProvider;
  bool? _lastHandledAuthState;

  bool _isInitialized = false;
  bool get isInitialized => _isInitialized;

  AppStateProvider(
    this._authProvider,
    this._notesProvider,
    this._searchProvider,
    this._tagNotesProvider,
    this._memoriesProvider,
    this._trashProvider,
  ) {
    SeqLogger.info('AppStateProvider: Constructor called - setting up listeners');
    _initializeProvider();
  }

  /// Initialize the app state provider
  void _initializeProvider() {
    // Listen to auth state changes
    _authProvider.addListener(_onAuthStateChanged);
    _isInitialized = true;
    notifyListeners();
  }

  /// Handle authentication state changes
  /// Coordinates state across all providers when auth changes
  void _onAuthStateChanged() async {
    final isAuthenticated = _authProvider.isAuthenticated;
    if (_lastHandledAuthState == isAuthenticated) {
      return;
    }
    _lastHandledAuthState = isAuthenticated;
    SeqLogger.info('AppStateProvider: Auth state changed - isAuthenticated: $isAuthenticated');

    // Always clear data first to prevent stale data
    await _clearAllProviderData();

    // Notify listeners immediately after clearing to update UI
    notifyListeners();

    // Then handle the auth state change
    await _notifyProvidersOfAuthChange(isAuthenticated);

    // Final notification
    notifyListeners();
  }

  /// Notify all auth-aware providers of authentication state changes
  Future<void> _notifyProvidersOfAuthChange(bool isAuthenticated) async {
    final List<Future<void>> futures = [];

    // Collect all auth-aware providers
    final List<AuthAwareProvider> providers = [
      _notesProvider,
      _searchProvider,
      _tagNotesProvider,
      _memoriesProvider,
      _trashProvider,
    ];

    // Notify all providers of auth state change
    for (final provider in providers) {
      futures.add(provider.onAuthStateChanged(isAuthenticated));
    }

    // Wait for all providers to complete their auth state handling
    await Future.wait(futures);
  }

  /// Clear data from all providers
  Future<void> _clearAllProviderData() async {
    final List<AuthAwareProvider> providers = [
      _notesProvider,
      _searchProvider,
      _tagNotesProvider,
      _memoriesProvider,
      _trashProvider,
    ];

    for (final provider in providers) {
      provider.clearNotesCache();
    }
  }

  /// Manual refresh of all provider data
  /// Useful for pull-to-refresh or manual sync
  Future<void> refreshAllData() async {
    if (!_authProvider.isAuthenticated) return;

    try {
      // Refresh all provider data
      await _notesProvider.refreshNotes();
      await _searchProvider.refreshSearch();
      await _memoriesProvider.refreshMemories();
      await _trashProvider.refresh();

      notifyListeners();
    } catch (e) {
      if (kDebugMode) {
        SeqLogger.info('Error refreshing app data: $e');
      }
    }
  }

  /// Get the current authentication state
  bool get isAuthenticated => _authProvider.isAuthenticated;

  /// Get the current user information
  Map<String, dynamic>? get currentUser {
    if (!_authProvider.isAuthenticated) return null;
    return {
      'id': _authProvider.currentUserId,
      'email': _authProvider.currentUserEmail,
    };
  }

  /// Check if any provider is currently loading
  bool get isLoading => _notesProvider.isLoadingList || _notesProvider.isLoadingAdd;

  /// Get any current errors from providers
  List<String> get errors {
    final List<String> errorList = [];

    if (_notesProvider.listError != null) {
      errorList.add(_notesProvider.listError!);
    }
    if (_notesProvider.addError != null) {
      errorList.add(_notesProvider.addError!);
    }

    return errorList;
  }

  /// Clear all errors from providers
  void clearAllErrors() {
    // Clear errors from all providers
    // Note: Individual providers should handle their own error clearing
    // This is a convenience method for global error management
    notifyListeners();
  }

  /// Notify all relevant providers that a note has been updated
  ///
  /// This method updates the local cache of all NoteListProvider instances
  /// that might contain the updated note. Each provider handles existence
  /// checking internally, making it safe to call on all providers.
  void notifyNoteUpdated(Note updatedNote) {
    SeqLogger.info('AppStateProvider: notifyNoteUpdated for note ${updatedNote.id}');
    _notesProvider.updateLocalCache(updatedNote);
    _searchProvider.updateLocalCache(updatedNote);
    _tagNotesProvider.updateLocalCache(updatedNote);
    _trashProvider.updateLocalCache(updatedNote);
  }

  /// Tell Home that another screen deleted a note.
  Future<void> notifyNoteDeleted(int noteId) {
    SeqLogger.info('AppStateProvider: notifyNoteDeleted for note $noteId');
    return _notesProvider.applyNoteDeleted(noteId);
  }

  /// Tell Home that another screen changed a note's privacy.
  Future<void> notifyNotePrivacyChanged(int noteId, bool isPrivate) {
    SeqLogger.info(
        'AppStateProvider: notifyNotePrivacyChanged for note $noteId');
    return _notesProvider.applyNotePrivacy(noteId, isPrivate);
  }

  /// Tell Home that another screen restored a note.
  Future<void> notifyNoteRestored() {
    SeqLogger.info('AppStateProvider: notifyNoteRestored');
    return _notesProvider.applyNoteRestored();
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthStateChanged);
    super.dispose();
  }
}
