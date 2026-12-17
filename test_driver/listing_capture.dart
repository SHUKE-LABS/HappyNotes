import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final evidencePath = Platform.environment['LISTING_CAPTURE_EVIDENCE_DIR'];
  if (evidencePath == null || evidencePath.isEmpty) {
    throw StateError('LISTING_CAPTURE_EVIDENCE_DIR must be set by the runner');
  }

  final evidenceDirectory = Directory(evidencePath);
  await evidenceDirectory.create(recursive: true);
  await integrationDriver(
    onScreenshot: (name, bytes, [_]) async {
      final file = File('${evidenceDirectory.path}/$name.png');
      await file.writeAsBytes(bytes, flush: true);
      return true;
    },
  );
}
