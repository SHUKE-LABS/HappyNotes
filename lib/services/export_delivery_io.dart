import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the system share sheet with the ZIP in [bytes], named [fileName].
/// Nothing is shared when the stream fails. The file is deleted afterwards.
///
/// [shareOrigin] is where the sheet points to on an iPad, which requires it.
Future<void> deliverExport(
  Stream<Uint8List> bytes,
  String fileName, {
  Rect? shareOrigin,
  @visibleForTesting Future<Directory> Function() temporaryDirectory = getTemporaryDirectory,
  @visibleForTesting Future<ShareResult> Function(ShareParams params)? share,
}) async {
  final directory = await (await temporaryDirectory()).createTemp('export');
  try {
    final file = File('${directory.path}/$fileName');
    final output = await file.open(mode: FileMode.write);
    try {
      await for (final chunk in bytes) {
        await output.writeFrom(chunk);
      }
    } finally {
      await output.close();
    }

    // The sheet returns once the other app has the file; on Android the plugin
    // hands out its own copy.
    await (share ?? SharePlus.instance.share)(ShareParams(
      files: [XFile(file.path, mimeType: 'application/zip')],
      sharePositionOrigin: shareOrigin,
    ));
  } finally {
    await directory.delete(recursive: true);
  }
}
