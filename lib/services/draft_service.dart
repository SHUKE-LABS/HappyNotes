import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:happy_notes/screens/account/user_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Draft {
  final String content;
  final bool isPrivate;
  final bool isMarkdown;
  final DateTime savedAt;

  Draft({
    required this.content,
    required this.isPrivate,
    required this.isMarkdown,
    required this.savedAt,
  });

  Map<String, dynamic> toJson() => {
        'content': content,
        'isPrivate': isPrivate,
        'isMarkdown': isMarkdown,
        'savedAt': savedAt.toIso8601String(),
      };

  factory Draft.fromJson(Map<String, dynamic> json) => Draft(
        content: json['content'] as String,
        isPrivate: json['isPrivate'] as bool,
        isMarkdown: json['isMarkdown'] as bool,
        savedAt: DateTime.parse(json['savedAt'] as String),
      );
}

/// An unsaved edit of an existing note.
class EditDraft extends Draft {
  /// The version of the note on the server when the edit began.
  final int baseVersion;

  EditDraft({
    required super.content,
    required super.isPrivate,
    required super.isMarkdown,
    required super.savedAt,
    required this.baseVersion,
  });

  @override
  Map<String, dynamic> toJson() => {
        ...super.toJson(),
        'baseVersion': baseVersion,
      };

  factory EditDraft.fromJson(Map<String, dynamic> json) {
    final draft = Draft.fromJson(json);
    return EditDraft(
      content: draft.content,
      isPrivate: draft.isPrivate,
      isMarkdown: draft.isMarkdown,
      savedAt: draft.savedAt,
      baseVersion: json['baseVersion'] as int,
    );
  }
}

/// Keeps one unsent draft per user, and one unsaved edit per user and note, on
/// this device.
///
/// Listeners are told only when the unsent draft is cleared.
///
/// Every operation knows its user when it is called, so one that finishes after
/// an account switch still applies to that user. Operations on the unsent draft
/// use the current user, and without one they do nothing.
class DraftService extends ChangeNotifier {
  /// Holds a draft from versions that did not record its author.
  static const String _legacyDraftKey = 'happy_notes_draft';

  /// Latest save or clear per storage key; a pending save that is no longer the
  /// latest is dropped.
  final Map<String, int> _operationGenerations = <String, int>{};

  static String keyForUser(int userId) => '${_legacyDraftKey}_$userId';

  /// Ends with a separator, so that user 1 does not match user 11.
  static String _editKeyPrefix(int userId) =>
      'happy_notes_edit_draft_${userId}_';

  static String editKeyFor(int userId, int noteId) =>
      '${_editKeyPrefix(userId)}$noteId';

  int _nextGeneration(String key) =>
      _operationGenerations[key] = (_operationGenerations[key] ?? 0) + 1;

  Future<void> _write(String key, Draft draft) async {
    final int generation = _nextGeneration(key);
    final prefs = await SharedPreferences.getInstance();
    if (generation != _operationGenerations[key]) return;
    await prefs.setString(key, jsonEncode(draft.toJson()));
  }

  Future<void> saveDraft({
    required String content,
    required bool isPrivate,
    required bool isMarkdown,
  }) async {
    final int? userId = UserSession().id;
    if (userId == null) return;
    await _write(
      keyForUser(userId),
      Draft(
        content: content,
        isPrivate: isPrivate,
        isMarkdown: isMarkdown,
        savedAt: DateTime.now(),
      ),
    );
  }

  Future<Draft?> loadDraft() async {
    final int? userId = UserSession().id;
    if (userId == null) return null;
    final prefs = await SharedPreferences.getInstance();
    await _claimLegacyDraft(prefs, userId);
    final draftJson = prefs.getString(keyForUser(userId));
    if (draftJson == null) return null;
    try {
      return Draft.fromJson(jsonDecode(draftJson) as Map<String, dynamic>);
    } catch (_) {
      await clearDraft(userId: userId);
      return null;
    }
  }

  /// Removes the draft of [userId], or of the current user when omitted.
  Future<void> clearDraft({int? userId}) async {
    final int? ownerId = userId ?? UserSession().id;
    if (ownerId == null) return;
    _nextGeneration(keyForUser(ownerId));
    final prefs = await SharedPreferences.getInstance();
    // An unclaimed legacy draft is this user's too; left behind, it would go to
    // the next account.
    await _claimLegacyDraft(prefs, ownerId);
    await prefs.remove(keyForUser(ownerId));
    notifyListeners();
  }

  /// Stores an unsaved edit of [noteId], which belongs to [userId].
  Future<void> saveEditDraft({
    required int userId,
    required int noteId,
    required String content,
    required bool isPrivate,
    required bool isMarkdown,
    required int baseVersion,
  }) =>
      _write(
        editKeyFor(userId, noteId),
        EditDraft(
          content: content,
          isPrivate: isPrivate,
          isMarkdown: isMarkdown,
          savedAt: DateTime.now(),
          baseVersion: baseVersion,
        ),
      );

  Future<EditDraft?> loadEditDraft({
    required int userId,
    required int noteId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final draftJson = prefs.getString(editKeyFor(userId, noteId));
    if (draftJson == null) return null;
    try {
      return EditDraft.fromJson(jsonDecode(draftJson) as Map<String, dynamic>);
    } catch (_) {
      await clearEditDraft(userId: userId, noteId: noteId);
      return null;
    }
  }

  Future<void> clearEditDraft({
    required int userId,
    required int noteId,
  }) async {
    final String key = editKeyFor(userId, noteId);
    _nextGeneration(key);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  /// Removes the draft and every unsaved edit of [userId].
  Future<void> clearAllDrafts(int userId) async {
    bool isEditKey(String key) => key.startsWith(_editKeyPrefix(userId));

    // Pending saves are not in the storage yet, so they are dropped first.
    _operationGenerations.keys
        .where(isEditKey)
        .toList()
        .forEach(_nextGeneration);
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where(isEditKey).toList()) {
      await prefs.remove(key);
    }
    await clearDraft(userId: userId);
  }

  /// Moves a legacy draft to [userId] unless that user already has a draft.
  Future<void> _claimLegacyDraft(SharedPreferences prefs, int userId) async {
    final legacyDraft = prefs.getString(_legacyDraftKey);
    if (legacyDraft == null || prefs.containsKey(keyForUser(userId))) return;
    // Write before removing, so an interruption cannot lose the text.
    await prefs.setString(keyForUser(userId), legacyDraft);
    await prefs.remove(_legacyDraftKey);
  }
}
