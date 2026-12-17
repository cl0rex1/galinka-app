import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:messenger/appearance.dart';
import 'package:messenger/conversation.dart';
import 'package:messenger/emoji.dart';
import 'package:messenger/home.dart';
import 'package:messenger/widgets.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('стеклянные шапка и поле ввода лежат поверх ленты и нажимаются', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final a = await Appearance.load();
    await t.pumpWidget(AppearanceHost(appearance: a, builder: (_, p) => MaterialApp(home: ConversationScreen(chat: demoChats[1]))));
    await t.pump(const Duration(seconds: 1));
    // Вверху парят «Назад», имя и закреп, внизу скрепка и поле ввода — у каждой части своё стекло.
    expect(find.byType(Glass), findsNWidgets(5));
    // Лента оставляет место под шапкой и полем: последнее сообщение не прячется под стеклом.
    final input = t.getRect(find.byType(TextField));
    final last = t.getRect(find.textContaining('угли', findRichText: true).first);
    expect(last.bottom, lessThan(input.top));
    await t.enterText(find.byType(TextField), 'Привет');
    await t.pump();
    expect(find.text('Привет'), findsOneWidget);
    await t.tap(find.byTooltip('Эмодзи'));
    await t.pumpAndSettle();
    expect(find.byType(EmojiPanel), findsOneWidget);
  });
}
