#!/usr/bin/env python3
"""
DanteIOS license key generator.

    python3 keygen.py 30          -> key valid for 30 days from today
    python3 keygen.py 7 10        -> 10 keys, 7 days each

Key layout (15 bytes -> 24 base32 chars -> DANTE-XXXXXX-XXXXXX-XXXXXX-XXXXXX):
    payload[5] = expiry_days_since_2024-01-01 (u32 big endian) + serial (u8)
    mac[10]    = HMAC-SHA256(secret, payload)[:10]
"""
import base64, hashlib, hmac, struct, sys, time

SECRET = bytes([
    0x44,0x61,0x6E,0x74,0x65,0x49,0x4F,0x53,
    0x5F,0x4B,0x65,0x79,0x5F,0x53,0x65,0x63,
    0x72,0x65,0x74,0x5F,0x32,0x30,0x32,0x35,
    0x21,0x21,0x21,0x21,0x21,0x21,0x21,0x21,
])
EPOCH = 1704067200  # 2024-01-01 UTC


def make_key(days: int, serial: int = 1) -> str:
    today = int((time.time() - EPOCH) // 86400)
    exp = today + days
    payload = struct.pack(">IB", exp, serial & 0xFF)
    mac = hmac.new(SECRET, payload, hashlib.sha256).digest()[:10]
    raw = payload + mac
    b32 = base64.b32encode(raw).decode().rstrip("=")  # 24 chars
    return "DANTE-" + "-".join(b32[i:i+6] for i in range(0, 24, 6))


if __name__ == "__main__":
    days = int(sys.argv[1]) if len(sys.argv) > 1 else 30
    n = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    for i in range(n):
        print(make_key(days, serial=i + 1))
