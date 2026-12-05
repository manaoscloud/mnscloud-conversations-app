import 'package:flutter/material.dart';

import '../core/browser.dart' as browser;

const localeStorageKey = 'mnscloud_conversations_locale';
const supportedLanguageCodes = ['pt', 'en', 'es'];

/// Language chosen in the account menu; null follows the system language.
final ValueNotifier<Locale?> appLocale = ValueNotifier<Locale?>(null);

/// Restores the language chosen before (a language code, nothing personal).
void restoreAppLocale() {
  final saved = browser.readLocal(localeStorageKey);
  if (saved != null && supportedLanguageCodes.contains(saved)) {
    appLocale.value = Locale(saved);
  }
}

void setAppLocale(Locale? locale) {
  appLocale.value = locale;
  browser.writeLocal(localeStorageKey, locale?.languageCode);
}
