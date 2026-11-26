import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'guide.dart';

/// Место для списка чатов. ponytail: пустое состояние, пока клиент не подключён к серверу.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Чаты', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -.6, color: p.text)),
            Expanded(
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox.square(dimension: 64, child: CustomPaint(painter: LineIcon(GuideIcons.chats(), p.text2, 1))),
                  const SizedBox(height: 16),
                  Text('Пока пусто', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: p.text)),
                  const SizedBox(height: 4),
                  Text('Чаты появятся, когда клиент подключится к серверу', textAlign: TextAlign.center, style: TextStyle(color: p.text2)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
