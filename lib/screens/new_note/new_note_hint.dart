import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../l10n/localizations.dart';
import '../../services/seq_logger.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';

/// A way to open the composer that is explained until the user dismisses it.
/// Each one is remembered separately on the device.
enum NewNoteHint {
  addMemory('hideAddMemoryHint'),
  comment('hideCommentHint');

  const NewNoteHint(this.preferenceKey);

  final String preferenceKey;

  /// Whether the hint is still to be shown. False when that cannot be read.
  Future<bool> shouldShow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return !(prefs.getBool(preferenceKey) ?? false);
    } catch (e) {
      SeqLogger.severe('Failed to read $preferenceKey: $e');
      return false;
    }
  }

  /// Stops the hint from being shown again.
  Future<void> dismiss() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(preferenceKey, true);
    } catch (e) {
      SeqLogger.severe('Failed to write $preferenceKey: $e');
    }
  }
}

/// The hint above the editor. Its text scrolls when [maxHeight] is too small.
class NewNoteHintBanner extends StatelessWidget {
  final String text;
  final double maxHeight;
  final VoidCallback onDismiss;

  const NewNoteHintBanner({
    Key? key,
    required this.text,
    required this.maxHeight,
    required this.onDismiss,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    // Counts as part of the editor, so a tap here keeps the keyboard open.
    return TextFieldTapRegion(
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: colors.accentSoft,
          borderRadius: HappyTheme.smallRadius,
        ),
        padding: const EdgeInsets.only(left: 12),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  text,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.ink,
                        height: 1.3,
                      ),
                ),
              ),
            ),
            TextButton(
              onPressed: onDismiss,
              child: Text(context.l10n.gotIt),
            ),
          ],
        ),
      ),
    );
  }
}
