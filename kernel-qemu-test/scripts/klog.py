#!/usr/bin/env python3
"""klog.py <RAM dump>: print the printk buffer of an arm64 Linux guest.

The text ring holds records of <u64 id><text><padding to 8 bytes>, and the ids
count up by one. Start at a line that is known, then follow the ids in both
directions. No symbols are needed.
"""
import mmap, struct, sys

GAP = 1 << 16   # how far to look for the next id
f = open(sys.argv[1], 'rb')
m = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
def u64(p): return struct.unpack_from('<Q', m, p)[0]

def text(p):
    b = m[p + 8:p + 8 + 2048]
    e = next((i for i, c in enumerate(b) if not (9 <= c < 127 or c >= 128)), len(b))
    # printk pads up to the next id, which can leave old bytes behind the text
    return b[:e].decode('utf-8', 'replace').rstrip()

def follow(p, step):
    out, n = [], u64(p)
    while True:
        want = struct.pack('<Q', (n + step) & (1 << 64) - 1)
        a, b = (p + 8, p + GAP) if step > 0 else (max(p - GAP, 0), p)
        q = m.find(want, a, b) if step > 0 else m.rfind(want, a, b)
        while q >= 0 and q % 8:
            q = m.find(want, q + 1, b) if step > 0 else m.rfind(want, a, q + 7)
        if q < 0: return out
        p, n = q, n + step
        out.append(q)

best = []
for anchor in (b'Linux version ', b'Kernel command line: ', b'Freeing initrd', b'Run /'):
    i = m.find(anchor)
    while i >= 0:
        p = i - 8
        if p >= 0 and p % 8 == 0 and u64(p):
            w = follow(p, -1)[::-1] + [p] + follow(p, 1)
            if len(w) > len(best): best = w
        i = m.find(anchor, i + 1)
if len(best) < 10: sys.exit('no kernel log found: the kernel may have stopped before its first message')
for p in best: print(text(p))
