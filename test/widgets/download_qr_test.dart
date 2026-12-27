import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/widgets/download_qr.dart';

final _qrCode =
    find.bySemanticsLabel('QR code for the HappyNotes download page');

Future<void> _pumpQr(
  WidgetTester tester, {
  required bool isWeb,
  required TargetPlatform platform,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: DownloadQr(isWeb: isWeb, platform: platform)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final platform in const [
    TargetPlatform.windows,
    TargetPlatform.macOS,
    TargetPlatform.linux,
  ]) {
    testWidgets('shows the code in a ${platform.name} browser', (tester) async {
      await _pumpQr(tester, isWeb: true, platform: platform);

      expect(_qrCode, findsOneWidget);
      expect(find.text('Scan with your phone to get the app'), findsOneWidget);
    });
  }

  for (final (isWeb, platform) in const [
    (true, TargetPlatform.android),
    (true, TargetPlatform.iOS),
    (false, TargetPlatform.android),
    (false, TargetPlatform.iOS),
    (false, TargetPlatform.macOS),
  ]) {
    testWidgets(
        'hides the code on ${platform.name} ${isWeb ? 'browsers' : 'apps'}',
        (tester) async {
      await _pumpQr(tester, isWeb: isWeb, platform: platform);

      expect(_qrCode, findsNothing);
      expect(find.text('Scan with your phone to get the app'), findsNothing);
    });
  }
}
