import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const appBoundaryKey = ValueKey<String>('e2e-app-boundary');
const e2eSearchNavigationKey = ValueKey<String>('e2e-nav-search');
const e2eSearchEntryKey = ValueKey<String>('e2e-search-entry');
const e2eSearchResultsKey = ValueKey<String>('e2e-search-results-page');
const _useScreenshotDriver = bool.fromEnvironment(
  'LISTING_CAPTURE_USE_DRIVER',
);

String requiredEnvironment(String key) {
  final value = Platform.environment[key];
  if (value == null || value.trim().isEmpty) {
    throw StateError('$key must be set by the runner');
  }
  return value;
}

Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  await pumpUntil(
    tester,
    () => finder.evaluate().isNotEmpty,
    timeout: timeout,
  );
}

Future<void> pumpUntilAbsent(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  await pumpUntil(
    tester,
    () => finder.evaluate().isEmpty,
    timeout: timeout,
  );
}

Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  required Duration timeout,
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (!DateTime.now().isBefore(deadline)) {
      throw TestFailure('Timed out waiting for the expected UI state');
    }
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> captureAppScreenshot(
  WidgetTester tester,
  Directory evidenceDirectory,
  String name, {
  double pixelRatio = 1.0,
}) async {
  if (_useScreenshotDriver) {
    await IntegrationTestWidgetsFlutterBinding.instance.takeScreenshot(name);
    return;
  }

  final boundaryFinder = find.byKey(appBoundaryKey);
  expect(boundaryFinder, findsOneWidget);

  final boundary = tester.renderObject<RenderRepaintBoundary>(boundaryFinder);
  final image = await boundary.toImage(pixelRatio: pixelRatio);
  try {
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('Could not encode screenshot $name');
    }

    final file = File('${evidenceDirectory.path}/$name.png');
    await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
    expect(file.existsSync(), isTrue,
        reason: 'Screenshot was not written: ${file.path}');
  } finally {
    image.dispose();
  }
}

Future<void> openSearchTab(WidgetTester tester) async {
  final searchNavigation = find.byKey(e2eSearchNavigationKey);
  await pumpUntilFound(tester, searchNavigation);
  expect(searchNavigation, findsOneWidget);
  await tester.tap(searchNavigation);
  await pumpUntilFound(tester, find.byKey(e2eSearchEntryKey));
}

Future<void> searchUntilFound(WidgetTester tester, String query) async {
  final deadline = DateTime.now().add(const Duration(seconds: 90));
  final searchEntry = find.byKey(e2eSearchEntryKey);

  while (DateTime.now().isBefore(deadline)) {
    await tester.tap(searchEntry);
    await tester.enterText(searchEntry, query);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await pumpUntil(
      tester,
      () =>
          find.byKey(e2eSearchResultsKey).evaluate().isNotEmpty &&
          (searchResultText(query).evaluate().isNotEmpty ||
              find
                  .descendant(
                    of: find.byKey(e2eSearchResultsKey),
                    matching: find.text('No notes found matching your query.'),
                  )
                  .evaluate()
                  .isNotEmpty),
      timeout: const Duration(seconds: 30),
    );

    if (searchResultText(query).evaluate().isNotEmpty) {
      return;
    }

    final searchResultsPage = find.byKey(e2eSearchResultsKey);
    Navigator.of(tester.element(searchResultsPage)).pop();
    await pumpUntil(
      tester,
      () =>
          searchResultsPage.evaluate().isEmpty &&
          searchEntry.evaluate().isNotEmpty,
      timeout: const Duration(seconds: 5),
    );
    await tester.ensureVisible(searchEntry);
    await tester.pump();
  }

  throw TestFailure(
      'Timed out waiting for the note to appear in search results');
}

Finder searchResultText(String query) {
  return find.descendant(
    of: find.byKey(e2eSearchResultsKey),
    matching: noteListContent(query),
  );
}

Finder noteListContent(String query) {
  return find.descendant(
    of: noteListItems(),
    matching: find.textContaining(query),
  );
}

Finder noteListItems() {
  return find.byWidgetPredicate((widget) {
    final key = widget.key;
    return key is ValueKey<String> &&
        key.value.startsWith('e2e-note-list-item-');
  });
}
