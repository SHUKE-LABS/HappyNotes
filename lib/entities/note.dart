import '../utils/util.dart';
import '../app_config.dart';
import 'user.dart'; // Assuming User class is defined in user.dart

class Note {
  final int id;
  final int userId;
  final String content;
  final bool isPrivate;
  final bool isLong;
  final bool isMarkdown;
  final int createdAt;
  final int? updatedAt;
  final int? deletedAt;
  final int? dayNoteCount;

  User? user;
  List<String>? tags;

  String get createdDate => Util.formatUnixTimestampToLocalDate(
        createdAt,
        'yyyy-MM-dd',
        timezone: AppConfig.timezone,
      );
  String get createdTime => Util.formatUnixTimestampToLocalDate(
        createdAt,
        'HH:mm',
        timezone: AppConfig.timezone,
      );

  /// The newest server timestamp that can identify a change to this note.
  ///
  /// This deliberately does not use the device clock: the value is sent back
  /// to the server as the changed-since cursor.
  int get latestServerTimestamp {
    var latest = createdAt;
    if (updatedAt != null && updatedAt! > latest) latest = updatedAt!;
    if (deletedAt != null && deletedAt! > latest) latest = deletedAt!;
    return latest;
  }

  String get formattedContent => content
      .replaceFirst(RegExp('\n{3,}'), '\n\n')
      .replaceFirst(RegExp(r'<!--\s*more\s*-->', caseSensitive: false), '');

  bool get isDeleted => deletedAt != null;

  String? get deletedDate =>
      deletedAt != null ? Util.formatUnixTimestampToLocalDate(deletedAt!, 'yyyy-MM-dd HH:mm') : null;

  Note({
    required this.id,
    required this.userId,
    required this.content,
    required this.isPrivate,
    required this.isLong,
    required this.isMarkdown,
    required this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.dayNoteCount,
    this.user,
    this.tags,
  });

  /// Create a copy of this note with optionally modified fields
  Note copyWith({
    int? id,
    int? userId,
    String? content,
    bool? isPrivate,
    bool? isLong,
    bool? isMarkdown,
    int? createdAt,
    int? updatedAt,
    int? deletedAt,
    int? dayNoteCount,
    User? user,
    List<String>? tags,
  }) {
    return Note(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      content: content ?? this.content,
      isPrivate: isPrivate ?? this.isPrivate,
      isLong: isLong ?? this.isLong,
      isMarkdown: isMarkdown ?? this.isMarkdown,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      dayNoteCount: dayNoteCount ?? this.dayNoteCount,
      user: user ?? this.user,
      tags: tags ?? this.tags,
    );
  }

  factory Note.fromJson(Map<String, dynamic> json) {
    final rawTags = json['tags'];
    final parsedTags = rawTags is String
        ? (rawTags.isEmpty ? <String>[] : rawTags.split(' '))
        : rawTags is List
            ? rawTags.whereType<String>().toList()
            : <String>[];

    return Note(
      id: json['id'],
      userId: json['userId'],
      content: json['content'],
      isPrivate: json['isPrivate'],
      isLong: json['isLong'],
      isMarkdown: json['isMarkdown'],
      createdAt: json['createdAt'],
      updatedAt: json['updatedAt'],
      deletedAt: json['deletedAt'],
      dayNoteCount: json['dayNoteCount'],
      user: json['user'] != null ? User.fromJson(json['user']) : null,
      tags: parsedTags,
    );
  }

  /// Serialize only the text and list metadata needed to render the home page.
  /// User/avatar data and image bytes are intentionally not persisted.
  Map<String, dynamic> toCacheJson() {
    return {
      'id': id,
      'userId': userId,
      'content': content,
      'isPrivate': isPrivate,
      'isLong': isLong,
      'isMarkdown': isMarkdown,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'deletedAt': deletedAt,
      'tags': tags ?? const <String>[],
    };
  }
}
