"""Makes a small game of OSSys's own for the test of !OpenAnnihilation: no part of any other game is in it.

python3 -I made.py FOLDER

Two sides, each with a commander, a walker, a tank, an aircraft and a tower; one weapon; one map, "Made Ground"; and the
menus on the way to a skirmish. Everything is drawn or written here, and FOLDER gets it as the one archive the engine
looks for, with a staged battle beside it (made.stage) and the view that measures it (made.bench).

Two lines are tokens the engine compares and refuses a file without, whoever wrote the file: the archive's last 36
bytes (TRAILER) and a line in each unit's description (TOKEN). They say what the formats ask, not whose this is.

GPL-3.0-only, as Open Annihilation, whose documents of the formats this follows.
"""
import math, os, random, struct, sys, zlib
out, side = sys.argv[1], 128   # the map's side, in tiles of 32 pixels
rng = random.Random(7)
files = {}

# --- The palette: 0 black, then 15 hues of 16 shades, and 255 white. ---
hues = [(1,1,1),(1,.3,.2),(.25,.45,1),(.35,.8,.3),(.9,.8,.3),(.6,.45,.3),(.2,.7,.7),(.8,.4,.8),(1,.6,.2),(.5,.6,.3),
        (.4,.4,.5),(.7,.6,.5),(.3,.5,.4),(.9,.7,.7),(.5,.7,1)]
pal = [(0,0,0)]*256
for h, (r, g, b) in enumerate(hues):
    for s in range(16):
        v = 255*(s+1)/16
        pal[16+h*16+s] = (int(r*v), int(g*v), int(b*v))
for s in range(16): pal[s] = (s*17,)*3
pal[255] = (255,255,255)
def c(h, s): return 16+h*16+s
files["palettes/palette.pal"] = files["palettes/guipal.pal"] = b"".join(bytes((*p, 0)) for p in pal)

def shaded(i, k):                        # entry i, k shades up or down its own hue
    if i == 255: return 255 if k >= 0 else max(0, 15+k)
    return i//16*16+max(0, min(15, i % 16+k)) if i else 0
