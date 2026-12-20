enum NoteImportSource {
  fanfou(1),
  mastodon(2);

  const NoteImportSource(this.value);

  final int value;

  static NoteImportSource fromJson(dynamic value) {
    final numeric = _sourceNumber(value);
    return switch (numeric) {
      1 => NoteImportSource.fanfou,
      2 => NoteImportSource.mastodon,
      _ => throw FormatException('Unknown note import source: $value'),
    };
  }
}

enum NoteImportJobState {
  pending(1),
  running(2),
  completed(3),
  failed(4);

  const NoteImportJobState(this.value);

  final int value;

  bool get isActive => this == pending || this == running;

  static NoteImportJobState fromJson(dynamic value) {
    final numeric = _stateNumber(value);
    return switch (numeric) {
      1 => NoteImportJobState.pending,
      2 => NoteImportJobState.running,
      3 => NoteImportJobState.completed,
      4 => NoteImportJobState.failed,
      _ => throw FormatException('Unknown note import state: $value'),
    };
  }
}

class NoteImportProgress {
  const NoteImportProgress({
    required this.id,
    required this.source,
    required this.accountId,
    required this.state,
    this.cursor,
    required this.imported,
    required this.skipped,
    required this.failed,
    this.lastError,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final NoteImportSource source;
  final int accountId;
  final NoteImportJobState state;
  final String? cursor;
  final int imported;
  final int skipped;
  final int failed;
  final String? lastError;
  final int createdAt;
  final int updatedAt;

  factory NoteImportProgress.fromJson(Map<String, dynamic> json) {
    return NoteImportProgress(
      id: _integer(json['id']),
      source: NoteImportSource.fromJson(json['source']),
      accountId: _integer(json['accountId']),
      state: NoteImportJobState.fromJson(json['state']),
      cursor: json['cursor']?.toString(),
      imported: _integer(json['imported']),
      skipped: _integer(json['skipped']),
      failed: _integer(json['failed']),
      lastError: _nonEmptyString(json['lastError']),
      createdAt: _integer(json['createdAt']),
      updatedAt: _integer(json['updatedAt']),
    );
  }
}

int _integer(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

int? _numericValue(dynamic value) {
  if (value is num) return value.toInt();
  final text = value?.toString().trim();
  return int.tryParse(text ?? '');
}

int? _sourceNumber(dynamic value) {
  final numeric = _numericValue(value);
  if (numeric != null) return numeric;

  return switch (value?.toString().trim().toLowerCase()) {
    'fanfou' => 1,
    'mastodon' => 2,
    _ => null,
  };
}

int? _stateNumber(dynamic value) {
  final numeric = _numericValue(value);
  if (numeric != null) return numeric;

  return switch (value?.toString().trim().toLowerCase()) {
    'pending' => 1,
    'running' => 2,
    'completed' => 3,
    'failed' => 4,
    _ => null,
  };
}

String? _nonEmptyString(dynamic value) {
  final text = value?.toString();
  return text == null || text.isEmpty ? null : text;
}
