import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../theme/happy_theme.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:intl/intl.dart';

import '../app_config.dart';
import '../l10n/localizations.dart';
import 'timezone_helper.dart';

class Util {
  static void showError(
      ScaffoldMessengerState scaffoldMessengerState, String errorMessage) {
    scaffoldMessengerState.showSnackBar(SnackBar(
      content: Text(errorMessage),
      backgroundColor: HappyTheme.warn,
    ));
  }

  static void showAlert(BuildContext context, String title, String message) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(context.l10n.ok),
            ),
          ],
        );
      },
    );
  }

  static void showInfo(
      ScaffoldMessengerState scaffoldMessengerState, String message) {
    scaffoldMessengerState.showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: HappyTheme.ink,
    ));
  }

  static void showInfoDialog(
      BuildContext context, String title, String message) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(context.l10n.ok),
            ),
          ],
        );
      },
    );
  }

  static Future<String?> showInputDialog(
      BuildContext context, String title, String hintText) async {
    TextEditingController controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: !AppConfig.isIOSWeb,
            decoration: InputDecoration(hintText: hintText),
            onSubmitted: (value) {
              Navigator.of(context).pop(controller.text); // Submit on Enter
            },
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(context).pop(controller.text);
              },
              child: Text(context.l10n.ok),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: Text(context.l10n.cancel),
            ),
          ],
        );
      },
    );
  }

  static Future<Map<String, String>?> showKeywordOrTagDialog(
      BuildContext context, String title, String hintText) async {
    TextEditingController controller = TextEditingController();
    return showDialog<Map<String, String>>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            autofocus: !AppConfig.isIOSWeb,
            decoration: InputDecoration(hintText: hintText),
            onSubmitted: (value) {
              // Submit as 'go' action on Enter
              if (controller.text.isNotEmpty) {
                Navigator.of(context)
                    .pop({'action': 'go', 'text': controller.text});
              } else {
                Navigator.of(context).pop(); // Mimic Cancel if empty
              }
            },
          ),
          actions: <Widget>[
            Tooltip(
              // Add Tooltip for Go
              message: context.l10n.navigateToDateOrSearchText,
              child: TextButton(
                onPressed: () {
                  if (controller.text.isNotEmpty) {
                    Navigator.of(context)
                        .pop({'action': 'go', 'text': controller.text});
                  } else {
                    // Optionally show a message that input is needed for go
                    // Or just do nothing / mimic cancel
                    Navigator.of(context).pop();
                  }
                },
                child: Text(context.l10n.go),
              ),
            ),
            Tooltip(
              // Add Tooltip for Cancel
              message: context.l10n.close,
              child: TextButton(
                onPressed: () {
                  Navigator.of(context).pop(); // Returns null for Cancel
                },
                child: Text(context.l10n.cancel),
              ),
            ),
          ],
        );
      },
    );
  }

  static String formatUnixTimestampToLocalDate(
      int unixTimestamp, String strFormat,
      {String? timezone}) {
    final dateTime = DateTime.fromMillisecondsSinceEpoch(unixTimestamp * 1000);

    if (timezone != null) {
      return TimezoneHelper.formatDateTime(dateTime, timezone, strFormat);
    }

    return DateFormat(strFormat).format(dateTime);
  }

  static String getErrorMessage(dynamic apiResult) {
    return '${apiResult['errorCode']}: ${apiResult['message']}';
  }

  static bool isPasteBoardSupported() {
    return kIsWeb ||
        (defaultTargetPlatform == TargetPlatform.android ||
            (defaultTargetPlatform == TargetPlatform.iOS ||
                defaultTargetPlatform == TargetPlatform.linux ||
                defaultTargetPlatform == TargetPlatform.windows ||
                defaultTargetPlatform == TargetPlatform.macOS));
  }

  static bool isImageCompressionSupported() {
    return !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.macOS);
  }

  static Future<Uint8List?> compressImage(
    Uint8List imageData,
    CompressFormat format, {
    int maxPixel = 3333,
  }) async {
    return await FlutterImageCompress.compressWithList(
      imageData,
      minWidth: maxPixel,
      minHeight: maxPixel,
      quality: 85,
      format: format,
    );
  }

  static Stack writeNoteIcon() {
    return Stack(
      children: [
        const Icon(Icons.edit, size: 28),
        Positioned(
          right: 0,
          bottom: 0,
          child: Icon(
              AppConfig.privateNoteOnlyIsEnabled ? Icons.lock : Icons.public,
              size: 12),
        ),
      ],
    );
  }
}
