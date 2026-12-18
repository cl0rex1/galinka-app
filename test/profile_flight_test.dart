import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:messenger/appearance.dart';
import 'package:messenger/conversation.dart';
import 'package:messenger/home.dart';
import 'package:messenger/profile.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  testWidgets('аватар в полёте в профиль и обратно рисуется под свой текущий размер', (t) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    t.view.physicalSize = const Size(1170, 2532);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final a = await Appearance.load();
    final chat = demoChats.firstWhere((c) => c.online && c.plus);
    await t.pumpWidget(AppearanceHost(appearance: a, builder: (_, p) => MaterialApp(home: ConversationScreen(chat: chat))));
    await t.pump(const Duration(seconds: 1));

    // Середина полёта: размер между шапкой (48) и профилем (112), и виджет заполняет его точно.
    void flying() {
      final sizes = [
        for (final e in find.byType(Avatar).evaluate())
          if ((e.widget as Avatar).size case final s when s > 49 && s < 111) (s, e.size!.width),
      ];
      expect(sizes, isNotEmpty);
      for (final (want, got) in sizes) {
        expect(got, closeTo(want, .01));
      }
    }

    await t.tap(find.bySemanticsLabel('Профиль').last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 180));
    flying();
    await t.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);

    await t.tap(find.byTooltip('Назад').last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 180));
    flying();
    await t.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsNothing);
  });
}
