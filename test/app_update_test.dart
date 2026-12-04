import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mnscloud_conversations_app/l10n/app_localizations.dart';
import 'package:mnscloud_conversations_app/src/core/composer_activity.dart';
import 'package:mnscloud_conversations_app/src/version/app_update_controller.dart';
import 'package:mnscloud_conversations_app/src/version/app_update_overlay.dart';
import 'package:mnscloud_conversations_app/src/version/runtime_version.dart';

/// The overlay starts the web checks (timers): unmount it and stop them before the test ends.
Future<void> unmount(WidgetTester tester, AppUpdateController update) async {
  await tester.pumpWidget(const SizedBox());
  update.dispose();
}

void main() {
  final t0 = DateTime(2026, 12, 4, 12);
  late DateTime now;

  AppUpdateController controller() => AppUpdateController(
    reader: () async => null,
    runningVersion: '0.1.0',
    clock: () => now,
    web: true,
  );

  Widget app(AppUpdateController update, {bool builder = false}) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    builder: builder
        ? (context, child) => AppUpdateOverlay(controller: update, child: child!)
        : null,
    home: builder
        ? const Scaffold(body: Text('content'))
        : AppUpdateOverlay(
            controller: update,
            child: const Scaffold(body: Text('content')),
          ),
  );

  void release(AppUpdateController update, RuntimeReleaseInfo build) {
    update.observe(build, t0);
    update.observe(build, t0.add(AppUpdateController.confirmDelay));
  }

  setUp(() {
    now = t0;
    composerActive.value = false;
  });

  test('announces a new release only after two reads agree 45 s apart', () {
    final update = controller();
    update.observe(const RuntimeReleaseInfo(version: '0.1.1'), t0);
    expect(update.updateAvailable, isFalse);
    update.observe(
      const RuntimeReleaseInfo(version: '0.1.1'),
      t0.add(AppUpdateController.confirmDelay),
    );
    expect(update.noticeVisible, isTrue);
    update.postpone();
    expect(update.noticeVisible, isFalse);
    update.dispose();
  });

  test('stays quiet on the running version', () {
    final update = controller();
    update.observe(const RuntimeReleaseInfo(version: 'v0.1.0'), t0);
    expect(update.updateAvailable, isFalse);
    update.dispose();
  });

  testWidgets('shows the notice over the app and hides it on "Later"', (tester) async {
    final update = controller();
    await tester.pumpWidget(app(update));
    expect(find.text('New version available'), findsNothing);

    release(update, const RuntimeReleaseInfo(version: '0.1.1'));
    await tester.pump();
    expect(find.textContaining('New version available'), findsOneWidget);

    await tester.tap(find.text('Later'));
    await tester.pump();
    expect(find.textContaining('New version available'), findsNothing);
    expect(find.text('content'), findsOneWidget);
    await unmount(tester, update);
  });

  testWidgets('a critical release shows no "Later"', (tester) async {
    final update = controller();
    await tester.pumpWidget(app(update));
    release(update, const RuntimeReleaseInfo(version: '0.2.0', minimumVersion: '0.2.0'));
    await tester.pump();
    expect(find.textContaining('Important update'), findsOneWidget);
    expect(find.text('Later'), findsNothing);
    await unmount(tester, update);
  });

  testWidgets('"Update now" never reloads while a message is being written', (tester) async {
    final update = controller();
    await tester.pumpWidget(app(update));
    release(update, const RuntimeReleaseInfo(version: '0.1.1'));
    await tester.pump();

    expect(tester.widget<FilledButton>(find.byKey(const Key('updateNow'))).onPressed, isNotNull);
    composerActive.value = true;
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('updateNow'))).onPressed, isNull);
    expect(find.text('Update after sending'), findsOneWidget);

    composerActive.value = false;
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const Key('updateNow'))).onPressed, isNotNull);
    await unmount(tester, update);
  });

  testWidgets('hovering the close button above the Navigator shows its tooltip', (tester) async {
    // Mounted like lib/main.dart: MaterialApp.builder, outside the Navigator.
    final update = controller();
    await tester.pumpWidget(app(update, builder: true));
    release(update, const RuntimeReleaseInfo(version: '0.1.1'));
    await tester.pump();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byIcon(Icons.close)));
    await tester.pump(const Duration(seconds: 2));

    expect(tester.takeException(), isNull);
    expect(find.byType(Tooltip), findsOneWidget);
    expect(find.text('Later'), findsNWidgets(2));
    expect(find.text('Update now'), findsOneWidget);
    expect(find.text('content'), findsOneWidget);
    await mouse.removePointer();
    await unmount(tester, update);
  });
}
