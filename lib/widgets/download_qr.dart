import 'package:flutter/foundation.dart' show TargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../l10n/localizations.dart';
import '../services/legal_link_launcher.dart' show happyNotesHomeUrl;
import 'store_badges.dart';

/// A QR code that takes a desktop reader to the app on a phone. It encodes
/// [happyNotesHomeUrl], never a store address, so it stays valid when a store
/// is added. Hidden on phones, which cannot scan their own screen.
class DownloadQr extends StatelessWidget {
  final bool isWeb;
  final TargetPlatform? platform;

  const DownloadQr({super.key, this.isWeb = kIsWeb, this.platform});

  /// Four logical pixels for each of the code's 37 modules.
  static const double _size = 148;

  @override
  Widget build(BuildContext context) {
    if (!isDesktopBrowser(isWeb: isWeb, platform: platform)) {
      return const SizedBox.shrink();
    }

    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // The asset has its own white background and quiet zone, so it scans
          // in the dark theme too.
          SvgPicture.asset(
            'assets/store/happynotes_qr.svg',
            width: _size,
            height: _size,
            semanticsLabel: l10n.downloadQrLabel,
          ),
          const SizedBox(width: 16),
          Flexible(child: Text(l10n.scanToGetApp)),
        ],
      ),
    );
  }
}
