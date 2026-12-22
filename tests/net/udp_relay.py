#!/usr/bin/env python3
"""A slow Wi-Fi in between: forwards UDP from LISTEN to HOST on 127.0.0.1 and back, each packet DELAY ms
late plus up to JITTER ms, dropping LOSS percent. One upstream socket per client.
Usage: udp_relay.py LISTEN HOST DELAY_MS JITTER_MS LOSS_PERCENT"""
import heapq
import random
import select
import socket
import sys
import time

listen, host = int(sys.argv[1]), int(sys.argv[2])
delay, jitter, loss = float(sys.argv[3]) / 1000, float(sys.argv[4]) / 1000, float(sys.argv[5]) / 100
random.seed(4)
front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
front.bind(("127.0.0.1", listen))
clients = {}  # address -> upstream socket
owner = {}  # upstream socket -> address
queue = []  # (due, n, socket, data, address)
n = 0
end = time.monotonic() + 300
while time.monotonic() < end:
    wait = max(0.0, queue[0][0] - time.monotonic()) if queue else 0.5
    ready, _, _ = select.select([front, *owner], [], [], wait)
    now = time.monotonic()
    for s in ready:
        try:
            data, addr = s.recvfrom(65536)
        except OSError:
            continue
        if s is front:
            if addr not in clients:
                up = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                up.bind(("127.0.0.1", 0))
                clients[addr], owner[up] = up, addr
            out, to = clients[addr], ("127.0.0.1", host)
        else:
            out, to = front, owner[s]
        if random.random() < loss:
            continue
        n += 1
        heapq.heappush(queue, (now + delay + random.random() * jitter, n, out, data, to))
    while queue and queue[0][0] <= time.monotonic():
        _, _, s, data, to = heapq.heappop(queue)
        try:
            s.sendto(data, to)
        except OSError:
            pass
