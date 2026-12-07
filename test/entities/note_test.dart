import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/note.dart';

Map<String, dynamic> _noteJson({int? dayNoteCount}) => {
      'id': 1,
      'userId': 7,
      'content': 'A note',
      'isPrivate': false,
      'isLong': false,
      'isMarkdown': false,
      'createdAt': 1700000000,
      if (dayNoteCount != null) 'dayNoteCount': dayNoteCount,
    };

void main() {
  test('parses dayNoteCount when supplied by the API', () {
    final note = Note.fromJson(_noteJson(dayNoteCount: 10));

    expect(note.dayNoteCount, 10);
  });

  test('leaves dayNoteCount null when it is absent', () {
    final note = Note.fromJson(_noteJson());

    expect(note.dayNoteCount, isNull);
  });
}
