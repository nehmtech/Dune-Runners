"""Prints raw / gzip -9 / brotli -9 sizes of every file in build/web (what a static host would transfer)."""
import gzip
import os
import sys

import brotli

d = sys.argv[1] if len(sys.argv) > 1 else "build/web"
tot = [0, 0, 0]
print(f"{'file':36s} {'raw':>12s} {'gzip-9':>12s} {'brotli-9':>12s}")
for f in sorted(os.listdir(d)):
    b = open(os.path.join(d, f), "rb").read()
    g = len(gzip.compress(b, 9))
    br = len(brotli.compress(b, quality=9))
    print(f"{f:36s} {len(b):>12,} {g:>12,} {br:>12,}")
    for i, v in enumerate((len(b), g, br)):
        tot[i] += v
print(f"{'TOTAL':36s} {tot[0]:>12,} {tot[1]:>12,} {tot[2]:>12,}")
