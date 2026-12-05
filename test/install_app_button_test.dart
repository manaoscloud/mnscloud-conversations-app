import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/l10n/app_localizations.dart';
import 'package:mnscloud_conversations_app/src/pwa/install_app_button.dart';
import 'package:mnscloud_conversations_app/src/pwa/pwa.dart';

void main() {
  testWidgets('outside an installable browser the install button is hidden', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: InstallAppButton(labeled: true)),
      ),
    );
    expect(find.byKey(const Key('installApp')), findsNothing);
  });

  test('embed mode (?embed=app) is detected from the page address', () {
    expect(isEmbedded(Uri.parse('https://t.example/conversations-app/?embed=app')), isTrue);
    expect(isEmbedded(Uri.parse('https://t.example/conversations-app/')), isFalse);
    expect(isEmbedded(Uri.parse('https://t.example/conversations-app/?embed=other')), isFalse);
  });

  test('the install state parses the bridge answer', () {
    expect(parsePwaInstallState('available'), PwaInstallState.available);
    expect(parsePwaInstallState('ios'), PwaInstallState.ios);
    expect(parsePwaInstallState('installed'), PwaInstallState.installed);
    expect(parsePwaInstallState(null), PwaInstallState.unavailable);
  });
}
