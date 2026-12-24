# Galinka

Мессенджер Galinka на Flutter: Android, iOS, Windows, Linux и веб.

## Ветки

- `dev` — разработка.
- `production` — выпущенная версия.

## Альфа на iPhone через SideStore или AltStore

Правки копятся в `dev`, а альфа «Galinka <версия> alpha <номер>» выпускается одной обновой вручную: Actions → iPhone alpha → Run workflow. Сборки лежат в [релизах](https://github.com/cl0rex1/galinka-app/releases).
В SideStore или AltStore откройте источники, нажмите «+» и вставьте ссылку

    https://github.com/cl0rex1/galinka-app/releases/latest/download/altstore.json

В SideStore источник добавится и сам, если открыть в Safari на iPhone

    sidestore://source?url=https://github.com/cl0rex1/galinka-app/releases/latest/download/altstore.json

Дальше SideStore или AltStore сообщает о новых альфах и обновляет приложение. Для них версия — 0.1.<номер альфы>.

## Запуск

- Веб на Windows: дважды нажать `galinka-8766.cmd`, откроется http://localhost:8766.
- Телефон или компьютер: `flutter pub get`, затем `flutter run`.
- iPhone: на Mac открыть `ios/Runner.xcworkspace` в Xcode, в Signing & Capabilities выбрать свой Apple ID, подключить телефон и выполнить `flutter run --release`.

Проверки: `flutter analyze` и `flutter test`.
