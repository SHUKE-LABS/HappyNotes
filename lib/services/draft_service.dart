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

/// Keeps one unsent draft per user on this device.
///
/// Every operation reads its user when it is called, so one that finishes after
/// an account switch still applies to that user. Without a user it does nothing.
class DraftService extends ChangeNotifier {
  /// Holds a draft from versions that did not record its author.
  static const String _legacyDraftKey = 'happy_notes_draft';

  /// Latest save or clear per user; a pending save that is no longer the latest
  /// is dropped.
  final Map<int, int> _operationGenerations = <int, int>{};

  static String keyForUser(int userId) => '${_legacyDraftKey}_$userId';

  int _nextGeneration(int userId) =>
      _operationGenerations[userId] = (_operationGenerations[userId] ?? 0) + 1;

  Future<void> saveDraft({
    required String content,
    required bool isPrivate,
    required bool isMarkdown,
  }) async {
    final int? userId = UserSession().id;
    if (userId == null) return;
    final int generation = _nextGeneration(userId);
    final prefs = await SharedPreferences.getInstance();
    if (generation != _operationGenerations[userId]) return;
    final draft = Draft(
      content: content,
      isPrivate: isPrivate,
      isMarkdown: isMarkdown,
      savedAt: DateTime.now(),
    );
    await prefs.setString(keyForUser(userId), jsonEncode(draft.toJson()));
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
    _nextGeneration(ownerId);
    final prefs = await SharedPreferences.getInstance();
    // An unclaimed legacy draft is this user's too; left behind, it would go to
    // the next account.
    await _claimLegacyDraft(prefs, ownerId);
    await prefs.remove(keyForUser(ownerId));
    notifyListeners();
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
