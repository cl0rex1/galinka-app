import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:messenger/appearance.dart';
import 'package:messenger/auth.dart';
import 'package:messenger/galinka_mark.dart';
import 'package:messenger/intro.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  test('GalinkaMark контуры и траектория переноса точки i → G сходятся точно в центре', () {
    expect(GalinkaMark.gRingPath.getBounds().width, closeTo(GalinkaMark.gSize, 1.0));
    expect(GalinkaMark.letterPaths.length, 6);

    const gHeroMult = 1.5;
    final startDot = IntroRig.dotState(0, gHeroMult);
    expect(startDot.pos, Offset(GalinkaMark.iDot.cx, GalinkaMark.iDot.cy));

    final endDot = IntroRig.dotState(1.3, gHeroMult);
    expect(endDot.pos, Offset.zero);
    expect(endDot.scaleX, closeTo(GalinkaMark.dotScaleInG * gHeroMult, 1e-3));

    final endG = IntroRig.gState(1.3, gHeroMult);
    expect(endG.pos, Offset.zero);
    expect(endG.scale, closeTo(gHeroMult, 1e-3));
  });

  testWidgets('первый запуск: 3D-пролёт и переход Galinka → G завершаются показом кнопок', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final a = await Appearance.load();
    var seen = false;
    await t.pumpWidget(AppearanceHost(
      appearance: a,
      builder: (_, p) => MaterialApp(
        home: IntroScreen(firstLaunch: true, ready: Future.value(), onSeen: () => seen = true),
      ),
    ));

    // Во время 3D-пролёта и морфинга кнопки ещё скрыты.
    await t.pump();
    await t.pump(const Duration(seconds: 2));
    expect(seen, isFalse);

    // После сворачивания в G появляются кнопки и вызывается onSeen.
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(seen, isTrue);
    expect(find.text('Регистрация'), findsOneWidget);
    expect(find.text('Вход'), findsOneWidget);
    expect(find.text('Без входа'), findsOneWidget);
  });

  testWidgets('кнопка «Пропустить» сразу переводит на G и открывает кнопки', (t) async {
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

  testWidgets('повторный запуск держит логотип G до готовности и затем открывает действия', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final a = await Appearance.load();
    final ready = Completer<void>();
    var seen = false;
    await t.pumpWidget(AppearanceHost(
      appearance: a,
      builder: (_, p) => MaterialApp(
        home: IntroScreen(firstLaunch: false, ready: ready.future, onSeen: () => seen = true),
      ),
    ));
    await t.pump();
    expect(seen, isFalse);

    ready.complete();
    await t.pumpAndSettle();
    expect(seen, isTrue);
    expect(find.text('Вход'), findsOneWidget);

    // Нажатие «Вход» запускает влёт сквозь G и открывает AuthScreen.
    await t.tap(find.text('Вход'));
    await t.pump(const Duration(milliseconds: 900));
    await t.pumpAndSettle();
    expect(find.byType(AuthScreen), findsOneWidget);
  });
}
