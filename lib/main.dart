import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/app_localizations.dart';
import 'src/app/app_locale.dart';
import 'src/app/app_shell.dart';
import 'src/auth/session.dart';
import 'src/brand/brand.dart';
import 'src/core/api_client.dart';
import 'src/notifications/deep_link.dart';
import 'src/offline/offline_storage.dart';
import 'src/version/app_update_controller.dart';
import 'src/version/app_update_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  restoreAppLocale();
  runApp(const ConversationsApp());
}

/// MNSCloud Atendimento: the Conversations inbox for attendants, served at `/conversations-app/`
/// on the tenant domain with the App session (cookie) of the same origin.
class ConversationsApp extends StatefulWidget {
  const ConversationsApp({
    super.key,
    this.session,
    this.updates,
    this.loadBrand = true,
    this.realtime = true,
    this.offlineBackend,
  });

  /// Session to use (tests); by default one over the same-origin [ApiClient].
  final SessionController? session;

  /// Update notice controller (tests); by default the web build.json / client policy checks.
  final AppUpdateController? updates;

  /// Whether to read the tenant brand at start (`GET /public/theme/context?app=app`).
  final bool loadBrand;

  /// Whether the inbox long-polls.
  final bool realtime;

  /// Offline storage backend override (tests).
  final OfflineStorageBackend? offlineBackend;

  @override
  State<ConversationsApp> createState() => _ConversationsAppState();
}

class _ConversationsAppState extends State<ConversationsApp> {
  // A notification click lands here with ?conversation=…&environment=… (identifiers only).
  late final SessionController _session =
      widget.session ??
      SessionController(
        ApiClient(),
        deepLink: DeepLink.parse(Uri.base),
        offlineBackend: widget.offlineBackend,
      );

  @override
  void initState() {
    super.initState();
    if (widget.loadBrand) loadAppBrand();
    _session.start();
  }

  @override
  void dispose() {
    if (widget.session == null) _session.dispose();
    super.dispose();
  }

  ThemeData _theme(Brightness brightness, Color seed) => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: brightness),
  );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Brand?>(
      valueListenable: appBrand,
      builder: (context, brand, _) => ValueListenableBuilder<Locale?>(
        valueListenable: appLocale,
        builder: (context, locale, _) {
          final seed = brand?.primaryColor ?? const Color(0xFF1264ED);
          return MaterialApp(
            onGenerateTitle: (context) =>
                brand?.title ?? AppLocalizations.of(context)!.appName,
            debugShowCheckedModeBanner: false,
            theme: _theme(Brightness.light, seed),
            darkTheme: _theme(Brightness.dark, seed),
            locale: locale,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            localeResolutionCallback: (device, supported) {
              // Portuguese first: anything that is not en/es opens in pt-BR.
              final code = device?.languageCode;
              for (final candidate in supported) {
                if (candidate.languageCode == code) return candidate;
              }
              return const Locale('pt');
            },
            builder: (context, child) => AppUpdateOverlay(
              controller: widget.updates,
              child: child ?? const SizedBox.shrink(),
            ),
            home: SessionGate(
              session: _session,
              realtime: widget.realtime,
              offlineBackend: widget.offlineBackend,
            ),
          );
        },
      ),
    );
  }
}
