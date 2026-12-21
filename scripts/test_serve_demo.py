"""Check the real Make target without building Flutter or opening desktop tabs."""

import os
import shutil
import signal
import socket
import subprocess
import tempfile
import time
import unittest
from pathlib import Path


class DemoTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        repo = Path(__file__).resolve().parents[1]
        (self.root / "scripts").mkdir()
        for name in ("Makefile", "scripts/serve_demo.py"):
            shutil.copyfile(repo / name, self.root / name)
        web = self.root / "mobile/build/web"
        web.mkdir(parents=True)
        (web / "index.html").write_text("demo")
        browser = self.root / "browser"
        browser.write_text('#!/bin/sh\necho "$1" >> opened\n')
        browser.chmod(0o700)

    def test_browser_and_ide_stop(self):
        for stop in (signal.SIGINT, signal.SIGTERM, signal.SIGKILL):
            with self.subTest(stop=stop):
                self.check_stop(stop)

    def check_stop(self, stop):
        opened = self.root / "opened"
        opened.write_text("")
        with socket.socket() as sock:
            sock.bind(("127.0.0.1", 0))
            port = sock.getsockname()[1]
        cmd = ["make", "run-demo", "FLUTTER=true", f"DEMO_PORT={port}"]
        env = dict(os.environ, BROWSER=str(self.root / "browser"))
        process = subprocess.Popen(
            cmd, cwd=self.root, env=env, stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL, start_new_session=True,
        )
        try:
            for _ in range(100):
                if opened.stat().st_size or process.poll() is not None:
                    break
                time.sleep(0.05)
            self.assertEqual(opened.read_text().strip(), f"http://127.0.0.1:{port}/")
            # An IDE may stop make alone, without signalling the process group.
            process.send_signal(stop)
            process.wait(timeout=3)
            with socket.socket() as sock:
                sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                for _ in range(40):
                    try:
                        sock.bind(("127.0.0.1", port))
                        return
                    except OSError:
                        time.sleep(0.05)
            self.fail(f"Port {port} remained occupied after {stop.name}")
        finally:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.wait()