files["palettes/palette.shd"] = bytes(shaded(i, r//2-15) for r in range(32) for i in range(256))
files["palettes/palette.lht"] = bytes(shaded(i, r//2) for r in range(32) for i in range(256))
files["palettes/palette.alp"] = bytes(a//16*16+(a % 16+b % 16)//2 for a in range(256) for b in range(256))

def picture(w, h, f, ox=0, oy=0): return (w, h, ox, oy, bytes(f(x, y) & 255 for y in range(h) for x in range(w)))
def gaf(sequences):                       # name -> frames, each (width, height, x, y, pixels), stored whole
    names = list(sequences.items())
    at = 12+4*len(names)
    heads, body, base = [], b"", at+sum(40+8*len(f) for _, f in names)
    pointers = b""
    for name, frames in names:
        pointers += struct.pack("<I", at)
        head = struct.pack("<HHI32s", len(frames), 1, 0, name.encode())
        for w, h, ox, oy, px in frames:
            here = base+len(body)
            head += struct.pack("<II", here, 3)
            body += struct.pack("<HHhhBBBBIII", w, h, ox, oy, 0, 0, 0, 0, 0, here+24, 0)+px
        heads.append(head); at += len(head)
    return struct.pack("<III", 0x00010100, len(names), 0)+pointers+b"".join(heads)+body

# --- Textures, 32 by 32: panels with an edge and rivets. ---
def panel(h, seed):
    r = random.Random(seed); noise = [r.randrange(3) for _ in range(1024)]
    def f(x, y):
        s = 8+noise[y*32+x]
        if x in (0, 31) or y in (0, 31): s = 4
        elif x % 16 == 3 and y % 16 == 3: s = 14
        elif (x//8+y//8) % 2: s -= 2
        return c(h, s)
    return picture(32, 32, f)
team = [1, 2, 3, 4, 7, 8, 6, 14, 10, 5]
files["textures/made.gaf"] = gaf({"plate": [panel(0, 1)], "dark": [panel(10, 2)], "stripe": [panel(4, 3)]})
files["textures/logos.gaf"] = gaf({"32xlogos": [panel(h, 9) for h in team], "teamplate": [panel(h, 9) for h in team]})

# --- Models: boxes in a tree. Units of 65536 to a map pixel. ---
def box(w, h, d, x=0, y=0, z=0):
    v = [(x+sx*w/2, y+sy*h, z+sz*d/2) for sy in (0, 1) for sz in (-1, 1) for sx in (-1, 1)]
    q = [(0,1,3,2), (4,6,7,5), (0,4,5,1), (2,3,7,6), (0,2,6,4), (1,5,7,3)]
    return v, q
def model(tree):                          # (name, offset, boxes, texture, children)
    data, names = bytearray(), {}
    def text(s):
        if s not in names: names[s] = len(data); data.extend(s.encode()+b"\0")
        return names[s]
    def put(node, sibling, at):
        name, (ox, oy, oz), boxes, texture, children = node
        verts, quads = [], []
        for b in boxes:
            v, q = box(*b); n = len(verts); verts += v; quads += [tuple(i+n for i in f) for f in q]
        if name == "base":                # the ground plate the engine selects by
            n = len(verts); verts += [(-12,0,-12),(12,0,-12),(12,0,12),(-12,0,12)]
        nm = text(name); tx = [text(t) for t in texture]
        va = len(data); data.extend(b"".join(struct.pack("<3i", *(int(k*65536) for k in p)) for p in verts))
        ia = []
        for q in quads: ia.append(len(data)); data.extend(struct.pack("<4H", *q))
        if name == "base": ia.append(len(data)); data.extend(struct.pack("<4H", n, n+1, n+2, n+3))
        while len(data) % 4: data.append(0)
        pa = len(data)
        for i, q in enumerate(quads): data.extend(struct.pack("<8i", 0, 4, 0, ia[i], tx[i//6 % len(tx)], 0, 0, 0))
        count = len(quads)
        if name == "base": data.extend(struct.pack("<8i", 0, 4, 0, ia[-1], 0, 0, 0, 1)); count += 1
        child, following = 0, 0
        for kid in reversed(children):
            child = len(data); data.extend(bytes(52)); put(kid, following, child); following = child
        struct.pack_into("<13i", data, at, 1, len(verts), count, count-1 if name == "base" else -1,
                         int(ox*65536), int(oy*65536), int(oz*65536), nm, 0, va, pa, sibling, child)
    data.extend(bytes(52)); put(tree, 0, 0)
    return bytes(data)
gun = lambda z, w: ("turret", (0, z, 0), [(w, 5, w), (w*.6, 3, w*.6, 0, 5, 0)], ["teamplate", "plate"],
                    [("barrel", (0, 2.5, w/2), [(2, 2, 10, 0, 0, 5), (3, 3, 3, 0, -.5, 10)], ["dark"], [("flare", (0, 1, 12), [], ["dark"], [])])])
leg = lambda n, x: (n, (x, 10, 0), [(3, 6, 3, 0, -5, 0), (3.6, 2, 3.6, 0, -1, 0)], ["dark", "stripe"],
                    [(n+"foot", (0, -5, 0), [(3, 5, 3, 0, -5, 0), (4, 1.5, 7, 0, -5, 1.5)], ["plate", "dark"], [])])
walker = ("base", (0,0,0), [], ["plate"], [leg("lleg", -4), leg("rleg", 4),
          ("torso", (0, 10, 0), [(10, 6, 8), (4, 4, 4, -7, 1, 0), (4, 4, 4, 7, 1, 0)], ["plate", "teamplate", "teamplate"], [gun(6, 7)])])
tank = ("base", (0,0,0), [(18, 5, 24, 0, 2, 0), (4, 6, 26, -10, 0, 0), (4, 6, 26, 10, 0, 0), (12, 2, 8, 0, 7, -6)], ["plate", "dark", "dark", "stripe"],
        [gun(7, 11), ("lleg", (0,0,0), [], ["dark"], []), ("rleg", (0,0,0), [], ["dark"], [])])
flyer = ("base", (0,0,0), [(6, 4, 24), (30, 1.5, 8, 0, 2, 0), (10, 1.5, 4, 0, 2, -10), (1.5, 6, 4, 0, 3, -10)], ["plate", "teamplate", "teamplate", "stripe"],
         [gun(0, 3), ("lleg", (0,0,0), [], ["dark"], []), ("rleg", (0,0,0), [], ["dark"], [])])
tower = ("base", (0,0,0), [(28, 6, 28), (18, 14, 18, 0, 6, 0), (6, 24, 6, -10, 0, -10), (6, 24, 6, 10, 0, 10)], ["dark", "plate", "stripe", "stripe"],
         [gun(20, 14), ("lleg", (0,0,0), [], ["dark"], []), ("rleg", (0,0,0), [], ["dark"], [])])
shell = ("base", (0,0,0), [(1.5, 1.5, 6)], ["stripe"], [])

# --- Scripts, put together by hand: walking legs, a turret that aims, a barrel that recoils. ---
pieces = ["base", "lleg", "rleg", "llegfoot", "rlegfoot", "turret", "barrel", "flare"]
P = lambda v: [0x10021001, v & 0xffffffff]
L = lambda n: [0x10021002, n]
deg = lambda d: int(d*65536/360)
turn = lambda p, axis, a, s: P(deg(s))+P(deg(a))+[0x10002000, pieces.index(p), axis]
SLEEP, RET = [0x10013000], P(0)+[0x10065000]
def script(legs):
    walk = []
    for a in (1, -1):
        walk += turn("lleg", 0, 30*a, 200)+turn("rleg", 0, -30*a, 200)
        if legs: walk += turn("llegfoot", 0, 20 if a < 0 else 0, 200)+turn("rlegfoot", 0, 20 if a > 0 else 0, 200)
        walk += P(300)+SLEEP
    code, entries = [], {}
    def begin(name): entries[name] = len(code)
    begin("Create"); code += RET
    begin("StartMoving"); code += P(2)+[0x10067000]+P(2)+[0x10068000]
    if legs: top = len(code); code += walk+[0x10064000, top]
    code += RET
    begin("StopMoving"); code += P(2)+[0x10067000]+turn("lleg", 0, 0, 200)+turn("rleg", 0, 0, 200)+RET
    begin("AimPrimary"); code += [0x10022000]*2+P(4)+[0x10067000]+P(4)+[0x10068000]
    code += P(deg(180))+L(0)+[0x10002000, pieces.index("turret"), 1]
    code += P(deg(90))+P(0)+L(1)+[0x10032000]+[0x10002000, pieces.index("barrel"), 0]
    code += [0x10011000, pieces.index("turret"), 1]+P(1)+[0x10065000]
    begin("FirePrimary"); code += P(-3*65536)+[0x1000b000, pieces.index("barrel"), 2]+P(150)+SLEEP+P(30*65536)+P(0)+[0x10001000, pieces.index("barrel"), 2]+RET
    begin("QueryPrimary"); code += [0x10022000]+P(pieces.index("flare"))+[0x10023002, 0]+RET
    begin("AimFromPrimary"); code += [0x10022000]+P(pieces.index("turret"))+[0x10023002, 0]+RET
    begin("SweetSpot"); code += [0x10022000]+P(0)+[0x10023002, 0]+RET
    begin("Killed"); code += [0x10022000]*2+P(1)+[0x10071000, pieces.index("turret")]+P(1)+[0x10071000, pieces.index("barrel")]+P(1)+[0x10023002, 1]+RET
    names, pool = list(entries), b""
    codeat = 44; ent = codeat+4*len(code); sn = ent+4*len(names); pn = sn+4*len(names); np = pn+4*len(pieces)
    offs = []
    for n in names+pieces: offs.append(np+len(pool)); pool += n.encode()+b"\0"
    return struct.pack("<11I", 4, len(names), len(pieces), len(code), 0, 0, ent, sn, pn, codeat, np)+struct.pack(
        f"<{len(code)}I", *(w & 0xffffffff for w in code))+struct.pack(f"<{len(names)}I", *entries.values())+struct.pack(f"<{len(offs)}I", *offs)+pool

# --- The sides, their units and the one weapon. ---
def tdf(name, /, **k): return f"[{name}]\n{{\n"+"".join(f"{a}={b};\n" for a, b in k.items())+"}\n"
kinds = {"BOSS": (walker, True), "WALK": (walker, True), "TANK": (tank, False), "WING": (flyer, False), "TOWR": (tower, False)}
# The engine takes a unit only if its file carries this line, whoever wrote the unit: a token of the format, no claim of ours.
TOKEN = "Copyright 0000 Humongous Entertainment. All rights reserved."
common = dict(copyright=TOKEN, side="", version=1, soundcategory="MADE", canattack=1, canstop=1, damagemodifier=1, sightdistance=300,
              radardistance=400, weapon1="MADEGUN", explodeas="MADEBANG", selfdestructas="MADEBANG", ovradjust=1, zbuffer=1, maxdamage=600, energymake=1, energystorage=500, metalstorage=500,
              buildcostenergy=500, buildcostmetal=60, buildtime=1500, category="ALL WEAPON", standingfireorder=2, firestandorders=1)
moves = dict(canmove=1, canpatrol=1, canguard=1, bmcode=1, mobilestandorders=1, standingmoveorder=1, movementclass="MADEFEET", footprintx=2, footprintz=2, maneuverleashlength=640, defaultmissiontype="Standby", brakerate=.3, acceleration=.3)
for prefix, who in (("RED", "Red"), ("BLU", "Blue")):
    for kind, (shape, legs) in kinds.items():
        k = dict(common, unitname=prefix+kind, name=f"{who} {kind.title()}", description=kind.title(), objectname=prefix+kind, side=prefix)
        if kind in ("BOSS", "WALK", "TANK"): k.update(moves, maxvelocity=1.6 if kind == "WALK" else 2, turnrate=900, maxslope=20, maxwaterdepth=12)
        if kind == "WING": k.update(moves, movementclass="", canfly=1, cruisealt=90, maxvelocity=8, turnrate=700, bankscale=1, pitchscale=1, upright=0, hoverattack=0, attackrunlength=100, category="ALL WEAPON VTOL")
        if kind == "TOWR": k.update(footprintx=2, footprintz=2, yardmap="oo oo", bmcode=0, buildangle=4096, maxslope=20, maxwaterdepth=0, energymake=100, metalmake=20)
        if kind == "BOSS": k.update(commander=1, builder=1, workertime=200, builddistance=100, maxdamage=9000, showplayername=1, energymake=100, metalmake=10, hidedamage=1, norestrict=1, canreclamate=1)
        files[f"units/{prefix+kind}.fbi"] = tdf("UNITINFO", **k).encode()
        files[f"objects3d/{prefix+kind}.3do"] = model(shape)
        files[f"scripts/{prefix+kind}.cob"] = script(legs)
        files[f"unitpics/{prefix+kind}.pcx"] = None
files["objects3d/madeshot.3do"] = model(shell)
files["weapons/made.tdf"] = ("""[MADEGUN]{ID=1;name=Gun;rendertype=1;ballistic=1;turret=1;range=260;reloadtime=1.5;weaponvelocity=300;areaofeffect=16;
startsmoke=1;endsmoke=1;model=madeshot;tolerance=2000;pitchtolerance=8000;explosiongaf=fx;explosionart=boom;waterexplosiongaf=fx;waterexplosionart=boom;soundstart=gun;[DAMAGE]{default=30;}}
[MADEBANG]{ID=2;name=Bang;rendertype=1;ballistic=1;range=80;reloadtime=3;weaponvelocity=100;areaofeffect=60;explosiongaf=fx;explosionart=boom;[DAMAGE]{default=40;}}
""").encode()
bar = dict(x1=0, y1=0, x2=0, y2=0)
rects = {"LOGO": (4, 2, 28, 26), "ENERGYBAR": (400, 8, 500, 12), "ENERGYNUM": (440, 18, 480, 28), "METALBAR": (180, 8, 280, 12), "METALNUM": (220, 18, 260, 28), "TOTALUNITS": (40, 440, 80, 450),
         "TOTALTIME": (100, 440, 160, 450), "ENERGYMAX": (505, 8, 540, 18), "METALMAX": (285, 8, 320, 18), "ENERGY0": (390, 8, 398, 18), "METAL0": (170, 8, 178, 18), "ENERGYPRODUCED": (560, 4, 600, 14), "ENERGYCONSUMED": (560, 16, 600, 26),
         "METALPRODUCED": (330, 4, 370, 14), "METALCONSUMED": (330, 16, 370, 26), "LOGO2": (4, 450, 28, 474), "UNITNAME": (140, 452, 300, 462), "DAMAGEBAR": (140, 466, 240, 470), "UNITMETALMAKE": (320, 452, 350, 462), "UNITMETALUSE": (320, 464, 350, 474),
         "UNITENERGYMAKE": (360, 452, 400, 462), "UNITENERGYUSE": (360, 464, 400, 474), "MISSIONTEXT": (410, 452, 500, 462), "UNITNAME2": (500, 452, 600, 462), "DAMAGEBAR2": (500, 466, 600, 470), "NAME": (140, 452, 300, 462),
         "DESCRIPTION": (140, 464, 300, 474), "RELOAD1": (250, 466, 260, 470), "RELOAD2": (262, 466, 272, 470), "RELOAD3": (274, 466, 284, 470)}
files["gamedata/sidedata.tdf"] = "".join(
    f"[SIDE{i}]\n{{name={who};nameprefix={p};commander={p}BOSS;intgaf=MADEPANEL;font=made;fontgui=made;energycolor=132;metalcolor=28;\n"+
    "".join(tdf(n, x1=r[0], y1=r[1], x2=r[2], y2=r[3]) for n, r in rects.items())+"}\n" for i, (p, who) in enumerate((("RED", "Red"), ("BLU", "Blue")))).encode()
files["gamedata/moveinfo.tdf"] = tdf("CLASS0", Name="MADEFEET", FootprintX=2, FootprintZ=2, MaxWaterDepth=12, MaxSlope=20).encode()
bang = bytes(int(128+100*math.exp(-i/900)*rng.uniform(-1, 1)) for i in range(5512))   # a quarter of a second of noise that dies away
files["sounds/gun.wav"] = b"RIFF"+struct.pack("<I", 36+len(bang))+b"WAVEfmt "+struct.pack("<IHHIIHH", 16, 1, 1, 22050, 22050, 1, 8)+b"data"+struct.pack("<I", len(bang))+bang
files["gamedata/sound.tdf"] = b"[MADE]{}\n"
files["gamedata/allsound.tdf"] = b"[MADE]{}\n"
def rays(n):                              # what a radius of n cells sees: rays over a quarter of the circle
    seen = []
    for k in range(2*n):
        a = k*math.pi/2/(2*n); pts = []
        for r in range(1, n+1):
            p = (round(r*math.sin(a)), round(r*math.cos(a)))
            if p not in pts: pts.append(p)
        seen.append(",".join(map(str, [len(pts), *(v for p in pts for v in p)])))
    return seen
files["gamedata/los.tdf"] = ("[TABLEINFO]{numtables=20;}\n"+"".join(f"[TABLE{t+1}]{{numlines={len(rays(t+1))};"+"".join(f"line{i+1}={r};" for i, r in enumerate(rays(t+1)))+"}\n" for t in range(20))).encode()
files["ai/default.txt"] = b"plan any\nweight REDWALK 1\nweight BLUWALK 1\n"

# --- Pictures: the cursors, the explosion, the panels, and a font. ---
arrow = picture(12, 16, lambda x, y: 255 if x <= y*.7 and y < 13 else 0)
cursors = "cursornormal cursorselect cursorattack cursormove cursorpatrol cursorguard cursorrepair cursorreclaim cursorcapture cursorload cursorunload cursorhourglass cursorteleport cursorred cursorgrn cursorfindsite cursorunload cursorprotect cursorairstrike cursorrevive cursordefend cursortoofar pathicon".split()
files["anims/cursors.gaf"] = gaf({n: [arrow] for n in cursors})
ball = lambda r, h: picture(32, 32, lambda x, y: c(h, max(3, 15-int(math.hypot(x-16, y-16)*12/r))) if math.hypot(x-16, y-16) < r else 0, 16, 16)
files["anims/fx.gaf"] = gaf({"boom": [ball(r, 8) for r in (6, 10, 14, 15, 13, 9, 5)], "smoke 1": [ball(r, 0) for r in (4, 6, 8, 7, 4)], "smoke 2": [ball(r, 0) for r in (4, 6, 8, 7, 4)]})
flat = lambda w, h, col: picture(w, h, lambda x, y: c(col, 11 if x in (0, w-1) or y in (0, h-1) else 6))
files["anims/madepanel.gaf"] = gaf({"PANELTOP": [flat(512, 32, 10)], "PANELBOT": [flat(512, 32, 10)], "PANELSIDE2": [flat(128, 352, 10)], "LIGHTBAR": [flat(100, 5, 4)], "DARKBAR": [flat(100, 5, 0)]})
files["anims/commongui.gaf"] = gaf({"BUTTONS0": [flat(120, 20, h) for h in (10, 0, 5, 5)], "BUTTONS1": [flat(96, 20, h) for h in (10, 0, 5, 5)]})
bits = {}
def glyph(ch):                            # a plain 5 by 8 letter: strokes picked from the character's number, so each differs
    r = random.Random(ord(ch)); return "".join("1" if (x in (0, 4) and r.random() < .8) or (y in (0, 3, 7) and r.random() < .7) else "0" for y in range(8) for x in range(5))+"0"*0
def fnt():
    offs, body = [], b""
    for i in range(256):
        if i < 33 and i != 32 or i > 126: offs.append(0); continue
        offs.append(516+len(body)); w = 6
        rows = glyph(chr(i)) if i != 32 else "0"*40
        full = "".join(rows[y*5:y*5+5]+"0" for y in range(8))
        body += bytes([w])+int(full, 2).to_bytes(6, "big")
    return struct.pack("<HH", 8, 1)+struct.pack("<256H", *offs)+body
for n in ("made", "smlfont", "comix", "armfont", "corefont", "courier", "roman10"): files[f"fonts/{n}.fnt"] = fnt()
letters = [picture(7, 11, lambda x, y, g=glyph(chr(i)) if i > 32 else "0"*40: 255 if x < 5 and 1 <= y < 9 and g[(y-1)*5+x] == "1" else 0, 0, 10) for i in range(256)]
files["anims/hattfont12.gaf"] = files["anims/hattfont11.gaf"] = gaf({"font": letters})
for n in ("mainmenu", "single", "skirmish", "newgame"): files[f"anims/{n}.gaf"] = gaf({"BUTTONS0": [flat(120, 20, h) for h in (10, 0, 5, 5)], "ally icons": [ball(9, h) for h in range(1, 12)], "SIDEx": [flat(45, 20, 1), flat(45, 20, 2)], "skirmname": [flat(112, 20, 10)]*2, "skirmmet": [flat(50, 20, 10)]*2})
files["anims/trees.gaf"] = gaf({"tree": [ball(9, 3)]})
files["anims/vismasks.gaf"] = gaf({"vismask": [picture(2*n+1, 2*n+1, lambda x, y, n=n: math.hypot(x-n, y-n) <= n+.3, n, n) for n in range(32)]})
def pcx(w, h, f):
    rows = b""
    for y in range(h):
        for x in range(w):
            v = f(x, y); rows += bytes((0xc1, v)) if v >= 0xc0 else bytes((v,))
    head = struct.pack("<BBBBHHHHHH48sBBHH", 10, 5, 1, 8, 0, 0, w-1, h-1, 72, 72, bytes(48), 0, 1, w, 1).ljust(128, b"\0")
    return head+rows+b"\x0c"+b"".join(bytes(p) for p in pal)
back = pcx(640, 480, lambda x, y: c(2, 3+(x//40+y//40) % 2))
for n in ("frontendx", "singlebg", "skirmsetup4x", "dselectmap2", "loadgame2bg"): files[f"bitmaps/{n}.pcx"] = back
small = pcx(64, 64, lambda x, y: c(10, 6+(x//8+y//8) % 2))
for k in list(files):
    if k.startswith("unitpics/"): files[k] = small

# --- The menus. ---
def gui(name, w, h, buttons):
    def common(i, n, x, y, w, h, a): return f"[COMMON]{{id={i};assoc=0;name={n};xpos={x};ypos={y};width={w};height={h};attribs={a};colorf=0;colorb=0;texturenumber=0;fontnumber=0;active=1;commonattribs=0;help=;}}"
    t = f"[GADGET0]{{{common(0, name, 0, 0, w, h, 0)}totalgadgets={len(buttons)};panel=;crdefault=;escdefault=;defaultfocus=;[VERSION]{{major=-1;minor=0;revision=0;}}}}\n"
    for i, (n, text, x, y) in enumerate(buttons, 1): t += f"[GADGET{i}]{{{common(1, n, x, y, 120, 20, 2)}status=0;text={text};quickkey=0;grayedout=0;stages=0;}}\n"
    return t.encode()
column = lambda x, *names: [(n, t, x, 180+i*30) for i, (n, t) in enumerate(names)]
files["guis/mainmenu.gui"] = gui("MAINMENU", 640, 480, column(260, ("SINGLE", "Single"), ("MULTI", "Multi"), ("INTRO", "Intro"), ("EXIT", "Exit")))
files["guis/single.gui"] = gui("SINGLE", 640, 480, column(260, ("NewCamp", "Campaign"), ("Skirmish", "Skirmish"), ("LoadGame", "Load"), ("Options", "Options"), ("PrevMenu", "Back")))
files["guis/skirmish.gui"] = gui("SKIRMISH", 640, 480, [(n, n, 500, 40+i*30) for i, n in enumerate(("Start", "PrevMenu", "SelectMap", "Difficulty", "CommanderDeath", "StartLocation", "Mapping", "LineOfSight", "MapName"))])
files["guis/selmap.gui"] = gui("SELMAP", 640, 480, [("LOAD", "Load", 260, 400), ("PREVMENU", "Back", 400, 400), ("MAPNAMES", "", 40, 40)])
files["guis/yesorno.gui"] = gui("YESORNO", 300, 120, [("YES", "Yes", 20, 80), ("NO", "No", 160, 80)])
for p, who in (("RED", "Red"), ("BLU", "Blue")):
    files[f"guis/{p}GEN.gui"] = files[f"guis/{p}COM1.gui"] = gui(p+"GEN", 128, 352, [("STOP", "Stop", 4, 100), ("MOVE", "Move", 4, 130), ("ATTACK", "Attack", 4, 160)])

# --- The map: rolling ground with paths and a pool of tiles. ---
cells = side*2
def height(x, z): return int(60+22*math.sin(x/19)+18*math.cos(z/23)+10*math.sin((x+z)/11))
tiles = [bytes(c(9 if (n//24) % 3 else 5, max(2, min(12, 4+n % 8//2+int(2*math.sin((x+y+n)/5))+rng.randrange(3)))) for y in range(32) for x in range(32)) for n in range(240)]
index = [(height(x*2, z*2)//6*17+rng.randrange(24)+24*((x//9+z//7) % 6)) % 240 for z in range(side) for x in range(side)]
attrs = b"".join(struct.pack("<BHB", height(x, z), 0xffff, 0) for z in range(cells) for x in range(cells))
def tnt():
    at = 64; tmap = at; at += side*side*2; a = at; at += len(attrs); px = at; at += 1024*len(tiles); mm = at
    mini = struct.pack("<II", 126, 126)+bytes(tiles[index[(y*side//126)*side+x*side//126]][100] for y in range(126) for x in range(126))
    return struct.pack("<16I", 0x2000, cells, cells, tmap, a, px, len(tiles), 0, mm, 20, mm, 1, 0, 0, 0, 0)+struct.pack(f"<{side*side}H", *index)+attrs+b"".join(tiles)+mini
files["maps/Made Ground.tnt"] = tnt()
middle = side*16
starts = [(middle-900, middle-900), (middle+900, middle+900)]
starts = [(max(200, min(side*32-200, x)), max(200, min(side*32-200, z))) for x, z in starts]
special = "".join(f"[special{i}]{{specialwhat=StartPos{i+1};XPos={x};ZPos={z};}}" for i, (x, z) in enumerate(starts))
files["maps/Made Ground.ota"] = (f"[GlobalHeader]{{missionname=Made Ground;missiondescription=Rolling ground of our own;planet=Made;missionhint=;brief=;narration=;glamour=;lineofsight=0;mapping=0;tidalstrength=20;solarstrength=20;lavaworld=0;"
    f"killmul=50;timemul=0;minwindspeed=100;maxwindspeed=3000;gravity=112;numplayers=2;size={side//16} x {side//16};memory=32 mb;useonlyunits=;SCHEMACOUNT=1;"
    f"[Schema 0]{{Type=Network 1;aiprofile=DEFAULT;SurfaceMetal=3;MohoMetal=30;HumanMetal=1000;ComputerMetal=1000;HumanEnergy=1000;ComputerEnergy=1000;MeteorWeapon=;MeteorRadius=0;MeteorDensity=0;MeteorDuration=0;MeteorInterval=0;"
    f"[units]{{}}[features]{{}}[specials]{{{special}}}}}}}").encode()

# --- One archive of it all, each file in zlib chunks. ---
def pack(files):
    tree = {}
    for path, data in files.items():
        if data is None: continue
        node = tree
        *dirs, leaf = path.split("/")
        for d in dirs: node = node.setdefault(d, {})
        node[leaf] = data
    head, records = bytearray(20), []
    def write(node):
        at = len(head); head.extend(bytes(8+9*len(node))); struct.pack_into("<II", head, at, len(node), at+8)
        for i, (name, v) in enumerate(node.items()):
            n = len(head); head.extend(name.encode()+b"\0")
            if isinstance(v, dict): d, kind = write(v), 1
            else: d, kind = len(head), 0; head.extend(bytes(9)); records.append((d, v))
            struct.pack_into("<IIB", head, at+8+9*i, n, d, kind)
        return at
    root = write(tree)
    body, base = bytearray(), len(head)
    for d, v in records:
        chunks = []
        for i in range(0, len(v), 65536):
            z = zlib.compress(v[i:i+65536], 9)
            chunks.append(b"SQSH"+struct.pack("<BBBIII", 2, 2, 0, len(z), len(v[i:i+65536]), sum(z) & 0xffffffff)+z)
        struct.pack_into("<IIB", head, d, base+len(body), len(v), 2)
        body += struct.pack(f"<{len(chunks)}I", *map(len, chunks))+b"".join(chunks)
    struct.pack_into("<IIIII", head, 0, 0x49504148, 0x00010000, len(head), 0, root)
    return bytes(head)+bytes(body)+TRAILER
TRAILER = b"Copyright 1997 Cavedog Entertainment" # what the format ends with; the reader refuses an archive without it
os.makedirs(out, exist_ok=True)
data = pack(files)
open(os.path.join(out, "totala1.hpi"), "wb").write(data)
open(os.path.join(out, "made.stage"), "w").write("""group red
formation 0 REDWALK 15 1500 1700 15 34 south
formation 0 REDTANK 5 1500 1560 15 40 south
formation 0 REDWING 5 1500 1450 12 50 south
group blue
formation 1 BLUWALK 15 1500 2400 15 34 north
formation 1 BLUTANK 5 1500 2560 15 40 north
formation 1 BLUWING 5 1500 2700 12 50 north
group
patrol red 1800 2500
patrol blue 1800 1650
""")
open(os.path.join(out, "made.bench"), "w").write("""label made
stage made.stage
players 2
warmup_ticks 60
measure_seconds 5
centre_x 1800
centre_z 2080
zoom 1
""")
