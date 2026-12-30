#!/usr/bin/env python3
"""Extend the exact independently qualified SceneOracle at its known air probe.
Integer pixel-center coverage and RGB code-value multiplication are independent
of both the Wang software raster and actual typed Metal provider.
"""
from SceneOracle import build
from hashlib import sha256
import json

def sample(center):
    scene=build(center)
    q=scene['probe_point']
    rgb=tuple(min(255,(c*k+128)//256) for c,k in zip((128,64,32),q))
    pixels=bytes(c for y in range(8) for x in range(8) for c in (rgb if x>=1 and y>=1 and x+y<=6 else (7,9,11)))
    return {'q8':q,'rgb':rgb,'rgb_sha256':sha256(pixels).hexdigest(),'bgir_sha256':scene['request_sha256'],'bgr_sha256':scene['result_sha256'],'covered':15}
if __name__=='__main__':
    result={'initial':sample(8),'moved':sample(12)}
    assert result['initial']['rgb']==(43,134,1) and result['moved']['rgb']==(16,132,1)
    print(json.dumps(result,sort_keys=True))
