import 'package:flutter/widgets.dart';

import '../generated/app_localizations.dart';
import '../generated/app_localizations_en.dart';

export '../generated/app_localizations.dart';

/// Returns the app translations, with English as a test/widget-tree fallback
/// when a caller is rendered outside a MaterialApp localization tree.
AppLocalizations localizationsOf(BuildContext context) {
  return Localizations.of<AppLocalizations>(context, AppLocalizations) ?? AppLocalizationsEn();
}

extension AppLocalizationsBuildContext on BuildContext {
  AppLocalizations get l10n => localizationsOf(this);
}
