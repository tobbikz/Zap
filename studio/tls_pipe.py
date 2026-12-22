#!/usr/bin/env python3
"""TLS for engines.lyn until Lyn has its own: opens HOST PORT and carries bytes between it and our input and output.
Says `ok` or the reason on the first line.   tls_pipe.py HOST PORT require|verify-ca|verify-full   (ZE_CA ZE_CERT ZE_KEY)"""
import os, selectors, socket, ssl, sys

host, port, mode = sys.argv[1], int(sys.argv[2]), sys.argv[3]
out = sys.stdout.buffer
try:
    c = ssl.create_default_context(cafile=os.environ.get("ZE_CA") or None)
    if os.environ.get("ZE_CERT"):
        c.load_cert_chain(os.environ["ZE_CERT"], os.environ.get("ZE_KEY") or None)
    c.check_hostname = mode != "require"
    if mode == "require":
        c.verify_mode = ssl.CERT_NONE
    s = c.wrap_socket(socket.create_connection((host, port), timeout=20), server_hostname=host)
except Exception as e:
    out.write((str(e).replace("\n", " ") + "\n").encode())
    sys.exit(1)
out.write(b"ok\n")
out.flush()
sel = selectors.DefaultSelector()
sel.register(0, selectors.EVENT_READ)
sel.register(s, selectors.EVENT_READ)
while True:
    for key, _ in sel.select():
        if key.fileobj == 0:
            d = os.read(0, 65536)
            if not d:
                sys.exit(0)
            s.settimeout(60)
            s.sendall(d)
        else:
            s.setblocking(False)  # what arrived may be a part of a record, or a session ticket: do not wait for more
            while True:
                try:
                    d = s.recv(65536)
                except ssl.SSLWantReadError:
                    break
                if not d:
                    sys.exit(0)
                out.write(d)
                out.flush()
