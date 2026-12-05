#!/usr/bin/env python3
# Town-theme preview without Xcode (design: docs/DESIGN-TOWN-THEMES.md).
#   python3 scripts/render-theme-preview.py Sources/OddlyTown/Town/TownArt.swift docs/theme-preview.png
# Draws the Level 1–3 village from render-art-preview.py, then the back row that Levels 4–10
# build behind it: one block per level, in the theme that led during that level.
# Placeholder art drawn in code to try the idea; NOT a screenshot of the app. Needs Pillow.
import importlib.util, math, os, sys
from PIL import Image, ImageDraw

_here = os.path.dirname(os.path.abspath(__file__))
_argv, sys.argv = sys.argv, [sys.argv[0], sys.argv[1]]
_spec = importlib.util.spec_from_file_location('art', os.path.join(_here, 'render-art-preview.py'))
art = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(art)
sys.argv = _argv
W, H, BASE = art.W, art.H, 15          # back-row buildings stand at y=15, under the ground's top edge
K = 0x3B2A33                           # outline (TownArt "k")
GLASS, LIT = 0x9CCBE8, 0xFFD36E
LIGHTS = []                            # (x, y, colour) drawn after the night tint
STATE = {'horizon': BASE}              # raised by a sea backdrop so far skylines sit across the water
HAZE, HAZE_K = 0xB9C6D6, 0.30          # ordinary blocks fade toward the far skyline; landmarks don't
ORDINARY_TOP, LOW_TOP = 44, 34         # sky stays above these; LOW_TOP on the lots behind the two houses
LOW_LOTS = {27, 92}

# ---------- primitives (art pixels, y up) ----------
def rgb(c): return (c >> 16, (c >> 8) & 255, c & 255, 255)
def px(img, x, y, c):
    if 0 <= x < W and 0 <= y < H: img.putpixel((int(x), H - 1 - int(y)), rgb(c))
def fill(img, x, y, w, h, c):
    for yy in range(int(y), int(y + h)):
        for xx in range(int(x), int(x + w)): px(img, xx, yy, c)
def hline(img, x0, x1, y, c):
    for x in range(int(x0), int(x1) + 1): px(img, x, y, c)
def vline(img, x, y0, y1, c):
    for y in range(int(y0), int(y1) + 1): px(img, x, y, c)
def line(img, x0, y0, x1, y1, c):
    n = int(max(abs(x1 - x0), abs(y1 - y0))) or 1
    for i in range(n + 1): px(img, round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), c)
def hsh(i): return ((i * 2654435761) >> 9) & 0xFF
def light(x, y, c=LIT): LIGHTS.append((x, y, c))
def sprite(img, rows, left, base, pal):
    art.draw(img, rows, left, base, dict(pal, k=K))

def block(img, x, w, h, body, shade=None, base=BASE, roof=None):
    """Outlined box from base up to base+h; right column shaded; returns the top y."""
    fill(img, x, base, w, h, K)
    fill(img, x + 1, base, w - 2, h - 1, body)
    if shade is not None: fill(img, x + w - 2, base, 1, h - 1, shade)
    if roof is not None: hline(img, x + 1, x + w - 2, base + h - 2, roof)
    return base + h

def windows(img, x, w, y0, y1, c=GLASS, dx=2, dy=3, lit=0.6, seed=0):
    for j, y in enumerate(range(int(y0), int(y1), dy)):
        for i, xx in enumerate(range(int(x), int(x + w), dx)):
            px(img, xx, y, c)
            if hsh(seed * 977 + j * 31 + i * 7 + xx) < 255 * lit: light(xx, y)

def gable(img, x, w, y, c, dark):
    """Pitched roof over a box of width w whose top is y."""
    half = (w + 1) // 2
    for i in range(half + 1):
        hline(img, x + i, x + w - 1 - i, y + i, K)
        if i < half: hline(img, x + i + 1, x + w - 2 - i, y + i, c if i % 2 == 0 else dark)

def disc(img, cx, cy, r, c, ring=None, top_only=False):
    for y in range(-r, r + 1):
        for x in range(-r, r + 1):
            d = x * x + y * y
            if top_only and y < 0: continue
            if d <= r * r + r * 0.6:
                edge = d > (r - 1) ** 2 + (r - 1) * 0.6
                px(img, cx + x, cy + y, ring if ring is not None and edge else c)

FONT = {'O': ['###', '#.#', '#.#', '#.#', '###'], 'D': ['##.', '#.#', '#.#', '#.#', '##.'],
        'L': ['#..', '#..', '#..', '#..', '###'], 'Y': ['#.#', '#.#', '.#.', '.#.', '.#.'],
        '1': ['.#.', '##.', '.#.', '.#.', '###'], '2': ['##.', '..#', '.#.', '#..', '###'],
        '3': ['##.', '..#', '.#.', '..#', '##.']}
def text(img, s, x, top, c, step=4):
    for ch in s:
        for r, row in enumerate(FONT[ch]):
            for i, b in enumerate(row):
                if b == '#': px(img, x + i, top - r, c)
        x += step

# ---------- shared backdrops ----------
def sea(img, top=27):
    fill(img, 0, BASE, W, top - BASE, 0x5DA9D6)
    hline(img, 0, W - 1, top - 1, 0x8CC8E8)
    for i in range(60):
        x, y = hsh(i * 3) * W // 256, BASE + 1 + hsh(i * 5 + 1) % (top - BASE - 3)
        hline(img, x, x + 2 + i % 3, y, 0xBFE3F5)
    STATE['horizon'] = top - 1

def hills(img, layers):
    for amp, mid, freq, phase, c in layers:
        for x in range(W):
            vline(img, x, BASE, int(mid + amp * math.sin(x * freq + phase)), c)

