import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/main.dart' as app;
import 'package:happy_notes/screens/components/memory_list.dart';
import 'package:happy_notes/screens/main_menu.dart';
import 'package:happy_notes/screens/memories/memories_on_day.dart';
import 'package:happy_notes/screens/navigation/bottom_navigation.dart';
import 'package:happy_notes/screens/note_detail/note_detail.dart';
import 'package:happy_notes/screens/search/search_results_page.dart';
import 'package:happy_notes/screens/tag_notes/tag_notes.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers/capture_helpers.dart';

const String _planKey = 'LISTING_CAPTURE_PLAN';
const String _passwordKey = 'LISTING_PASSWORD';
const String _evidenceKey = 'LISTING_CAPTURE_EVIDENCE_DIR';

const String _definedPlan = String.fromEnvironment(_planKey);
const String _definedPassword = String.fromEnvironment(_passwordKey);
const String _definedEvidence = String.fromEnvironment(_evidenceKey);

const Duration _networkTimeout = Duration(seconds: 90);

/// One screen of the listing. [open] shows it, and [arrange] scrolls it into
/// place after each change of the screen size.
class _Scene {
  final Future<void> Function() open;
  final Future<void> Function()? arrange;

  const _Scene(this.open, {this.arrange});
}

void main() {
  final String plan = _value(_planKey, _definedPlan);
  if (plan.isEmpty) {
    testWidgets(
      'listing capture is opt-in through tool/listings/run.sh or run_ipad.sh',
      (WidgetTester tester) async {},
      skip: true,
    );
    return;
  }

  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('capture the listing scenes from the real app',
      (WidgetTester tester) async {
    final _Capture capture = _Capture(
      tester,
      jsonDecode(plan) as Map<String, dynamic>,
      Directory(_value(_evidenceKey, _definedEvidence)),
    );
    addTearDown(tester.view.reset);
    await capture.signIn(_value(_passwordKey, _definedPassword));

    final Map<String, _Scene> scenes = capture.scenes();
    expect(capture.plan['scenes'], unorderedEquals(scenes.keys));
    for (final MapEntry<String, _Scene> scene in scenes.entries) {
      await capture.captureScene(scene.key, scene.value);
    }
  });
}

/// Values come from the environment on Linux and from defines on iOS, where an
/// app does not get the environment of the runner.
String _value(String key, String defined) =>
    defined.isNotEmpty ? defined : Platform.environment[key] ?? '';

class _Capture {
  final WidgetTester tester;
  final Map<String, dynamic> plan;
  final Directory evidence;

  late final MainMenuState _menu;
  late final NavigatorState _navigator;

  _Capture(this.tester, this.plan, this.evidence);

  Map<String, dynamic> get _profiles =>
      plan['profiles'] as Map<String, dynamic>;

  String _text(String key) => plan[key] as String;

  Map<String, _Scene> scenes() {
    return <String, _Scene>{
      '1-memories': _Scene(
        () => _openTab(indexMemories, find.byType(MemoryPostcard)),
        arrange: _showFiveYearsAgo,
      ),
      '2-sync': _Scene(
        () => _openTab(indexSettings, find.byIcon(Icons.view_list_outlined)),
        // The last row of the sync card at the bottom keeps the plan, the
        // account and the version rows below it off the screen.
        arrange: () => _scrollTo(
          find.byIcon(Icons.archive_outlined),
          alignment: 0.95,
        ),
      ),
      '8-private': _Scene(() => _openTab(indexNotes, noteListItems())),
      '3-backfill': _Scene(
        () => _openPage(
          MemoriesOnDay(date: DateTime.parse(_text('photoDay'))),
          noteListItems(),
        ),
      ),
      '5-linked': _Scene(
        () => _openPage(
          NoteDetail(noteId: plan['linkedNoteId'] as int),
          noteListItems(),
        ),
      ),
      '6-tag': _Scene(
        () => _openPage(
          TagNotes(tag: _text('tag'), myNotesOnly: true),
          noteListItems(),
        ),
      ),
      '7-day': _Scene(
        () => _openPage(
          MemoriesOnDay(date: DateTime.parse(_text('dayPage'))),
          noteListItems(),
        ),
      ),
      // Last, so that the search index has had the most time to catch up.
      '4-search': _Scene(_openSearchResults),
    };
  }

  Future<void> signIn(String password) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    // The run before this one was signed in as the account of another language.
    await preferences.clear();
    await preferences.setString('app_locale', _text('language'));
    await preferences.setBool('app_locale_auto_detect', false);
    await preferences.setString('app_theme_mode', 'light');
    _resize(_profiles.values.first as Map<String, dynamic>, captioned: false);

