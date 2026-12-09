import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:messenger/appearance.dart';
import 'package:messenger/intro.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  test('galinka_intro.json разбирается Lottie без ошибок', () async {
    final bytes = await File('assets/animations/galinka_intro.json').readAsBytes();
    final comp = await LottieComposition.fromBytes(bytes);
    expect(comp.bounds.width, 1400);
    expect(comp.bounds.height, 480);
    expect(comp.durationFrames, closeTo(156, 0.1));
    expect(comp.frameRate, 60);
  });

  testWidgets('первый запуск проигрывает переход G → Galinka и открывает кнопки входа', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final a = await Appearance.load();
    var seen = false;
    await t.pumpWidget(AppearanceHost(
      appearance: a,
      builder: (_, p) => MaterialApp(
        home: IntroScreen(firstLaunch: true, ready: Future.value(), onSeen: () => seen = true),
      ),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(Lottie), findsOneWidget);
    expect(seen, isFalse);

    // После завершения перехода появляются кнопки входа и вызывается onSeen.
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(seen, isTrue);
    expect(find.text('Регистрация'), findsOneWidget);
    expect(find.text('Вход'), findsOneWidget);
    expect(find.text('Без входа'), findsOneWidget);
  });

  testWidgets('кнопка «Пропустить» сразу показывает кнопки входа', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final a = await Appearance.load();
    var seen = false;
    await t.pumpWidget(AppearanceHost(
      appearance: a,
      builder: (_, p) => MaterialApp(
        home: IntroScreen(firstLaunch: true, ready: Future.value(), onSeen: () => seen = true),
      ),
    ));
    await t.pump();
    await t.tap(find.text('Пропустить'));
    await t.pumpAndSettle();
    expect(seen, isTrue);
    expect(find.text('Регистрация'), findsOneWidget);
  });

  testWidgets('повторный запуск сразу показывает логотип и кнопки', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final a = await Appearance.load();
    var seen = false;
    await t.pumpWidget(AppearanceHost(
      appearance: a,
      builder: (_, p) => MaterialApp(
        home: IntroScreen(firstLaunch: false, ready: Future.value(), onSeen: () => seen = true),
      ),
    ));
    await t.pumpAndSettle();
    expect(seen, isTrue);
    expect(find.text('Регистрация'), findsOneWidget);
  });
}
