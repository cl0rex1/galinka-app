import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:messenger/appearance.dart';
import 'package:messenger/auth.dart';
import 'package:messenger/conversation.dart';
import 'package:messenger/home.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

Future<void> show(WidgetTester t, Widget home) async {
  SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  t.view.physicalSize = const Size(1800, 2532); // шире телефона: тестовый шрифт крупнее настоящего
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  final a = await Appearance.load();
  await t.pumpWidget(AppearanceHost(appearance: a, builder: (_, p) => MaterialApp(home: home)));
  await t.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('касание мимо открытой строки только закрывает её', (t) async {
    await show(t, const HomeScreen());
    final masha = find.text('Маша Соколова'), home = t.getTopLeft(masha).dx;
    for (final target in ['Неля', 'Чаты']) {
      await t.timedDrag(masha, const Offset(-170, 0), const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(t.getTopLeft(masha).dx, lessThan(home - 100));
      await t.tap(find.text(target).first, warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.byType(ConversationScreen), findsNothing);
      expect(t.getTopLeft(masha).dx, home);
    }
    // Закрытый список снова открывает чаты.
    await t.tap(find.text('Неля'));
    await t.pumpAndSettle();
    expect(find.byType(ConversationScreen), findsOneWidget);
  });

  testWidgets('открытая строка не мешает смахнуть соседнюю и нажать свою кнопку', (t) async {
    await show(t, const HomeScreen());
    final masha = find.text('Маша Соколова'), anton = find.text('Антон Ким'), home = t.getTopLeft(masha).dx;
    await t.timedDrag(masha, const Offset(-170, 0), const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    await t.timedDrag(anton, const Offset(-170, 0), const Duration(milliseconds: 500), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(t.getTopLeft(masha).dx, home);
    expect(t.getTopLeft(anton).dx, lessThan(home - 100));
    await t.tap(find.text('Удалить'));
    await t.pump(const Duration(seconds: 1));
    expect(anton, findsNothing);
    expect(masha, findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 1));
  });

  for (final button in [true, false]) {
    testWidgets('после ошибки в логине курсор остаётся в поле (${button ? 'кнопка' : 'клавиатура'})', (t) async {
      await show(t, const AuthScreen(register: true));
      await t.enterText(find.byType(TextField), 'не логин');
      button ? await t.tap(find.text('Далее')) : await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(find.text('От 3 до 24 знаков: латинские буквы, цифры и «_»'), findsOneWidget);
      expect(t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
      expect(t.testTextInput.isVisible, isTrue);
      // Верный адрес пускает дальше, к паролю.
      await t.enterText(find.byType(TextField), 'masha_s');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(find.byType(TextField).last).focusNode!.hasFocus, isTrue);
      expect(find.text('Пароль'), findsWidgets);
    });
  }

  test('строка в списке чатов совпадает с последним сообщением переписки', () {
    for (final c in demoChats) {
      final m = demoMessages(c).last;
      if (c.time.contains(':')) expect(m.time, c.time, reason: c.name);
      if (c.status != null) continue; // «печатает…» и черновик стоят вместо сообщения
      final who = c.saved || !c.group ? '' : '${m.author ?? 'Вы'}: ';
      expect('$who${m.preview}', c.last, reason: c.name);
    }
  });
}
