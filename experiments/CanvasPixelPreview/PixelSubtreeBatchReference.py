#!/usr/bin/env python3
"""Independent full packet/image oracle for two disjoint subtree moves."""
import hashlib,json
from PixelAdmissionReference import pack,rgb
from PixelSubtreeMoveReference import solid
for frame,red,green,front in [
 (1,solid(1,1,4,4,0xfe0000),solid(2,2,4,4,0x00ff00),solid(6,0,8,2,0x00ffff)),
 (2,solid(4,3,7,6,0xfe0000),solid(5,4,7,6,0x00ff00),solid(4,1,6,3,0x00ffff))]:
    rows=[solid(0,0,8,8,0x0000fe),red,green,solid(5,4,7,6,0xffff00),front,solid(0,6,2,8,0xff00ff)]
    p=pack(rows,frame);v=rgb(rows)
    print(json.dumps(dict(frame=frame,packet_bytes=len(p),rgb_bytes=len(v),packet_sha256=hashlib.sha256(p).hexdigest(),rgb_sha256=hashlib.sha256(v).hexdigest(),packet_hex=p.hex(),rgb_hex=v.hex()),sort_keys=True))
