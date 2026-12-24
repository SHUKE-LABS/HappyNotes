import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/providers/app_state_provider.dart';
import 'package:happy_notes/services/seq_logger.dart';

/// Coordinator service for updating note caches across all relevant providers
///
/// This service provides a centralized way to notify all NoteListProvider instances
/// when a note has been updated, ensuring data consistency across the application
/// without tight coupling between NoteDetail and specific providers.
class NoteUpdateCoordinator {
  final AppStateProvider _appStateProvider;

  NoteUpdateCoordinator({
    required AppStateProvider appStateProvider,
  })  : _appStateProvider = appStateProvider;

  /// Notify all relevant providers that a note has been updated
  ///
  /// This method will call updateLocalCache on all NoteListProvider instances
  /// that are currently instantiated. Providers handle existence checking
  /// internally, so it's safe to call this for all providers.
  void notifyNoteUpdated(Note updatedNote) {
    try {
      _appStateProvider.notifyNoteUpdated(updatedNote);
    } catch (e) {
      SeqLogger.severe('NoteUpdateCoordinator.notifyNoteUpdated error: $e');
      rethrow;
    }
  }

  /// Tell Home that another screen deleted a note.
  ///
  /// This and the methods below are for changes the server has accepted. They
  /// complete once Home and its saved copy are up to date.
  Future<void> notifyNoteDeleted(int noteId) =>
      _appStateProvider.notifyNoteDeleted(noteId);

  /// Tell Home that another screen changed a note's privacy.
  Future<void> notifyNotePrivacyChanged(int noteId, bool isPrivate) =>
      _appStateProvider.notifyNotePrivacyChanged(noteId, isPrivate);

  /// Tell Home that another screen restored a note.
  Future<void> notifyNoteRestored() => _appStateProvider.notifyNoteRestored();
}
