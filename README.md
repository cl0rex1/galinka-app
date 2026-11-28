# Galinka

Мессенджер Galinka на Flutter: Android, iOS, Windows, Linux и веб.

## Ветки

- `dev` — разработка.
- `production` — выпущенная версия.

## Альфа на iPhone через AltStore

Правки копятся в `dev`, а альфа «Galinka <версия> alpha <номер>» выпускается одной обновой вручную: Actions → iPhone alpha → Run workflow. Сборки лежат в [релизах](https://github.com/cl0rex1/galinka-app/releases).
В AltStore: «Обзор» → «Источники» → «+» и ссылка

    https://github.com/cl0rex1/galinka-app/releases/latest/download/altstore.json

Дальше AltStore сам сообщает о новых альфах и обновляет приложение.

## Запуск

- Веб на Windows: дважды нажать `galinka-8766.cmd`, откроется http://localhost:8766.
- Телефон или компьютер: `flutter pub get`, затем `flutter run`.
- iPhone: на Mac открыть `ios/Runner.xcworkspace` в Xcode, в Signing & Capabilities выбрать свой Apple ID, подключить телефон и выполнить `flutter run --release`.

Проверки: `flutter analyze` и `flutter test`.
