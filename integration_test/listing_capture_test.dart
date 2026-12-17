import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/main.dart' as app;
import 'package:intl/intl.dart';
import 'package:integration_test/integration_test.dart';

import 'test_helpers/capture_helpers.dart';

const _usernameEnvironmentKey = 'LISTING_USERNAME';
const _passwordEnvironmentKey = 'LISTING_PASSWORD';
const _captureDateEnvironmentKey = 'LISTING_CAPTURE_DATE';
const _evidenceEnvironmentKey = 'LISTING_CAPTURE_EVIDENCE_DIR';
const _profileEnvironmentKey = 'LISTING_CAPTURE_PROFILE';

const _loginUsernameKey = ValueKey<String>('e2e-login-username');
const _loginPasswordKey = ValueKey<String>('e2e-login-password');
const _loginSubmitKey = ValueKey<String>('e2e-login-submit');
const _newNoteEntryKey = ValueKey<String>('e2e-new-note-entry');
const _noteEditorKey = ValueKey<String>('e2e-note-editor');

class _ListingCaptureProfile {
  final String name;
  final Size logicalViewport;
  final Size physicalViewport;
  final double pixelRatio;

  const _ListingCaptureProfile({
    required this.name,
    required this.logicalViewport,
    required this.physicalViewport,
    required this.pixelRatio,
  });

  String outputName(String scene) =>
      name == 'iphone-6.9' ? '$scene.raw' : '$name-$scene';
}

const _iphoneProfile = _ListingCaptureProfile(
  name: 'iphone-6.9',
  logicalViewport: Size(440, 897),
  physicalViewport: Size(1320, 2691),
  pixelRatio: 3.0,
);

const _ipadProfile = _ListingCaptureProfile(
  name: 'ipad-13',
  logicalViewport: Size(1032, 1376),
  physicalViewport: Size(2064, 2752),
  pixelRatio: 2.0,
);

const _markdownSample = '''# A gentle Saturday

**Three small joys**

- Coffee on the balcony
- A chapter before lunch
- Time to make plans slowly

> Small rituals make a day feel like yours.

#journaling #weekend''';

void main() {
  final evidencePath = Platform.environment[_evidenceEnvironmentKey];
  if (evidencePath == null || evidencePath.isEmpty) {
    testWidgets(
      'listing capture is opt-in through tool/listings/run.sh or run_ipad.sh',
      (tester) async {},
      skip: true,
    );
    return;
  }

  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('capture listing scenes from the real Flutter UI',
      (tester) async {
    final profile = _captureProfile();
    final username = requiredEnvironment(_usernameEnvironmentKey);
    final password = requiredEnvironment(_passwordEnvironmentKey);
    final captureDate =
        DateTime.parse(requiredEnvironment(_captureDateEnvironmentKey));
    final evidenceDirectory = Directory(evidencePath);
    await evidenceDirectory.create(recursive: true);

    final view = tester.view;
    view.physicalSize = profile.physicalViewport;
    view.devicePixelRatio = profile.pixelRatio;
    addTearDown(() {
      view.resetPhysicalSize();
      view.resetDevicePixelRatio();
    });

    app.main();
    await pumpUntilFound(tester, find.byKey(_loginUsernameKey));
    await tester.enterText(find.byKey(_loginUsernameKey), username);
    await tester.enterText(find.byKey(_loginPasswordKey), password);
    await tester.tap(find.byKey(_loginSubmitKey));
    await pumpUntilFound(
      tester,
      find.byKey(_newNoteEntryKey),
      timeout: const Duration(seconds: 90),
    );

    await tester.tap(find.byIcon(Icons.calendar_month_outlined));
    await pumpUntilFound(
      tester,
      find.textContaining('Golden-hour walk'),
      timeout: const Duration(seconds: 90),
    );
    await tester.tap(find.textContaining('Golden-hour walk').first);
    await pumpUntilFound(
      tester,
      find.byTooltip('Previous Day'),
      timeout: const Duration(seconds: 60),
    );
    await pumpUntilFound(
      tester,
      find.textContaining(DateFormat('MMM d, yyyy').format(captureDate)),
      timeout: const Duration(seconds: 30),
    );
    await pumpUntilFound(
      tester,
      find.textContaining('Golden-hour walk'),
      timeout: const Duration(seconds: 60),
    );
    _expectViewport(tester, profile.logicalViewport);
    await captureAppScreenshot(
      tester,
      evidenceDirectory,
      profile.outputName('day-view'),
      pixelRatio: profile.pixelRatio,
    );

    await tester.tap(find.text('Add Memory'));
    await pumpUntilFound(
      tester,
      find.byKey(_noteEditorKey),
      timeout: const Duration(seconds: 30),
    );
    await tester.tap(find.text('M↓'));
    await tester.pump();
    await tester.enterText(find.byKey(_noteEditorKey), _markdownSample);
    await tester.pump();
    _expectViewport(tester, profile.logicalViewport);
    await captureAppScreenshot(
      tester,
      evidenceDirectory,
      profile.outputName('note-editor'),
      pixelRatio: profile.pixelRatio,
    );

    await tester.pageBack();
    await pumpUntilFound(
      tester,
      find.text('Unsaved changes'),
      timeout: const Duration(seconds: 30),
    );
    await tester.tap(find.text('Yes'));
    await pumpUntilAbsent(
      tester,
      find.byKey(_noteEditorKey),
      timeout: const Duration(seconds: 90),
    );

    await tester.pageBack();
    await pumpUntilAbsent(
      tester,
      find.byTooltip('Previous Day'),
      timeout: const Duration(seconds: 30),
    );
    final tagsNavigation = find.text('Tags');
    await pumpUntilFound(tester, tagsNavigation,
        timeout: const Duration(seconds: 30));
    expect(tagsNavigation, findsOneWidget);
    await tester.tap(tagsNavigation);
    await pumpUntilFound(
      tester,
      find.text('walks'),
      timeout: const Duration(seconds: 90),
    );
    _expectViewport(tester, profile.logicalViewport);
    await captureAppScreenshot(
      tester,
      evidenceDirectory,
      profile.outputName('tags'),
      pixelRatio: profile.pixelRatio,
    );

    const searchQuery = 'Golden-hour walk';
    await openSearchTab(tester);
    await searchUntilFound(tester, searchQuery);
    expect(
      searchResultText(searchQuery),
      findsAtLeastNWidgets(1),
      reason: 'the listing search capture must show a real seeded result',
    );
    await tester.pumpAndSettle();
    _expectViewport(tester, profile.logicalViewport);
    await captureAppScreenshot(
      tester,
      evidenceDirectory,
      profile.outputName('search'),
      pixelRatio: profile.pixelRatio,
    );
  });
}

_ListingCaptureProfile _captureProfile() {
  switch (Platform.environment[_profileEnvironmentKey] ?? _iphoneProfile.name) {
    case 'iphone-6.9':
      return _iphoneProfile;
    case 'ipad-13':
      return _ipadProfile;
    default:
      throw StateError(
        '$_profileEnvironmentKey must be iphone-6.9 or ipad-13',
      );
  }
}

void _expectViewport(WidgetTester tester, Size logicalViewport) {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(appBoundaryKey),
  );
  expect(boundary.size, logicalViewport);
}
