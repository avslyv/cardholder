"""Serve the local Flutter demo and reuse an existing server for this checkout."""

import errno
import hashlib
import os
import signal
import sys
import webbrowser
from functools import partial
from http.client import HTTPConnection, HTTPException
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread

HOST = "127.0.0.1"
WEB = Path(__file__).resolve().parents[1] / "mobile" / "build" / "web"


class DemoHandler(SimpleHTTPRequestHandler):
    server_version = "CardholderDemo/" + hashlib.sha256(bytes(WEB)).hexdigest()[:16]

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


def already_running(port):
    connection = HTTPConnection(HOST, port, timeout=1)
    try:
        connection.request("HEAD", "/index.html")
        response = connection.getresponse()
        return response.status == 200 and response.getheader("Server", "").startswith(
            DemoHandler.server_version + " "
        )
    except (OSError, HTTPException):
        return False
    finally:
        connection.close()


def open_browser(url):
    try:
        if webbrowser.open_new_tab(url):
            return
    except (OSError, webbrowser.Error):
        pass
    print(f"Откройте демо вручную — {url}", flush=True)


def running(pid):
    try:
        os.kill(pid, 0)  # Check existence without sending a signal.
        return True
    except ProcessLookupError:
        return False


def main(port, owner):
    if not 1 <= port <= 65535:
        raise SystemExit("DEMO_PORT должен быть от 1 до 65535.")
    handler = partial(DemoHandler, directory=WEB)
    try:
        server = ThreadingHTTPServer((HOST, port), handler)
    except OSError as error:
        if error.errno != errno.EADDRINUSE:
            raise
        if already_running(port):
            url = f"http://{HOST}:{port}/"
            print(f"Демо уже запущено — {url}", flush=True)
            open_browser(url)
            return
        print(f"Порт {port} занят другой программой. Выбираю свободный порт.")
        server = ThreadingHTTPServer((HOST, 0), handler)

    with server:
        url = f"http://{HOST}:{server.server_port}/"
        print(f"Демо — {url}  ·  Для остановки нажмите Stop в IDE или Ctrl+C", flush=True)
        # Some browsers wait for a response before returning from open().
        Thread(target=open_browser, args=(url,), daemon=True).start()
        # The IDE can terminate make without signalling the server.
        server.timeout = 0.2
        while running(owner):
            server.handle_request()


if __name__ == "__main__":
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, signal.default_int_handler)
    try:
        main(int(sys.argv[1]), int(sys.argv[2]) if len(sys.argv) > 2 else os.getppid())
    except KeyboardInterrupt:
        pass
