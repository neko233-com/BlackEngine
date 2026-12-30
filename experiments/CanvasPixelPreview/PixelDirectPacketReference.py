#!/usr/bin/env python3
"""Extend exact independent pixel admission oracle with empty ordered packet."""
import hashlib,json
from PixelAdmissionReference import expected,pack,rgb
for row in expected():print(json.dumps(row,sort_keys=True))
packet=pack([],1);image=rgb([])
print(json.dumps(dict(case="empty",frame=1,hit=-1,scans=32,emitted=0,plan_hex=packet.hex(),rgb_hex=image.hex(),plan_sha256=hashlib.sha256(packet).hexdigest(),rgb_sha256=hashlib.sha256(image).hexdigest()),sort_keys=True))
