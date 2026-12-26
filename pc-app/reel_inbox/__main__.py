"""Starts Reel Inbox: python -m reel_inbox"""
import argparse
import logging
import threading
import webbrowser

import uvicorn

from . import config
from .server.app import create_app
from .server.discovery import Discovery


def main() -> None:
    options = argparse.ArgumentParser(prog="reel_inbox")
    options.add_argument("--this-pc-only", action="store_true", help="do not accept phones")
    options.add_argument("--no-browser", action="store_true", help="do not open the page")
    chosen = options.parse_args()

    logging.basicConfig(level=logging.WARNING, format="%(message)s")
    logging.getLogger("reel_inbox").setLevel(logging.INFO)
    port = config.load()["port"]
    address = f"http://localhost:{port}"
    print(f"\n  Reel Inbox is running at {address}\n  Keep this window open. Close it to stop.\n")
    if not chosen.this_pc_only:
        Discovery(port).start()
    if not chosen.no_browser:
        threading.Timer(1.5, webbrowser.open, [address]).start()
    uvicorn.run(
        create_app(), host="127.0.0.1" if chosen.this_pc_only else "0.0.0.0", port=port,
        log_level="warning", proxy_headers=False, server_header=False,
    )


if __name__ == "__main__":
    main()
