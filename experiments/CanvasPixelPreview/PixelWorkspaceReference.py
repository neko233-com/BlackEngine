#!/usr/bin/env python3
"""Independent prior scaled packet authority with sparse slot and move."""
import contextlib,io,hashlib,json
# Reuse exact prior independent CPT2 formatter, not any engine code.
with contextlib.redirect_stdout(io.StringIO()):
    from PixelScaledTextureReference import pack,back,particle,image
s=list(particle);s[8]=15
for frame in (1,2,3):
    if frame==3:s[2]=3
    b=pack([back,tuple(s),image],frame)
    print(json.dumps(dict(frame=frame,packet_hex=b.hex(),packet_sha256=hashlib.sha256(b).hexdigest()),sort_keys=True))
