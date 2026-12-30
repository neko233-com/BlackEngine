import struct,hashlib,json
A=[(0, 0, 8, 8, 0, 0, 254, 255, 4294967295, 4294967295, 0), (0, 0, 4, 4, 254, 0, 0, 128, 0, 2, 0), (2, 2, 6, 6, 0, 255, 0, 255, 4294967295, 4294967295, 0), (2, 2, 6, 6, 0, 0, 254, 128, 0, 3, 1)]
B=A[2:]+A[:2]
def pack(records,frame):
    return struct.pack("<4s7Iq",b"CMP1",8,8,4,2,2,4,32,frame)+b"".join(struct.pack("<4i4B3I",*r) for r in records)
def rgb(records):
    out=bytearray(8*8*3)
    for x0,y0,x1,y1,r,g,b,a,slot,source,blend in records:
        keep=255 if blend else 255-a
        for y in range(y0,y1):
            for x in range(x0,x1):
                at=(y*8+x)*3
                for c,v in enumerate((r,g,b)):out[at+c]=min(255,(out[at+c]*keep+v*a+127)//255)
    return bytes(out)
if __name__=="__main__":
    for case,records,frame,hit in (("front",A,1,1),("back",B,2,0)):
        p=pack(records,frame);im=rgb(records)
        print(json.dumps(dict(case=case,frame=frame,hit=hit,plan_sha256=hashlib.sha256(p).hexdigest(),plan_hex=p.hex(),rgb_sha256=hashlib.sha256(im).hexdigest(),rgb_hex=im.hex()),sort_keys=True))
