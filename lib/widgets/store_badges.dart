import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../app_config.dart';
import '../l10n/localizations.dart';
import '../services/legal_link_launcher.dart';
import '../theme/happy_theme.dart';

/// Whether the app runs in a browser on a computer, not on a phone or tablet.
bool isDesktopBrowser({required bool isWeb, TargetPlatform? platform}) {
  final currentPlatform = platform ?? defaultTargetPlatform;
  return isWeb &&
      currentPlatform != TargetPlatform.android &&
      currentPlatform != TargetPlatform.iOS;
}

/// Official store badges for the web-to-native-app entry points.
class StoreBadges extends StatelessWidget {
  final bool isWeb;
  final TargetPlatform? platform;
  final bool showBoth;
  final LegalLinkLauncher? urlLauncher;
  final Future<void> Function(String url, String label)? onOpen;

  const StoreBadges({
    super.key,
    this.isWeb = kIsWeb,
    this.platform,
    this.showBoth = false,
    this.urlLauncher,
    this.onOpen,
  });

  static bool get hasConfiguredUrl =>
      AppConfig.googlePlayUrl.isNotEmpty || AppConfig.appStoreUrl.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    if (!isWeb) return const SizedBox.shrink();

    final l10n = context.l10n;
    final badges = <_StoreBadgeSpec>[
      _StoreBadgeSpec(
        kind: _StoreKind.googlePlay,
        label: l10n.googlePlay,
        url: AppConfig.googlePlayUrl,
        assetPath: 'assets/store/google_play_badge.png',
      ),
      _StoreBadgeSpec(
        kind: _StoreKind.appStore,
        label: l10n.appStore,
        url: AppConfig.appStoreUrl,
        assetPath: 'assets/store/app_store_badge.svg',
      ),
    ];
    final currentPlatform = platform ?? defaultTargetPlatform;
    final showAll =
        showBoth || isDesktopBrowser(isWeb: isWeb, platform: currentPlatform);
    final visibleBadges = badges.where((badge) {
      if (badge.url.isEmpty) return false;
      if (showAll) return true;
      return currentPlatform == TargetPlatform.android
          ? badge.kind == _StoreKind.googlePlay
          : badge.kind == _StoreKind.appStore;
    }).toList(growable: false);

    if (visibleBadges.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final badge in visibleBadges)
          _StoreBadge(
            spec: badge,
            urlLauncher: urlLauncher,
            onOpen: onOpen,
          ),
      ],
    );
  }
}

enum _StoreKind { googlePlay, appStore }

class _StoreBadgeSpec {
  final _StoreKind kind;
  final String label;
  final String url;
  final String assetPath;

  const _StoreBadgeSpec({
    required this.kind,
    required this.label,
    required this.url,
    required this.assetPath,
  });
}

class _StoreBadge extends StatelessWidget {
  final _StoreBadgeSpec spec;
  final LegalLinkLauncher? urlLauncher;
  final Future<void> Function(String url, String label)? onOpen;

  const _StoreBadge({
    required this.spec,
    required this.urlLauncher,
    required this.onOpen,
  });

  Future<void> _open() async {
    if (onOpen != null) {
      await onOpen!(spec.url, spec.label);
      return;
    }
    await launchLegalLink(spec.url, launcher: urlLauncher);
  }

  Widget _image() {
    if (spec.assetPath.endsWith('.svg')) {
      return SvgPicture.asset(spec.assetPath, fit: BoxFit.contain);
    }
    return Image.asset(spec.assetPath, fit: BoxFit.contain);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: spec.label,
      child: InkWell(
        borderRadius: HappyTheme.inputRadius,
        onTap: () => unawaited(_open()),
        child: SizedBox(
          width: 180,
          height: 52,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox(height: 44, child: _image()),
            ),
          ),
        ),
      ),
    );
  }
}
