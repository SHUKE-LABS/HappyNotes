// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:typed_data';
import 'dart:html' as html;
import '../app_config.dart';

// Web implementation for downloading/saving images
bool downloadImageOnWeb(Uint8List? imageBytes, String imageUrl) {
  try {
    // Check if this is iOS web (Safari or Chrome)
    if (AppConfig.isIOSWeb) {
      // For iOS web, we don't open a new window
      // Instead, the user should use the long-press context menu to save to Photos
      // We just return true to indicate the save option was triggered
      return true;
    }

    // For other browsers, use standard download approach
    if (imageBytes != null) {
      return _downloadImageWithBlob(imageBytes, imageUrl);
    }

    // Fallback for non-iOS browsers: open in new tab
    html.window.open(imageUrl, '_blank');
    return true;
  } catch (e) {
    return false;
  }
}

bool _downloadImageWithBlob(Uint8List imageBytes, String originalUrl) {
  try {
    downloadBytesOnWeb([imageBytes], _getImageFileName(originalUrl), 'image/jpeg');
    return true;
  } catch (e) {
    return false;
  }
}

/// Makes the browser download [parts], joined, as a file named [fileName].
void downloadBytesOnWeb(List<Uint8List> parts, String fileName, String mimeType) {
  final url = html.Url.createObjectUrlFromBlob(html.Blob(parts, mimeType));
  final anchor = html.AnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';

  html.document.body!.children.add(anchor);
  anchor.click();
  anchor.remove();

  // Safari reads the blob only after the click returns.
  Timer(const Duration(minutes: 1), () => html.Url.revokeObjectUrl(url));
}

String _getImageFileName(String imageUrl) {
  try {
    final uri = Uri.parse(imageUrl);
    String filename = uri.pathSegments.last;

    // If no extension, add .jpg
    if (!filename.contains('.')) {
      filename += '.jpg';
    }

    // If filename is empty or just extension, use default
    if (filename.isEmpty || filename.startsWith('.')) {
      filename = 'image.jpg';
    }

    return filename;
  } catch (e) {
    return 'image.jpg';
  }
}
