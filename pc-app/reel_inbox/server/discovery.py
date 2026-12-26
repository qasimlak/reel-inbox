"""Lets the phone app find this PC again when the router gives it a new address.

The phone broadcasts a random number; only the paired PC can answer with the right proof, so
the phone never sends its secret to a stranger.
"""
import hashlib
import hmac
import json
import logging
import socket
import threading

from .. import config

log = logging.getLogger("reel_inbox")


def proof(token: str, nonce: str) -> str:
    return hmac.new(token.encode(), nonce.encode(), hashlib.sha256).hexdigest()


def answer(packet: bytes) -> bytes | None:
    try:
        question = json.loads(packet)
        nonce = question["nonce"]
        if question["find"] != "reel-inbox" or not 16 <= len(nonce) <= 64:
            return None
    except (ValueError, KeyError, TypeError):
        return None
    settings = config.load()
    return json.dumps({"port": settings["port"], "proof": proof(settings["token"], nonce)}).encode()


class Discovery(threading.Thread):
    def __init__(self, port: int) -> None:
        super().__init__(daemon=True, name="discovery")
        self.port = port

    def run(self) -> None:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as listener:
            try:
                listener.bind(("0.0.0.0", self.port))
            except OSError as error:
                log.warning("Phones cannot find this PC automatically: %s", error)
                return
            while True:
                try:
                    packet, sender = listener.recvfrom(512)
                    if reply := answer(packet):
                        listener.sendto(reply, sender)
                except OSError:
                    continue  # Windows reports unreachable phones here; keep listening


def lan_address() -> str:
    """This PC's address on the home network. Nothing is actually sent."""
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        try:
            probe.connect(("192.0.2.1", 9))
            return probe.getsockname()[0]
        except OSError:
            return "127.0.0.1"
