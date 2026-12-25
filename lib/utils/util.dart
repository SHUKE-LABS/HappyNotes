import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../theme/happy_theme.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:intl/intl.dart';

import '../app_config.dart';
import '../l10n/localizations.dart';
import '../theme/happy_colors.dart';
import 'timezone_helper.dart';
import '../widgets/happy_dialog.dart';
import '../widgets/sparrow.dart';

class Util {
  static void showError(
      ScaffoldMessengerState scaffoldMessengerState, String errorMessage) {
    scaffoldMessengerState.showSnackBar(SnackBar(
      content: Text(errorMessage),
      backgroundColor: HappyColors.of(scaffoldMessengerState.context).warn,
    ));
  }

  /// The message to show for a failed API request: [error] as text, or
  /// [fallback] when there is none. A request that got no response has no
  /// message from the API, so it gets a localized one.
  static String requestErrorMessage(Object? error, AppLocalizations l10n,
      {required String fallback}) {
    if (error is DioException && error.response == null) {
      return l10n.serverUnreachable;
    }
    return error?.toString() ?? fallback;
  }

  /// How long ago [time] was, for example "5 min ago".
  static String formatRelativeTime(DateTime time, AppLocalizations l10n) {
    final diff = DateTime.now().difference(time);
    if (diff.inSeconds < 60) return l10n.justNow;
    if (diff.inMinutes < 60) return l10n.minutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return l10n.hoursAgo(diff.inHours);
    if (diff.inDays == 1) return l10n.yesterday;
    return l10n.daysAgo(diff.inDays);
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
      backgroundColor: HappyColors.of(scaffoldMessengerState.context).ink,
    ));
  }

  static void showSaveSuccess(
      ScaffoldMessengerState scaffoldMessengerState, String message,
      {HappyColors? colors}) {
    final palette = colors ?? HappyColors.of(scaffoldMessengerState.context);
    scaffoldMessengerState.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Sparrow(pose: SparrowPose.chirping, size: 64),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: palette.ink),
              ),
            ),
          ],
        ),
        backgroundColor: palette.accentSoft,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.fromLTRB(6, 8, 12, 8),
        shape: const RoundedRectangleBorder(
          borderRadius: HappyTheme.inputRadius,
        ),
      ),
    );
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
    BuildContext context,
    String title,
    String hintText, {
    bool showNotePrefix = false,
    TextInputType? keyboardType,
    String? goTooltip,
  }) async {
    return showDialog<Map<String, String>>(
      context: context,
      builder: (_) => _KeywordOrTagDialog(
        title: title,
        hintText: hintText,
        showNotePrefix: showNotePrefix,
        keyboardType: keyboardType,
        goTooltip: goTooltip,
      ),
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

class _KeywordOrTagDialog extends StatefulWidget {
  const _KeywordOrTagDialog({
    required this.title,
    required this.hintText,
    required this.showNotePrefix,
    required this.keyboardType,
    required this.goTooltip,
  });

  final String title;
  final String hintText;
  final bool showNotePrefix;
  final TextInputType? keyboardType;
  final String? goTooltip;

  @override
  State<_KeywordOrTagDialog> createState() => _KeywordOrTagDialogState();
}

class _KeywordOrTagDialogState extends State<_KeywordOrTagDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.isNotEmpty) {
      Navigator.of(context).pop({
        'action': 'go',
        'text': _controller.text,
      });
    } else {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    Widget goButton = FilledButton(
      onPressed: _submit,
      style: FilledButton.styleFrom(
        backgroundColor: colors.accent,
        foregroundColor: colors.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: HappyTheme.pillRadius,
        ),
      ),
      child: Text(context.l10n.go),
    );
    if (widget.goTooltip != null) {
      goButton = Tooltip(message: widget.goTooltip, child: goButton);
    }

    return HappyDialog(
      title: widget.title,
      content: TextField(
        controller: _controller,
        autofocus: !AppConfig.isIOSWeb,
        keyboardType: widget.keyboardType ??
            (widget.showNotePrefix ? TextInputType.number : TextInputType.text),
        textInputAction: TextInputAction.done,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontFamily: 'Space Mono',
              color: colors.ink,
            ),
        decoration: InputDecoration(
          hintText: widget.hintText,
          prefixText: widget.showNotePrefix ? '#' : null,
          prefixStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontFamily: 'Space Mono',
                color: colors.accent,
              ),
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        const SizedBox(width: 8),
        goButton,
      ],
    );
  }
}
