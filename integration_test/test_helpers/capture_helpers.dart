import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const appBoundaryKey = ValueKey<String>('e2e-app-boundary');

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
