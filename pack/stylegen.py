#!/usr/bin/env python3
"""Original, deterministic world artwork. Create and validate a shareable pack, never install it."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
import random
import shutil
import sys
import tempfile

# Works as a standalone module, inside the packaged Skill, and in the repo.
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from archive import dump, label, need, color, parse, read
import palette
import creator

W, H = 1536, 864
PHASES = ('dawn', 'day', 'dusk', 'night')
# Design language is explicit data, not a prompt or executable config.
PRESETS = {
    'orbit': {
        'title': 'Orbit Observatory', 'motif': 'rings / telemetry / orbital survey',
        'material': 'machined enamel', 'shape': 'rectangle', 'radius': 7,
        'font': 'mono', 'icon': 'rounded-square', 'motion': 'subtle',
        'palette': {
            'light': dict(base='#E8F2F2', surface='#D6E8EA', accent='#125968', signal='#954520', ink='#183D47'),
            'dark': dict(base='#101D30', surface='#21354D', accent='#8BE5D8', signal='#F5B378', ink='#E9F6F8')},
        'sky': {'dawn':('#8F819A','#F1BEA3'), 'day':('#9EC2D1','#E8F1DE'),
                'dusk':('#283952','#B0786E'), 'night':('#0C162B','#263D60')},
    },
    'garden': {
        'title': 'Paper Garden', 'motif': 'ink hills / reed leaves / moon gate',
        'material': 'layered paper', 'shape': 'rounded', 'radius': 20,
        'font': 'serif', 'icon': 'medallion', 'motion': 'subtle',
        'palette': {
            'light': dict(base='#F4EDDF', surface='#E1E3CF', accent='#305F51', signal='#984D37', ink='#374D3F'),
            'dark': dict(base='#172C2C', surface='#28453D', accent='#C1D5A1', signal='#ECA884', ink='#EEF1DA')},
        'sky': {'dawn':('#D8B9A5','#F3E1BC'), 'day':('#E6E0C8','#FAF2DC'),
                'dusk':('#8C9B85','#E6B194'), 'night':('#1A3437','#58706A')},
    },
    'atelier': {
        'title': 'Brass Atelier', 'motif': 'sunburst / stepped arches / glasswork',
        'material': 'brass and stained glass', 'shape': 'rectangle', 'radius': 2,
        'font': 'serif', 'icon': 'stepped', 'motion': 'none',
        'palette': {
            'light': dict(base='#F2E6D0', surface='#E2CFAB', accent='#74482D', signal='#77473D', ink='#3E2D27'),
            'dark': dict(base='#251B27', surface='#45323B', accent='#E6C17C', signal='#F2A8B0', ink='#FFF0DB')},
        'sky': {'dawn':('#B07A75','#F2D2A0'),'day':('#C0B5A2','#F4E3B9'),
                'dusk':('#624253','#D99B85'),'night':('#231D35','#60435E')},
    },
}


def pil():
    try:
        from PIL import Image, ImageDraw, ImageFont
    except ImportError as exc:
        raise ValueError('The optional authoring generator requires Pillow. Importing an existing pack does not require this generator.') from exc
    return Image, ImageDraw, ImageFont


def rgb(c):
    return tuple(int(c[i:i+2], 16) for i in (1, 3, 5))


def blend(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def tone(a, b, t):
    return '#'+''.join('%02X' % v for v in blend(rgb(a), rgb(b), t))


def get_palette(style, accent=None):
    p = json.loads(json.dumps(PRESETS[style]['palette']))
    if accent:
        need(color(accent), '--accent requires #RRGGBB')
        for look in ('light','dark'):
            p[look]['accent'] = palette.readable(accent, p[look]['surface'], 3)
    result = dict(format='scene.colors/1', **p)
    return palette.validate(result)


def phase_roles(p, phase):
    amt = {'dawn': .24, 'day': 0, 'dusk': .66, 'night': 1}[phase]
    roles = {role: tone(p['light'][role], p['dark'][role], amt) for role in p['light']}
    if phase in ('dawn','dusk'):
        # Keep foreground usable during intermediate stages rather than blending to gray-on-gray.
        look = 'light' if phase=='dawn' else 'dark'
        roles['ink'] = p[look]['ink']
        endpoint = '#FFFFFF' if look=='light' else '#000000'
        for key in ('base','surface'):
            start=roles[key]
            for n in range(101):
                roles[key]=tone(start,endpoint,n/100)
                if palette.contrast(roles['ink'],roles[key])>=4.5:break
        for key in ('accent','signal'):
            # One hue correction against both backgrounds, not alternating two conflicting fixes.
            start=roles[key];end='#000000' if look=='light' else '#FFFFFF'
            for n in range(101):
                roles[key]=tone(start,end,n/100)
                if all(palette.contrast(roles[key],roles[bg])>=3 for bg in ('base','surface')):break
    return roles


def gradient(a,b):
    Image, ImageDraw, _ = pil()
    im=Image.new('RGB',(W,H)); d=ImageDraw.Draw(im)
    for y in range(H):
        d.line((0,y,W,y),fill=blend(rgb(a),rgb(b),y/(H-1)))
    return im


def orbital(phase, p, seed):
    Image, ImageDraw, _=pil(); im=gradient(*PRESETS['orbit']['sky'][phase]); d=ImageDraw.Draw(im)
    dark=phase in ('dusk','night'); rng=random.Random(seed)
    if dark:
        for _ in range(150):
            x,y=rng.randrange(W),rng.randrange(430); radius=rng.choice([1,1,1,2])
            d.ellipse((x-radius,y-radius,x+radius,y+radius),fill=blend(rgb(p['ink']),rgb('#40556A'),rng.random()*.65))
    # Large atmospheric orbital body with elliptical ring system, diagonal horizons.
    cx,cy,r=1070,275,176
    for q in range(7,0,-1):
        d.ellipse((cx-r-q*11,cy-r-q*11,cx+r+q*11,cy+r+q*11),outline=tone(PRESETS['orbit']['sky'][phase][0],p['accent'],.12+q*.02),width=2)
    # Separate orbital ring and planetary sphere. Ring typography never gets baked into wallpaper.
    ring=Image.new('RGBA',(680,355)); rd=ImageDraw.Draw(ring)
    for n in range(8): rd.ellipse((42+n*7,110+n*4,638-n*7,247-n*4),outline=(*rgb(p['accent']),130+n*12),width=2)
    ring=ring.rotate(21,expand=True,resample=Image.Resampling.BICUBIC)
    im.paste(ring,(cx-ring.width//2,cy-ring.height//2),ring); d=ImageDraw.Draw(im)
    d.ellipse((cx-r,cy-r,cx+r,cy+r),fill=tone(p['surface'],p['accent'],.17),outline=p['ink'],width=2)
    for y in range(cy-r+1,cy+r):
        xw=math.sqrt(max(0,r*r-(cy-y)**2)); t=(y-(cy-r))/(2*r)
        d.line((int(cx-xw),y,int(cx+xw),y),fill=tone(p['surface'],p['accent'],.38-.25*t))
    for j in range(5):
        yy=cy-70+j*33; xw=math.sqrt(r*r-(cy-yy)**2)
        d.line((int(cx-xw)+4,yy,int(cx+xw)-4,yy),fill=tone(p['surface'],p['ink'],.20),width=3)
    # Front arc crosses in front of the sphere, adding depth.
    im.paste(ring.crop((0, ring.height//2,ring.width,ring.height)),(cx-ring.width//2,cy),ring.crop((0, ring.height//2,ring.width,ring.height)))
    d=ImageDraw.Draw(im)
    d.line((0,470,W,615),fill=tone(p['accent'],p['surface'],.55),width=3)
    d.polygon([(0,585),(500,510),(1030,635),(W,550),(W,H),(0,H)],fill=tone(p['base'],p['accent'],.26))
    d.polygon([(0,688),(520,608),(W,690),(W,H),(0,H)],fill=p['surface'])
    for x in range(-500,2200,120): d.line((W//2,580,x,H),fill=tone(p['surface'],p['accent'],.22),width=1)
    for y in (710,750,810,863): d.line((0,y,W,y),fill=tone(p['surface'],p['accent'],.22),width=1)
    # Asymmetric observatory silhouette, telescope and small beacon (real hotspot positions).
    d.polygon([(168,650),(168,493),(227,437),(552,437),(616,500),(616,649)],fill=p['base'],outline=p['accent'],width=3)
    d.polygon([(190,493),(245,451),(542,451),(592,493)],fill=p['surface'],outline=p['accent'],width=2)
    d.rectangle((206,519,579,624),outline=p['accent'],width=2)
    for j in range(5):
        x=220+68*j;d.rectangle((x,538,x+53,603),fill=tone(p['surface'],p['accent'],.27),outline=p['accent'],width=2)
    d.ellipse((300,365,460,473),fill=p['surface'],outline=p['accent'],width=4)
    d.line((380,404,469,337),fill=p['ink'],width=18)
    d.polygon([(437,336),(489,302),(515,341),(470,378)],fill=p['accent'],outline=p['base'],width=3)
    d.rounded_rectangle((535,384,606,430),radius=6,fill=p['surface'],outline=p['ink'],width=2)
    d.ellipse((555,393,587,425),fill=p['signal'],outline=p['ink'],width=2)
    return im, [{'action':'light','rect':[.342,.433,.061,.076]},{'action':'terminal','rect':[.13,.57,.247,.16]}]


def paper(phase,p,seed):
    Image, ImageDraw, _=pil(); im=gradient(*PRESETS['garden']['sky'][phase]); d=ImageDraw.Draw(im);rng=random.Random(seed)
    dark=phase in ('dusk','night'); moon='#F5E4BC' if not dark else '#E7E7C4'
    d.ellipse((1080,116,1226,262),fill=moon)
    # Landscapes constructed as successive cut-paper ridges, each in a different silhouette.
    layers=[(390,105,.25),(480,125,.44),(565,96,.68)]
    for j,(baseline,amplitude,amount) in enumerate(layers):
        points=[(-3,H)]
        for x in range(-30,W+31,18):
            ridge=baseline-amplitude*(math.sin(x/185+j*1.84)*.58+math.sin(x/87+j*.7)*.22+math.sin(x/40+j*2.3)*.10)
            points.append((x,int(ridge)))
        points.extend([(W+3,H),(-3,H)])
        d.polygon(points,fill=tone(PRESETS['garden']['sky'][phase][1],p['accent'],amount),outline=tone(p['surface'],p['accent'],amount*.6))
    # River bands and pale winding reflections.
    d.polygon([(0,645),(300,610),(615,662),(1000,608),(W,650),(W,H),(0,H)],fill=tone(p['surface'],p['accent'],.30))
    for j in range(32):
        y=645+j*7; x=rng.randrange(W); length=rng.randrange(36,150)
        d.line((x,y,min(W,x+length),y),fill=tone(p['surface'],p['ink'],.23),width=2)
    # Moon gate in garden foreground; thick paper rings + stone path.
    gate=(165,315,555,705);d.ellipse(gate,fill=p['surface'],outline=p['ink'],width=4)
    d.ellipse((195,345,525,675),outline=p['accent'],width=9)
    d.ellipse((210,360,510,660),fill=tone(p['surface'],p['base'],.75),outline=p['ink'],width=2)
    # Opening shows distant hills, using same geometry and different tone.
    mask=Image.new('L',(W,H)); md=ImageDraw.Draw(mask);md.ellipse((215,365,505,655),fill=255)
    inside=im.copy(); inner=ImageDraw.Draw(inside)
    inner.rectangle((210,360,510,660),fill=tone(p['base'],p['surface'],.32))
    for j, h in enumerate((488,550,610)):
        inner.polygon([(210,660),(210,h),(270,h-70),(330,h-38),(390,h-88),(510,h-10),(510,660)],fill=tone(p['surface'],p['accent'],.18+j*.25))
    im.paste(inside,(0,0),mask);d=ImageDraw.Draw(im)
    d.polygon([(245,690),(471,690),(585,H),(130,H)],fill=p['base'],outline=p['accent'],width=2)
    for y in (704,733,770,816):d.line((230-(y-700)//3,y,485+(y-700)//3,y),fill=p['accent'],width=2)
    # Hand-shaped reeds and willow sprays; deterministic arrangement.
    for center in (80,625,1320,1460):
        for _ in range(19):
            x=center+rng.randint(-50,50); h=rng.randrange(80,250); y=H-rng.randrange(0,60); bend=rng.randrange(-50,51)
            stem=tone(p['accent'],p['ink'],rng.random()*.4)
            d.line([(x,y),(x+bend//2,y-h//2),(x+bend,y-h)],fill=stem,width=rng.choice((2,3,4)))
            for sign in (-1,1):
                yy=y-h*3//4; xx=x+bend*3//4
                d.polygon([(xx,yy),(xx+sign*29,yy-28),(xx+sign*38,yy+2),(xx+sign*7,yy+6)],fill=stem)
    # Lantern attached to reed garden gate; warm even at night.
    d.line((602,370,602,485),fill=p['ink'],width=5); d.polygon([(580,430),(624,430),(638,480),(566,480)],fill=p['signal'],outline=p['ink'],width=3)
    d.line((572,467,634,467),fill=p['ink'],width=3)
    return im,[{'action':'light','rect':[.365,.485,.057,.082]},{'action':'folder','rect':[.14,.44,.192,.32]}]


def deco(phase,p,seed):
    Image,ImageDraw,_=pil();im=gradient(*PRESETS['atelier']['sky'][phase]);d=ImageDraw.Draw(im);rng=random.Random(seed)
    # Art Deco interior: repeated windows, tapered pilasters and geometric stained glass.
    for x in range(-40,W+120,256):
        d.rectangle((x,75,x+206,625),fill=p['base'],outline=p['accent'],width=3)
        d.rounded_rectangle((x+16,95,x+190,605),radius=84,fill=p['surface'],outline=p['accent'],width=4)
        d.rounded_rectangle((x+29,109,x+177,590),radius=70,outline=p['accent'],width=2)
        for y in range(230,572,95):
            d.polygon([(x+103,y-58),(x+158,y),(x+103,y+66),(x+48,y)],fill=tone(p['surface'],p['signal'],rng.choice((.16,.22,.30,.36))),outline=p['accent'],width=3)
        d.line((x+103,120,x+103,588),fill=p['accent'],width=3)
        for edge in (x+8,x+198):d.line((edge,80,edge,620),fill=tone(p['accent'],p['surface'],.35),width=3)
    # Main oversized stepped portal; separate fan geometry, not just recolored orbital rings.
    d.rectangle((465,46,1071,715),fill=p['base'],outline=p['accent'],width=5)
    d.rectangle((485,66,1051,695),outline=p['accent'],width=2)
    for pad in (37,55,73):
        d.rounded_rectangle((465+pad,46+pad,1071-pad,715-pad),radius=160-pad//2,outline=tone(p['accent'],p['signal'],pad/175),width=5)
    d.arc((550,118,986,568),180,360,fill=p['accent'],width=6)
    center=(768,366)
    for deg in range(196,345,13):
        th=math.radians(deg);x=center[0]+210*math.cos(th); y=center[1]+210*math.sin(th)
        d.line((center[0],center[1],x,y),fill=p['accent'],width=3)
    for y in range(405,655,70):
        d.polygon([(578,y),(758,y+14),(758,y+52),(578,y+38)],fill=tone(p['surface'],p['signal'],.17),outline=p['accent'],width=2)
        d.polygon([(778,y+14),(958,y),(958,y+38),(778,y+52)],fill=tone(p['surface'],p['signal'],.17),outline=p['accent'],width=2)
    # Brass door pull / light control.
    d.ellipse((729,520,755,546),fill=p['accent'],outline=p['ink'],width=2)
    d.ellipse((781,520,807,546),fill=p['accent'],outline=p['ink'],width=2)
    d.ellipse((750,342,786,378),fill=p['signal'],outline=p['ink'],width=2)
    d.rectangle((0,710,W,H),fill=p['surface'])
    for x in range(-1000,2600,165):d.line((768,710,x,H),fill=tone(p['accent'],p['surface'],.42),width=2)
    for y in (742,777,820,860):d.line((0,y,W,y),fill=tone(p['accent'],p['surface'],.42),width=1)
    return im,[{'action':'light','rect':[.476,.39,.048,.069]},{'action':'applications','rect':[.36,.48,.28,.28]}]


RENDER={'orbit':orbital,'garden':paper,'atelier':deco}


def art(style,phase,p,seed):
    return RENDER[style](phase,phase_roles(p,phase),seed)


def glyph(d,name,c):
    # Draw one legible and distinct symbol at 256px scale. All roles share the style frame, not the glyph.
    if name=='terminal':
        d.line([(70,99),(114,132),(70,165)],fill=c,width=22,joint='curve');d.line((127,169,185,169),fill=c,width=20)
    elif name=='grid':
        for x in (76,139):
            for y in (76,139):d.rounded_rectangle((x,y,x+42,y+42),radius=4,fill=c)
    elif name=='home':
        d.polygon([(62,122),(128,65),(194,122),(183,122),(183,188),(145,188),(145,149),(113,149),(113,188),(73,188),(73,122)],fill=c)
    elif name=='folder':
        d.rounded_rectangle((62,92,194,184),radius=10,outline=c,width=12);d.rectangle((65,70,121,96),fill=c)
    elif name in ('settings','mark'):
        d.ellipse((85,85,171,171),outline=c,width=15)
        for a in range(0,360,45):
            x=128+56*math.cos(math.radians(a));y=128+56*math.sin(math.radians(a));d.line((128+40*math.cos(math.radians(a)),128+40*math.sin(math.radians(a)),x,y),fill=c,width=11)
    elif name=='browser':
        d.ellipse((65,65,191,191),outline=c,width=13);d.line((68,128,188,128),fill=c,width=11);d.ellipse((103,65,153,191),outline=c,width=9)
    elif name=='editor' or name=='code':
        d.line([(112,87),(74,128),(112,169)],fill=c,width=13);d.line([(144,87),(182,128),(144,169)],fill=c,width=13);d.line((135,83,121,174),fill=c,width=9)
    elif name=='mail':
        d.rounded_rectangle((66,89,190,175),radius=8,outline=c,width=12);d.line([(72,99),(128,143),(184,99)],fill=c,width=12)
    elif name=='music':
        d.line([(102,161),(102,79),(183,67),(183,151)],fill=c,width=14);d.ellipse((70,147,108,181),fill=c);d.ellipse((150,137,188,171),fill=c)
    elif name=='photos' or name=='image':
        d.rectangle((67,81,189,177),outline=c,width=11);d.ellipse((145,95,163,113),fill=c);d.line([(77,158),(115,118),(148,156),(164,139),(179,153)],fill=c,width=11)
    elif name=='codex':
        d.polygon([(128,65),(168,88),(168,142),(128,165),(88,142),(88,88)],outline=c,width=12);d.line((128,165,128,188),fill=c,width=10)
    else:
        d.rounded_rectangle((91,63,165,193),radius=7,outline=c,width=10);d.line((105,108,151,108),fill=c,width=9);d.line((105,138,151,138),fill=c,width=9);d.line((105,168,138,168),fill=c,width=9)


def tile(style,name,p):
    Image,ImageDraw,_=pil()
    im=Image.new('RGBA',(256,256)); d=ImageDraw.Draw(im)
    edge=tone(p['base'],p['accent'],.35)
    fill=tone(p['base'],p['surface'],.6)
    # Distinct silhouettes and light material shading. One rim only; icon
    # ornament is secondary to a legible symbol at real dock size.
    if style=='garden':
        d.ellipse((13,17,243,247),fill=(*rgb(p['ink']),38))
        d.ellipse((12,10,244,242),fill=fill,outline=edge,width=3)
        d.arc((17,15,239,237),210,330,fill=p['base'],width=4)
        if name not in ('slot','plate','hover','selected'):
            d.ellipse((115,29,141,39),fill=tone(p['surface'],p['accent'],.7))
    elif style=='atelier':
        points=[(28,10),(228,10),(246,28),(246,228),(228,246),(28,246),(10,228),(10,28)]
        d.polygon(points,fill=fill,outline=edge,width=3)
        d.line((30,15,226,15),fill=p['accent'],width=4)
        d.line((15,30,15,226),fill=p['base'],width=3)
        if name not in ('slot','plate','hover','selected'):
            d.polygon([(128,25),(138,35),(128,45),(118,35)],fill=p['signal'])
    else:
        d.rounded_rectangle((13,18,243,248),radius=38,fill=(*rgb(p['ink']),36))
        d.rounded_rectangle((12,10,244,242),radius=38,fill=fill,outline=edge,width=3)
        d.line((92,25,164,25),fill=p['signal'],width=4)
    if name in ('slot','plate','hover','selected'):
        if name in ('hover','selected'):
            d.rounded_rectangle((24,24,232,232),radius=22,outline=p['signal'],width=5)
        return im
    glyph(d,name,p['ink']);return im


def bar(style,which,p):
    Image,ImageDraw,_=pil(); size=(1440,240) if which=='dock' else (1536,84);im=Image.new('RGBA',size);d=ImageDraw.Draw(im);w,h=size
    if which=='top':
        d.line((0,18,w,18),fill=(*rgb(p['accent']),185),width=3)
        if style=='garden':
            for x in range(10,w,56):
                d.arc((x,-4,x+35,38),0,160,fill=(*rgb(p['accent']),160),width=2)
        elif style=='atelier':
            for x in range(0,w,32):
                d.polygon([(x,18),(x+12,4),(x+24,18),(x+12,32)],outline=(*rgb(p['accent']),185),width=2)
        else:
            for x in range(0,w,72):d.rectangle((x,6,x+7,13),fill=(*rgb(p['signal']),220))
        return im
    d.rounded_rectangle((7,10,w-7,h-10),radius=35 if style=='garden' else 11,fill=(*rgb(p['base']),244),outline=p['accent'],width=5)
    d.line((56,27,w-56,27),fill=p['accent'],width=3);d.line((56,h-27,w-56,h-27),fill=p['accent'],width=3)
    for x in (44,w-44):
        if style=='garden':d.ellipse((x-20,90,x+20,130),outline=p['accent'],width=4)
        elif style=='atelier':d.polygon([(x,82),(x+24,120),(x,158),(x-24,120)],fill=p['signal'],outline=p['accent'],width=3)
        else:d.rectangle((x-4,80,x+4,160),fill=p['signal']);d.ellipse((x-12,100,x+12,124),outline=p['accent'],width=3)
    return im


def crop_surface(style,p,scene,kind):
    Image,ImageDraw,_=pil();im=Image.new('RGB',(W,H),p['base']);d=ImageDraw.Draw(im)
    if kind=='terminal':
        # An inset ornament, majority flat base for live terminal text.
        mini=scene.resize((480,270),Image.Resampling.LANCZOS).convert('RGB')
        im.paste(Image.blend(Image.new('RGB',mini.size,p['base']),mini,.12),(W-480,H-270));d=ImageDraw.Draw(im)
        d.line((0,H-22,W,H-22),fill=tone(p['base'],p['accent'],.22),width=3)
    else:
        mini=scene.resize((360,202),Image.Resampling.LANCZOS).convert('RGB')
        im.paste(Image.blend(Image.new('RGB',mini.size,p['base']),mini,.20),(W-390,H-232));d=ImageDraw.Draw(im)
        d.rectangle((12,12,W-12,H-12),outline=tone(p['base'],p['accent'],.24),width=2)
    return im


def save(im,path): im.save(path,'PNG',optimize=True)


def font(size,bold=False):
    _,_,Font=pil()
    # Contact sheets are generated evidence; no system font is included in the pack.
    names=('DejaVuSans-Bold.ttf','Arial Bold.ttf') if bold else ('DejaVuSans.ttf','Arial.ttf')
    for n in names:
        try:return Font.truetype(n,size)
        except OSError:pass
    return Font.load_default()


def contact_sheet(folder,style,title,p,scenes):
    Image,ImageDraw,_=pil(); im=Image.new('RGB',(1280,990),'#101922');d=ImageDraw.Draw(im)
    d.text((36,24),title,fill='#F2F4EC',font=font(31,True));d.text((37,66),PRESETS[style]['motif'].upper(),fill='#AABAC9',font=font(14))
    for i,phase in enumerate(PHASES):
        x=36+(i%2)*615;y=105+(i//2)*328; roles=phase_roles(p,phase)
        im.paste(scenes[phase].resize((593,333),Image.Resampling.LANCZOS).crop((0,0,593,292)),(x,y));d=ImageDraw.Draw(im)
        d.rectangle((x,y+292,x+592,y+321),fill=roles['surface']);d.text((x+12,y+297),phase.upper(),fill=roles['ink'],font=font(16,True))
        for j,k in enumerate(('base','surface','accent','signal','ink')):d.rectangle((x+315+52*j,y+296,x+360+52*j,y+317),fill=roles[k])
    # Real files composing an artwork sheet: no buttons pretending to be a running desktop.
    y=790;d.text((36,y),'ACTUAL PACK ARTWORK / DAY + NIGHT',fill='#B4C3CE',font=font(13,True))
    for row,look in enumerate(('light','dark')):
        suffix='' if look=='light' else '-dark'; yy=818+row*75; plate=Image.open(folder/f'bar-dock{suffix}.png').convert('RGBA').resize((590,69),Image.Resampling.LANCZOS)
        im.paste(plate,(36,yy),plate)
        for j,name in enumerate(('terminal','grid','folder','browser','settings','editor','music','mail')):
            icon=Image.open(folder/f'bar-{name}{suffix}.png').convert('RGBA').resize((60,60),Image.Resampling.LANCZOS)
            im.paste(icon,(42+j*72,yy+4),icon)
        for j,k in enumerate(('base','surface','accent','signal','ink')):
            xx=661+j*110;d.rectangle((xx,yy,xx+93,yy+49),fill=p[look][k]);d.text((xx,yy+53),k.upper(),fill='#BED0DA',font=font(11,True))
    return im


def recipe_value(style,name,seed,accent):
    need(style in PRESETS,'Unknown style')
    need(type(seed) is int and 0<=seed<=4294967295,'seed must be an integer in 0…4294967295')
    if accent is not None:need(color(accent),'accent requires #RRGGBB')
    name=name or PRESETS[style]['title'];need(label(name,36),'name must have 1–36 visible characters')
    return dict(format='scene.creator/1',style=style,name=name,seed=seed,accent=accent)


def load_recipe(path):
    need(path.is_file() and not path.is_symlink() and 0<path.stat().st_size<=8192,'Use a local recipe JSON <= 8 KiB')
    r=parse(path.read_bytes());need(isinstance(r,dict) and set(r)=={'format','style','name','seed','accent'} and r['format']=='scene.creator/1','Invalid creator recipe')
    return recipe_value(r['style'],r['name'],r['seed'],r['accent'])


def write_recipe(recipe,target):
    with target.open('xb') as stream:stream.write(dump(recipe))


def generate(recipe,out,*,extended=False):
    out=out.absolute();need(not out.exists() and not out.is_symlink(),'Choose a fresh output directory; existing work is never replaced')
    need(out.parent.is_dir() and not out.parent.is_symlink(),'Output parent must be an existing local directory')
    style,title,seed,accent=(recipe[k] for k in ('style','name','seed','accent'))
    spec=PRESETS[style]; p=get_palette(style,accent)
    # Stage and verify before creating the exclusive output directory.
    with tempfile.TemporaryDirectory(dir=out.parent,prefix='.scene-author-') as t:
        folder=Path(t)/'world';folder.mkdir();assets=folder/'assets';assets.mkdir();scenes={}
        for phase in PHASES:
            scenes[phase],zones=art(style,phase,p,seed)
            # dawn/dusk original frames kept for extended format or manual creation, ignored by v3 builder.
            if phase in ('day','night'):save(scenes[phase],assets/f'{phase}.png')
        (assets/'zones.json').write_bytes(dump(zones))
        (assets/'appearance.json').write_bytes(dump(dict(enabled=True,dockSize=62,tuning=dict(look='auto',style='stars' if style=='orbit' else 'mixed',density=.8,speed=.8,ripple=style=='garden',glow=style!='atelier'))))
        (assets/'palette.json').write_bytes(dump(p))
        (assets/'bars.json').write_bytes(dump(dict(topCap=50,topFit='tile',dockCap=86,dockFit='stretch',iconScale=89)))
        for look,phase in (('light','day'),('dark','night')):
            suffix='' if look=='light' else '-dark';c=p[look];scene=scenes[phase]
            for which in ('dock','top'):save(bar(style,which,c),assets/f'bar-{which}{suffix}.png')
            for name in ('slot','plate','hover','selected','mark','home','grid','folder','settings','terminal','browser','editor','codex','mail','music','notes','photos'):save(tile(style,name,c),assets/f'bar-{name}{suffix}.png')
            indicator=pil()[0].new('RGBA',(192,48));dr=pil()[1].Draw(indicator);dr.rounded_rectangle((64,10,128,38),radius=14 if style=='garden' else 2,fill=c['signal']);save(indicator,assets/f'bar-running{suffix}.png')
            save(crop_surface(style,c,scene,'finder'),assets/f'finder{suffix}.png')
        for name in ('folder','pdf','image','text','code','audio'):
            save(tile(style,{'audio':'music'}.get(name,name),p['light']),assets/f'icon-{name}.png')
        save(crop_surface(style,p['dark'],scenes['night'],'terminal'),assets/'terminal.png')
        for name,phase in (('chrome.png','day'),('chrome-2.png','dusk'),('chrome-3.png','night')):save(scenes[phase],assets/name)
        write_recipe(recipe,folder/'recipe.json')
        for phase in ('dawn','dusk'):save(scenes[phase],folder/f'{phase}.png')
        design_tokens={'format':'scene.creator.tokens/1','motif':spec['motif'],'material':spec['material'],'shape':spec['shape'],'radius':spec['radius'],'font':spec['font'],'icon':spec['icon'],'motion':spec['motion'],'phases':{phase:phase_roles(p,phase) for phase in PHASES}}
        (folder/'design-tokens.json').write_bytes(dump(design_tokens))
        pack=folder/f'{style}.scenepack'
        args=argparse.Namespace(dir=assets,out=pack,id=f'world-{style}',name=title,version='1.0.0',author=None,license='local-only',on_login=None)
        creator.make(args)
        with tempfile.TemporaryDirectory() as check:
            manifest=read(pack,Path(check))
        # Verify exact expected v3 coverage, not successful image generation alone.
        wanted={'desktop','bars','items','finder','terminal','chrome','apps'}
        need(set(manifest['components'])==wanted,'Generated v3 component set is incomplete')
        sheet=contact_sheet(assets,style,title,p,scenes);sheet.save(folder/'artwork-preview.jpg','JPEG',quality=88,optimize=True)
        result={'format':manifest['format'],'pack':pack.name,'components':sorted(wanted),'sha256':hashlib.sha256(pack.read_bytes()).hexdigest(),'bytes':pack.stat().st_size,'contrast':palette.audit(p),'recipe':recipe,'preview':'artwork-preview.jpg','preview_kind':'composed artwork from exact source files; not a running desktop','not_included':['boot','greeter','lock','entry','arbitrary-app-interiors'],'installed':False}
        if extended:
            result.update(extend_v4(folder,style,manifest,p,scenes,pack,design_tokens))
        (folder/'report.json').write_bytes(dump(result));shutil.copytree(folder,out,dirs_exist_ok=False)
    return dict(result,output=str(out))


def extend_v4(folder,style,manifest,p,scenes,pack,tokens):
    try:
        import skinpack_v4 as v4
    except ImportError as exc:
        raise ValueError('This creator build does not contain the v4 registry. Create v3 or use a newer build.') from exc
    sources={'base.scenepack':pack}; art_folder=folder/'assets'; source_folder=folder/'v4-art'; source_folder.mkdir()
    def ref(name,source):
        key=f'assets/{name}.png'; sources[key]=source; return key
    bg={phase:ref('world-'+phase,art_folder/f'{phase}.png' if phase in ('day','night') else folder/f'{phase}.png') for phase in PHASES}
    spec=PRESETS[style]; common=dict(shape=spec['shape'],radius=spec['radius'],border=2 if style!='atelier' else 3,
        spacing=12 if style=='garden' else 8,font=spec['font'],motion=spec['motion'],opacity=1.0,
        colors={'background':'surface','foreground':'ink','border':'accent','accent':'accent','indicator':'signal'})
    def roles(phase):
        q=tokens['phases'][phase]
        return {'background':q['surface'],'foreground':q['ink'],'border':q['accent'],'accent':q['accent'],'indicator':q['signal']}
    components={}
    def component(name,layout,size=None,day_assets=None,night_assets=None,phase_assets=None,base_color=None):
        skin=dict(common,layout=layout)
        if size is not None:skin['size']=size
        if base_color:skin=dict(skin,colors=dict(skin['colors'],background=base_color))
        def variant(phase):
            colors=roles(phase)
            if base_color:colors['background']=tokens['phases'][phase][base_color]
            record={'style':{'colors':colors}}
            if phase_assets:record['assets']=phase_assets[phase]
            elif night_assets and phase in ('dusk','night'):record['assets']=night_assets
            return record
        components[name]={'required':False,'style':skin,'variants':{phase:variant(phase) for phase in PHASES}}
        if day_assets:components[name]['assets']=day_assets
    def phase_pair(name,stem):
        return ({name:ref(stem+'-day',art_folder/f'{stem}.png')},{name:ref(stem+'-night',art_folder/f'{stem}-dark.png')})
    component('desktop','center',phase_assets={ph:{'background':bg[ph]} for ph in PHASES},base_color='base')
    day,night=phase_pair('frame','bar-top');component('panel','top',40,day,night)
    # Dock is a single authored surface, not three nested frames. Keep
    # legacy bar art in the embedded pack; V4 uses real geometry instead.
    component('dock','bottom',{'orbit':40,'garden':42,'atelier':40}[style])
    components['dock']['style'].update(shape='rounded' if style!='atelier' else 'rectangle',
        radius={'orbit':14,'garden':23,'atelier':0}[style],border=1,
        spacing={'orbit':5,'garden':8,'atelier':6}[style],font='system',motion='none')
    day,night=phase_pair('icon','bar-grid');component('launcher','grid',56,day,night)
    day,night=phase_pair('icon','bar-settings');component('control-center','stack',48,day,night)
    day,night=phase_pair('icon','bar-mail');component('notification','stack',48,day,night)
    component('window','center',base_color='base')
    day,night=phase_pair('background','finder');component('file-manager','center',day_assets=day,night_assets=night,base_color='base')
    component('terminal','center',day_assets={'background':ref('terminal',art_folder/'terminal.png')},base_color='base')
    component('app-icons','grid',64,{'icon':ref('folder-icon',art_folder/'icon-folder.png')})
    component('toolkit','stack',base_color='base')
    # Static non-authentication visual targets only; no code or login controls.
    for target in ('greeter','lock'):
        component(target,'center',phase_assets={phase:{'background':bg[phase]} for phase in PHASES},base_color='base')
    envelope=dict(format='scene.pack/4',id=manifest['id'],name=manifest['name'],version=manifest['version'],license=manifest['license'],
                  base='base.scenepack',components=components,phases=dict(zip(PHASES,('05:30','08:00','17:00','20:00'))))
    # An editable author artifact separate from the validated portable ZIP.
    (folder/'v4-design.json').write_bytes(dump(envelope))
    for key,source in sources.items():
        dest=source_folder/key;dest.parent.mkdir(exist_ok=True);shutil.copyfile(source,dest)
    dest=folder/f'{style}-v4.scenepack'; v4.build(envelope,sources,dest); actual=v4.validate(dest)
    with tempfile.TemporaryDirectory() as tmp:
        projected=Path(tmp)/'compat.scenepack';loss=v4.project(dest,projected)
        need(projected.read_bytes()==pack.read_bytes(),'v4 compatibility projection differs from the v3 pack')
    return {'v4_pack':dest.name,'v4_sha256':hashlib.sha256(dest.read_bytes()).hexdigest(),'v4_components':sorted(actual['components']),
            'v4_assets':len(actual['files'])-1,'v4_projection_loss':loss['lost_components'],'v4_original_phase_art':True,
            'v4_coverage':{'greeter':'static preview data only','lock':'static preview data only','host_activation':'not performed'}}


def main(argv=None):
    parser=argparse.ArgumentParser(description=__doc__);subs=parser.add_subparsers(dest='command',required=True)
    subs.add_parser('list',help='List original art styles and motifs')
    p=subs.add_parser('create',help='Create asset folder, validated package, and artwork preview')
    p.add_argument('output',type=Path);src=p.add_mutually_exclusive_group(required=True);src.add_argument('--style',choices=PRESETS);src.add_argument('--recipe',type=Path)
    p.add_argument('--name');p.add_argument('--seed',type=int,default=1);p.add_argument('--accent');p.add_argument('--v4',action='store_true',help='Also compose v4 when the v4 registry is available')
    a=parser.parse_args(argv)
    try:
        if a.command=='list':result={name:{k:spec[k] for k in ('title','motif','material','shape','font','motion')} for name,spec in PRESETS.items()}
        else:
            if a.recipe:
                need(a.name is None and a.accent is None and a.seed==1,'Edit the recipe instead of mixing it with style overrides')
                recipe=load_recipe(a.recipe)
            else:recipe=recipe_value(a.style,a.name,a.seed,a.accent)
            result=generate(recipe,a.output,extended=a.v4)
        print(json.dumps(result,ensure_ascii=False,sort_keys=True,indent=2));return 0
    except (OSError,ValueError,TypeError) as exc:
        print(f'Creator: {exc}',file=sys.stderr);return 2

if __name__=='__main__':sys.exit(main())
