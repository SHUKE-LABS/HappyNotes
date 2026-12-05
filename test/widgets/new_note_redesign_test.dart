import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/screens/new_note/new_note.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    await di.locator.reset();
    di.init();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    await di.locator.reset();
  });

  Future<void> pumpNewNote(WidgetTester tester, NewNote newNote) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: newNote,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('keeps dated title and editor save/privacy keys', (tester) async {
    await pumpNewNote(
      tester,
      NewNote(
        isPrivate: true,
        date: DateTime(2026, 12, 5),
      ),
    );

    expect(find.text('Private note on 05-Dec-2026'), findsOneWidget);
    expect(
        find.byKey(const ValueKey<String>('e2e-note-editor')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('e2e-note-save')), findsOneWidget);
    expect(find.byIcon(Icons.lock), findsOneWidget);
  });

  testWidgets('restores a draft but skips it when an initial tag is supplied',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'happy_notes_draft': jsonEncode(<String, Object>{
        'content': 'restored draft',
        'isPrivate': false,
        'isMarkdown': true,
        'savedAt': DateTime.now().toIso8601String(),
      }),
    });

    await pumpNewNote(tester, const NewNote(isPrivate: true));
    expect(
      tester
          .widget<TextField>(find.byKey(
            const ValueKey<String>('e2e-note-editor'),
          ))
          .controller
          ?.text,
      'restored draft',
    );
    expect(find.textContaining('Draft restored from'), findsOneWidget);

    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .removeCurrentSnackBar();
    await tester.pump();
    await pumpNewNote(
      tester,
      const NewNote(
        key: ValueKey<String>('initial-tag-note'),
        isPrivate: true,
        initialTag: 'work',
      ),
    );
    expect(find.textContaining('Draft restored from'), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(
            const ValueKey<String>('e2e-note-editor'),
          ))
          .controller
          ?.text,
      '#work ',
    );
  });
}