    app.main();
    final Finder username =
        find.byKey(const ValueKey<String>('e2e-login-username'));
    await pumpUntilFound(tester, username);
    await tester.enterText(username, _text('username'));
    await tester.enterText(
      find.byKey(const ValueKey<String>('e2e-login-password')),
      password,
    );
    await tester.tap(find.byKey(const ValueKey<String>('e2e-login-submit')));
    await pumpUntilFound(tester, find.byType(MainMenu),
        timeout: _networkTimeout);
    _menu = tester.state<MainMenuState>(find.byType(MainMenu));
    _navigator = Navigator.of(_menu.context);
  }

  /// Captures [scene] at every size: the full screen, and the shorter screen
  /// that goes under the caption band.
  Future<void> captureScene(String name, _Scene scene) async {
    await scene.open();
    for (final MapEntry<String, dynamic> profile in _profiles.entries) {
      final Map<String, dynamic> sizes = profile.value as Map<String, dynamic>;
      for (final bool captioned in <bool>[false, true]) {
        final Size size = _resize(sizes, captioned: captioned);
        await tester.pumpAndSettle();
        await scene.arrange?.call();
        await _waitForImages();
        expect(
          tester.renderObject<RenderBox>(find.byKey(appBoundaryKey)).size,
          size,
        );
        final String kind = captioned ? 'short' : 'full';
        await captureAppScreenshot(
          tester,
          evidence,
          '${profile.key}-$name-$kind',
          pixelRatio: tester.view.devicePixelRatio,
        );
      }
    }
    _navigator.popUntil((Route<dynamic> route) => route.isFirst);
    await tester.pumpAndSettle();
  }

  /// Sets the size of the app body and returns it in logical pixels.
  Size _resize(Map<String, dynamic> sizes, {required bool captioned}) {
    final int band = captioned ? sizes['bandHeight'] as int : 0;
    final int statusBar = sizes['statusBarHeight'] as int? ?? 0;
    final Size physicalSize = Size(
      (sizes['width'] as int).toDouble(),
      ((sizes['height'] as int) - band - statusBar).toDouble(),
    );
    final double pixelRatio = (sizes['pixelRatio'] as int).toDouble();
    tester.view.physicalSize = physicalSize;
    tester.view.devicePixelRatio = pixelRatio;
    // No status bar is drawn over the app here, so it needs no room for one.
    tester.view.padding = FakeViewPadding.zero;
    tester.view.viewPadding = FakeViewPadding.zero;
    return physicalSize / pixelRatio;
  }

  Future<void> _openTab(int index, Finder content) async {
    _menu.switchToPage(index);
    await pumpUntilFound(tester, content, timeout: _networkTimeout);
    await tester.pumpAndSettle();
  }

  Future<void> _openPage(Widget page, Finder content) async {
    _navigator.push(MaterialPageRoute<void>(builder: (_) => page));
    await pumpUntilFound(tester, content, timeout: _networkTimeout);
    await tester.pumpAndSettle();
  }

  /// The search shares no word with the notes it must find, so this only passes
  /// when the server searches by meaning.
  Future<void> _openSearchResults() async {
    // Markdown notes are drawn as RichText.
    final Finder expected = find.descendant(
      of: find.byKey(e2eSearchResultsKey),
      matching: find.textContaining(_text('searchText'), findRichText: true),
    );
    final DateTime deadline = DateTime.now().add(_networkTimeout);
    while (true) {
      _navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => SearchResultsPage(query: _text('query')),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      if (expected.evaluate().isNotEmpty) return;
      if (DateTime.now().isAfter(deadline)) {
        throw TestFailure('Timed out: the search by meaning found no note. '
            'Is semantic search on at this server?');
      }
      _navigator.pop();
      await tester.pump(const Duration(seconds: 3));
    }
  }

  Future<void> _showFiveYearsAgo() async {
    final Finder card = find.ancestor(
      of: find.textContaining(_text('memoryText')),
      matching: find.byType(MemoryPostcard),
    );
    final Finder list = find
        .descendant(
          of: find.byType(MemoryList),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(card, 200, scrollable: list);
    await _scrollTo(card, alignment: 0.55);
  }

  Future<void> _scrollTo(Finder target, {required double alignment}) async {
    await Scrollable.ensureVisible(
      tester.element(target),
      alignment: alignment,
    );
    await tester.pumpAndSettle();
  }

  Future<void> _waitForImages() async {
    await pumpUntil(
      tester,
      () => tester
          .widgetList<RawImage>(find.byType(RawImage))
          .every((RawImage image) => image.image != null),
      timeout: _networkTimeout,
    );
    await tester.pumpAndSettle();
  }
}