def haze_skyline(img, count, seed=1, c=0xCBD5E1, win=0xDCE3EC):
    """Far towers: no outline, pale and low, so the near row reads in front and sky stays."""
    base, x, count = STATE['horizon'], 0, min(count, 3)
    while x < W:
        w = 6 + hsh(seed + x) % 7
        h = 10 + (hsh(seed * 7 + x) % (6 + count * 4)) - (base - BASE) // 2
        fill(img, x, base, w - 1, h, c)
        if h > 18 and hsh(x) % 3 == 0: vline(img, x + w // 2 - 1, base + h, base + h + 3, c)
        for yy in range(base + 4, base + h - 2, 3):
            for xx in range(x + 1, x + w - 2, 2):
                px(img, xx, yy, win)
                if hsh(xx * 13 + yy) < 70: light(xx, yy, 0xE8C56A)
        x += w

# ---------- themes ----------
# Each theme: six ordinary pieces, a landmark, a backdrop. A theme's 1st–4th blocks use
# pieces 0–3, its 5th block is the landmark, its 6th–7th use pieces 4–5.
# piece(img, cx, tier): cx = lot centre, tier = the theme's block count in the whole town.
BRICK, BRICK_D = 0xB5654A, 0x8E4A37
STONE, STONE_D = 0xD9CBB0, 0xB3A385
STEEL, STEEL_D = 0x8FA3BD, 0x6C7F99
TEAL, TEAL_D = 0x6FA3A6, 0x4F7F84
DARKG, DARKG_D = 0x5D6E86, 0x47566B
RED, RED_D = 0xD0644A, 0x9C3D2E
CREAM, CREAM_D = 0xF3E6C8, 0xDCC7A2
WHITE, WHITE_D = 0xEDE7DA, 0xD3CABA
PASTEL = [(0xF29AB5, 0xD7779A), (0xA8DCC8, 0x84BFA9), (0xF6E08A, 0xD9C266), (0xC3A6E0, 0xA286C2), (0xF6B98A, 0xD99A6A)]

def water_tower(img, cx, y, legs=0):
    if legs:
        vline(img, cx - 2, y - legs, y - 1, K); vline(img, cx + 2, y - legs, y - 1, K)
        line(img, cx - 2, y - legs, cx + 2, y - 1, K)
    sprite(img, ['.kkkkk.', 'kMMMMMk', 'kMmmmMk', 'kMMMMMk', '.kMMMk.', '.k...k.', '.k...k.'],
           cx - 3, y, {'M': 0x8A5A34, 'm': 0xB57D4C})

# --- Metropolis: documents, spreadsheets, slides, mail, work chat, meetings
def city_tower(w, h0, dh, body, shade, style, seed):
    def draw(img, cx, tier):
        # what sits on the roof, so the whole tower stays under the lot's cap
        extra = {'water': 8, 'antenna': 6}.get(style, 0)
        if style == 'setback' and tier >= 3: extra = 7 + tier + (5 if tier >= 5 else 0)
        cap = (LOW_TOP if cx in LOW_LOTS else ORDINARY_TOP) - BASE
        h = max(10, min(h0 + dh * (tier - 1), cap - extra))
        x = cx - w // 2
        top = block(img, x, w, h, body, shade, roof=shade)
        windows(img, x + 2, w - 4, BASE + 3, top - 3, dy=3 if style == 'water' else 2, seed=seed * 11 + tier)
        if style == 'water': water_tower(img, x + 4, top)
        if style == 'setback' and tier >= 3:
            t2 = block(img, x + 2, w - 4, 6 + tier, body, shade, base=top - 1)
            windows(img, x + 4, w - 8, top + 1, t2 - 2, dy=2, seed=seed + 5)
            if tier >= 5: block(img, x + 4, w - 8, 5, body, shade, base=t2 - 1)
        if style == 'antenna':
            vline(img, x + w // 2, top, top + 5, K); light(x + w // 2, top + 5, 0xE0574A)
        if style == 'glass': hline(img, x + 1, x + w - 2, top - 2, 0xBFE0EA)
    return draw
def deco_tower(img, cx, tier):
    """Landmark: art-deco tower with a stepped crown and a spire."""
    w, body, shade = 13, 0xC9CED6, 0x8C94A3
    top = block(img, cx - w // 2, w, 24 + 2 * min(tier, 4), body, shade)   # crown stays in frame
    windows(img, cx - w // 2 + 2, w - 4, BASE + 3, top - 2, dx=2, dy=2, seed=7)
    for ww in [11, 9, 7, 5, 3]:
        top = block(img, cx - ww // 2, ww, 3, body, shade, base=top - 1)
        if ww >= 5: px(img, cx, top - 2, GLASS); light(cx, top - 2)
    vline(img, cx, top - 1, min(H - 1, top + 6), shade)
METROPOLIS = dict(
    pieces=[city_tower(16, 18, 2, BRICK, BRICK_D, 'water', 0), city_tower(14, 16, 5, STONE, STONE_D, 'setback', 1),
            city_tower(12, 16, 5, TEAL, TEAL_D, 'glass', 2), city_tower(16, 14, 4, BRICK, BRICK_D, 'water', 3),
            city_tower(12, 16, 4, STEEL, STEEL_D, 'antenna', 4), city_tower(14, 14, 4, DARKG, DARKG_D, 'glass', 5)],
    landmark=deco_tower,
    backdrop=lambda img, t: haze_skyline(img, t, seed=3))

# --- Launch town: code editors, terminals, dev tools
def dish(img, cx, base):
    sprite(img, ['k....kk', 'Wk.kkWk', 'WWkWWk.', '.WWWk..', '..kSk..', '...S...', '..SSS..'],
           cx - 3, base, {'W': 0xEDEDED, 'S': 0x8A8F96})
def lab(img, cx, tier, w=16, h=16, body=0xA7B5C2, shade=0x8494A3, with_dish=True):
    top = block(img, cx - w // 2, w, h, body, shade, roof=shade)
    windows(img, cx - w // 2 + 2, w - 4, BASE + 4, top - 3, dx=3, seed=cx)
    if with_dish: dish(img, cx + 2, top)
def hangar(img, cx, tier, w=22, h=14, c=0xC2C8CF, d=0x9AA3AD):
    x = cx - w // 2
    for i in range(w):
        t = abs(i - (w - 1) / 2) / (w / 2)
        top = BASE + int(h * (1 - t * t) ** 0.5)
        vline(img, x + i, BASE, top, K)
        if 0 < i < w - 1: vline(img, x + i, BASE, top - 1, c if i % 3 else d)
    fill(img, cx - 4, BASE, 8, 7, 0x5C5F66)
def control_tower(img, cx, tier):
    block(img, cx - 3, 6, 28, 0xC9CED6, 0x8C94A3)
    top = block(img, cx - 5, 10, 5, TEAL, TEAL_D, base=BASE + 27)
    windows(img, cx - 3, 7, BASE + 29, BASE + 31, dx=2, seed=9, lit=1)
    vline(img, cx, top, top + 3, K); light(cx, top + 3, 0xE0574A)
def fuel_tanks(img, cx, tier):
    for x, h in ((cx - 6, 20), (cx + 1, 16)):
        top = block(img, x, 6, h, 0xEDEDED, 0xC9CED6)
        disc(img, x + 2, top - 1, 2, 0xEDEDED, ring=K, top_only=True)
        hline(img, x + 1, x + 4, BASE + h // 2, RED)
def launch_pad(img, cx, tier):
    """Landmark: rocket on its gantry."""
    fill(img, cx - 12, BASE, 24, 3, 0x8A8F96)
    x = cx - 9
    for y in range(BASE, BASE + 40):
        px(img, x, y, 0xC0473A); px(img, x + 4, y, 0xC0473A)
        if (y - BASE) % 4 == 0: hline(img, x, x + 4, y, 0xC0473A)
        else: px(img, x + (y - BASE) % 4, y, 0xE07A5F)
    for y in range(BASE + 8, BASE + 38, 8): hline(img, x + 5, x + 7, y, 0xC0473A)
    base, h = BASE + 2, 30
    for y in range(base, base + h):
        hline(img, cx - 2, cx + 2, y, K); hline(img, cx - 1, cx + 1, y, 0xF2F2EE); px(img, cx + 1, y, 0xD2D2CC)
    for y in range(base + h, base + h + 5):
        r = (base + h + 4 - y) // 2
        hline(img, cx - r - 1, cx + r + 1, y, K); hline(img, cx - r, cx + r, y, RED)
    px(img, cx, base + h + 5, K)
    for s in (-1, 1):
        for i in range(4): hline(img, cx + s * 2, cx + s * (3 + (3 - i) // 2), base + i, K)
        px(img, cx + s * 3, base + 1, RED); px(img, cx + s * 3, base + 2, RED)
    hline(img, cx - 1, cx + 1, base + h // 2, 0x3D405B); px(img, cx, base + h - 6, GLASS)
    light(x + 4, BASE + 40, 0xE0574A)
LAUNCH = dict(
    pieces=[lab, hangar, control_tower, fuel_tanks,
            lambda img, cx, t: lab(img, cx, t, 18, 12, 0xE4E0D6, 0xC4BFB2, False), lambda img, cx, t: lab(img, cx, t, 12, 20)],
    landmark=launch_pad,
    backdrop=lambda img, t: hills(img, [(3, 21, 0.05, 1.0, 0xCDBE9A)]))

# --- Artist hill: design, illustration, photo
def row_house(img, cx, i, h=14):
    body, shade = PASTEL[i % 5]
    top = block(img, cx - 5, 10, h, body, shade)
    gable(img, cx - 5, 10, top - 1, RED if i % 2 else 0x5B7FC4, RED_D if i % 2 else 0x3F5E9A)
    windows(img, cx - 3, 6, BASE + 3, top - 2, dx=3, dy=4, seed=i)
def row_pair(i):
    return lambda img, cx, t: (row_house(img, cx - 5, i, 15 + i % 3 * 2), row_house(img, cx + 5, i + 1, 13 + (i + 1) % 3 * 2))
def museum(img, cx, tier):
    x = cx - 12
    top = block(img, x, 24, 13, WHITE, WHITE_D)
    for c in range(x + 3, x + 22, 4): vline(img, c, BASE, top - 3, 0xC9BFA8)
    gable(img, x - 1, 26, top - 1, WHITE, WHITE_D)
    disc(img, cx, top + 10, 6, TEAL, ring=K, top_only=True)
    vline(img, cx, top + 17, top + 19, K)
def big_brush(img, cx, tier):
    """Landmark: a giant paintbrush planted in the hill, still dripping."""
    for y in range(BASE, BASE + 34): hline(img, cx - 1, cx + 1, y, K); px(img, cx, y, 0xC0703A)
    fill(img, cx - 2, BASE + 34, 5, 3, 0xA4A9AE); hline(img, cx - 3, cx + 3, BASE + 34, K)
    for i, c in enumerate([RED, 0xF6D55C, 0x5B8FD0, 0xF29AB5, 0x63A84C]):
        vline(img, cx - 2 + i, BASE + 37, BASE + 42 - abs(i - 2), c)
    px(img, cx + 4, BASE + 30, 0x5B8FD0); px(img, cx + 5, BASE + 27, 0x5B8FD0)
    for i, (dx, c) in enumerate([(-7, RED), (6, 0xF6D55C), (-5, 0x5B8FD0)]):   # paint splats on the hill
        disc(img, cx + dx, BASE + 2 + i, 1, c)
def artist_backdrop(img, tier):
    hills(img, [(5, 25, 0.045, 2.0, 0x9CCB7A)])
    if tier >= 2:
        for x in range(0, W, 9): fill(img, x, BASE, 9, 6, PASTEL[(x // 9) % 5][0])    # mural wall
        hline(img, 0, W - 1, BASE + 6, K)
ARTIST = dict(pieces=[row_pair(0), museum, row_pair(2), row_pair(3), row_pair(4), row_pair(1)],
              landmark=big_brush, backdrop=artist_backdrop)

# --- Studio lot: video editing, streaming, motion graphics
def stage(n):
    def draw(img, cx, tier):
        x = cx - 10
        top = block(img, x, 20, 15, 0xE8DCC0, 0xC9BB9A)
        for i in range(21):
            t = abs(i - 10) / 10.5
            y = top - 1 + int(5 * (1 - t * t) ** 0.5)
            vline(img, x + i, top - 1, y, K)
            if 0 < i < 20: vline(img, x + i, top - 1, y - 1, 0xCBB993)
        fill(img, cx - 3, BASE + 5, 7, 7, 0x3D405B); text(img, n, cx - 1, BASE + 11, 0xF6D55C)
    return draw
def studio_office(img, cx, tier):
    top = block(img, cx - 7, 14, 20, WHITE, WHITE_D)
    windows(img, cx - 5, 10, BASE + 3, top - 2, seed=3)
    water_tower(img, cx - 2, top)
def palace(img, cx, tier):
    """Landmark: premiere theatre with a marquee and two searchlights."""
    x = cx - 12
    top = block(img, x, 24, 20, 0x9C3D2E, 0x7A2E22)
    gable(img, x - 1, 26, top - 1, 0xF6D55C, 0xD9C266)
    fill(img, x + 2, BASE + 11, 20, 4, 0xF6D55C); hline(img, x + 1, x + 22, BASE + 10, K); hline(img, x + 1, x + 22, BASE + 15, K)
    for i in range(x + 2, x + 22, 2): px(img, i, BASE + 16, 0xFFF2B0); light(i, BASE + 16, 0xFFF2B0)
    for i in range(x + 3, x + 21, 3): px(img, i, BASE + 13, 0x3D405B)
    fill(img, cx - 3, BASE, 6, 8, 0x5C2A22)
    for s in (-1, 1):                                  # searchlight beams (drawn by day as pale rays)
        for d in range(0, 5):                          # short rays: they stop inside the frame
            bx, by = cx + s * (6 + d // 2), top + 12 + d
            px(img, bx, by, 0xFFF6D8); light(bx, by, 0xFFF0B8)
def studio_backdrop(img, tier):
    hills(img, [(9, 38, 0.025, 1.2, 0xB9A77A), (3, 27, 0.06, 2.4, 0xA0B46B)])
    if tier >= 5:                                      # the town's own name on the hill
        for i, ch in enumerate('ODDLY'):
            x, top = 6 + i * 6, 52 - (i % 2)
            text(img, ch, x, top, 0xFFFFFF)
            for dx in range(3): px(img, x + dx, top - 5, 0x8A7F62)
STUDIO = dict(pieces=[stage('1'), studio_office, stage('2'), stage('3'),
                      lambda img, cx, t: (block(img, cx - 6, 12, 16, 0xC2826A, 0xA0664F), windows(img, cx - 4, 8, BASE + 3, BASE + 13, seed=5)),
                      lambda img, cx, t: water_tower(img, cx, BASE + 16, legs=16)],
              landmark=palace, backdrop=studio_backdrop)

# --- Music quarter: music making and listening
def club(i):
    def draw(img, cx, tier):
        body, shade = [(0x4A3B5C, 0x372B45), (0x6B4A3A, 0x523629), (0x3F5E9A, 0x2F4775)][i % 3]
        top = block(img, cx - 7, 14, 17 + i * 2, body, shade)
        windows(img, cx - 5, 10, BASE + 3, top - 6, dx=3, dy=3, seed=i)
        neon = 0xF29AB5 if i % 2 else 0x7FE0D0
        fill(img, cx - 5, top - 5, 10, 3, neon)
        for xx in range(cx - 5, cx + 5): light(xx, top - 4, neon)
        if i == 0: sprite(img, ['.kk', '.kY', '.k.', 'kk.', 'kk.'], cx + 4, top, {'Y': 0xF6D55C})
    return draw
def speakers(img, cx, tier):
    for x, h in ((cx - 4, 22), (cx + 4, 18)):
        block(img, x - 3, 7, h, 0x2E2A30)
        for y in range(BASE + 3, BASE + h - 2, 5): disc(img, x, y, 2, 0x6F747C)
def radio_tower(img, cx, tier, h=42):
    for y in range(BASE, BASE + h):
        r = max(0, (BASE + h - y) // 8)
        px(img, cx - r, y, 0xC0473A); px(img, cx + r, y, 0xC0473A)
        if (y - BASE) % 5 == 0: hline(img, cx - r, cx + r, y, 0xEDEDED)
    px(img, cx, BASE + h, 0xE0574A); light(cx, BASE + h, 0xFF5B4A)
def record_shop(img, cx, tier):
    top = block(img, cx - 8, 16, 16, 0xF2A541, 0xD08A2E)
    windows(img, cx - 6, 12, BASE + 3, BASE + 8, dx=2, dy=2, seed=8)
    disc(img, cx, top + 5, 5, 0x2E2A30, ring=K); disc(img, cx, top + 5, 1, RED)
def band_shell(img, cx, tier):
    """Landmark: open-air band shell."""
    fill(img, cx - 14, BASE, 29, 4, 0x8A5A34); hline(img, cx - 14, cx + 14, BASE + 4, K)
    for r, c in [(16, K), (15, CREAM), (13, CREAM_D), (11, CREAM), (9, CREAM_D), (7, CREAM)]:
        disc(img, cx, BASE + 4, r, c, top_only=True)
    disc(img, cx, BASE + 4, 4, 0x3D405B, top_only=True)
    for i in range(-14, 15, 3): light(cx + i, BASE + 4 + int(math.sqrt(max(0, 256 - i * i))) - 1, 0xF29AB5)
MUSIC = dict(pieces=[club(0), speakers, club(1), radio_tower, club(2), record_shop],
             landmark=band_shell, backdrop=lambda img, t: None)

# --- Castle town: 3D and game engines
def ctower(img, cx, h, roof=0x5B7FC4, droof=0x3F5E9A, flag=RED):
    top = block(img, cx - 4, 9, h, 0xB9B2A6, 0x948C80)
    for i in range(6):
        hline(img, cx - 4 + i, cx + 4 - i, top + i, K)
        if i < 5: hline(img, cx - 3 + i, cx + 3 - i, top + i, roof if i % 2 == 0 else droof)
    vline(img, cx, top + 6, top + 10, K); fill(img, cx + 1, top + 8, 3, 2, flag)
    px(img, cx, BASE + h // 2, 0x3D405B); light(cx, BASE + h // 2)
def wall(img, x0, x1, h=11):
    fill(img, x0, BASE, x1 - x0, h, 0xA59E92); hline(img, x0, x1 - 1, BASE + h, K)
    for x in range(x0, x1, 3):
        fill(img, x, BASE + h, 2, 2, 0xA59E92); px(img, x, BASE + h + 2, K); px(img, x + 1, BASE + h + 2, K)
    for y in range(BASE + 2, BASE + h, 3):
        for x in range(x0 + (y % 2) * 2, x1, 5): hline(img, x, x + 1, y, 0x948C80)
def walled(tower):
    return lambda img, cx, t: (wall(img, cx - 11, cx + 11), tower(img, cx))
def keep(img, cx, tier):
    """Landmark: the castle keep with three spires."""
    wall(img, cx - 16, cx + 16, 14)
    block(img, cx - 9, 18, 26, 0xB9B2A6, 0x948C80)
    ctower(img, cx - 6, 34); ctower(img, cx + 6, 30, RED, RED_D)
    ctower(img, cx, 40, 0x5B7FC4, 0x3F5E9A, 0xF6D55C)
def castle_backdrop(img, tier):
    for x in range(W):
        top = BASE + max(0, 38 - abs(x - 100) * 2 // 3)
        vline(img, x, BASE, top, 0x9AA7BF)
        if top - BASE > 30: vline(img, x, top - 3, top, 0xF4F8FB)
    hills(img, [(2, 20, 0.08, 0.0, 0x7FAF62)])
CASTLE = dict(pieces=[walled(lambda img, cx: ctower(img, cx, 20)),
                      walled(lambda img, cx: ctower(img, cx - 5, 16, RED, RED_D, 0x5B8FD0)),
                      walled(lambda img, cx: ctower(img, cx, 24)),
                      walled(lambda img, cx: row_house(img, cx, 3, 16)),
                      walled(lambda img, cx: ctower(img, cx + 3, 18, 0x63A84C, 0x3F7A3A)),
                      walled(lambda img, cx: ctower(img, cx, 21))],
              landmark=keep, backdrop=castle_backdrop)

# --- Scholar town: notes, writing, reading, studying
def hall(w=22, h=15):
    def draw(img, cx, tier):
        x = cx - w // 2
        top = block(img, x, w, h, BRICK, BRICK_D)
        for wx in range(x + 2, x + w - 2, 4):
            vline(img, wx, BASE + 4, BASE + 9, GLASS); vline(img, wx + 1, BASE + 4, BASE + 9, GLASS)
            light(wx, BASE + 6); light(wx + 1, BASE + 6)
        gable(img, x - 1, w + 2, top - 1, 0x6F747C, 0x5A5F66)
        fill(img, cx - 2, BASE, 5, 8, WHITE)
    return draw
def library(img, cx, tier):
    top = block(img, cx - 10, 20, 15, STONE, STONE_D)
    for c in range(cx - 8, cx + 9, 3): vline(img, c, BASE, top - 3, WHITE)
    disc(img, cx, top, 6, 0x4FA89F, ring=K, top_only=True); vline(img, cx, top + 7, top + 9, K)
def observatory(img, cx, tier):
    top = block(img, cx - 6, 13, 16, STONE, STONE_D)
    disc(img, cx, top, 6, 0xE1EAF3, ring=K, top_only=True); vline(img, cx, top + 1, top + 6, 0x3D405B)
    line(img, cx, top + 3, cx + 5, top + 9, 0x6F747C)
def clock_tower(img, cx, tier):
    """Landmark: the college clock tower."""
    hall(30, 13)(img, cx, tier)
    top = block(img, cx - 4, 9, 36, BRICK, BRICK_D)
    disc(img, cx, top - 5, 3, CREAM, ring=K); px(img, cx, top - 4, K); px(img, cx + 1, top - 5, K)
    gable(img, cx - 5, 11, top - 1, 0x3F7A6A, 0x2F5F52); vline(img, cx, top + 6, top + 9, K)
    light(cx, top - 5, 0xFFF2B0)
SCHOLAR = dict(pieces=[hall(), library, hall(18, 18), observatory, hall(20, 14),
                       lambda img, cx, t: (block(img, cx - 5, 10, 24, BRICK, BRICK_D), windows(img, cx - 3, 6, BASE + 3, BASE + 22, dx=3, seed=6))],
               landmark=clock_tower, backdrop=lambda img, t: hills(img, [(3, 22, 0.05, 0.3, 0x8CC26A)]))

# --- Garden town: calendars, to-dos, planners
def greenhouse(w=16, h=10):
    def draw(img, cx, tier):
        x = cx - w // 2
        top = block(img, x, w, h, 0xCFEDE6, 0xB0D8CF)
        for gx in range(x + 3, x + w - 1, 3): vline(img, gx, BASE, top - 1, 0xF4F8FB)
        gable(img, x, w, top - 1, 0xCFEDE6, 0xB0D8CF)
        for i in range(x + 1, x + w - 1, 2):
            px(img, i, BASE + 1, 0x63A84C); px(img, i, BASE + 2, 0xF29AB5 if i % 4 else 0x63A84C)
    return draw
def topiaries(img, cx, tier):
    for x, s in ((cx - 5, 1), (cx + 5, 0)):
        vline(img, x, BASE, BASE + 6, 0x7A4B2A)
        disc(img, x, BASE + 10, 4, 0x3F7A3A, ring=K); disc(img, x, BASE + 17 + s * 2, 3, 0x63A84C, ring=K)
def gazebo(img, cx, tier):
    fill(img, cx - 8, BASE, 17, 3, WHITE); hline(img, cx - 8, cx + 8, BASE + 3, K)
    for x in (cx - 7, cx - 2, cx + 2, cx + 7): vline(img, x, BASE + 3, BASE + 13, WHITE)
    disc(img, cx, BASE + 13, 9, 0x63A84C, ring=K, top_only=True); vline(img, cx, BASE + 23, BASE + 25, K)
    for x in range(cx - 7, cx + 8, 2): px(img, x, BASE + 14, 0xF29AB5)
def conservatory(img, cx, tier, r=18):
    """Landmark: a glass dome full of trees."""
    disc(img, cx, BASE, r, 0xCFEDE6, ring=K, top_only=True)
    for rr in range(5, r, 5):
        for a in range(0, 181, 3):
            px(img, cx + round(rr * math.cos(math.radians(a))), BASE + round(rr * math.sin(math.radians(a))), 0xF4F8FB)
    for a in range(20, 161, 20):
        line(img, cx, BASE, cx + round((r - 1) * math.cos(math.radians(a))), BASE + round((r - 1) * math.sin(math.radians(a))), 0xF4F8FB)
    for i, h in ((-9, 6), (-3, 10), (4, 8), (10, 5)):
        disc(img, cx + i, BASE + h, 3, 0x63A84C); px(img, cx + i + 1, BASE + h + 1, 0x93CF63)
    vline(img, cx, BASE + r, BASE + r + 3, K); px(img, cx, BASE + r + 4, 0xF6D55C)
GARDEN = dict(pieces=[greenhouse(), topiaries, gazebo, greenhouse(20, 12), topiaries, greenhouse(14, 11)],
              landmark=conservatory, backdrop=lambda img, t: hills(img, [(2, 21, 0.1, 0.0, 0x5F9E4E)]))

# --- Harbor: messages and personal chat
def warehouse(c=0x7F95B0, d=0x6C7F99):
    def draw(img, cx, tier):
        top = block(img, cx - 9, 18, 13, c, d)
        gable(img, cx - 9, 18, top - 1, c, d); fill(img, cx - 3, BASE, 6, 7, 0x5C5F66)
    return draw
def crane(img, cx, tier):
    containers(img, cx + 8, tier, rows=2)
    vline(img, cx - 4, BASE, BASE + 26, 0xE07A3A); vline(img, cx + 3, BASE, BASE + 26, 0xE07A3A)
    for y in range(BASE + 4, BASE + 26, 6): line(img, cx - 4, y, cx + 3, y + 5, 0xE07A3A)
    hline(img, cx - 13, cx + 7, BASE + 26, K); hline(img, cx - 13, cx + 7, BASE + 27, 0xE07A3A)
    vline(img, cx - 10, BASE + 18, BASE + 25, 0x6F747C); fill(img, cx - 12, BASE + 15, 5, 3, 0x5B8FD0)
    light(cx + 7, BASE + 28, 0xE0574A)
def containers(img, cx, tier, rows=5):
    cols = [RED, 0x5B8FD0, 0x63A84C, 0xF2A541, 0x9B6BD3]
    for row in range(rows):
        for i in range(3):
            x = cx - 8 + i * 5 + (row % 2) * 2
            fill(img, x, BASE + row * 3, 5, 3, K); fill(img, x, BASE + row * 3, 4, 2, cols[(i + row * 2) % 5])
def ship(img, cx, base):
    for i in range(4): hline(img, cx - 14 + i, cx + 14 - i // 2, base + i, K if i == 0 else RED_D)
    hline(img, cx - 11, cx + 12, base + 4, K)
    for i in range(5): fill(img, cx - 10 + i * 4, base + 5, 4, 3, [RED, 0x5B8FD0, 0xF2A541, 0x63A84C, WHITE][i])
    block(img, cx + 9, 5, 7, WHITE, WHITE_D, base=base + 4); light(cx + 10, base + 8)
def lighthouse(img, cx, tier, h=36):
    """Landmark: lighthouse on the breakwater."""
    fill(img, cx - 8, BASE, 17, 3, 0xA4A9AE); hline(img, cx - 8, cx + 8, BASE + 3, K)
    for y in range(BASE + 3, BASE + h):
        r = 3 - (y - BASE) * 2 // h
        hline(img, cx - r - 1, cx + r + 1, y, K)
        hline(img, cx - r, cx + r, y, RED if ((y - BASE) // 5) % 2 else CREAM)
    top = BASE + h
    hline(img, cx - 3, cx + 3, top, K); fill(img, cx - 1, top + 1, 3, 3, 0xFFE58A)
    vline(img, cx - 2, top + 1, top + 3, K); vline(img, cx + 2, top + 1, top + 3, K)
    for i in range(3): hline(img, cx - 2 + i, cx + 2 - i, top + 4 + i, K if i == 2 else RED)
    for d in range(3, 30):                              # night beam, one side, widening
        for w in range(-(d // 9), d // 9 + 1): light(cx + d, top + 2 + w, 0xFFF0B8)
HARBOR = dict(pieces=[warehouse(), crane, containers, warehouse(0xC2826A, 0xA0664F), crane, warehouse(0x6FA3A6, 0x4F7F84)],
              landmark=lighthouse,
              backdrop=lambda img, t: (sea(img), ship(img, 40, BASE + 10) if t >= 3 else None))

def dock(img):
    """Harbor's spot: water inlet, rowboat and jetty behind the village (ThemeArt.outing)."""
    for y in range(16, 21): hline(img, 44, 63, y, 0x5DA9D6)
    hline(img, 44, 63, 20, 0x8CC8E8); hline(img, 47, 49, 18, 0xBFE3F5); hline(img, 60, 62, 19, 0xBFE3F5)
    fill(img, 54, 17, 9, 2, 0xB57D4C); hline(img, 54, 62, 19, 0x8A5A34)
    for x in (54, 58, 62): vline(img, x, 15, 16, 0x8A5A34)
    vline(img, 62, 19, 22, K); px(img, 62, 22, 0x8A5A34)
    hline(img, 45, 51, 18, K); hline(img, 46, 50, 17, 0xD0644A); hline(img, 47, 49, 16, K)
    vline(img, 63, 17, 26, K); fill(img, 62, 26, 3, 2, 0xF6D55C); px(img, 63, 28, K)   # lantern post
    for i, x in enumerate(range(48, 53)): px(img, x, 27 + i % 2, K)                       # a gull
OUTING_PATH_X = 56                     # the side path's stem; residents stand on its landing (y 13)
OUTING_PATH_LEFT = 53                  # TownArt.outingPathLeft

# The leading theme's spot at the end of the side path (one per town, ThemeArt.outing).
# Generated alongside the Swift: keep the two in step.
def outing_artist_hill(img, extras=True):
    fill(img, 45, 15, 17, 7, 0xF3E6C8); hline(img, 44, 62, 22, K); vline(img, 44, 15, 21, K)
    vline(img, 62, 15, 21, K); fill(img, 46, 17, 4, 3, 0xF29AB5); fill(img, 51, 18, 3, 3, 0xF6D55C)
    fill(img, 55, 16, 3, 3, 0x5B8FD0); fill(img, 59, 18, 2, 2, 0x63A84C); line(img, 45, 16, 49, 20, 0x9B6BD3)
    line(img, 56, 20, 61, 16, 0xD0644A)
def outing_boardwalk(img, extras=True):
    fill(img, 46, 16, 9, 5, 0xEDE7DA); hline(img, 46, 54, 19, 0xF29AB5); hline(img, 46, 54, 21, K)
    fill(img, 47, 15, 2, 2, K); fill(img, 52, 15, 2, 2, K); vline(img, 50, 22, 27, K); px(img, 47, 22, 0xF2A541)
    px(img, 47, 23, 0xF29AB5); px(img, 48, 22, 0xF2A541); px(img, 48, 23, 0xF6D55C)
    hline(img, 45, 55, 27, 0xF29AB5); hline(img, 46, 54, 28, 0xF3E6C8); hline(img, 47, 53, 29, 0xF29AB5)
    hline(img, 48, 52, 30, K)
def outing_castle_town(img, extras=True):
    vline(img, 47, 15, 24, 0x8A5A34); vline(img, 54, 15, 24, 0x8A5A34); fill(img, 47, 19, 8, 6, 0xB57D4C)
    hline(img, 46, 55, 25, K); hline(img, 47, 54, 26, 0x9C3D2E); fill(img, 48, 21, 2, 3, 0xF3E6C8)
    fill(img, 51, 20, 2, 3, 0xF3E6C8); px(img, 49, 23, 0xD0644A); px(img, 52, 22, 0xD0644A)
    if extras:
        vline(img, 58, 15, 27, K); fill(img, 59, 23, 3, 3, 0x5B7FC4); px(img, 62, 24, 0x5B7FC4)
def outing_countryside(img, extras=True):
    vline(img, 48, 15, 15, K); vline(img, 53, 15, 15, K); fill(img, 47, 16, 8, 5, 0xD0644A)
    vline(img, 46, 16, 20, K); vline(img, 55, 16, 20, K); fill(img, 50, 16, 2, 3, K)
    hline(img, 46, 55, 21, 0x8A5A34); hline(img, 47, 54, 22, 0x8A5A34); hline(img, 48, 53, 23, 0x8A5A34)
    hline(img, 49, 52, 24, K)
    if extras:
        fill(img, 59, 16, 3, 2, 0xEDE7DA); px(img, 58, 17, 0xEDE7DA); px(img, 58, 18, 0xD0644A)
        px(img, 57, 17, 0xF2A541); px(img, 60, 15, 0xF2A541)
def outing_garden_town(img, extras=True):
    fill(img, 45, 15, 12, 3, 0x8A5A34); fill(img, 46, 16, 10, 2, 0x6B4A3A); px(img, 47, 18, 0x63A84C)
    px(img, 47, 19, 0x8FC85A); px(img, 46, 19, 0x63A84C); px(img, 50, 18, 0x63A84C); px(img, 50, 19, 0x8FC85A)
    px(img, 49, 19, 0x63A84C); px(img, 53, 18, 0x63A84C); px(img, 53, 19, 0x8FC85A); px(img, 52, 19, 0x63A84C)
    vline(img, 56, 18, 21, 0x8A5A34); px(img, 56, 21, 0xF3E6C8); vline(img, 47, 18, 26, 0x8A5A34)
    vline(img, 54, 18, 26, 0x8A5A34); hline(img, 46, 55, 27, 0x8A5A34); px(img, 47, 20, 0x63A84C)
    px(img, 47, 23, 0x63A84C); px(img, 54, 21, 0x63A84C); px(img, 54, 24, 0x63A84C); px(img, 48, 27, 0x63A84C)
    px(img, 51, 27, 0x8FC85A); px(img, 53, 27, 0x63A84C); px(img, 46, 22, 0xD0644A); px(img, 55, 23, 0xD0644A)
    px(img, 50, 26, 0xD0644A)
    if extras:
        fill(img, 59, 15, 3, 3, 0x5B8FD0); hline(img, 59, 61, 18, K); px(img, 58, 17, 0x5B8FD0)
        px(img, 62, 17, 0x6C7F99)
def outing_launch_town(img, extras=True):
    fill(img, 46, 15, 10, 2, 0xA4A9AE); hline(img, 46, 55, 17, K); vline(img, 53, 18, 27, 0x6C7F99)
    fill(img, 50, 19, 2, 7, 0xEDE7DA); vline(img, 49, 20, 25, K); px(img, 50, 26, 0xD0644A)
    px(img, 51, 26, 0xD0644A); px(img, 50, 27, K); px(img, 49, 19, 0xD0644A); px(img, 52, 19, 0xD0644A)
    hline(img, 50, 51, 22, 0xD0644A)
    if extras:
        fill(img, 58, 15, 3, 4, 0x8FA3BD); hline(img, 58, 60, 19, K); px(img, 59, 17, 0xE0574A)
def outing_metropolis(img, extras=True):
    fill(img, 47, 17, 8, 6, 0x9CCBE8); vline(img, 46, 15, 24, K); vline(img, 55, 15, 24, K)
    hline(img, 45, 56, 25, K); hline(img, 46, 55, 24, 0x8FA3BD); hline(img, 47, 54, 17, 0xB57D4C)
    px(img, 48, 16, K); px(img, 53, 16, K); fill(img, 52, 18, 2, 4, 0xF6D55C)
    if extras:
        vline(img, 59, 15, 22, 0x6C7F99); fill(img, 58, 23, 3, 3, 0x5B8FD0); px(img, 59, 24, 0xEDE7DA)
def outing_music_quarter(img, extras=True):
    fill(img, 46, 15, 9, 8, 0x6B4A3A); vline(img, 45, 15, 23, K); vline(img, 55, 15, 23, K)
    hline(img, 45, 55, 23, K); hline(img, 46, 54, 24, 0x8A5A34); hline(img, 46, 54, 19, 0xEDE7DA)
    px(img, 47, 19, K); px(img, 49, 19, K); px(img, 52, 19, K); fill(img, 48, 21, 5, 1, 0xF3E6C8)
    vline(img, 51, 26, 28, K); px(img, 50, 26, K); px(img, 52, 28, K)
    if extras:
        fill(img, 58, 15, 5, 1, K); fill(img, 59, 16, 3, 1, K); px(img, 60, 17, 0xD0644A)
def outing_scholar_town(img, extras=True):
    fill(img, 45, 18, 11, 1, 0x8A5A34); vline(img, 46, 15, 17, 0x8A5A34); vline(img, 54, 15, 17, 0x8A5A34)
    fill(img, 46, 19, 2, 3, 0xD0644A); fill(img, 48, 19, 1, 4, 0x5B8FD0); fill(img, 49, 19, 2, 3, 0x63A84C)
    fill(img, 52, 19, 3, 2, 0xF6D55C); fill(img, 52, 21, 3, 1, 0x9B6BD3); vline(img, 45, 19, 25, 0x8A5A34)
    vline(img, 55, 19, 25, 0x8A5A34); hline(img, 44, 56, 26, K); px(img, 44, 25, 0xD0644A)
    px(img, 45, 25, 0xD0644A); px(img, 46, 25, 0xF3E6C8); px(img, 47, 25, 0xF3E6C8); px(img, 48, 25, 0xD0644A)
    px(img, 49, 25, 0xD0644A); px(img, 50, 25, 0xF3E6C8); px(img, 51, 25, 0xF3E6C8); px(img, 52, 25, 0xD0644A)
    px(img, 53, 25, 0xD0644A); px(img, 54, 25, 0xF3E6C8); px(img, 55, 25, 0xF3E6C8); px(img, 56, 25, 0xD0644A)
    if extras:
        line(img, 58, 15, 60, 20, 0x8A5A34); line(img, 62, 15, 60, 20, 0x8A5A34); fill(img, 59, 17, 3, 2, 0xF3E6C8)
def outing_studio_lot(img, extras=True):
    line(img, 47, 15, 49, 20, K); line(img, 51, 15, 49, 20, K); vline(img, 49, 15, 20, K)
    fill(img, 47, 21, 6, 4, 0x2E2A30); fill(img, 45, 22, 2, 2, 0x6C7F99); fill(img, 47, 25, 2, 2, K)
    fill(img, 50, 25, 2, 2, K)
    if extras:
        line(img, 58, 15, 62, 19, 0x8A5A34); line(img, 62, 15, 58, 19, 0x8A5A34); hline(img, 58, 62, 19, 0xD0644A)
        vline(img, 58, 19, 23, 0x8A5A34); vline(img, 62, 19, 23, 0x8A5A34); fill(img, 59, 21, 3, 2, 0xD0644A)
OUTINGS = {'Artist Hill': outing_artist_hill, 'Boardwalk': outing_boardwalk, 'Castle Town': outing_castle_town, 'Countryside': outing_countryside, 'Garden Town': outing_garden_town, 'Launch Town': outing_launch_town, 'Metropolis': outing_metropolis, 'Music Quarter': outing_music_quarter, 'Scholar Town': outing_scholar_town, 'Studio Lot': outing_studio_lot,
           'Harbor': dock}

# --- Boardwalk: games and watching
def big_top(img, cx, tier):
    fill(img, cx - 9, BASE, 19, 9, CREAM)
    for x in range(cx - 8, cx + 9, 4): vline(img, x, BASE, BASE + 8, RED)
    for i in range(10):
        hline(img, cx - 10 + i, cx + 10 - i, BASE + 9 + i, K if i in (0, 9) else (RED if (i // 2) % 2 else CREAM))
    vline(img, cx, BASE + 19, BASE + 22, K); fill(img, cx + 1, BASE + 20, 3, 2, 0xF6D55C)
    for x in range(cx - 9, cx + 10, 2): light(x, BASE + 9, LIT)
def carousel(img, cx, tier):
    fill(img, cx - 8, BASE, 17, 9, CREAM)
    for x in range(cx - 7, cx + 8, 3): vline(img, x, BASE, BASE + 8, 0xF6D55C)
    for i in range(8):
        hline(img, cx - 9 + i, cx + 9 - i, BASE + 9 + i, K if i in (0, 7) else (RED if i % 2 else CREAM))
    vline(img, cx, BASE + 17, BASE + 19, K); px(img, cx, BASE + 20, RED)
    for x in range(cx - 8, cx + 9, 2): light(x, BASE + 9, LIT)
def drop_tower(img, cx, tier):
    fill(img, cx - 1, BASE, 3, 38, K); vline(img, cx, BASE, BASE + 37, WHITE)
    fill(img, cx - 4, BASE + 24, 9, 3, 0x9B6BD3); hline(img, cx - 4, cx + 4, BASE + 27, K)
    px(img, cx, BASE + 38, 0xE0574A); light(cx, BASE + 38, 0xFF5B4A)
    for y in range(BASE + 4, BASE + 36, 4): light(cx, y, 0x7FE0D0)
def coaster(img, cx, tier):
    x0, x1, prev = cx - 15, cx + 16, None
    for x in range(x0, x1):
        y = BASE + 16 + int(9 * math.sin((x - x0) * 0.18) * (0.5 + 0.5 * math.cos((x - x0) * 0.05)))
        if x % 4 == 0: vline(img, x, BASE, y - 1, WHITE)
        if prev is not None and abs(prev - y) > 1: vline(img, x, min(prev, y), max(prev, y), RED)
        px(img, x, y, RED); px(img, x, y - 1, RED_D); prev = y
    fill(img, x0 + 10, BASE + 22, 3, 2, 0x5B8FD0); fill(img, x0 + 14, BASE + 22, 3, 2, 0xF6D55C)
def arcade(img, cx, tier):
    top = block(img, cx - 7, 14, 18, 0x9B6BD3, 0x7A52AE)
    fill(img, cx - 5, top - 7, 10, 5, 0x2E2A30); text(img, '3', cx - 1, top - 3, 0x7FE0D0)
    for x in range(cx - 5, cx + 5): light(x, top - 8, 0xF29AB5)
    fill(img, cx - 2, BASE, 4, 6, 0x2E2A30)
def ferris(img, cx, tier, r=18):
    """Landmark: the Ferris wheel."""
    cy = BASE + 23
    for a in range(0, 360, 4):
        px(img, cx + round(r * math.cos(math.radians(a))), cy + round(r * math.sin(math.radians(a))), WHITE)
    for k in range(8):
        a = math.radians(k * 45 + 10)
        line(img, cx, cy, cx + round(r * math.cos(a)), cy + round(r * math.sin(a)), 0xC9BFA8)
    line(img, cx, cy, cx - 9, BASE, 0x8A8F96); line(img, cx, cy, cx + 9, BASE, 0x8A8F96)
    cols = [RED, 0xF6D55C, 0x5B8FD0, 0xF29AB5, 0x63A84C, 0xF2A541, 0x9B6BD3, 0x4FA89F]
    for k in range(8):
        a = math.radians(k * 45 + 10)
        gx, gy = cx + round(r * math.cos(a)), cy + round(r * math.sin(a))
        fill(img, gx - 1, gy - 3, 3, 3, cols[k]); px(img, gx, gy - 1, K)
    disc(img, cx, cy, 1, RED)
    for a in range(0, 360, 15):
        light(cx + round(r * math.cos(math.radians(a))), cy + round(r * math.sin(math.radians(a))), [LIT, 0xF29AB5, 0x7FE0D0][a // 15 % 3])
def boardwalk_backdrop(img, tier):
    sea(img, 26); fill(img, 0, BASE, W, 3, 0xEBD9A8)
BOARDWALK = dict(pieces=[big_top, carousel, drop_tower, coaster, arcade, carousel],
                 landmark=ferris, backdrop=boardwalk_backdrop)

# --- Countryside: browsers, everything else, or no clear lead
def barn(img, cx, tier):
    top = block(img, cx - 8, 16, 13, 0xC0473A, RED_D)
    gable(img, cx - 9, 18, top - 1, 0x6F4A3A, 0x5A3A2C)
    fill(img, cx - 3, BASE, 6, 7, CREAM)
    line(img, cx - 3, BASE, cx + 2, BASE + 6, 0xC0473A); line(img, cx - 3, BASE + 6, cx + 2, BASE, 0xC0473A)
def silo(h=24):
    def draw(img, cx, tier):
        top = block(img, cx - 3, 7, h, 0xB8C0C8, 0x9098A2)
        for y in range(BASE + 3, top, 4): hline(img, cx - 2, cx + 2, y, 0x9098A2)
        disc(img, cx, top - 1, 3, 0x8A929C, ring=K, top_only=True)
    return draw
def farmhouse(img, cx, tier):
    top = block(img, cx - 7, 14, 12, CREAM, CREAM_D)
    gable(img, cx - 8, 16, top - 1, 0x5B7FC4, 0x3F5E9A)
    windows(img, cx - 5, 10, BASE + 5, BASE + 9, dx=4, seed=2)
    haystack = lambda x: disc(img, x, BASE + 1, 3, 0xE8C66A, ring=K, top_only=True)
    haystack(cx + 10)
def orchard(img, cx, tier):
    for x in (cx - 6, cx + 2):
        vline(img, x + 2, BASE, BASE + 8, 0x7A4B2A); disc(img, x + 2, BASE + 12, 5, 0x63A84C, ring=K)
        px(img, x + 1, BASE + 13, RED); px(img, x + 4, BASE + 11, RED); px(img, x + 2, BASE + 15, RED)
def windmill(img, cx, tier):
    """Landmark: the windmill."""
    for y in range(BASE, BASE + 24):
        r = 4 - (y - BASE) // 6
        hline(img, cx - r - 1, cx + r + 1, y, K); hline(img, cx - r, cx + r, y, CREAM)
    fill(img, cx - 1, BASE, 3, 4, 0x7A4B2A)
    hx, hy = cx, BASE + 25
    for k in range(4):
        a = math.radians(k * 90 + 25)
        ca, sa = math.cos(a), math.sin(a)
        for d in range(2, 15):
            x, y = hx + round(d * ca), hy + round(d * sa)
            px(img, x, y, 0x8A5A34)
            if d > 4:
                for o in (1, 2): px(img, x + round(-sa * o), y + round(ca * o), CREAM if (d + o) % 2 else 0xDCC7A2)
    disc(img, hx, hy, 1, K)
def country_backdrop(img, tier):
    for x in range(W):
        far = int(26 + 4 * math.sin(x * 0.04 + 1))
        near = int(21 + 3 * math.sin(x * 0.07 + 2.5))
        for y in range(BASE, far + 1):
            c = 0xA9D18A
            if y <= near:
                c = (0xD8C46A if ((x + y * 2) // 3) % 2 else 0x8CBF5E) if x < 90 else (0xC9A86A if y % 2 else 0x9C7A50)
            if y == far: c = 0x7FAF55
            px(img, x, y, c)
COUNTRY = dict(pieces=[barn, farmhouse, silo(), orchard, silo(19), orchard],
               landmark=windmill, backdrop=country_backdrop)

THEMES = {
    'Metropolis': METROPOLIS, 'Launch Town': LAUNCH, 'Artist Hill': ARTIST, 'Studio Lot': STUDIO,
    'Music Quarter': MUSIC, 'Castle Town': CASTLE, 'Scholar Town': SCHOLAR, 'Garden Town': GARDEN,
    'Harbor': HARBOR, 'Boardwalk': BOARDWALK, 'Countryside': COUNTRY,
}
SEA_THEMES = {'Harbor', 'Boardwalk'}

# Where two themes meet in the back row, a pair of slim cypresses ties the blocks together
# (ThemeArt.boundary). Evergreen, so it doesn't need seasonal colours; not hazed.
CYPRESS, CYPRESS_D, TRUNK = 0x6F9A6A, 0x587F57, 0x6B4A3A
def cypress(img, cx, h):
    vline(img, cx, BASE, BASE + 1, TRUNK)
    for i in range(h):
        y = BASE + 2 + i
        r = 0 if i >= h - 2 else (1 if i >= h * 2 // 3 or i == 0 else 2)
        if i == h - 1: px(img, cx, y, K); continue
        px(img, cx - r - 1, y, K); px(img, cx + r + 1, y, K)
        hline(img, cx - r, cx, y, CYPRESS); hline(img, cx + 1, cx + r, y, CYPRESS_D)
def boundary(img, x):
    cypress(img, x - 2, 14); cypress(img, x + 3, 10)
def boundary_xs(placed):
    """Midpoints between neighbouring lots of different themes; one clear of the side path."""
    by_x = sorted((cx, t) for cx, t, _ in placed)
    xs = []
    for (a, ta), (b, tb) in zip(by_x, by_x[1:]):
        if ta == tb: continue
        x = (a + b) // 2
        xs.append(BOUNDARY_CLEAR if OUTING_LEFT <= x <= OUTING_RIGHT else x)
    return xs
OUTING_LEFT, OUTING_RIGHT, BOUNDARY_CLEAR = 44, 63, 66
GARDEN_SHIFT = 6                       # with the art garden: the spot's main piece moves right, the easel left
def lead_of(blocks):
    counts = {t: blocks.count(t) for t in blocks}
    return max(counts, key=lambda t: (counts[t], -blocks[::-1].index(t)))
# Lot centres for the blocks of Levels 4…10, filled from the middle out. A landmark takes
# the first lot (the centre) and the block that stood there moves to the landmark's lot.
LOTS = [70, 48, 92, 27, 113, 8, 132]

def piece_for(theme, k):
    t = THEMES[theme]
    return t['landmark'] if k == 4 else t['pieces'][k if k < 4 else k - 1]

def town(blocks, night=False, garden=False):
    """garden: with the art garden, whose easel shares the gap left of the side path."""
    """blocks: theme names in level order (Level 4 first)."""
    def backdrop(img):
        LIGHTS.clear(); STATE['horizon'] = BASE
        counts = {t: blocks.count(t) for t in blocks}
        lead = max(counts, key=lambda t: (counts[t], -blocks[::-1].index(t)))
        # Backdrops of themes with 2+ blocks: sea first (it sets the horizon), the leading theme last.
        shown = [t for t in counts if counts[t] >= 2]
        for t in sorted(shown, key=lambda t: (t not in SEA_THEMES, t == lead)):
            THEMES[t]['backdrop'](img, counts[t])
        seen, placed = {}, []
        for i, t in enumerate(blocks):
            k = seen.get(t, 0); seen[t] = k + 1
            placed.append([LOTS[i], t, k])
        for p in placed:
            if p[2] == 4:                                # landmark swaps into the centre lot
                placed[0][0], p[0] = p[0], placed[0][0]
        for cx, t, k in sorted(placed, key=lambda p: p[2] == 4):   # landmarks drawn last
            if k == 4:
                piece_for(t, k)(img, cx, counts[t]); continue
            layer = Image.new('RGBA', img.size, (0, 0, 0, 0))       # ordinary: hazed (lights aren't)
            piece_for(t, k)(layer, cx, counts[t])
            p = layer.load()
            for yy in range(layer.size[1]):
                for xx in range(layer.size[0]):
                    r, g, b, a = p[xx, yy]
                    if a: p[xx, yy] = tuple(int(v * (1 - HAZE_K) + ((HAZE >> sh) & 255) * HAZE_K)
                                            for v, sh in ((r, 16), (g, 8), (b, 0))) + (a,)
            img.alpha_composite(layer)
        for x in boundary_xs(placed): boundary(img, x)
        if blocks and garden and lead not in ('Harbor', 'Artist Hill'):
            layer = Image.new('RGBA', img.size, (0, 0, 0, 0))    # main piece only, GARDEN_SHIFT right
            OUTINGS[lead](layer, extras=False)
            img.alpha_composite(layer.crop((0, 0, W - GARDEN_SHIFT, H)), (GARDEN_SHIFT, 0))
        elif blocks: OUTINGS[lead](img)
    def overlay(img):
        if blocks:                                      # the side path to the spot, over the ground
            for r, row in enumerate(art.rows('outingPathRows')):          # TownArt.outingPathRows
                for i, ch in enumerate(row):
                    if ch != 'P': continue
                    c = art.pal['P']
                    if night: c = (int((c >> 16) * .5 + 41 * .5) << 16) | (int(((c >> 8) & 255) * .5 + 51 * .5) << 8) | int((c & 255) * .5 + 107 * .5)
                    px(img, OUTING_PATH_LEFT + i, 15 - r, c)
        if night:
            for x, y, c in LIGHTS: px(img, x, y, c)
    art.EASEL_LEFT[0] = 44 if garden and blocks and lead_of(blocks) not in ('Harbor', 'Artist Hill') else 49
    return art.scene(True, garden, night=night, backdrop=backdrop, overlay=overlay)

def main():
    panels = [
        ('Harbor - Level 4', ['Harbor'], False),
        ('Metropolis - Level 4', ['Metropolis'], False),
        ('Metropolis - Level 7', ['Metropolis'] * 4, False),
        ('Metropolis - Level 10', ['Metropolis'] * 7, False),
        ('Metropolis - Level 10, night', ['Metropolis'] * 7, True),
        ('Mixed - 5 Metropolis + 2 Harbor', ['Metropolis', 'Metropolis', 'Harbor', 'Metropolis', 'Harbor', 'Metropolis', 'Metropolis'], False),
        ('Mixed - Countryside, Garden, Scholar', ['Countryside', 'Countryside', 'Garden Town', 'Scholar Town', 'Countryside', 'Garden Town', 'Garden Town'], False),
    ] + [(f'{name} - Level 10' + (', night' if name in ('Harbor', 'Music Quarter', 'Boardwalk') else ''),
          [name] * 7, name in ('Harbor', 'Music Quarter', 'Boardwalk'))
         for name in THEMES if name != 'Metropolis']
    cols, cw, ch, pad, label = 3, 280, 120, 16, 14
    rows = (len(panels) + cols - 1) // cols
    sheet = Image.new('RGBA', (cols * cw + (cols - 1) * pad, rows * (ch + label) + (rows - 1) * pad), (236, 236, 240, 255))
    d = ImageDraw.Draw(sheet)
    for n, (title, blocks, night) in enumerate(panels):
        x, y = (n % cols) * (cw + pad), (n // cols) * (ch + label + pad)
        d.text((x + 2, y), title, fill=(60, 60, 70, 255))
        bg = Image.new('RGBA', (cw, ch), (40, 44, 52, 255) if night else (236, 236, 240, 255))
        img = town(blocks, night)
        sheet.paste(bg, (x, y + label)); sheet.paste(img, (x, y + label), img)
    sheet.save(sys.argv[2])

if __name__ == '__main__':
    main()
