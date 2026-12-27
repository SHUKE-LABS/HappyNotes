import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/app_config.dart';
import 'package:happy_notes/app_constants.dart';
import 'package:happy_notes/widgets/store_badges.dart';

const _googlePlayUrl = 'https://play.example/happynotes';
const _appStoreUrl = 'https://apps.example/happynotes';

void _configureStoreUrls({
  String googlePlayUrl = _googlePlayUrl,
  String appStoreUrl = _appStoreUrl,
}) {
  AppConfig.setConfigValues({
    AppConstants.googlePlayUrl: googlePlayUrl,
    AppConstants.appStoreUrl: appStoreUrl,
  });
}

Future<void> _pumpBadges(
  WidgetTester tester, {
  bool isWeb = true,
  TargetPlatform? platform,
  bool showBoth = false,
  Future<void> Function(String url, String label)? onOpen,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StoreBadges(
          isWeb: isWeb,
          platform: platform,
          showBoth: showBoth,
          onOpen: onOpen,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(AppConfig.clearConfigOverrides);
  tearDown(AppConfig.clearConfigOverrides);

  test(
      'store URLs are empty by default and available through property accessors',
      () {
    expect(AppConfig.googlePlayUrl, isEmpty);
    expect(AppConfig.appStoreUrl, isEmpty);

    _configureStoreUrls();
    expect(AppConfig.getProperty(AppConstants.googlePlayUrl), _googlePlayUrl);
    expect(AppConfig.getProperty(AppConstants.appStoreUrl), _appStoreUrl);
  });

  test('production settings carry the Play listing and no App Store address',
      () {
    final lines = File('.env.production').readAsLinesSync();

    expect(
      lines,
      contains('GOOGLE_PLAY_URL=https://play.google.com/store/apps/details'
          '?id=com.shukebeta.happynotes'),
    );
    expect(lines, contains('APP_STORE_URL='));
  });

  testWidgets('shows only Google Play for Android web visitors',
      (tester) async {
    _configureStoreUrls();
    await _pumpBadges(tester, platform: TargetPlatform.android);

    expect(find.bySemanticsLabel('Google Play'), findsOneWidget);
    expect(find.bySemanticsLabel('App Store'), findsNothing);
  });

  testWidgets('shows only App Store for iOS web visitors', (tester) async {
    _configureStoreUrls();
    await _pumpBadges(tester, platform: TargetPlatform.iOS);

    expect(find.bySemanticsLabel('Google Play'), findsNothing);
    expect(find.bySemanticsLabel('App Store'), findsOneWidget);
  });

  testWidgets('shows both configured badges for desktop web visitors',
      (tester) async {
    _configureStoreUrls();
    await _pumpBadges(tester, platform: TargetPlatform.macOS);

    expect(find.bySemanticsLabel('Google Play'), findsOneWidget);
    expect(find.bySemanticsLabel('App Store'), findsOneWidget);
  });

  testWidgets('filters a desktop visitor to the configured badge URLs',
      (tester) async {
    _configureStoreUrls(appStoreUrl: '');
    await _pumpBadges(tester, platform: TargetPlatform.windows);

    expect(find.bySemanticsLabel('Google Play'), findsOneWidget);
    expect(find.bySemanticsLabel('App Store'), findsNothing);
  });

  testWidgets('hides badges and unavailable text when URLs are empty',
      (tester) async {
    await _pumpBadges(tester, platform: TargetPlatform.macOS);

    expect(find.bySemanticsLabel('Google Play'), findsNothing);
    expect(find.bySemanticsLabel('App Store'), findsNothing);
    expect(find.textContaining('unavailable'), findsNothing);
  });

  testWidgets('hides badges on native builds even when URLs are configured',
      (tester) async {
    _configureStoreUrls();
    await _pumpBadges(
      tester,
      isWeb: false,
      platform: TargetPlatform.android,
    );

    expect(find.bySemanticsLabel('Google Play'), findsNothing);
    expect(find.bySemanticsLabel('App Store'), findsNothing);
  });

  testWidgets('opens the selected badge URL', (tester) async {
    _configureStoreUrls();
    final opened = <String>[];
    await _pumpBadges(
      tester,
      showBoth: true,
      onOpen: (url, _) async => opened.add(url),
    );

    await tester.tap(find.bySemanticsLabel('Google Play'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('App Store'));
    await tester.pump();

    expect(opened, [_googlePlayUrl, _appStoreUrl]);
  });
}
