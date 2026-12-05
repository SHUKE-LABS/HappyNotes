import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../l10n/localizations.dart';

typedef AuthUrlLauncher = Future<bool> Function(Uri url);

/// Opens an OAuth authorize page for the user.
///
/// A browser lets a page open a new tab only from inside the user's tap. The
/// authorize URL is known only after a network round trip, by which time that
/// tap is over, so Safari and other popup blockers silently drop the window.
/// On web this asks for one more tap and opens the page from its handler.
///
/// Throws if the page cannot be opened or the user cancels.
Future<void> openAuthUrl(
  BuildContext context,
  Uri url, {
  @visibleForTesting bool? isWeb,
  @visibleForTesting AuthUrlLauncher? launcher,
}) async {
  final launch = launcher ?? launchUrl;
  if (!(isWeb ?? kIsWeb)) {
    if (!await launch(url)) {
      throw Exception('Could not launch $url');
    }
    return;
  }
  if (!context.mounted) {
    throw Exception('Authorization cancelled');
  }
  final opened = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      title: Text(context.l10n.continueInBrowser),
      content: Text(context.l10n.openAuthorizationPage(url.host)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(context.l10n.cancel),
        ),
        TextButton(
          onPressed: () {
            // The launcher must start inside this tap: no await before it.
            launch(url);
            Navigator.of(dialogContext).pop(true);
          },
          child: Text(context.l10n.open),
        ),
      ],
    ),
  );
  if (opened != true) {
    throw Exception('Authorization cancelled');
  }
}
