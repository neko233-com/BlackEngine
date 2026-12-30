import struct,hashlib,json
RECORDS=[(5, 3, 7, 5, 0, 254, 0, 128, 0, 10, 0), (1, 1, 2, 2, 0, 0, 254, 255, 1, 10, 0), (1, 1, 4, 4, 254, 0, 0, 128, 2, 10, 0), (2, 2, 6, 6, 0, 0, 254, 128, 0, 20, 1), (1, 1, 5, 5, 254, 0, 0, 128, 1, 20, 1), (5, 3, 7, 5, 0, 254, 0, 128, 0, 30, 0), (1, 1, 2, 2, 0, 0, 254, 255, 1, 30, 0), (1, 1, 4, 4, 254, 0, 0, 128, 2, 30, 0)]
def pack(records,generation=1,w=8,h=6):
    runs=sum(i==0 or r[-1]!=records[i-1][-1] for i,r in enumerate(records))
    return struct.pack("<4sIIIIIq",b"BPI1",w,h,len(records),runs,32,generation)+b"".join(struct.pack("<4i4B3I",*r) for r in records)
def pixels(records):
    out=bytearray([8,16,24]*48)
    for x0,y0,x1,y1,r,g,b,a,slot,source,blend in records:
        keep=255 if blend else 255-a
        for y in range(y0,y1):
            for x in range(x0,x1):
                pos=(y*8+x)*3
                for c,v in enumerate((r,g,b)):
                    out[pos+c]=min(255,(out[pos+c]*keep+v*a+127)//255)
    return bytes(out)
if __name__=="__main__":
    for case,seq,gen in (("aba",RECORDS,1),("ba",RECORDS[3:5]+RECORDS[:3],2),("ab",RECORDS[:5],3),("empty",[],3)):
        wire=pack(seq,gen);rgb=pixels(seq)
        print(json.dumps(dict(case=case,generation=gen,records=len(seq),wire_sha256=hashlib.sha256(wire).hexdigest(),rgb_sha256=hashlib.sha256(rgb).hexdigest(),rgb_hex=rgb.hex()),sort_keys=True))
