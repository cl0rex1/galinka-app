{{flutter_js}}
{{flutter_build_config}}

// Без сервис-воркера: он отдавал из кэша прошлую сборку вместо новой.
// Заодно снимаем воркер, оставшийся в браузере от прежних сборок.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.getRegistrations().then((all) => all.forEach((r) => r.unregister()));
}

_flutter.loader.load();
