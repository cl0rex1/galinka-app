"""Раздаёт build/web на http://localhost:8766 и запрещает браузеру кэшировать файлы,
чтобы после каждой сборки открывалась новая версия, а не прошлая из кэша."""

import functools
import http.server
import pathlib

WEB = pathlib.Path(__file__).resolve().parent.parent / "build" / "web"


class NoCache(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


if __name__ == "__main__":
    print(f"Galinka: http://localhost:8766  ({WEB})")
    http.server.ThreadingHTTPServer(("127.0.0.1", 8766), functools.partial(NoCache, directory=str(WEB))).serve_forever()
