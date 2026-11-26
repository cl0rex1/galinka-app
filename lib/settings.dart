import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'guide.dart';
import 'icons.dart';

/// Настройки. ponytail: пока только «Оформление»; остальные разделы — с подключением к серверу.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Scaffold(
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
            child: Row(children: [
              IconButton(tooltip: 'Назад', onPressed: () => Navigator.of(context).maybePop(), icon: Icon24(Ic.back, color: p.text)),
              Text('Оформление', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: p.text)),
            ]),
          ),
          const Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(24, 16, 24, 32),
              child: AppearancePicker(center: false),
            ),
          ),
        ]),
      ),
    );
  }
}
