#!/usr/bin/env python3
"""Independent exact synthetic camera/light request and zero-light result."""
import hashlib,json,struct
H=lambda data:hashlib.sha256(data).hexdigest()
N=16**3
def p(data,offset,value):struct.pack_into('<I',data,offset,value)
def packet(point):
    points=0 if point is None else 1
    start=128+4*N
    data=bytearray(start+points*28)
    for i,v in enumerate((826885954,128,len(data),16,16,16,1,1,N,points,0,N*(6+7*points))):p(data,4*i,v)
    p(data,112,128);p(data,116,start)
    if point is not None:struct.pack_into('<7I',data,start,*point)
    return bytes(data)
def dark_result(request):
    data=bytearray(72+12*N)
    for i,v in enumerate((827475778,72,len(data),16,16,16,N,1,N*6)):p(data,4*i,v)
    data[40:72]=hashlib.sha256(request).digest()
    return bytes(data)
initial=packet((2176,2176,2176,512,256,0,0))
moved=packet((128,2176,2176,512,256,0,0))
dark=packet(None)
print(json.dumps({'initial':H(initial),'moved':H(moved),'dark':H(dark),'dark_result':H(dark_result(dark))},sort_keys=True))
