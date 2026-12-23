#!/usr/bin/env python3
"""Original geometric brand artwork, rendered with the Python standard library."""
from pathlib import Path
import json, math, struct, zlib
root = Path(__file__).resolve().parents[1]
assets = root/'Resources/Assets.xcassets'
icon = assets/'AppIcon.appiconset'
icon.mkdir(parents=True, exist_ok=True)

def png(path, width, height, data):
    def chunk(kind, body):
        return struct.pack('!I',len(body))+kind+body+struct.pack('!I',zlib.crc32(kind+body)&0xffffffff)
    payload=b''.join(b'\x00'+data[y*width*3:(y+1)*width*3] for y in range(height))
    path.write_bytes(b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('!2I5B',width,height,8,2,0,0,0))+chunk(b'IDAT',zlib.compress(payload,9))+chunk(b'IEND',b''))
def seg(x,y,a,b,c,d):
    dx,dy=c-a,d-b
    t=max(0,min(1,((x-a)*dx+(y-b)*dy)/(dx*dx+dy*dy)))
    return math.hypot(x-(a+t*dx),y-(b+t*dy))
def rounded_distance(x,y,a,b,c,d,r):
    qx=abs(x-(a+c)/2)-(c-a)/2+r; qy=abs(y-(b+d)/2)-(d-b)/2+r
    return abs(math.hypot(max(qx,0),max(qy,0))+min(max(qx,qy),0)-r)
def draw(size):
    data=bytearray()
    lines=[(33,40,39,46),(39,46,48,34),(54,40,68,40),
           (33,56,39,62),(39,62,48,50),(54,56,68,56),
           (33,72,39,78),(39,78,48,66),(54,72,68,72)]
    for j in range(size):
        for i in range(size):
            x=(i+.5)*100/size;y=(j+.5)*100/size
            base=(25+int(7*y/100),19+int(4*y/100),29+int(6*y/100))
            clipboard=rounded_distance(x,y,21,18,79,87,8)
            tab=rounded_distance(x,y,35,11,65,25,4)
            if 35<x<65 and 10<y<25: clipboard=999
            dist=min(clipboard,tab,*(seg(x,y,*p) for p in lines))
            opacity=max(0,min(1,(1.65-dist)*size/100+.5))
            t=max(0,min(1,(x+y-30)/150))
            rgb=tuple(int((1-t)*a+t*b) for a,b in zip((255,153,79),(196,74,145)))
            data.extend(int((1-opacity)*a+opacity*b) for a,b in zip(base,rgb))
    return bytes(data)
entries=[]
sizes={}
for platform, size, scale in [('ios',1024,1)]+[('mac',n,s) for n in [16,32,128,256,512] for s in [1,2]]:
    px=size*scale
    if px not in sizes:
        filename=f'icon-{px}.png';png(icon/filename,px,px,draw(px));sizes[px]=filename
    entry={'filename':sizes[px],'idiom':'universal' if platform=='ios' else 'mac','size':f'{size}x{size}'}
    if platform=='ios':entry['platform']='ios'
    else:entry['scale']=f'{scale}x'
    entries.append(entry)
(icon/'Contents.json').write_text(json.dumps({'images':entries,'info':{'author':'xcode','version':1}},indent=2)+'\n')
(assets/'Contents.json').write_text('{"info":{"author":"xcode","version":1}}\n')
(assets/'AccentColor.colorset/Contents.json').write_text(json.dumps({'colors':[{'idiom':'universal','color':{'color-space':'srgb','components':{'red':'0.98','green':'0.57','blue':'0.35','alpha':'1.0'}}}],'info':{'author':'xcode','version':1}},indent=2)+'\n')
(root/'docs/branding').mkdir(parents=True,exist_ok=True)
png(root/'docs/branding/executive-queer-icon.png',512,512,draw(512))
png(root/'docs/branding/favicon.png',64,64,draw(64))
