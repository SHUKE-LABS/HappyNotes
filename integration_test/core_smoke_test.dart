import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/dependency_injection.dart' as di;
import 'package:happy_notes/providers/search_provider.dart';
import 'package:happy_notes/main.dart' as app;
import 'package:happy_notes/services/image_service.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:integration_test/integration_test.dart';
import 'package:provider/provider.dart';
import 'test_helpers/capture_helpers.dart';

const _stateEnvironmentKey = 'HAPPYNOTES_E2E_STATE';
const _usernameEnvironmentKey = 'E2E_SEED_USERNAME';
const _passwordEnvironmentKey = 'E2E_SEED_PASSWORD';
const _evidenceEnvironmentKey = 'HAPPYNOTES_E2E_EVIDENCE_DIR';

const _loginUsernameKey = ValueKey<String>('e2e-login-username');
const _loginPasswordKey = ValueKey<String>('e2e-login-password');
const _loginSubmitKey = ValueKey<String>('e2e-login-submit');
const _newNoteEntryKey = ValueKey<String>('e2e-new-note-entry');
const _noteEditorKey = ValueKey<String>('e2e-note-editor');
const _noteSaveKey = ValueKey<String>('e2e-note-save');

const _uploadFixturePath = 'integration_test/fixtures/upload_smoke.png';
const _uploadFixtureMd5 = '18609e09dd597923184b72ab83f2dddd';
const _uploadTimeout = Duration(seconds: 60);

void main() {
  final stateFile = Platform.environment[_stateEnvironmentKey];
  if (stateFile == null || stateFile.isEmpty) {
    testWidgets(
      'live e2e smoke is opt-in through tool/e2e/run.sh',
      (tester) async {},
      skip: true,
    );
    return;
  }

  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('core note lifecycle smoke test', (tester) async {
    expect(File(stateFile).existsSync(), isTrue,
        reason: 'API e2e state file is missing');

    final username = requiredEnvironment(_usernameEnvironmentKey);
    final password = requiredEnvironment(_passwordEnvironmentKey);
    final evidenceDirectory = Directory(
      '${requiredEnvironment(_evidenceEnvironmentKey)}/app',
    );
    await evidenceDirectory.create(recursive: true);

    final noteContent = 'e2eui${DateTime.now().toUtc().microsecondsSinceEpoch}';

    app.main();
    await pumpUntilFound(tester, find.byKey(_loginUsernameKey));
    await captureAppScreenshot(tester, evidenceDirectory, '01-login');

    await tester.enterText(find.byKey(_loginUsernameKey), username);
    await tester.enterText(find.byKey(_loginPasswordKey), password);
    await tester.tap(find.byKey(_loginSubmitKey));
    await pumpUntilFound(tester, find.byKey(_newNoteEntryKey),
        timeout: const Duration(seconds: 60));

    await tester.tap(find.byKey(_newNoteEntryKey));
    await pumpUntilFound(tester, find.byKey(_noteEditorKey));
    await tester.enterText(find.byKey(_noteEditorKey), noteContent);
    await tester.pump();
    await captureAppScreenshot(tester, evidenceDirectory, '02-note-editor');

    final imageMarkdown = await _uploadFixture();
    expect(imageMarkdown, startsWith('![image]('));
    expect(imageMarkdown, contains(_uploadFixtureMd5));
    expect(imageMarkdown, contains(AppConfig.imgBaseUrl));
    await tester.enterText(
      find.byKey(_noteEditorKey),
      '$noteContent\n\n$imageMarkdown',
    );
    await tester.pump();
    await captureAppScreenshot(tester, evidenceDirectory, '03-image-uploaded');

    await tester.tap(find.byKey(_noteSaveKey));
    await pumpUntilFound(tester, noteListContent(noteContent),
        timeout: const Duration(seconds: 60));
    await captureAppScreenshot(tester, evidenceDirectory, '04-note-created');

    await openSearchTab(tester);
    await searchUntilFound(tester, noteContent);
    await tester.pumpAndSettle();
    await captureAppScreenshot(tester, evidenceDirectory, '05-search-results');

    final searchResultsPage = find.byKey(e2eSearchResultsKey);
    final searchProvider = Provider.of<SearchProvider>(
      tester.element(searchResultsPage),
      listen: false,
    );
    final indexedNote = searchProvider.searchResults.firstWhere(
      (note) => note.content.contains(noteContent),
    );
    final savedNote = await di.locator<NotesService>().get(indexedNote.id);
    expect(savedNote.content, contains('![image]('));
    expect(savedNote.content, contains(_uploadFixtureMd5));
    expect(savedNote.content, contains(imageMarkdown));

    final searchResult = searchResultText(noteContent);
    final noteItem = find.ancestor(
      of: searchResult,
      matching: noteListItems(),
    );
    expect(noteItem, findsOneWidget);
    final slidable = find.ancestor(
      of: noteItem,
      matching: find.byType(Slidable),
    );
    expect(slidable, findsOneWidget);
    await tester.ensureVisible(slidable);
    await tester.pump();
    final slidableRect = tester.getRect(slidable);
    await tester.dragFrom(
      Offset(slidableRect.right - 4, slidableRect.center.dy),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    final deleteAction = find.descendant(
      of: find.byKey(e2eSearchResultsKey),
      matching: find.text('Delete'),
    );
    expect(deleteAction, findsOneWidget);
    await tester.tap(deleteAction);
    await pumpUntilFound(
      tester,
      find.text('Note deleted successfully.'),
      timeout: const Duration(seconds: 60),
    );
    await pumpUntilAbsent(tester, searchResult,
        timeout: const Duration(seconds: 30));
    await captureAppScreenshot(tester, evidenceDirectory, '06-note-deleted');
  });
}

Future<String> _uploadFixture() async {
  final fixture = File(_uploadFixturePath);
  if (!fixture.existsSync()) {
    throw TestFailure('Image uploader fixture is missing: $_uploadFixturePath');
  }

  String? imageMarkdown;
  String? uploadError;
  try {
    await di
        .locator<ImageService>()
        .uploadImage(
          MultipartFile.fromBytes(
            await fixture.readAsBytes(),
            filename: 'upload_smoke.png',
          ),
          (text) => imageMarkdown = text,
          (error) => uploadError = error,
        )
        .timeout(_uploadTimeout);
  } catch (error) {
    uploadError ??= error.toString();
  }

  if (uploadError != null || imageMarkdown == null) {
    throw TestFailure(
      'Image uploader upload failed: ${uploadError ?? 'no Markdown response'}',
    );
  }
  return imageMarkdown!;
}
