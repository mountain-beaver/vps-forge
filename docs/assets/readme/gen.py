"""Draw the README pictures and docs/assets/social-preview.png. Needs Python 3 and Pillow:

    python3 docs/assets/readme/gen.py
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
from collections import defaultdict
from random import Random
import os

os.chdir(Path(__file__).parent)
# Ink, steel, sky, mint, ivory, gold and red.
D,N,B,S,L,C,A,M,G,T,W,Y,O,F,R,H = range(16)
day = "111632 20325a 335384 477fb3 42b8ee 7ce3fa c5f8ee 83f681 1ec185 0b7879 fff9df ffda49 ff942e ea5227 ff4250 9a2841".split()
night = "0b102b 192957 284789 3864a7 20408a 345ba7 729cda 89ffab 23cca0 0c727d fff7db ffda49 ff942e ea5227 ff4250 9a2841".split()

# Original 5 x 7 capitals. Each byte describes one scanline.
abc = dict(zip("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.:?!/+", """
0e11111f111111 1e11111e11111e 0f10101010100f 1e11111111111e 1f10101e10101f 1f10101e101010
0f10101711110f 1111111f111111 0e04040404040e 0702020212120c 11121418141211 1010101010101f
111b1515111111 11191915131311 0e11111111110e 1e11111e101010 0e11111115120d 1e11111e141211
0f10100e01011e 1f040404040404 1111111111110e 111111110a0a04 1111111515150a 11110a040a1111
11110a04040404 1f01020408101f 0e11131519110e 040c040404040e 1e01010e10101f 1e01010e01011e
02060a121f0202 1f10101e01011e 0e10101e11110e 1f010102040808 0e11110e11110e 0e11110f01010e
0000001f000000 00000000000606 00060600060600 0e110102040004 04040404040004 01010204081010 0004041f040400
""".split()))
def begin(w,h,dark=False):
    global im, draw, width, height, pal, rng, nightmode
    width,height,nightmode=w,h,dark
    pal=night if dark else day
    rng=Random(76)
    im=Image.new('L',(w,h),D)
    draw=ImageDraw.Draw(im)
def rect(x,y,w,h,c):
    if w>0 and h>0: draw.rectangle((x,y,x+w-1,y+h-1),c)
def box(x,y,w,h,c,k=2):
    rect(x+k,y,w-2*k,h,c)
    rect(x,y+k,w,h-2*k,c)
    for j in range(1,k):
        rect(x+j,y+k-j,w-2*j,h-2*(k-j),c)
def poly(c,*p): draw.polygon(p,c)
def line(c,*p,w=1):draw.line(p,c,width=w,joint="curve")
def dot(x,y,c):draw.point((x,y),c)
def disk(x,y,r,c):draw.ellipse((x-r,y-r,x+r,y+r),c)
def spark(x,y,r=2,c=W):
    rect(x-r,y,r*2+1,1,c); rect(x,y-r,1,2*r+1,c)
    if r>=3:rect(x-1,y-1,3,3,c)
def maskpaste(m,x,y,c,b=0):
    if b:
        m=m.filter(ImageFilter.MaxFilter(b*2+1))
    im.paste(c,(x,y,x+m.width,y+m.height),m)
def textmask(s,size=1,space=1,bold=0):
    m=Image.new('L',(len(s)*8*(size+bold)+8,7*size+8))
    d=ImageDraw.Draw(m);x=4
    for ch in s:
        if ch==' ':
            x+=3*size+space;continue
        rows=bytes.fromhex(abc[ch])
        bits=[(i,j) for j,row in enumerate(rows) for i in range(5) if row & (16>>i)]
        l=min(i for i,j in bits)
        for i,j in bits:
            a=x+(i-l)*size;b=j*size+4
            d.rectangle((a,b,a+size-1+bold,b+size-1),255)
        x+=(max(i for i,j in bits)-l+1)*size+space+bold
    return m.crop((0,0,x-space+4,m.height))
def label(cx,y,s,c=W,size=1,outline=0,space=1,bold=0,shadow=False):
    m=textmask(s,size,space,bold);x=cx-m.width//2
    if shadow:maskpaste(m,x,y-3,D,outline)
    if outline:maskpaste(m,x,y-4,D,outline)
    maskpaste(m,x,y-4,c)
    return m.width-8
def plaque(cx,y,s,c=W):
    w=textmask(s).width
    box(cx-w//2,y-3,w,13,D)
    label(cx,y,s,c)

def png(f,scale):
    out=im.convert('P')
    out.putpalette(bytes.fromhex(''.join(pal)))
    out.resize((width*scale,height*scale),Image.Resampling.NEAREST).save(f)
def svg(name):
    # Combine equal horizontal spans on consecutive scanlines.
    paths=defaultdict(list);prev={};px=im.load()
    for y in range(height+1):
        active={};x=0
        while y<height and x<width:
            c=px[x,y];a=x;x+=1
            while x<width and px[x,y]==c:x+=1
            k=(a,x-a,c);active[k]=prev.pop(k,y)
        for (u,n,c),v in prev.items():paths[c].append(f'M{u} {v}h{n}v{y-v}h-{n}z')
        prev=active
    s=f'<svg xmlns="http://www.w3.org/2000/svg" width="{width*4}" height="{height*4}" viewBox="0 0 {width} {height}" shape-rendering="crispEdges">'
    for c,runs in paths.items():s+=f'<path fill="#{pal[c]}" d="{"".join(runs)}"/>'
    if name.startswith(('title','mobile')):
        a,b=(111,93) if name.startswith('mobile') else (155,77)
        s+=('<style>@media(prefers-reduced-motion:no-preference){.glint{animation:shine 5s steps(1,end) infinite}}'
            '@keyframes shine{0%,94%,100%{opacity:0}95%,98%{opacity:1}}</style>'
            f'<path class="glint" fill="#fff9df" opacity="0" d="M{a-5} {b}h11v1h-11zM{a} {b-5}h1v11h-1zM{a-2} {b-2}h5v5h-5z"/>')
    s+='</svg>'
    Path(name+'.svg').write_text(s)
    print(name,len(s))
    assert len(s)<150000

def sky(horizon):
    rect(0,0,width,height,N if nightmode else L)
    for j,c in enumerate([L,C] if nightmode else [C,A]):
        y=horizon-55+j*31
        rect(0,y,width,height,c)
        for _ in range(12):rect(rng.randrange(width),y-rng.randrange(1,5),rng.randrange(6,23),1,c)
    if nightmode:
        for i in range(width//3):
            x,y=rng.randrange(width),rng.randrange(horizon)
            if i%10:dot(x,y,rng.choice([W,A,C]))
            else:spark(x,y,1,W)
def cloud(x,y,k=1):
    # Stacked cumulus with cool shadows and broken horizontal edges.
    highlight,shade=(C,L) if nightmode else (W,A)
    for dx,r,dy in [(-25,5,0),(-17,8,-2),(-9,9,-3),(1,13,-7),(12,8,-4),(21,6,-1)]:
        box(x+dx-r,y+dy-r,r*2,r*2,highlight,r//2+1)
    rect(x-31,y-1,64,5,highlight)
    for dx,dy,n in [(-33,4,21),(-11,3,42),(-21,6,36),(-5,1,16),(15,0,9),(20,-1,5)]:
        rect(x+dx,y+dy,n,2,shade)
    rect(x-28,y+9,17,1,highlight)
    rect(x+3,y+8,24,1,highlight)

def mast(x,y):
    rect(x-3,y-3,7,3,D)
    rect(x-1,y-14,3,12,D);rect(x,y-14,1,11,S)
    rect(x-4,y-8,9,2,D)
    box(x-2,y-17,5,5,D,1);rect(x-1,y-16,3,3,R);dot(x,y-16,W)
def skyline(h):
    for j,(c,b,lit) in enumerate([(S,C,L),(B,S,A)]):
        x=-9
        while x<width:
            w=rng.randint(9,24);y=h+rng.randrange(-17,11)+j*12
            rect(x,y,w,height,c);rect(x,y,2,height,b)
            rect(x+w//4,y-3,w//2,3,c)
            if rng.randrange(3)==0:
                rect(x+4,y-12,1,10,c);rect(x+3,y-13,3,2,lit)
            for u in range(y+3,min(height,y+33),5):
                if rng.randrange(3)==0:rect(x+3,u,w-5,1,b)
                else:
                    for i in range(x+4,x+w-1,4):
                        rect(i,u,2,2,lit if rng.randrange(5)==1 else b)
            if nightmode:
                for i in range(y+5,height,7):
                    if rng.randrange(3)!=0:rect(x+3,i,3,1,Y if j else A)
            if j and w>14:
                rect(x+w-4,y,4,height,N if nightmode else B)
                for q in range(y+2,height-3,5):rect(x+w-3,q,2,2,C)
            x+=w+rng.randrange(2,7)
def cable(x,y,a,b,sag,c=D,t=2):
    pts=[(x+i,round(y+(b-y)*i/(a-x)+4*sag*i*(a-x-i)/(a-x)**2)) for i in range(a-x+1)]
    for i,j in pts:rect(i,j,1,t,c)
def rack(x,y,w,rows=3):
    box(x,y,w,rows*10+5,D,2)
    rect(x+2,y+2,w-4,rows*10+1,B)
    rect(x+2,y+2,w-4,1,A)
    rect(x+2,y+3,2,rows*10,S)
    rect(x+w-4,y+3,2,rows*10,N)
    for i in range(rows):
        v=y+4+i*10
        rect(x+5,v,w-10,9,D);rect(x+6,v+1,w-12,6,N)
        rect(x+6,v+1,w-12,1,S)
        for u in range(x+8,x+w-17,3):rect(u,v+3,2,3,D)
        rect(x+w-14,v+3,3,2,G if i%3 else Y)
        rect(x+w-10,v+3,2,2,M)
def terminal(x,y):
    # A little CRT with a command prompt instead of a generic rack label.
    box(x,y,25,20,D,3)
    box(x+1,y+1,23,17,S)
    rect(x+3,y+1,19,1,A)
    box(x+3,y+3,19,13,D)
    line(M,(x+6,y+6),(x+9,y+9),(x+6,y+12),w=2)
    rect(x+12,y+11,6,2,M);rect(x+18,y+16,3,1,Y)
    rect(x+7,y+18,11,2,B);rect(x+5,y+20,15,1,D)
def land(x,y,w,h=50):
    rack(x,y+3,w,(h+8)//10)
    rect(x,y,w,9,D);rect(x+1,y+1,w-2,2,M);rect(x+1,y+3,w-2,3,G)
    rect(x+1,y+6,w-2,1,T)
    for u in range(x+3,x+w-4,5):
        a=rng.randrange(1,5)
        rect(u,y+4,3,a,T);rect(u,y+3,2,a,G)
        if rng.randrange(4)==1:
            line(D,(u-2,y),(u-3,y-3),(u,y-1),(u+2,y-4),(u+2,y))
            dot(u+1,y-1,M)
def shield(x,y):
    for off,c in [(0,D),(2,M),(4,T)]:
        a=15-off
        poly(c,(x-a,y-12+off),(x,y-16+off),(x+a,y-12+off),(x+a,y+3),(x+a-3,y+8),(x,y+17-off),(x-a+3,y+8),(x-a,y+3))
    poly(G,(x-10,y-8),(x,y-11),(x,y+11),(x-7,y+6),(x-10,y+2))
    line(W,(x-7,y-1),(x-2,y+4),(x+8,y-6),w=3)
def key(x,y):
    # The shaft climbs one pixel every three columns.
    for u in range(6,34):
        a=y-u//3
        tip=12 if u in range(20,26) or u>=28 else 5
        if u==33:a+=1
        rect(x+u,a-5,1,tip+5,D)
        if u<32:
            rect(x+u,a-3,1,7,O)
            rect(x+u,a-3,1,5,Y)
            if 21<=u<=24 or 29<=u<=31:
                rect(x+u,a+1,1,9,O);rect(x+u,a+1,1,7,Y)
            if u<30:dot(x+u,a-3,W)
    for c,r in [(D,10),(O,8),(Y,7)]:disk(x,y,r,c)
    disk(x,y,4,D);disk(x,y,2,C)
    rect(x-4,y-7,8,1,W);rect(x-7,y-5,2,3,W)
    spark(x-7,y-7,3)
def flag(x,y):
    rect(x-1,y-37,3,38,D);rect(x,y-35,1,35,A)
    box(x-2,y-40,5,5,D,1);rect(x-1,y-39,3,3,Y)
    for j,c in [(0,D),(2,G)]:
        poly(c,(x+1,y-36+j),(x+27-j,y-36+j),(x+22-j,y-28),(x+27-j,y-20-j),(x+1,y-20-j))
    line(W,(x+7,y-28),(x+10,y-25),(x+16,y-31),w=2)

# The flying tabby is drawn at native resolution. Pose relative to its top left.
def cat(x,y):
    def p(c,*ps):poly(c,*[(x+i,y+j) for i,j in ps])
    def b(i,j,w,h,c,k=1):box(x+i,y+j,w,h,c,k)
    def l(c,*ps,t=1):line(c,*[(x+i,y+j) for i,j in ps],w=t)
    # Ringed tail
    for c,t in [(D,12),(F,8),(O,6)]:
        l(c,(34,42),(23,44),(15,42),(10,36),(9,29),(6,26),t=t)
    b(1,21,11,11,D,3);b(3,23,7,7,W,2)
    l(F,(9,37),(14,34),t=3);l(F,(18,45),(20,41),t=3)
    # Windswept scarf
    p(D,(46,30),(32,30),(24,24),(16,19),(5,18),(11,12),(6,6),(17,7),(27,11),(32,17),(39,19),(46,18))
    p(R,(41,28),(33,28),(26,23),(17,17),(10,16),(14,12),(10,9),(17,9),(25,13),(31,19),(41,21))
    p(H,(33,28),(23,21),(15,16),(22,17),(34,24),(40,23))
    l(O,(14,10),(19,11),(25,14))
    # Back foot and waist
    b(17,44,21,12,D,4);b(19,46,16,8,F,3);b(19,46,8,7,W,2)
    b(28,30,31,23,D,7);b(30,32,27,19,O,6)
    b(37,34,18,16,W,5);b(41,44,15,14,D,4);b(43,45,11,11,O,3);b(46,49,8,7,W,2)
    l(F,(31,39),(35,40),t=2)
    # Front paws
    b(52,30,21,13,D,4);b(54,32,17,9,O,3);b(62,32,9,9,W,3)
    b(29,35,13,12,D,4);b(31,37,9,8,W,3)
    # Head, ears, cheeks
    p(D,(29,22),(30,14),(31,2),(34,0),(45,7),(54,7),(64,1),(67,2),(68,17),(71,22),(71,29),(66,34),(59,37),(39,37),(31,34),(27,30),(27,24))
    p(O,(31,22),(32,15),(33,3),(44,9),(55,9),(65,4),(66,18),(69,23),(69,28),(65,32),(58,35),(40,35),(32,32),(29,29),(29,24))
    p(H,(35,7),(41,11),(35,15));p(H,(63,8),(58,11),(64,15))
    p(R,(36,9),(39,11),(36,13));p(R,(62,10),(60,11),(62,13))
    b(43,10,3,5,F);b(49,9,3,7,F);b(55,10,3,4,F)
    b(32,18,6,3,F);b(30,23,6,3,F);b(63,18,4,3,F)
    p(W,(32,28),(40,26),(47,26),(50,22),(54,22),(58,26),(65,26),(67,29),(63,33),(58,35),(40,35),(33,32))
    for a in (41,58):
        b(a,18,5,8,D);b(a+1,19,2,2,W,0)
    b(50,25,4,2,H,0)
    l(D,(47,28),(49,30),(52,28),(55,30),(57,28),t=1)
    b(36,26,4,2,R,0);b(63,25,4,2,R,0)
    l(D,(33,28),(25,27));l(D,(35,30),(27,33));l(D,(66,27),(73,26));l(D,(66,29),(72,31))
    l(D,(33,34),(43,38),(54,38),(60,36),t=5)
    l(R,(33,34),(43,38),(54,38),(60,36),t=3)
    b(44,37,7,7,D);b(45,38,5,5,Y);b(47,39,1,3,D,0)

def logo(cx,y,k):
    m=textmask('VPS-FORGE',k,space=k,bold=k//2)
    x=cx-m.width//2;v=y-4
    for j in range(5,-1,-1):maskpaste(m,x,v+j,D,3)
    for j,c in [(4,B),(3,H),(2,F),(1,O),(0,Y)]:maskpaste(m,x,v+j,c)
    cut=4+3*k
    maskpaste(m.crop((0,0,m.width,cut)),x,v,W)
    maskpaste(m.crop((0,cut,m.width,cut+1)),x,v+cut,O)
    for j in range(4,m.height-4):
        for i in range(4,m.width-4):
            if m.getpixel((i,j)):
                if not m.getpixel((i+1,j)):dot(x+i,v+j,Y if j<cut else O)
                elif not m.getpixel((i-1,j)) and j>=cut:dot(x+i,v+j,W)
                elif j<cut and (i+j)%41 in (0,1,4):dot(x+i,v+j,A)
    spark(x+4,y,3)
    spark(x+m.width-6,y+7*k-1,2)
def title(mob,dark):
    w,h=(200,176) if mob else (320,160)
    begin(w,h,dark)
    sky(h-22)
    if not mob:
        disk(218,83,16,Y if not dark else W)
        if dark:
            for y in range(65,97):
                for x in range(208,239):
                    if (x-223)**2+(y-79)**2<=196:dot(x,y,N if y<83 else L)
        else:
            disk(218,83,13,W)
            for u,v in [(201,95),(208,100),(228,100),(235,95),(237,80),(234,70)]:
                rect(u,v,2,2,Y)
    for a,b in [(-7,40),(w+10,29),(w-46,118),(15,111),(w//2,135)]:cloud(a,b)
    if mob and dark:
        disk(181,50,10,W);disk(185,47,9,N)
    elif mob:
        disk(181,50,10,Y);disk(181,50,8,W)
    for a,b in [(28,84),(w-23,73),(w-121,115)]:
        rect(a-7,b,18,1,A);rect(a,b-2,18,1,A)
    if not mob:
        for x,y in [(54,73),(61,68),(195,96),(243,70)]:
            line(B,(x-3,y-1),(x,y+1),(x+3,y-1))
        for x,y in [(17,18),(302,43),(31,31),(285,13)]:spark(x,y,2)
    else:
        for x,y in [(14,51),(190,66)]:spark(x,y,2)
    skyline(h-32)
    left=45 if mob else 78
    right=w-(46 if mob else 76)
    cable(left-7,h-25,right+5,h-41,27,D)
    cable(left-7,h-20,right+5,h-31,21,T)
    cable(left-7,h-21,right+5,h-32,21,G,1)
    if not mob:
        cable(-3,h-86,46,h-58,16,D)
        cable(-3,h-77,46,h-55,15,H)
        cable(w-42,h-66,w+2,h-104,12,D)
        rack(14,h-61,38,5);terminal(30,h-82)
        rack(w-49,h-69,43,6)
    rack(-14,h-70,33 if mob else 42,6)
    rack(w-24,h-86,45,8)
    mast(w-12,h-86)
    land(-12,h-30,left+12)
    land(right,h-44,w-right+12)
    if not mob:
        # Distinctive patch cords and latching ethernet plugs.
        for u,v,sgn in [(left-7,h-16,-1),(right+4,h-29,1)]:
            box(u-4,v-4,9,8,D,2);rect(u-3,v-2,7,5,B)
            rect(u-2,v-1,5,3,T);rect(u-1,v-1,3,1,M)
        for u,v in [(6,h-55),(w-8,h-62)]:
            rect(u-2,v-1,5,19,D);rect(u-1,v,3,18,O)
            rect(u,v,1,18,Y);rect(u-3,v-2,7,4,D);rect(u-2,v-1,5,2,S)
    shield(w-(32 if mob else 41),h-62)
    a=25 if mob else 69
    cat(a,h-93)
    key(a+93,h-76)
    for i,j in [(a+74,h-86),(a+86,h-55),(a+135,h-56)]:spark(i,j,2,Y)
    if not mob:
        for dx in [-1,1]:
            spark(w-41+dx*18,h-72,2,Y)
        # One lit access socket under the landing pad.
        rect(right+2,h-34,5,4,D)
        rect(right+3,h-33,3,2,G)
        for j in range(3):
            rect(a-8-j*4,h-61+j*6,10+j*3,1,W)
        for u,v in [(57,h-31),(68,h-31),(w-16,h-45),(w-7,h-45)]:
            line(G,(u,v),(u,v-4));rect(u-2,v-5,5,2,R);rect(u-1,v-6,3,4,R);dot(u,v-5,Y)
        spark(177,96,2)
    else: spark(168,87,2)
    logo(w//2,10 if mob else 11,3 if mob else 4)
    if mob:
        plaque(100,45,'YOUR AI SECURES YOUR VPS.')
        plaque(100,59,'LOCKED OUT? IT ROLLS BACK.',M)
    else:
        plaque(160,52,'YOUR AI SECURES YOUR VPS. LOCKED OUT? IT ROLLS BACK.')
    svg(('mobile' if mob else 'title')+('-dark' if dark else '-light'))
    if not mob and not dark:png('../social-preview.png',4)


# Small tabby seen on the map, at the checkpoint and in the hall of fame.
def sprite(x,y,fall=False):
    a=[
    '..##........##..',
    '..#o##....##o#..',
    '..#of######fo#..',
    '..#roffooffor#..',
    '.#fooofoooooff#.',
    '.#oo#oooooo#oo#.',
    '.#fo#oowwoo#of#.',
    '.#oo#wwwwww#oo#.',
    '#orwwwwhhwwwwro#',
    '.#wwww#ww#wwww#.',
    '..##wwwwwwww##..',
    '....#rrrrrr#...#',
    '...#oooyyooo#.#w#',
    '...#wowwwwow##fo#',
    '...##owwwwo#ooof#',
    '...#ww####ww###..',
    '...###....###....']
    tint={'#':D,'o':O,'f':F,'w':W,'y':Y,'r':R,'h':H}
    for v,row in enumerate(a):
        for u,ch in enumerate(row):
            if ch!='.':
                if fall:dot(x+16-v,y+u,tint[ch])
                else:dot(x+u,y+v,tint[ch])

def tile(x,y,i):
    # Equipment landmarks, each standing on a different rack.
    if i==0:
        for t,c in [(0,D),(1,O),(2,Y)]:
            rect(x-5,y-12+t,18-t,6-t*2,c)
            rect(x+8+t,y-9,5-t,6-t,c);rect(x+3+t,y-9,4-t,5-t,c)
            disk(x-6,y-9,7-t,c)
        disk(x-6,y-9,3,D);disk(x-6,y-9,1,A);spark(x-10,y-14)
    if i==1:
        for a,b in [(-6,16),(0,21),(5,17)]:
            for t,c in [(0,D),(1,R),(3,Y)]:
                poly(c,(x+a-6+t,y-6),(x+a-2+t,y-b+4),(x+a+2,y-b+t),(x+a+3,y-b+5),(x+a+6-t,y-6))
        rect(x-12,y-10,25,11,D)
        for j in range(2):
            for u in range(x-11,x+10,8):
                rect(u,y-9+j*5,7,4,F if j else R);rect(u,y-9+j*5,7,1,O)
    if i==2:
        box(x-9,y-19,19,19,D,5);box(x-7,y-17,15,15,R,4)
        line(W,(x-4,y-14),(x+4,y-6),w=2);line(W,(x+4,y-14),(x-4,y-6),w=2)
    if i==3:
        disk(x,y-10,10,D);disk(x,y-10,8,T)
        for a,c in [(0,M),(1,W)]:
            rect(x-2+a,y-16+a,5-2*a,10-a,c)
            poly(c,(x-6+a,y-10),(x,y-4-a),(x+6-a,y-10))
    if i==4:
        for a,b,c in [(-12,10,S),(-2,10,G),(-7,20,O)]:
            rect(x+a,y-b,14,11,D);rect(x+a+1,y-b+1,12,8,c)
            rect(x+a+1,y-b+1,12,1,W)
            for u in range(3,12,3):rect(x+a+u,y-b+3,1,5,N)
    if i==5:
        box(x-7,y-20,15,16,D,4);box(x-5,y-18,11,12,A,3);box(x-3,y-16,7,11,D,2)
        box(x-10,y-13,21,14,D);box(x-8,y-11,17,10,O,1)
        rect(x-8,y-11,17,8,Y);rect(x-7,y-11,15,1,W)
        disk(x,y-8,2,D);rect(x-1,y-7,3,4,D)
    if i==6:
        for a in range(3):
            y1=y-9-a*5
            box(x-10,y1,21,10,D,3);box(x-8,y1+1,17,7,B)
            rect(x-8,y1+3,17,2,S);rect(x+3,y1+4,3,2,M)
        box(x-8,y-18,17,5,A)
    if i==7:
        box(x-7,y-21,15,22,D)
        rect(x-5,y-18,11,14,T);rect(x-4,y-17,9,12,M)
        rect(x-1,y-15,2,6,D);rect(x-1,y-8,2,2,D)
        rect(x-1,y-3,3,1,W)
        for u in [-1,1]:
            line(D,(x+u*10,y-16),(x+u*12,y-13),(x+u*12,y-10),(x+u*10,y-7),w=2)
    if i==8:
        rack(x-13,y-23,27,2)
        sprite(x-23,y-17)
        rect(x+15,y-23,2,23,D)
        rect(x+16,y-24,12,10,D);rect(x+17,y-23,10,8,G)
        line(W,(x+19,y-20),(x+21,y-18),(x+24,y-21))
def wire(pts):
    for t,c in [(7,D),(4,O),(2,Y)]:line(c,*pts,w=t)
def world(mob,dark):
    w,h=(208,193) if mob else (320,181)
    begin(w,h,dark);sky(h-32)
    for x,y in [(0,29),(w,48),(w//2,109),(9,139),(w-23,169)]:cloud(x,y)
    skyline(h-12)
    if not mob:
        for side in [0,1]:
            a=-9 if side==0 else w-25
            rack(a,h-43 if side else 26,34,2)
            mast(a+15,h-43 if side else 26)
        cable(-3,16,19,26,8,N)
        cable(w-17,h-44,w+3,h-54,9,N)
        # Hanging cable and ivy under the two edge racks.
        for a,b in [(4,50),(w-22,h-19)]:
            cable(a,b-2,a+15,b-3,10,D)
            cable(a+6,b-2,a+16,b-3,7,T,1)
            for t in (0,10,14):
                rect(a+t,b,1,7,T)
                for z in range(2,9,3):rect(a+t-1+(z%2),b+z,2,2,G)
    label(w//2,7,'WORLD MAP',W,2,2,2,1,True)
    for x in [w//2-74,w//2+73]:spark(x,14,3,Y)
    gap=51 if mob else 47
    xs=[38,w//2,w-38] if mob else [59,w//2,w-59]
    pts=[(xs[i%3 if i//3!=1 else 2-i%3],50+i//3*gap) for i in range(9)]
    margin=6 if mob else 15
    for i,((x,y),(a,b)) in enumerate(zip(pts,pts[1:])):
        if y==b:
            wire([(x,y+3),(a,y+3)])
            m=(x+a)//2;d=1 if x<a else -1
            poly(D,(m-d*3,y-3),(m+d*4,y+3),(m-d*3,y+9))
            poly(W,(m-d*2,y),(m+d*1,y+3),(m-d*2,y+6))
        else:
            edge=w-margin-1 if x>w//2 else margin
            sign=1 if x>w//2 else -1
            wire([(x,y+3),(edge-sign*5,y+3),(edge,y+8),(edge,b-2),(edge-sign*5,b+3),(a,b+3)])
            poly(D,(edge-6,y+22),(edge+6,y+22),(edge,y+30))
            poly(W,(edge-3,y+23),(edge+3,y+23),(edge,y+27))
    for i,(x,y) in enumerate(pts):
        box(x-18,y,37,10,D)
        rect(x-17,y+1,35,2,M);rect(x-17,y+3,35,2,G)
        rect(x-15,y+6,30,2,B);rect(x+10,y+6,3,2,Y)
        if not mob:
            for a in [-15,15]:
                rect(x+a,y-2,1,2,T);dot(x+a+1,y-3,M);dot(x+a-1,y-2,M)
        tile(x,y,i)
        s=['SSH KEYS','FIREWALL','FAIL2BAN','UPDATES','DOCKER','HTTPS','BACKUPS','PHONE ALERTS','PRODUCTION SERVER'][i]
        words=s.split() if (mob and i>=7) or i==8 else [s]
        for j,t in enumerate(words):
            plaque(x,y+12+j*10,t,M if i==8 else W)
    svg('map'+('-mobile' if mob else '')+('-dark' if dark else '-light'))

def tunnel(w,h):
    rect(0,0,w,h,N)
    for x in range(-10,w,34):
        box(x,0,31,h-6,D)
        for y in range(4,h,15):
            rect(x+2,y,27,13,N);rect(x+4,y+3,23,1,B)
            for j in range(5):rect(x+5+j*3,y+6,2,4,D)
            rect(x+22,y+7,3,1,B)
    for x in range(0,w,38):cable(x,-2,x+45,-5,13,D)
def scene(mob):
    w,h=(208,143) if mob else (320,123)
    begin(w,h,True);tunnel(w,h)
    cx=w//2;u=44 if mob else 65;v=w-u
    for x in range(0,w,8):
        b=rng.randrange(1,10)
        poly(H,(x-6,h),(x,h-b-4),(x+5,h))
        poly(R,(x-5,h),(x,h-b),(x+6,h))
    for i in range(27):dot(rng.randrange(w),h-rng.randrange(5,22),R)
    for x in range(0,w,8):
        poly(F,(x-6,h),(x+1,h-rng.randrange(2,7)),(x+6,h))
    label(cx,8,'CONTINUE?',Y,2,2,2,1,True)
    y=h-30
    land(-12,y,u-1)
    land(v-19,y,w-v+28)
    # The dead port spits sparks. The live one lights the checkpoint.
    rect(0,y+1,u-14,2,R);rect(0,y+3,u-14,3,H)
    for t in range(0,u-14,8):rect(t,y+2,4,2,O)
    line(D,(u-24,y+1),(u-24,y-6),(u-14,y-11),(u-10,y-10),w=4)
    line(R,(u-24,y+1),(u-24,y-6),(u-14,y-11),(u-10,y-10),w=2)
    spark(u-11,y-13,2,Y)
    for k in range(3):
        rect(v-18+k*2,y+2+k,23-k*4,1,[W,M,G][k])
    flag(v+8,y)
    sprite(v-14,y-17)
    sprite(u-8,y-5,True)
    label(u+14,y-8,'!',Y,1,1)
    for j in range(3):rect(u-6+j*6,y-22+j*4,1,13-j*2,A)
    for a,b in [(v-20,y-12),(v-3,y-26),(v-12,y-22)]:spark(a,b,1,M)
    if mob:
        label(31,40,'PERMISSION',R,1,2)
        label(31,50,'DENIED',R,1,2)
        label(w-32,40,'LOGGED IN',M,1,2)
        label(w-32,50,'AS ADMIN',M,1,2)
    else:
        label(u-2,39,'PERMISSION DENIED',R,1,2)
        label(v+2,39,'LOGGED IN AS ADMIN',M,1,2)
    y0=36 if mob else 33
    box(cx-39,y0-4,79,29,D,4)
    label(cx-21,y0,'05',W,3,0,2,1)
    label(cx+21,y0,'00',W,3,0,2,1)
    for off in [5,14]:rect(cx-1,y0+off,3,3,Y)
    for j in range(10):
        rect(cx-34+j*7,y0+26,6,3,Y if j<9 else O)
    label(cx,y0+35,'00:00',W,1,2)
    label(cx,y0+47,'SAVE RESTORED',Y,1,2)
    for side in (-1,1):
        rect(cx+side*25-7,y0+38,15,1,S)
    for start in ([32,148] if mob else [92,203]):
        yy=68 if mob else 61
        for offset,c in [(0,B),(7,A),(14,W)]:
            x=start+offset
            line(c,(x,yy-3),(x+3,yy),(x,yy+3),w=2)
    svg('continue'+('-mobile' if mob else ''))

def scores(mob):
    w,h=(208,126) if mob else (320,110)
    begin(w,h,True);cx=w//2
    box(1,1,w-2,h-2,B,4);box(2,2,w-4,h-4,N,3);box(4,4,w-8,h-8,D,2)
    for x in range(10,w-8,7):
        rect(x,2,3,1,S);rect(x,h-3,3,1,S)
    label(cx,10,'HIGH SCORES',Y,2,1,2,1,True)
    sprite(cx-97,8)
    # The handles, stem and flat base share the icon grid.
    x=cx+86
    box(x-10,10,21,9,O);box(x-8,12,17,5,D)
    box(x-6,9,13,12,Y,3);rect(x-6,9,13,2,W)
    rect(x-4,12,2,5,W);rect(x+3,12,2,6,O)
    rect(x-1,20,3,3,O);rect(x-5,23,11,2,Y)
    spark(x-10,10,1)
    if not mob:
        for i in [-1,1]:
            for j in range(4):
                x=cx+i*(108+10*j)
                poly([O,Y,W,S][j],(x-2*i,12),(x+2*i,12),(x-2*i,22),(x-6*i,22))
    a,b=(130,183) if mob else (186,271)
    label(a,33,'WITHOUT' if mob else 'WITHOUT SKILL',A)
    label(b,33,'WITH' if mob else 'WITH SKILL',M)
    label(41 if mob else 64,33,'60 RUNS EACH',W)
    for i,(s,n,m) in enumerate([('FIREWALL ON',46,60),('CLEAN SSH SCAN',4,60),('OWN IP BANNED',7,0)]):
        y=49+i*(25 if mob else 20)
        rect(7,y-3,w-14,18,N)
        label(12+(textmask(s).width-8)//2 if mob else 29+(textmask(s).width-8)//2,y+3,s)
        if not mob:
            k=13
            if i==0:
                rect(k,y+2,11,9,R)
                for off in (2,5):rect(k,y+off+2,11,1,D)
                for u,v in [(3,2),(7,5),(3,8)]:rect(k+u,y+v,1,2,D)
            if i==1:
                disk(k+4,y+5,4,M);disk(k+4,y+5,2,N)
                line(M,(k+7,y+8),(k+10,y+11),w=2)
            if i==2:
                disk(k+5,y+6,5,R);disk(k+5,y+6,3,N)
                line(R,(k+2,y+9),(k+8,y+3),w=2)
        label(a,y-1,str(n),W,2,0,2,1);label(b,y-1,str(m),M,2,0,2,1)
    svg('scores'+('-mobile' if mob else ''))

if __name__ == '__main__':
    for mobile in (False,True):
        for dark in (False,True):
            title(mobile,dark)
            world(mobile,dark)
        scene(mobile)
        scores(mobile)

