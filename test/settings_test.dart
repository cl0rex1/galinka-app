import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:messenger/appearance.dart';
import 'package:messenger/prefs.dart';
import 'package:messenger/settings.dart';
import 'package:messenger/theme.dart';
import 'package:messenger/wallpaper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('настройки: все разделы открываются, значения меняются и сохраняются', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await Prefs.load();
    final a = await Appearance.load();
    await t.pumpWidget(AppearanceHost(appearance: a, builder: (_, p) => const MaterialApp(home: SettingsScreen())));
    await t.pumpAndSettle();

    Future<void> open(String section) async {
      await t.tap(find.text(section));
      await t.pumpAndSettle();
    }

    Future<void> back() async {
      await t.tap(find.byTooltip('Назад'));
      await t.pumpAndSettle();
    }

    // Вертикальный список страницы; внутри есть и горизонтальный — плитки фонов.
    final page = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

    // Пустой профиль зовёт заполнить; имя из профиля появляется в карточке.
    expect(find.text('Заполните профиль'), findsOneWidget);
    await open('Без имени');
    await t.enterText(find.byType(TextField).first, 'Галя Калинина');
    await t.enterText(find.byType(TextField).at(1), 'ab'); // короткое имя пользователя не сохраняется
    await t.pump();
    expect(find.text('Не короче 5 знаков'), findsOneWidget);
    expect(Prefs.i.get<String>('me_login'), '');
    await back();
    expect(find.text('Галя Калинина'), findsOneWidget);

    // Тумблер.
    await open('Оформление');
    expect(Prefs.i.reduceMotion, isFalse);
    // Фон чата: плитка меняет настройку, превью сверху рисует тот же фон.
    await t.scrollUntilVisible(find.text('Размер текста'), 200, scrollable: page);
    await t.tap(find.text('Каракули'));
    await t.pumpAndSettle();
    expect(Prefs.i.get<String>('chat_bg'), 'doodles');
    expect(find.byWidgetPredicate((w) => w is Backdrop && w.id == 'doodles' && w.scale == 1), findsOneWidget);
    await t.scrollUntilVisible(find.text('Меньше анимации'), 200, scrollable: page);
    await t.tap(find.text('Меньше анимации'));
    await t.pump(); // тумблер переключается сразу, на следующем кадре
    expect(t.widget<Switch>(find.descendant(of: find.ancestor(of: find.text('Меньше анимации'), matching: find.byType(Row)).first, matching: find.byType(Switch))).value, isTrue);
    expect(Prefs.i.reduceMotion, isTrue);
    expect(Motion.ms(400), const Duration(milliseconds: 1)); // анимации сразу на месте
    await t.pumpAndSettle();
    // Ползунок размера текста и плитки углов меняют и настройку, и превью сверху.
    await t.scrollUntilVisible(find.byType(Slider), -200, scrollable: page);
    t.widget<Slider>(find.byType(Slider)).onChanged!(2);
    await t.pumpAndSettle();
    expect(Prefs.i.textSize, 17);
    expect(find.text('Крупный'), findsOneWidget);
    double previewSize() => t.widget<AnimatedDefaultTextStyle>(find.ancestor(of: find.text('Я за! Возьму гитару'), matching: find.byType(AnimatedDefaultTextStyle)).first).style.fontSize!;
    expect(previewSize(), 17);
    await t.scrollUntilVisible(find.text('Острые'), 200, scrollable: page);
    await t.tap(find.text('Острые'));
    await t.pumpAndSettle();
    expect(Prefs.i.bubbleRadius, 4);
    await back();

    // Выбор в шторке.
    await open('Чаты');
    await t.tap(find.text('Полный свайп влево'));
    await t.pumpAndSettle();
    await t.tap(find.text('Удалить'));
    await t.pumpAndSettle();
    expect(Prefs.i.fullSwipeDeletes, isTrue);
    await back();

    for (final s in ['Данные и память', 'Уведомления', 'Конфиденциальность', 'Устройства', 'О приложении']) {
      await open(s);
      expect(find.text(s), findsWidgets);
      await back();
    }

    // Записано на телефон: после перечтения значения те же.
    await t.pump(const Duration(milliseconds: 100));
    expect(await SharedPreferencesAsync().getBool('pref_reduce_motion'), isTrue);
    expect(await SharedPreferencesAsync().getString('pref_me_name'), 'Галя Калинина');
    await Prefs.i.reset();
  });
}
