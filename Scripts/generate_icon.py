#!/usr/bin/env python3
"""Original cobalt blueprint grid and lime location mark; opaque RGB PNG."""
from pathlib import Path
import math,struct,zlib,json
N=1024; rows=[]
for y in range(N):
    row=bytearray([0])
    for x in range(N):
        # An original non-cartographic guide: only a symmetric coordinate grid.
        rgb=(22,65,217)
        if 188<=x<=836 and 188<=y<=836:
            rgb=(30,76,226)
            if min((x-188)%108,108-(x-188)%108)<3 or min((y-188)%108,108-(y-188)%108)<3:
                rgb=(100,147,247)
            if min(x-188,836-x,y-188,836-y)<7:
                rgb=(205,229,255)
        # Single bold lime point over the graphic grid. No real map data.
        circle=math.hypot(x-512,y-447)<158
        triangle=447<=y<=718 and abs(x-512)<154*(718-y)/(718-447)
        if circle or triangle:rgb=(194,245,71)
        if math.hypot(x-512,y-447)<66:rgb=(19,56,188)
        row.extend(rgb)
    rows.append(row)
def chunk(t,d):return struct.pack('!I',len(d))+t+d+struct.pack('!I',zlib.crc32(t+d)&0xffffffff)
png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('!2I5B',N,N,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(rows),9))+chunk(b'IEND',b'')
root=Path(__file__).resolve().parent.parent/'Places/Resources/Assets.xcassets';app=root/'AppIcon.appiconset'
(app/'Icon.png').write_bytes(png)
(root/'Contents.json').write_text(json.dumps({'info':{'author':'xcode','version':1}},indent=2)+'\n')
(app/'Contents.json').write_text(json.dumps({'images':[{'filename':'Icon.png','idiom':'universal','platform':'ios','size':'1024x1024'}],'info':{'author':'xcode','version':1}},indent=2)+'\n')
