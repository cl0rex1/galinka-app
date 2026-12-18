"""Раздаёт build/web на http://localhost:8766 и запрещает браузеру кэшировать файлы,
чтобы после каждой сборки открывалась новая версия, а не прошлая из кэша.
Запросы /api передаёт серверу Galinka из GALINKA_SERVER (или из файла .galinka-server рядом с pubspec.yaml):
для браузера всё на одном адресе, поэтому вход по cookie работает как на настоящем сайте."""

import functools
import http.client
import http.server
import os
import pathlib
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent
WEB = ROOT / "build" / "web"


def server():
    """Адрес читается на каждый запрос: сменить его можно без перезапуска."""
    file = ROOT / ".galinka-server"
    return os.environ.get("GALINKA_SERVER") or (file.read_text("utf-8").strip() if file.exists() else "")


class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def do_GET(self):
        self.proxy() if self.path.startswith("/api/") else super().do_GET()

    def proxy(self):
        if not self.path.startswith("/api/") or not server():
            return self.send_error(502, "GALINKA_SERVER is not set")
        url = urllib.parse.urlsplit(server())
        kind = http.client.HTTPSConnection if url.scheme == "https" else http.client.HTTPConnection
        up = kind(url.hostname, url.port, timeout=70)  # отметки в потоке событий идут раз в 25 секунд
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        keep = ("Content-Type", "Cookie", "Origin", "User-Agent", "Range", "If-None-Match")
        try:
            up.request(self.command, self.path, body or None, {k: self.headers[k] for k in keep if self.headers[k]})
            res = up.getresponse()
        except OSError:
            return self.send_error(502, "Galinka server is unreachable")
        try:
            self.send_response(res.status)
            for k, v in res.getheaders():
                if k.lower() in ("content-type", "set-cookie", "content-length", "content-range", "accept-ranges", "content-disposition", "etag"):
                    self.send_header(k, v)
            self.end_headers()
            while chunk := res.read1(65536):
                self.wfile.write(chunk)
                self.wfile.flush()
        except OSError:
            pass  # вкладку закрыли или сервер перезапустили
        finally:
            up.close()

    do_POST = do_PUT = do_PATCH = do_DELETE = proxy


if __name__ == "__main__":
    print(f"Galinka: http://localhost:8766  ({WEB}), API: {server() or 'нет'}")
    http.server.ThreadingHTTPServer(("127.0.0.1", 8766), functools.partial(Handler, directory=str(WEB))).serve_forever()
