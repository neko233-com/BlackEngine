"""Independent fixed synthetic CGP1 byte and RGB oracle (no engine imports)."""
import struct,hashlib,json
W,H=24,14
BG=(16,32,48,255); INK=(224,192,64,255); PARTICLE=(254,0,0,128)
# Stock B columns explicitly pinned from the identified ASCII fixture; don't
# call the product atlas or glyph placement for this independent oracle.
COLS=(127,73,73,73,54)
MASK=bytes(sum(((col>>y)&1)<<(4-x) for x,col in enumerate(COLS)) for y in range(7))
def record(box,rgba,slot,source,blend,kind,index=0xffffffff,mask=b'\0'*7):
 return struct.pack('<4I4B5I7sB',*box,*rgba,slot,source,blend,kind,index,mask,0)
solid=record((0,0,W,H),BG,0xffffffff,0xffffffff,0,0)
# Text full x=0,w=23, y=2,h=7; parent clip x=[4,22), so A and C are not
# wholly contained. B at ordinal1/x6 and space ordinal2/x12 survive.
b=record((6,2,11,9),INK,1,2,0,3,34,MASK)
space=record((12,2,17,9),INK,2,2,0,3,0)
particle=record((5,2,11,8),PARTICLE,0,3,0,1)
def blend(dst,src,a):return (src*a+dst*(255-a)+127)//255
def rgb(order):
 pixels=[BG[:3]]*(W*H)
 for token in order:
  if token=='glyph':
   for yy,row in enumerate(MASK):
    for xx in range(5):
     if row&(1<<(4-xx)):pixels[(yy+2)*W+xx+6]=INK[:3]
  elif token=='particle':
   for y in range(2,8):
    for x in range(5,11):
     off=y*W+x;pixels[off]=tuple(blend(d,s,128) for d,s in zip(pixels[off],PARTICLE[:3]))
 return bytes(v for px in pixels for v in px)
def digest(b):return hashlib.sha256(b.hex().encode()).hexdigest()
for frame,order,records in [(1,('glyph','particle'),(solid,b,space,particle)),(2,('particle','glyph'),(solid,particle,b,space))]:
 packet=struct.pack('<4s8IqI',b'CGP1',W,H,4,1,1,2,3,48,frame,0)+b''.join(records)
 raw=rgb(order);assert len(packet)==240 and len(raw)==1008
 print(json.dumps(dict(frame=frame,packet_hex=packet.hex(),rgb_hex=raw.hex(),packet_sha256=digest(packet),rgb_sha256=digest(raw),packet_bytes=len(packet),rgb_bytes=len(raw)),sort_keys=True))
