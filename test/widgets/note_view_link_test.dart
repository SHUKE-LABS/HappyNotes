// These platform-interface imports are used to install a test URL launcher.
// ignore_for_file: depend_on_referenced_packages

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/entities/note.dart';
import 'package:happy_notes/models/note_model.dart';
import 'package:happy_notes/providers/linked_notes_provider.dart';
import 'package:happy_notes/screens/components/note_view.dart';
import 'package:happy_notes/services/notes_services.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:provider/provider.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _NoopLinkedProvider extends LinkedNotesProvider {
  _NoopLinkedProvider() : super(NotesService());

  @override
  Future<void> loadLinkedNotes(int parentNoteId) async {}
}

class _FakeUrlLauncher extends Fake
    with MockPlatformInterfaceMixin
    implements UrlLauncherPlatform {
  String? launchedUrl;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launch(
    String url, {
    required bool useSafariVC,
    required bool useWebView,
    required bool enableJavaScript,
    required bool enableDomStorage,
    required bool universalLinksOnly,
    required Map<String, String> headers,
    String? webOnlyWindowName,
  }) async {
    launchedUrl = url;
    return true;
  }

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launchedUrl = url;
    return true;
  }

  @override
  Future<void> closeWebView() async {}

  @override
  Future<bool> supportsMode(PreferredLaunchMode mode) async => true;

  @override
  Future<bool> supportsCloseForMode(PreferredLaunchMode mode) async => true;
}

Note _note() => Note(
      id: 42,
      userId: 7,
      content: '[Read the source](https://example.com/source)',
      isPrivate: false,
      isLong: false,
      isMarkdown: true,
      createdAt: 1700000000,
    );

void main() {
  testWidgets('markdown links launch through the platform URL launcher',
      (tester) async {
    final previous = UrlLauncherPlatform.instance;
    final launcher = _FakeUrlLauncher();
    UrlLauncherPlatform.instance = launcher;
    final noteModel = NoteModel(isPrivate: false, isMarkdown: true);
    final linkedProvider = _NoopLinkedProvider();
    addTearDown(() {
      UrlLauncherPlatform.instance = previous;
      noteModel.dispose();
      linkedProvider.dispose();
    });

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<NoteModel>.value(value: noteModel),
          ChangeNotifierProvider<LinkedNotesProvider>.value(
            value: linkedProvider,
          ),
        ],
        child: MaterialApp(
          theme: HappyTheme.light(),
          home: Scaffold(body: NoteView(note: _note())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Read the source'));
    await tester.pump();
    expect(launcher.launchedUrl, 'https://example.com/source');
  });
}
