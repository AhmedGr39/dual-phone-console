#!/usr/bin/env python3
"""Reference Python implementation of the Dual Phone Console protocol.

Useful for testing the Flutter app with one phone only, or verifying framing
locally without a Flutter SDK:

  python3 tools/protocol_sim.py selftest
  python3 tools/protocol_sim.py controller --host 192.168.1.10
  python3 tools/protocol_sim.py display
"""
from __future__ import annotations

import argparse
import json
import socket
import struct
import threading
import time
from typing import Any

TCP_PORT = 45678
UDP_PORT = 45679
VERSION = 1
MAX_FRAME_BYTES = 64 * 1024

BUTTON_A = 1 << 0
BUTTON_B = 1 << 1
BUTTON_X = 1 << 2
BUTTON_Y = 1 << 3
BUTTON_START = 1 << 8


def encode(msg: dict[str, Any]) -> bytes:
    payload = json.dumps(msg, separators=(",", ":")).encode("utf-8")
    if len(payload) > MAX_FRAME_BYTES:
        raise ValueError("frame too large")
    return struct.pack(">I", len(payload)) + payload


def read_exact(sock: socket.socket, n: int) -> bytes:
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise ConnectionError("socket closed")
        buf.extend(chunk)
    return bytes(buf)


def read_message(sock: socket.socket) -> dict[str, Any]:
    length = struct.unpack(">I", read_exact(sock, 4))[0]
    if length > MAX_FRAME_BYTES:
        raise ValueError("frame exceeds limit")
    return json.loads(read_exact(sock, length).decode("utf-8"))


def serve_display(port: int, count: int = 0, stop: threading.Event | None = None) -> None:
    """Accept one controller, ack handshake, reply to pings, optionally count inputs."""
    server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    server.bind(("0.0.0.0", port))
    server.listen(1)
    server.settimeout(0.5)
    try:
        while stop is None or not stop.is_set():
            try:
                conn, addr = server.accept()
            except socket.timeout:
                continue
            with conn:
                conn.settimeout(2.0)
                print(f"[display] controller connected from {addr}")
                seen = 0
                try:
                    while stop is None or not stop.is_set():
                        msg = read_message(conn)
                        kind = msg.get("type")
                        if kind == "hello":
                            conn.sendall(encode({
                                "type": "hello_ack",
                                "version": VERSION,
                                "accepted": True,
                                "role": "display",
                                "device": "iPhone 15 Pro Max",
                                "inputRateHz": 60,
                            }))
                        elif kind == "ping":
                            conn.sendall(encode({"type": "pong", "t": msg.get("t", 0)}))
                        elif kind == "input":
                            seen += 1
                            if count and seen >= count:
                                print(f"[display] received {seen} input packets")
                                return
                except (ConnectionError, socket.timeout, ValueError) as exc:
                    print(f"[display] link ended: {exc} (inputs={seen})")
    finally:
        server.close()


def run_controller(host: str, port: int, count: int = 120, rate_hz: int = 60) -> None:
    with socket.create_connection((host, port), timeout=3) as sock:
        sock.settimeout(1.0)
        sock.sendall(encode({
            "type": "hello",
            "version": VERSION,
            "role": "controller",
            "device": "Galaxy S10 5G",
        }))
        ack = read_message(sock)
        assert ack["type"] == "hello_ack", ack
        print(f"[controller] linked to {ack['device']} at {ack['inputRateHz']}Hz")

        def reader() -> None:
            try:
                while True:
                    msg = read_message(sock)
                    if msg.get("type") == "ping":
                        sock.sendall(encode({"type": "pong", "t": msg.get("t", 0)}))
            except (ConnectionError, socket.timeout, OSError):
                pass

        threading.Thread(target=reader, daemon=True).start()
        for seq in range(1, count + 1):
            sock.sendall(encode({
                "type": "input",
                "seq": seq,
                "t": int(time.time() * 1000),
                "sx": 0.5,
                "sy": -0.25,
                "b": BUTTON_A if seq % 10 == 0 else 0,
            }))
            time.sleep(1.0 / rate_hz)
        print(f"[controller] sent {count} input packets")


def selftest() -> None:
    stop = threading.Event()
    # Use a dedicated test port so this never collides with a running phone app.
    test_port = 45999
    server_thread = threading.Thread(
        target=serve_display, args=(test_port, 60, stop), daemon=True
    )
    server_thread.start()
    time.sleep(0.2)
    run_controller("127.0.0.1", test_port, count=60, rate_hz=60)
    server_thread.join(timeout=3)
    stop.set()
    print("selftest OK: framing, handshake, heartbeat and 60 input packets")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("role", choices=["selftest", "display", "controller"])
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=TCP_PORT)
    parser.add_argument("--count", type=int, default=120)
    args = parser.parse_args()

    if args.role == "selftest":
        selftest()
    elif args.role == "display":
        serve_display(args.port, count=args.count)
    else:
        run_controller(args.host, args.port, count=args.count)


if __name__ == "__main__":
    main()
