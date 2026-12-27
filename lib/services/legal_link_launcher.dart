import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

const String appleTermsOfUseUrl =
    'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';
const String androidTermsOfUseUrl = 'https://shukelabs.com/happynotes/terms/';
/// The permanent address that leads to every way to get the app.
const String happyNotesHomeUrl = 'https://shukelabs.com/happynotes/';
const String privacyPolicyUrl = 'https://shukelabs.com/happynotes/privacy/';

typedef LegalLinkLauncher = Future<bool> Function(String url, LaunchMode mode);

String termsOfUseUrlFor(TargetPlatform platform) {
  return platform == TargetPlatform.iOS
      ? appleTermsOfUseUrl
      : androidTermsOfUseUrl;
}

Future<bool> launchLegalLink(
  String url, {
  LegalLinkLauncher? launcher,
}) {
  final open = launcher ?? _launchExternalUrl;
  return open(url, LaunchMode.externalApplication);
}

Future<bool> _launchExternalUrl(String url, LaunchMode mode) {
  return launchUrl(Uri.parse(url), mode: mode);
}
