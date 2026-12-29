#!/usr/bin/env python3
"""Original folded-map mark and terracotta pin; opaque RGB PNG, no outside assets."""
from pathlib import Path
import math,struct,zlib,json
N=1024; rows=[]
def inside(x,y,poly):
    result=False; previous=poly[-1]
    for current in poly:
        ax,ay=previous; bx,by=current
        if (ay>y)!=(by>y) and x<(bx-ax)*(y-ay)/(by-ay)+ax: result=not result
        previous=current
    return result
folds=[([(194,313),(405,240),(405,709),(194,782)],(239,227,201)), ([(405,240),(619,309),(619,778),(405,709)],(198,216,199)), ([(619,309),(830,240),(830,709),(619,778)],(239,227,201))]
for y in range(N):
    row=bytearray([0])
    for x in range(N):
        rgb=(28,57,57)
        for poly,color in folds:
            if inside(x,y,poly):rgb=color
        # geometric location pin with circular aperture
        if math.hypot(x-512,y-455)<145 or inside(x,y,[(380,490),(644,490),(512,706)]):rgb=(181,69,34)
        if math.hypot(x-512,y-455)<58:rgb=(247,238,216)
        row.extend(rgb)
    rows.append(row)
def chunk(t,d):return struct.pack('!I',len(d))+t+d+struct.pack('!I',zlib.crc32(t+d)&0xffffffff)
png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('!2I5B',N,N,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(rows),9))+chunk(b'IEND',b'')
root=Path(__file__).resolve().parent.parent/'Places/Resources/Assets.xcassets';app=root/'AppIcon.appiconset'
(app/'Icon.png').write_bytes(png)
(root/'Contents.json').write_text(json.dumps({'info':{'author':'xcode','version':1}},indent=2)+'\n')
(app/'Contents.json').write_text(json.dumps({'images':[{'filename':'Icon.png','idiom':'universal','platform':'ios','size':'1024x1024'}],'info':{'author':'xcode','version':1}},indent=2)+'\n')
