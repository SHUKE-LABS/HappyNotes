import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'web_download_stub.dart' if (dart.library.html) 'web_download_impl.dart';

/// Downloads the ZIP in [bytes] in the browser as [fileName]. Nothing is
/// downloaded when the stream fails. [shareOrigin] has no use here.
Future<void> deliverExport(Stream<Uint8List> bytes, String fileName, {Rect? shareOrigin}) async {
  downloadBytesOnWeb(await bytes.toList(), fileName, 'application/zip');
}
