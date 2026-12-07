import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:messenger/appearance.dart';
import 'package:messenger/conversation.dart';
import 'package:messenger/home.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('выбор нескольких сообщений: отметить и удалить', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final a = await Appearance.load();
    await t.pumpWidget(AppearanceHost(
      appearance: a,
      builder: (_, p) => MaterialApp(home: ConversationScreen(chat: demoChats[1])),
    ));
    await t.pump(const Duration(seconds: 1));
    final msg = find.textContaining('гитару', findRichText: true);
    expect(msg, findsWidgets);
    await t.longPress(msg.first);
    await t.pumpAndSettle();
    await t.tap(find.text('Выбрать'));
    await t.pumpAndSettle();
    expect(find.text('Выбрано: 1'), findsOneWidget);
    await t.tap(find.textContaining('балкона', findRichText: true).first);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Выбрано: 2'), findsOneWidget);
    await t.tap(find.text('Удалить'));
    await t.pumpAndSettle();
    expect(find.text('Выбрано: 2'), findsNothing);
    expect(find.textContaining('балкона', findRichText: true), findsNothing);
  });
}
