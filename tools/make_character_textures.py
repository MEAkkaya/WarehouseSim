#!/usr/bin/env python3
"""Generates the layered character textures: assets/textures/character/<layer>/<name>.png (256x256 RGBA, pixel art).

    python tools/make_character_textures.py            # all layers
    python tools/make_character_textures.py shirt hair # only these layers

HOW THE TEXTURES ARE USED (see scripts/character/ and assets/shaders/character_layers.gdshader)
  * every person is ONE low-poly model that shares ONE 256x256 UV atlas (assets/textures/character/uv_regions.json);
    skin, face, hair, pants, shoes and shirt are separate layers of the same atlas, painted bottom to top;
  * every layer's rgb is MULTIPLIED by a tint colour from CharacterLibrary, so all textures are drawn LIGHT (near white,
    details as darker greys). Only the face layer is not tinted (it is painted in real colours);
  * the alpha of every layer is exactly 0 or 255 (no soft edges). 0 = the layer underneath shows;
  * a clothing layer covers its zone (uv_regions.json "zones") and is bled 2 px outwards into the unused (black) texels
    so seams never flash the skin; nothing is ever painted on texels of another zone. Skin is opaque everywhere (the
    unused texels are filled by dilation).
Everything is deterministic (fixed seeds). To change a design edit its function below and run the script again; the
colours are the constants in the "palette" block.

Geometry notes (derived from assets/models/human_male.glb; the atlas pieces are unrolled like this):
  * limb tubes have 4 facets side by side (see FACETS), rows run along the limb (top row = shoulder / hip / knee end) and
    stay horizontal rings, so row-based patterns (stripes, hems, cuffs) are continuous around the limb;
  * torso row [side_R | front | side_L | back] is one ring (the rows are the same height on all four); the shoulder
    "roofs" (rows 8..23) hold the neckline: roof row 8 = beside the neck, row 23 = the front/back panel;
  * hips ring (rows 73..92) continues the torso (waist row 73), thighs 95..138, shins 141..189, feet below;
  * left limbs are mirrored copies of the right ones.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
CHAR_DIR = ROOT / "assets" / "textures" / "character"
SIZE = 256

# ======================================================================================================= atlas data

_J = json.loads((CHAR_DIR / "uv_regions.json").read_text(encoding="utf-8"))
_REG_RGB = np.asarray(Image.open(CHAR_DIR / "uv_regions.png").convert("RGB"))
REGION_NAMES = list(_J["regions"])
REG = np.full((SIZE, SIZE), -1, dtype=int)  # region index of every texel, -1 = unused (black)
for _i, _name in enumerate(REGION_NAMES):
    REG[(_REG_RGB == np.array(_J["regions"][_name]["color"])).all(axis=2)] = _i
UNUSED = REG < 0
YY, XX = np.mgrid[0:SIZE, 0:SIZE]


def region(*names: str) -> np.ndarray:
    m = np.zeros((SIZE, SIZE), bool)
    for n in names:
        m |= REG == REGION_NAMES.index(n)
    return m


def zone(name: str) -> np.ndarray:
    return region(*_J["zones"][name])


def island(name: str) -> np.ndarray:
    """The texels of one island (the owning region's colour inside the island's bounding box)."""
    for rname, r in _J["regions"].items():
        for x0, y0, x1, y1, iname in r["islands"]:
            if iname == name:
                return region(rname) & (XX >= x0) & (XX <= x1) & (YY >= y0) & (YY <= y1)
    raise KeyError(name)


def box(x0, y0, x1, y1) -> np.ndarray:
    return (XX >= x0) & (XX <= x1) & (YY >= y0) & (YY <= y1)


# facets of the limb tubes: name -> {facet: (x0, x1)}. torso/hips: see below.
FACETS = {
    "thigh_R": {"outer": (2, 24), "front": (25, 45), "inner": (46, 67), "back": (68, 90)},
    "thigh_L": {"back": (93, 115), "inner": (116, 137), "front": (138, 158), "outer": (159, 181)},
    "shin_R": {"outer": (2, 20), "front": (21, 38), "inner": (39, 56), "back": (57, 75)},
    "shin_L": {"back": (93, 111), "inner": (112, 129), "front": (130, 147), "outer": (148, 166)},
    "upperarm_R": {"back": (187, 197), "top": (198, 210), "front": (211, 221), "bottom": (222, 233)},
    "upperarm_L": {"bottom": (185, 196), "front": (197, 207), "top": (208, 220), "back": (221, 231)},
    "forearm_R": {"back": (186, 194), "top": (195, 205), "front": (206, 213), "bottom": (214, 224)},
    "forearm_L": {"bottom": (185, 195), "front": (196, 203), "top": (204, 214), "back": (215, 223)},
    "neck": {"back_a": (177, 181), "right": (182, 188), "front": (189, 195), "left": (196, 202), "back_b": (203, 207)},
}
# rows of the tubes (inclusive)
ROWS = {"thigh": (95, 138), "shin": (141, 189), "upperarm_R": (77, 104), "upperarm_L": (165, 192),
        "forearm_R": (107, 130), "forearm_L": (195, 218), "hips": (73, 92)}
TORSO_X = {"side_R": (2, 33), "front": (36, 72), "side_L": (75, 104), "back": (107, 143)}
TORSO_ROWS = (26, 70)       # front/back panel rows (waist = 70); the side panels start higher (row 20)
ROOF_ROWS = (8, 23)
FRONT_CX, BACK_CX = 54.0, 125.0      # x of the body's middle line on the front / back panels and roofs
HIPS_FRONT_CX = 64.5                 # hips ring: front panel x 44..85, centre of the back = the seam (x 125|4)
FACE_CX = 218.0                      # head_face columns 207..229 (centre 218)


def hand_to_left(x: int, y: int) -> tuple[int, int]:
    """Right-hand atlas texel -> the same texel of the mirrored left hand."""
    return 396 - x, y + 88


# ======================================================================================================= helpers

def col(c):
    if c is None:
        return None
    if isinstance(c, (int, float)):
        return (int(c),) * 3
    return tuple(int(v) for v in c[:3])


class Layer:
    """A 256x256 RGBA canvas that can only be painted inside `allowed` (alpha is 0 or 255)."""

    def __init__(self, allowed: np.ndarray):
        self.allowed = allowed.copy()
        self.a = np.zeros((SIZE, SIZE, 4), np.uint8)

    # -- primitives (all take a colour: grey int, (r, g, b) or None = make transparent)
    def paint(self, m: np.ndarray, c) -> "Layer":
        c = col(c)
        if c is None:
            self.a[m] = (255, 255, 255, 0)
        else:
            m = m & self.allowed
            self.a[m] = (*c, 255)
        return self

    def fill(self, m: np.ndarray, c) -> "Layer":
        return self.paint(m, c)

    def rect(self, x0, y0, x1, y1, c) -> "Layer":
        return self.paint(box(x0, y0, x1, y1), c)

    def hline(self, y, x0, x1, c):
        return self.rect(x0, y, x1, y, c)

    def vline(self, x, y0, y1, c):
        return self.rect(x, y0, x, y1, c)

    def px(self, x, y, c):
        if 0 <= x < SIZE and 0 <= y < SIZE:
            c = col(c)
            if c is None:
                self.a[y, x] = (255, 255, 255, 0)
            elif self.allowed[y, x]:
                self.a[y, x] = (*c, 255)
        return self

    def pts(self, points, c):
        for p in points:
            self.px(p[0], p[1], c)
        return self

    def _shape(self, fn) -> np.ndarray:
        im = Image.new("L", (SIZE, SIZE), 0)
        fn(ImageDraw.Draw(im))
        return np.asarray(im) > 0

    def line(self, pts, c, width=1):
        return self.paint(self._shape(lambda d: d.line(pts, fill=255, width=width)), c)

    def poly(self, pts, c):
        return self.paint(self._shape(lambda d: d.polygon(pts, fill=255)), c)

    def ellipse(self, x0, y0, x1, y1, c):
        return self.paint(self._shape(lambda d: d.ellipse([x0, y0, x1, y1], fill=255)), c)

    def dither(self, m: np.ndarray, c, phase=0, only=None):
        """Checkerboard of colour c on the mask m (every second texel)."""
        return self.paint(m & (((XX + YY + phase) % 2) == 0), c)

    def dashes(self, m: np.ndarray, c, on=2, off=1, vertical=False):
        t = YY if vertical else XX
        return self.paint(m & ((t % (on + off)) < on), c)

    def where(self, m: np.ndarray, fn):
        """fn(x, y) -> colour or False (keep) or None (transparent) for every texel of the mask."""
        for y, x in zip(*np.nonzero(m)):
            c = fn(int(x), int(y))
            if c is not False:
                self.px(int(x), int(y), c)
        return self

    def covered(self) -> np.ndarray:
        return self.a[..., 3] == 255


def rng_for(seed: int) -> np.random.Generator:
    return np.random.default_rng(seed)


def dilate(a: np.ndarray, steps: int, into: np.ndarray) -> np.ndarray:
    """Bleeds the painted (alpha 255) texels outwards `steps` times (8-neighbourhood) but only into texels of `into`."""
    out = a.copy()
    for _ in range(steps):
        painted = out[..., 3] == 255
        pp = np.pad(out, ((1, 1), (1, 1), (0, 0)))
        pa = np.pad(painted, 1)
        new = out.copy()
        filled = np.zeros_like(painted)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            src_a = pa[1 + dy:1 + dy + SIZE, 1 + dx:1 + dx + SIZE]
            src = pp[1 + dy:1 + dy + SIZE, 1 + dx:1 + dx + SIZE]
            cand = into & ~painted & ~filled & src_a
            new[cand] = src[cand]
            filled |= cand
        out = new
    return out


def finish(layer: Layer, bleed: int = 2) -> np.ndarray:
    """Binary alpha, bled `bleed` px into the unused texels, transparent texels get a neutral white."""
    a = layer.a.copy()
    a[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
    a = dilate(a, bleed, UNUSED)
    a[a[..., 3] == 0] = (255, 255, 255, 0)
    return a


def finish_opaque(layer: Layer) -> np.ndarray:
    """Skin: everything opaque; unused texels take the colour of the nearest painted texel."""
    a = layer.a.copy()
    a[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
    allm = np.ones((SIZE, SIZE), bool)
    while (a[..., 3] == 0).any():
        a = dilate(a, 1, allm)
    return a


def save(layer_dir: str, name: str, a: np.ndarray):
    d = CHAR_DIR / layer_dir
    d.mkdir(parents=True, exist_ok=True)
    assert a.shape == (SIZE, SIZE, 4) and a.dtype == np.uint8
    assert set(np.unique(a[..., 3])) <= {0, 255}
    Image.fromarray(a, "RGBA").save(d / f"{name}.png", optimize=True)
    print("  wrote", f"{layer_dir}/{name}.png")


# ======================================================================================================= palette
# cloth / hair are LIGHT greys (they get multiplied by the tint colour); skin is a warm white; the face is real colour.
CW = 243      # cloth base
C1, C2, C3, C4, C5 = 230, 214, 192, 160, 120     # cloth detail greys (light -> dark)
HB = 232      # hair base
SK = (250, 244, 240)      # skin base
SK0 = (244, 236, 231)     # skin, one step darker
SK1 = (234, 222, 216)     # skin shadow
SK2 = (218, 200, 192)     # skin deep shadow
SK_PINK = (255, 232, 226)
SK_NAIL = (255, 238, 233)

SKINS: dict = {}
FACES: dict = {}
HAIRS: dict = {}
SHIRTS: dict = {}
PANTS: dict = {}
SHOES: dict = {}


def register(table, name):
    def deco(fn):
        table[name] = fn
        return fn
    return deco


# ======================================================================================================= SKIN

def _tube_rows(base: str, side: str):
    if base in ("upperarm", "forearm"):
        return ROWS[f"{base}_{side}"]
    return ROWS[base]


def skin_common(L: Layer, p: dict):
    """Everything that every skin has; p = the variant's colours."""
    base, s0, s1, s2 = p["base"], p["s0"], p["s1"], p["s2"]
    L.fill(np.ones((SIZE, SIZE), bool), base)

    # -- head ---------------------------------------------------------------------------------------------
    face = region("head_face")
    L.fill((box(209, 48, 211, 50) | box(225, 48, 227, 50)) & face, p["pink"])       # cheeks
    L.fill(box(216, 50, 220, 53) & face, p["pink"])                                 # nose tip / upper lip
    for e in ("head_ear_L", "head_ear_R"):
        L.fill(region(e), p["ear"])
    # ear rim: a darker outline on the larger ear pieces
    for nm in ("ear_a_L", "ear_b_L", "ear_a_R", "ear_b_R"):
        m = island(nm)
        edge = m & ~(np.roll(m, 1, 0) & np.roll(m, -1, 0) & np.roll(m, 1, 1) & np.roll(m, -1, 1))
        L.dither(edge, s0)
    # -- neck: shadow under the chin, throat ------------------------------------------------------------------
    neck = region("neck")
    L.fill(neck & (YY <= 20), s0)
    L.dither(neck & (YY == 21), s0)
    L.pts([(192, 24), (192, 25)], s1)
    # -- torso (mostly under the shirt): navel ----------------------------------------------------------------
    L.px(54, 60, s1)
    # -- arms ----------------------------------------------------------------------------------------------------
    for side in ("R", "L"):
        ua0, ua1 = ROWS[f"upperarm_{side}"]
        fa0, fa1 = ROWS[f"forearm_{side}"]
        ua = region(f"upperarm_{side}")
        fa = region(f"forearm_{side}")
        L.fill(island(f"upperarm_cap_elbow_{side}") | island(f"forearm_cap_elbow_{side}"), s1)
        L.fill(island(f"upperarm_cap_shoulder_{side}"), s1)
        # elbow: a slightly darker ring at the end of the upper arm, wrist line on the forearm
        L.dither(ua & (YY >= ua1 - 1) & (YY <= ua1), s0)
        L.dither(fa & (YY == fa1), s0)
        # underside of the arms is a tick darker
        fac = FACETS[f"upperarm_{side}"]["bottom"]
        L.fill(ua & box(fac[0], ua0, fac[1], ua1), s0)
        fac = FACETS[f"forearm_{side}"]["bottom"]
        L.fill(fa & box(fac[0], fa0, fac[1], fa1), s0)
    # -- hands: knuckles, finger lines, nails, palm creases (right hand drawn, left is its mirror) ---------------
    for side in ("R", "L"):
        def T(x, y, side=side):
            return (x, y) if side == "R" else hand_to_left(x, y)
        def hp(x, y, c, side=side):
            tx, ty = T(x, y)
            L.px(tx, ty, c)
        for x in (188, 191, 194, 197):                       # knuckles
            hp(x, 147, s1)
            hp(x, 146, s0)
        for y in range(149, 160):                            # finger gaps
            for x in (190, 193, 196):
                if y % 2 == 1:
                    hp(x, y, s0)
        for x in (187, 188, 190, 191, 193, 194, 196, 197):   # finger tips / nails
            hp(x, 160, p["nail"])
            hp(x, 161, p["nail"])
        for x in range(218, 229):                            # palm creases
            if x % 2 == 0:
                hp(x, 139, s0)
                hp(x, 146, s0)
        for x in (239, 240, 241):                            # thumb nail
            hp(x, 147, p["nail"])
        hp(240, 135, s0)
    # -- hips / legs (visible with shorts): knees, calves, ankles, toes --------------------------------------
    for side in ("R", "L"):
        th = FACETS[f"thigh_{side}"]
        sh = FACETS[f"shin_{side}"]
        t0, t1 = ROWS["thigh"]
        s_0, s_1 = ROWS["shin"]
        tm = region(f"thigh_{side}")
        sm = region(f"shin_{side}")
        L.dither(tm & box(th["front"][0], t1 - 3, th["front"][1], t1), s0)          # kneecap
        L.dither(sm & box(sh["front"][0] + 4, s_0 + 3, sh["front"][1] - 4, s_0 + 6), s0)
        L.fill(sm & box(sh["back"][0], s_0 + 6, sh["back"][1], s_0 + 20), s0)       # calf
        L.fill(sm & box(sh["inner"][0], s_1 - 5, sh["inner"][1], s_1 - 2), s0)      # ankle bones
        L.fill(sm & box(sh["outer"][0], s_1 - 5, sh["outer"][1], s_1 - 2), s0)
        L.fill(island(f"shin_cap_knee_{side}") | island(f"shin_cap_ankle_{side}") | island(f"thigh_cap_top_{side}")
               | island(f"thigh_cap_knee_{side}"), s1)
    L.fill(island("hips_septum") | island("hips_top") | island("hips_bottom") | island("torso_septum") | island("torso_bottom"), s0)
    # feet: toes
    for fx0, xs in ((2, (5, 8, 11, 14)), (93, (96, 99, 102, 105))):
        for x in xs:
            L.vline(x, 193, 199, s1)
        for x in range(fx0 + 3, fx0 + 15):
            L.px(x, 199, p["nail"]) if (x - fx0) % 3 != 2 else None
    L.where(region("foot_R", "foot_L") & (YY >= 224) & (YY <= 232), lambda x, y: s0 if (x + y) % 2 == 0 else False)


def _skin_finish(L: Layer) -> np.ndarray:
    return finish_opaque(L)


def _skin_params(**kw):
    p = dict(base=SK, s0=SK0, s1=SK1, s2=SK2, pink=SK_PINK, ear=(255, 228, 220), nail=SK_NAIL)
    p.update(kw)
    return p


@register(SKINS, "plain")
def skin_plain():
    L = Layer(np.ones((SIZE, SIZE), bool))
    skin_common(L, _skin_params())
    return L


@register(SKINS, "freckled")
def skin_freckled():
    L = Layer(np.ones((SIZE, SIZE), bool))
    p = _skin_params()
    skin_common(L, p)
    rng = rng_for(11)
    fr = (222, 180, 158)
    fr2 = (232, 196, 176)

    def scatter(mask, n, c=fr):
        ys, xs = np.nonzero(mask)
        for i in rng.choice(len(xs), size=min(n, len(xs)), replace=False):
            L.px(int(xs[i]), int(ys[i]), c if rng.random() < 0.65 else fr2)
    # face: nose bridge and cheeks
    scatter(box(209, 44, 215, 52) & region("head_face"), 9)
    scatter(box(221, 44, 227, 52) & region("head_face"), 9)
    scatter(box(215, 45, 221, 50) & region("head_face"), 5)
    # shoulders, upper arms (top + front), forearms, hands, neck
    scatter(region("torso_shoulders"), 26)
    scatter(region("upperarm_R") | region("upperarm_L"), 34)
    scatter(region("forearm_R") | region("forearm_L"), 34)
    scatter(island("hand_back_R") | island("hand_back_L"), 14)
    scatter(region("neck"), 5)
    scatter(region("torso_front") & (YY < 40), 10)
    scatter(region("torso_back") & (YY < 40), 10)
    return L


@register(SKINS, "weathered")
def skin_weathered():
    L = Layer(np.ones((SIZE, SIZE), bool))
    p = _skin_params(base=(248, 241, 236), pink=(250, 226, 218), nail=(246, 232, 226))
    skin_common(L, p)
    s0, s1, s2 = SK0, SK1, SK2
    rng = rng_for(23)
    face = region("head_face")
    # forehead lines, crow's feet, under-eye bags, nose-to-mouth lines, brow furrow
    for y in (35, 37):
        L.dashes(face & (YY == y) & (XX >= 211) & (XX <= 225), s0, 3, 2)
    L.dashes(face & (YY == 39) & (XX >= 212) & (XX <= 224), s0, 2, 2)
    for x, ys in ((208, (42, 43, 44)), (227, (42, 43, 44))):
        L.pts([(x, ys[0]), (x + 1 if x < 218 else x - 1, ys[1]), (x, ys[2])], s1)
    L.pts([(207, 44), (228, 44)], s1)
    L.dither(face & (YY == 46) & (((XX >= 210) & (XX <= 215)) | ((XX >= 221) & (XX <= 226))), s1)
    L.dither(face & (YY == 47) & (((XX >= 211) & (XX <= 214)) | ((XX >= 222) & (XX <= 225))), s0)
    for k in range(5):
        L.pts([(213 - k // 2, 48 + k), (223 + k // 2, 48 + k)], s1)
    L.pts([(217, 39), (219, 39)], s0)
    # neck lines
    for y in (22, 25):
        L.dashes(region("neck") & (YY == y), s1, 3, 1)
    # worn knuckles, tendons, spots, mottling
    for side in ("R", "L"):
        def T(x, y, side=side):
            return (x, y) if side == "R" else hand_to_left(x, y)
        for x in (188, 191, 194, 197):
            L.pts([T(x - 1, 147), T(x, 147), T(x + 1, 147)], s1)
        for x in (190, 194):
            for y in range(136, 146):
                if (y + x) % 2 == 0:
                    L.px(*T(x, y), s0)
    spots = (SK2[0] + 8, SK2[1] + 6, SK2[2] + 4)
    for m, n in ((island("hand_back_R"), 5), (island("hand_back_L"), 5), (region("forearm_R"), 9), (region("forearm_L"), 9),
                 (region("head_face"), 4), (region("torso_shoulders"), 6), (region("upperarm_R") | region("upperarm_L"), 8)):
        ys, xs = np.nonzero(m)
        for i in rng.choice(len(xs), size=n, replace=False):
            x, y = int(xs[i]), int(ys[i])
            L.pts([(x, y), (x + 1, y)] if rng.random() < 0.5 else [(x, y)], spots)
    # slightly blotchy overall tone
    blot = rng.random((SIZE // 4 + 1, SIZE // 4 + 1)) < 0.22
    big = np.kron(blot, np.ones((4, 4), bool))[:SIZE, :SIZE]
    L.dither(big & (region("forearm_R", "forearm_L", "upperarm_R", "upperarm_L", "neck", "head_face") & True), s0, phase=1)
    return L


@register(SKINS, "pale")
def skin_pale():
    L = Layer(np.ones((SIZE, SIZE), bool))
    blue = (236, 242, 252)
    p = _skin_params(base=blue, s0=(226, 233, 246), s1=(210, 218, 238), s2=(190, 200, 226), pink=(238, 238, 248),
                     ear=(236, 232, 244), nail=(230, 232, 246))
    skin_common(L, p)
    vein = (196, 208, 238)
    vein2 = (214, 222, 244)
    rng = rng_for(31)

    def wiggle(x0, y0, y1, amp=1, c=vein, phase=0.0):
        for y in range(y0, y1 + 1):
            L.px(int(round(x0 + amp * math.sin(y * 0.7 + phase))), y, c)
    # veins: back of the hands, forearms (top facet), temples, neck, shoulders
    for side in ("R", "L"):
        def T(x, y, side=side):
            return (x, y) if side == "R" else hand_to_left(x, y)
        for x, ph in ((190, 0.0), (194, 1.7), (198, 3.1)):
            for y in range(134, 147):
                L.px(*T(int(round(x + math.sin(y * 0.6 + ph))), y), vein if (y + x) % 3 else vein2)
        fa = FACETS[f"forearm_{side}"]["top"]
        f0, f1 = ROWS[f"forearm_{side}"]
        wiggle((fa[0] + fa[1]) // 2 - 2, f0 + 1, f1 - 1, 1, vein, 0.5)
        wiggle((fa[0] + fa[1]) // 2 + 2, f0 + 3, f1 - 2, 1, vein2, 2.0)
        ua = FACETS[f"upperarm_{side}"]["top"]
        u0, u1 = ROWS[f"upperarm_{side}"]
        wiggle((ua[0] + ua[1]) // 2, u0 + 2, u1 - 3, 1, vein2, 1.0)
    L.pts([(234, 38), (234, 39), (235, 40), (235, 41), (236, 42), (250, 38), (250, 39)], vein2)
    L.pts([(186, 38), (186, 39), (185, 40), (185, 41), (202, 38), (203, 39), (203, 40)], vein2)
    wiggle(186, 20, 28, 1, vein, 0.0)
    wiggle(198, 21, 28, 1, vein, 2.0)
    for x in range(41, 49):                             # shoulder veins
        L.px(x, 15 + (x % 3 == 0), vein2)
    # cold lips are in the face layer; an unhealthy grey-blue ring around the eyes
    L.dither(region("head_face") & (((XX >= 209) & (XX <= 215) & (YY == 45)) | ((XX >= 221) & (XX <= 227) & (YY == 45))), (214, 220, 240))
    return L


# ======================================================================================================= FACE
# real colours, not tinted. Alpha 0 = the skin shows (so the face fits every skin tone): only features are painted.

EYE_WHITE = (238, 234, 232)
IRIS = (92, 74, 62)
PUPIL = (24, 20, 24)
LASH = (58, 44, 42)
BROW = (72, 56, 46)
LIP = (176, 96, 98)
LIP_LINE = (96, 48, 52)
NOSE_SH = (112, 68, 56)
TEETH = (240, 236, 228)
PLUM = (92, 62, 82)

EYE_L_X = (210, 214)     # viewer-left eye (the model's right eye), outer corner first
EYE_R_X = (222, 226)     # viewer-right eye, inner corner first
EYE_Y = 43               # middle row of the eyes


def face_allowed() -> np.ndarray:
    return zone("face")


# Head height (mm above 1.6 m) of the texels of the chin shell (head_mouth): its rows are chevrons (the rows of the 3D
# shell go down toward the middle), so a horizontal mouth line needs a different row in every column.
MOUTH_Y_X0 = 209
MOUTH_Y = {
    61: (-1, -1, -1, -1, -1, -1, -1, -1, 33, 33, -1, -1, -1, -1, -1, -1, -1, -1),
    62: (-1, -1, -1, -1, -1, -1, 31, 29, 26, 26, 29, 31, -1, -1, -1, -1, -1, -1),
    63: (-1, -1, -1, -1, 30, 27, 25, 22, 20, 20, 24, 27, 29, 31, -1, -1, -1, -1),
    64: (-1, -1, 33, 29, 26, 23, 19, 16, 14, 14, 18, 21, 24, 28, 31, 33, -1, -1),
    65: (-1, 33, 28, 25, 21, 18, 15, 12, 8, 8, 12, 15, 18, 21, 25, 28, 33, -1),
    66: (35, 30, 25, 20, 16, 12, 10, 8, 5, 5, 8, 10, 12, 16, 20, 25, 30, 35),
    67: (32, 27, 22, 17, 13, 10, 8, 6, 4, 4, 6, 8, 10, 13, 17, 22, 27, 32),
    68: (29, 24, 19, 15, 10, 8, 6, 4, 3, 3, 4, 6, 8, 10, 15, 19, 24, 29),
}


def mouth_row(x: int, target_mm: float) -> int | None:
    """The row of head_mouth at column x whose height is closest to target_mm (None: no texel there)."""
    best = None
    for r, vals in MOUTH_Y.items():
        i = x - MOUTH_Y_X0
        if 0 <= i < len(vals) and vals[i] >= 0:
            d = abs(vals[i] - target_mm)
            if best is None or d < best[0]:
                best = (d, r)
    return None if best is None else best[1]


def mouth_px(L: "Layer", x: int, target_mm: float, c, dy: int = 0):
    r = mouth_row(x, target_mm)
    if r is not None:
        L.px(x, r + dy, c)


def draw_eye(L: Layer, side: str, kind: str = "open", shift=(0, 0)):
    x0, x1 = EYE_L_X if side == "L" else EYE_R_X
    outer = x0 if side == "L" else x1
    inner = x1 if side == "L" else x0
    y = EYE_Y + shift[1]
    xs = list(range(x0, x1 + 1))
    cx = (x0 + x1) // 2 + shift[0]
    if kind == "open":                                      # lash line, 2 rows of eyeball
        L.hline(y - 1, x0, x1, LASH)
        for yy in (y, y + 1):
            for x in xs:
                L.px(x, yy, EYE_WHITE)
            L.hline(yy, cx - 1, cx + 1, IRIS)
        L.vline(cx, y, y + 1, PUPIL)
    elif kind == "half":                                    # heavy lids, tired
        L.hline(y - 1, x0, x1, LASH)
        L.hline(y, x0, x1, (160, 128, 116))
        L.hline(y + 1, x0, x1, EYE_WHITE)
        L.hline(y + 1, cx - 1, cx + 1, IRIS)
        L.px(cx, y + 1, PUPIL)
    elif kind == "narrow":                                  # stern, narrowed
        L.hline(y - 1, x0, x1, LASH)
        L.hline(y, x0, x1, LASH)
        L.hline(y + 1, x0, x1, EYE_WHITE)
        L.hline(y + 1, cx - 1, cx + 1, IRIS)
        L.px(cx, y + 1, PUPIL)
    elif kind == "happy":                                   # eyes that curve upwards when smiling
        L.hline(y, x0 + 1, x1 - 1, LASH)
        L.px(outer, y + 1, LASH)
        L.px(inner, y + 1, LASH)
        L.hline(y + 1, x0 + 1, x1 - 1, EYE_WHITE)
        L.hline(y + 1, cx - 1, cx + 1, IRIS)
        L.px(cx, y + 1, PUPIL)
    elif kind == "hollow":                                  # a dark socket with a pin-prick of light
        dark, mid = (24, 14, 20), (58, 38, 46)
        L.rect(x0, y - 1, x1, y + 2, dark)
        L.hline(y - 2, x0 + 1, x1 - 1, dark)
        L.hline(y + 3, x0 + 1, x1 - 1, mid)
        L.px(cx + shift[0], y + 1, (214, 214, 222))
    return L


def draw_brows(L: Layer, kind: str = "neutral"):
    ys = EYE_Y - 4
    for side in ("L", "R"):
        x0, x1 = EYE_L_X if side == "L" else EYE_R_X
        outer = x0 if side == "L" else x1
        inner = x1 if side == "L" else x0
        step = 1 if inner > outer else -1
        n = x1 - x0 + 1
        if kind == "neutral":
            L.hline(ys, x0, x1, BROW)
            L.px(outer, ys + 1, BROW)
        elif kind == "raised":
            L.hline(ys - 1, x0, x1, BROW)
            L.px(outer, ys, BROW)
        elif kind == "stern":                               # inner end low, outer end high
            for i in range(n):
                x = outer + step * i
                yy = ys - 1 + (i * 2) // (n - 1)
                L.px(x, yy, BROW)
                L.px(x, yy + 1, BROW)
        elif kind == "tired":
            L.hline(ys + 1, x0, x1, BROW)
            L.px(outer, ys + 2, BROW)
            L.px(inner, ys, BROW)
    return L


def draw_nose(L: Layer):
    L.pts([(217, 51), (219, 51)], NOSE_SH)                  # nostrils
    L.pts([(216, 50), (220, 50)], (150, 100, 86))


def draw_mouth(L: Layer, kind: str = "neutral"):
    """Mouth lines are kept narrow (6..8 columns): the chin shell's rows are chevrons, a wider line zig-zags."""
    if kind in ("neutral", "tired"):
        droop = 0.0 if kind == "neutral" else -0.02
        for x in range(215, 221):
            X = (x - 217.5) * 4.8
            mouth_px(L, x, 21 + droop * X * X, LIP_LINE)
        for x in (216, 217, 218, 219):
            mouth_px(L, x, 21, LIP, 1)
    elif kind == "smile":
        for x in range(214, 222):
            X = (x - 217.5) * 4.8
            t = 20 + 0.012 * X * X
            mouth_px(L, x, t, LIP_LINE)
            if abs(x - 217.5) <= 2.5:
                mouth_px(L, x, t, TEETH, 1)
            if abs(x - 217.5) <= 1.5:
                mouth_px(L, x, t, LIP, 2)
    elif kind == "stern":
        for x in range(215, 221):
            X = (x - 217.5) * 4.8
            mouth_px(L, x, 21 - 0.014 * X * X, LIP_LINE)
        for x in (217, 218):
            mouth_px(L, x, 21, (168, 104, 104), 1)
    elif kind == "thin":
        for x in range(214, 222):
            mouth_px(L, x, 21, (36, 20, 24))
    return L


def face_base() -> Layer:
    return Layer(face_allowed())


@register(FACES, "neutral")
def face_neutral():
    L = face_base()
    draw_brows(L, "neutral")
    draw_eye(L, "L")
    draw_eye(L, "R")
    draw_nose(L)
    draw_mouth(L, "neutral")
    return L


@register(FACES, "tired")
def face_tired():
    L = face_base()
    draw_brows(L, "tired")
    draw_eye(L, "L", "half")
    draw_eye(L, "R", "half")
    # dark circles + bags
    for x0, x1 in ((209, 215), (221, 227)):
        L.dither(box(x0, EYE_Y + 2, x1, EYE_Y + 2), PLUM, 0)
        L.hline(EYE_Y + 2, x0 + 1, x1 - 1, PLUM)
        L.dither(box(x0 + 1, EYE_Y + 3, x1 - 1, EYE_Y + 3), (118, 84, 100), 1)
    draw_nose(L)
    draw_mouth(L, "tired")
    return L


@register(FACES, "smile")
def face_smile():
    L = face_base()
    draw_brows(L, "raised")
    draw_eye(L, "L", "happy")
    draw_eye(L, "R", "happy")
    draw_nose(L)
    draw_mouth(L, "smile")
    return L


@register(FACES, "stern")
def face_stern():
    L = face_base()
    draw_brows(L, "stern")
    draw_eye(L, "L", "narrow")
    draw_eye(L, "R", "narrow")
    draw_nose(L)
    draw_mouth(L, "stern")
    return L


@register(FACES, "hollow")
def face_hollow():
    L = face_base()
    draw_eye(L, "L", "hollow", (1, 0))
    draw_eye(L, "R", "hollow", (-1, 0))
    draw_brows(L, "none")
    # hollow cheeks
    for x0, x1 in ((210, 214), (222, 226)):
        L.rect(x0 + 1, 49, x1 - 1, 50, (84, 54, 58))
    L.pts([(216, 51), (220, 51), (217, 50), (219, 50)], (70, 40, 40))
    draw_mouth(L, "thin")
    return L


@register(FACES, "stubble")
def face_stubble():
    L = face_neutral()
    rng = rng_for(47)
    dots = (98, 86, 80)
    m_face = region("head_face") & (YY >= 48)
    m_face &= ~box(215, 45, 221, 53)
    ys, xs = np.nonzero(m_face)
    for i in range(len(xs)):
        if rng.random() < 0.24 and (abs(xs[i] - 218) >= 4 or ys[i] >= 53):
            L.px(int(xs[i]), int(ys[i]), dots)
    ys, xs = np.nonzero(region("head_mouth"))
    for i in range(len(xs)):
        if rng.random() < 0.26 and not (abs(xs[i] - 217.5) <= 4 and 62 <= ys[i] <= 65):
            L.px(int(xs[i]), int(ys[i]), dots)
    return L


# ======================================================================================================= HAIR
# Light grey strands (tinted by the hair colour). The hair layer covers head_top, head_back, head_side_L/R and (as a hairline)
# the top rows of head_face. Atlas facts: head_top row 2 is the FRONT (it continues the forehead: head_face row 32), row 23 the
# back, which continues into head_back row 2 (crown) .. row 29 (nape). The side strips: u = distance from their front edge
# (side_L: x - 232, side_R: 204 - x); rows 32 (crown) .. 58; the ear notch is at rows 42..47, u >= 10.

HAIR_LEVELS = (240, 228, 214, 198, 178)
HAIR_PROBS = (0.34, 0.30, 0.22, 0.10, 0.04)
H_PART = 150


def strand_field(seed: int, slant: float = 0.0, chunk: int = 2, run=(3, 9)) -> np.ndarray:
    """A 256x256 field of grey values: vertical strands (optionally slanted: x shifts by slant per row)."""
    rng = rng_for(seed)
    base = np.zeros((SIZE, SIZE), int)
    for x in range(SIZE):
        y = 0
        while y < SIZE:
            n = int(rng.integers(run[0], run[1] + 1))
            base[y:y + n, x] = rng.choice(len(HAIR_LEVELS), p=HAIR_PROBS)
            y += n
    # strands are 'chunk' columns wide: take the value of the chunk's first column, sometimes 1 level different
    out = np.zeros_like(base)
    for y in range(SIZE):
        for x in range(SIZE):
            sx = int(round(x + slant * y))
            v = base[y, (sx // chunk * chunk) % SIZE]
            if (sx % chunk) and rng.random() < 0.25:
                v = min(len(HAIR_LEVELS) - 1, v + 1)
            out[y, x] = v
    return np.array(HAIR_LEVELS)[out]


def side_u(m_side_l: bool, x: int) -> int:
    return x - 232 if m_side_l else 204 - x


def hair_layer() -> Layer:
    return Layer(region("head_top", "head_back", "head_side_L", "head_side_R", "head_face"))


def cover_columns(cover: np.ndarray, region_mask: np.ndarray, x_range, fn):
    """fn(x) -> (row_min, row_max) (inclusive) hair rows of this column inside region_mask."""
    for x in x_range:
        r = fn(x)
        if r is not None:
            cover[r[0]:r[1] + 1, x] |= region_mask[r[0]:r[1] + 1, x]


def cover_sides(cover: np.ndarray, fn):
    """fn(u) -> list of (row_min, row_max) for both side strips."""
    for is_l, name in ((True, "head_side_L"), (False, "head_side_R")):
        m = region(name)
        for x in range(184, 253):
            if not m[:, x].any():
                continue
            u = side_u(is_l, x)
            for r in fn(u) or ():
                cover[r[0]:r[1] + 1, x] |= m[r[0]:r[1] + 1, x]


def hair_finish(L: Layer, cover: np.ndarray, field: np.ndarray, edge_dark: bool = True) -> Layer:
    L.where(cover, lambda x, y: int(field[y, x]))
    if edge_dark:        # a slightly darker rim along the lower edge so the hairline reads
        below = np.zeros_like(cover)
        below[:-1] = ~cover[1:]
        rim = cover & below & ~np.roll(cover, -1, 0)
        L.where(rim, lambda x, y: min(int(field[y, x]), HAIR_LEVELS[2]))
    return L


def top_all() -> np.ndarray:
    return region("head_top").copy()


@register(HAIRS, "short")
def hair_short():
    L = hair_layer()
    rng = rng_for(101)
    cover = top_all()
    face, back = region("head_face"), region("head_back")
    cover_columns(cover, back, range(228, 245), lambda x: (2, 22 - (1 if abs(x - 236) > 6 else 0) - int(rng.integers(0, 2))))
    cover_sides(cover, lambda u: [(32, 41)] + ([(42, 45 if u < 6 else 44)] if 3 <= u <= 7 else []) + ([(48, 49)] if u >= 12 else []))
    cover_columns(cover, face, range(207, 230), lambda x: (32, 34 + (1 if 212 <= x <= 224 and x % 3 == 0 else 0)
                                                           + (2 if x <= 209 or x >= 227 else 0)))
    hair_finish(L, cover, strand_field(201))
    # a little crown whorl and a highlight band
    L.where(region("head_top") & (YY >= 9) & (YY <= 10), lambda x, y: 244 if (x + y) % 3 else False)
    return L


@register(HAIRS, "buzz")
def hair_buzz():
    L = hair_layer()
    rng = rng_for(103)
    cover = top_all() & (YY >= 4)
    face, back = region("head_face"), region("head_back")
    cover_columns(cover, back, range(228, 245), lambda x: (2, 20 - (1 if abs(x - 236) > 6 else 0)))
    cover_sides(cover, lambda u: [(32, 40)] + ([(41, 42)] if 3 <= u <= 5 else []) + ([(48, 48)] if u >= 12 else []))
    cover_columns(cover, face, range(207, 230), lambda x: (32, 32 + (1 if x <= 210 or x >= 226 else 0)
                                                           + (2 if x <= 209 or x >= 227 else 0)))
    # buzzed: fine grey speckle, and a ragged 1 px hairline where the skin shines through (dither)
    inner = cover.copy()
    edge = np.zeros_like(cover)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            edge |= np.roll(np.roll(~cover, dy, 0), dx, 1)
    ragged = cover & edge
    keep = cover & ~(ragged & (((XX + YY) % 2) == 0))
    levels = (214, 202, 190, 176, 160)
    noise = rng.choice(len(levels), size=(SIZE, SIZE), p=(0.30, 0.30, 0.22, 0.12, 0.06))
    field = np.array(levels)[noise]
    L.where(keep, lambda x, y: int(field[y, x]))
    return L


@register(HAIRS, "long")
def hair_long():
    L = hair_layer()
    rng = rng_for(107)
    cover = top_all()
    face, back = region("head_face"), region("head_back")
    cover_columns(cover, back, range(228, 245), lambda x: (2, 29))
    cover_sides(cover, lambda u: [(32, 41)] + ([(42, 58)] if u >= 3 else []) + ([(42, 47)] if u < 3 else []))
    # centre part with curtains: the hairline dips lower toward the sides
    cover_columns(cover, face, range(207, 230), lambda x: (32, 34 + min(4, abs(x - 217) // 2)))
    field = strand_field(207, slant=0.0, chunk=2, run=(5, 14))
    hair_finish(L, cover, field)
    # the middle part line (head_top x 217|218 and the forehead)
    for xx in (217, 218):
        L.where(region("head_top", "head_face") & (XX == xx) & ((YY <= 16) | ((YY >= 32) & (YY <= 36))), lambda x, y: H_PART if x == 217 else 205)
    return L


@register(HAIRS, "parted")
def hair_parted():
    L = hair_layer()
    rng = rng_for(109)
    cover = top_all()
    face, back = region("head_face"), region("head_back")
    cover_columns(cover, back, range(228, 245), lambda x: (2, 23 - (1 if abs(x - 236) > 6 else 0)))
    cover_sides(cover, lambda u: [(32, 42)] + ([(43, 46)] if 3 <= u <= 6 else []) + ([(48, 50)] if u >= 11 else []))
    part = 213
    # fringe swept to the right (viewer's): short on the part side, long on the other side
    def face_rows(x):
        if x < part:
            return (32, 33 + (2 if x <= 209 else 0))
        return (32, 33 + min(5, (x - part) // 2 + 1) + (1 if x >= 227 else 0))
    cover_columns(cover, face, range(207, 230), face_rows)
    # strands: on the big side they slant away from the part
    f_left = strand_field(211, slant=-0.25)
    f_right = strand_field(213, slant=0.4)
    field = np.where(XX < part, f_left, f_right)
    hair_finish(L, cover, field)
    L.where(region("head_top") & (XX == part) & (YY <= 18), lambda x, y: H_PART)      # the part line
    L.where(region("head_top") & (XX == part + 1) & (YY <= 18), lambda x, y: 246)
    L.where(region("head_face") & (XX == part) & (YY <= 33), lambda x, y: H_PART)
    return L


@register(HAIRS, "receding")
def hair_receding():
    L = hair_layer()
    rng = rng_for(113)
    top = region("head_top")
    cover = np.zeros((SIZE, SIZE), bool)
    # the front of the head is bare; the hairline is thin (dither) for a few rows, full from row 14
    cover |= top & (YY >= 14)
    thin = top & (YY >= 10) & (YY <= 13) & (((XX + YY) % 2) == 0)
    cover |= thin
    # a few stray wisps in the bald part
    for _ in range(7):
        x = int(rng.integers(212, 224))
        y = int(rng.integers(3, 10))
        cover |= box(x, y, x, y) & top
    back, face = region("head_back"), region("head_face")
    cover_columns(cover, back, range(228, 245), lambda x: (2, 23 - (1 if abs(x - 236) > 6 else 0)))
    cover_sides(cover, lambda u: ([(36 if u < 6 else 34, 41)] if u >= 1 else []) + ([(48, 50)] if u >= 11 else []))
    # temple tufts of the M-shaped hairline
    cover_columns(cover, face, range(207, 210), lambda x: (35, 36))
    cover_columns(cover, face, range(227, 230), lambda x: (35, 36))
    hair_finish(L, cover, strand_field(217))
    return L


@register(HAIRS, "messy")
def hair_messy():
    L = hair_layer()
    rng = rng_for(127)
    cover = top_all()
    face, back = region("head_face"), region("head_back")
    cover_columns(cover, back, range(228, 245), lambda x: (2, 23 + int(rng.integers(0, 4))))
    cover_sides(cover, lambda u: [(32, 40 + int(rng.integers(0, 5)))] + ([(48, 49 + int(rng.integers(0, 3)))] if u >= 11 else []))
    cover_columns(cover, face, range(207, 230), lambda x: (32, 33 + int(rng.integers(1, 6))))
    # tufts that stick out: an extra jagged lower fringe on the forehead
    for x in range(208, 229, 3):
        cover_columns(cover, face, [x], lambda xx: (32, 40 + int(rng.integers(0, 2))))
    # strands in all directions: choose the slant per 6-row band
    field = strand_field(221, slant=0.0, chunk=1, run=(2, 6))
    f2 = strand_field(223, slant=0.7, chunk=1, run=(2, 6))
    f3 = strand_field(225, slant=-0.7, chunk=1, run=(2, 6))
    sel = ((XX // 5 + YY // 7) % 3)
    field = np.where(sel == 0, field, np.where(sel == 1, f2, f3))
    # holes: tousled gaps inside the edge rows
    holes = rng.random((SIZE, SIZE)) < 0.08
    near_edge = np.zeros_like(cover)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            near_edge |= np.roll(np.roll(~cover, dy, 0), dx, 1)
    cover &= ~(holes & near_edge)
    hair_finish(L, cover, field, edge_dark=False)
    return L


# ======================================================================================================= SHIRTS
# Light greys again (tinted). Torso panels: front x36..72, back x107..143, sides x2..33 / 75..104; roofs (rows 8..23) hold the
# neckline; sleeves are the upper-arm / forearm tubes (see ROWS). Short sleeves end SLEEVE_SHORT rows below the shoulder.

SLEEVE_SHORT = 15


def shirt_layer(long: bool) -> Layer:
    L = Layer(zone("shirt_long" if long else "shirt_short"))
    L.fill(L.allowed, CW)
    return L


def sleeve_tubes(side: str):
    return island(f"upperarm_tube_{side}"), island(f"forearm_tube_{side}")


def cut_short_sleeves(L: Layer, length: int = SLEEVE_SHORT):
    """Bare arm below the sleeve hem; draws the hem (stitch line + folded band)."""
    for side in ("R", "L"):
        u0, u1 = ROWS[f"upperarm_{side}"]
        hem = u0 + length
        tube, _ = sleeve_tubes(side)
        L.paint(tube & (YY > hem), None)
        L.paint(island(f"upperarm_cap_elbow_{side}"), None)
        L.paint(tube & (YY == hem - 1), C2)
        L.paint(tube & (YY == hem), C1)


def torso_masks():
    return (region("torso_front"), region("torso_back"), region("torso_side_R"), region("torso_side_L"))


def body_rows(L: Layer, y0: int, y1: int):
    return region("torso_front", "torso_back", "torso_side_R", "torso_side_L") & (YY >= y0) & (YY <= y1)


def hem_torso(L: Layer, rows: int = 3, style: str = "plain"):
    ring = body_rows(L, 70 - rows + 1, 70)
    L.paint(ring, C1)
    L.paint(body_rows(L, 70 - rows, 70 - rows), C2)
    if style == "rib":
        L.paint(body_rows(L, 66, 70) & (XX % 2 == 0), C2)
        L.paint(body_rows(L, 66, 70) & (XX % 2 == 1), CW)
        L.paint(body_rows(L, 65, 65), C3)


def side_seams(L: Layer, y0=44, y1=67, c=C1):
    for x in (18, 89):
        L.vline(x, y0, y1, c)


def crew_neck(L: Layer, rx=5.5, ry=6.0, rib=2.2, back_ry=4.2, rib_col=C2, ribbed=False):
    """Round neckline on the two roofs: transparent hole, ribbed collar ring around it."""
    for cx, ryy, roof in ((54, ry, region("torso_shoulders") & (XX < 100)), (125, back_ry, region("torso_shoulders") & (XX > 100))):
        yy = (YY - 8.0) / (ryy + rib)
        xx = (XX - cx) / (rx + rib)
        ring = roof & (xx * xx + yy * yy < 1.0)
        yy2 = (YY - 8.0) / ryy
        xx2 = (XX - cx) / rx
        hole = roof & (xx2 * xx2 + yy2 * yy2 < 1.0)
        L.paint(ring, rib_col)
        if ribbed:
            L.paint(ring & ((XX + YY) % 2 == 1), CW)
        L.paint(hole, None)
        # a lighter inner edge so the rim reads
        yy3 = (YY - 8.0) / (ryy + 1.0)
        xx3 = (XX - cx) / (rx + 1.0)
        L.paint(roof & ~hole & (xx3 * xx3 + yy3 * yy3 < 1.0), C1 if not ribbed else C2)


@register(SHIRTS, "tshirt")
def shirt_tshirt():
    L = shirt_layer(False)
    cut_short_sleeves(L)
    hem_torso(L)
    side_seams(L)
    crew_neck(L)
    return L


@register(SHIRTS, "tshirt_striped")
def shirt_tshirt_striped():
    L = shirt_layer(False)
    stripe = (YY % 6) < 3
    dark = 168
    L.paint((region("torso_front", "torso_back", "torso_side_R", "torso_side_L") & stripe & (YY < 67))
            | (island("upperarm_tube_R") | island("upperarm_tube_L")) & stripe, dark)
    cut_short_sleeves(L)
    hem_torso(L)
    side_seams(L, 44, 64, C2)
    crew_neck(L, rib_col=dark)
    # shoulder yoke: plain, no stripes on the roofs; a plain chest band is not needed
    return L


def collar_flaps(L: Layer, size: str = "polo"):
    """Two collar flaps on the front roof (pointing down along the placket) and the collar stand at the back."""
    if size == "polo":
        left = [(44, 10), (50, 8), (54, 14), (54, 19), (50, 18)]
    else:
        left = [(41, 11), (50, 8), (54, 13), (54, 21), (48, 22)]
    right = [(108 - x, y) for x, y in left]
    for poly in (left, right):
        L.poly(poly, C1)
        L.line(poly + [poly[0]], C3)


@register(SHIRTS, "polo")
def shirt_polo():
    L = shirt_layer(False)
    cut_short_sleeves(L)
    hem_torso(L, 3)
    side_seams(L)
    crew_neck(L, rx=5.5, ry=5.0, rib=2.0, back_ry=3.8, rib_col=C2)
    collar_flaps(L, "polo")
    # placket with two buttons (down the roof and the front panel)
    L.paint(box(53, 14, 55, 22) | box(53, 26, 55, 38), C1)
    L.vline(52, 14, 22, C3), L.vline(56, 14, 22, C3), L.vline(52, 26, 38, C3), L.vline(56, 26, 38, C3)
    L.hline(39, 52, 56, C3)
    L.pts([(54, 29), (54, 35)], C4)
    # sleeve rib band
    for side in ("R", "L"):
        u0, _ = ROWS[f"upperarm_{side}"]
        tube, _ = sleeve_tubes(side)
        L.paint(tube & (YY == u0 + SLEEVE_SHORT - 2) & ((XX % 2) == 0), C3)
    return L


@register(SHIRTS, "workshirt")
def shirt_workshirt():
    L = shirt_layer(True)
    hem_torso(L, 4)
    side_seams(L, 40, 65, C2)
    crew_neck(L, rx=5.0, ry=4.5, rib=1.6, back_ry=3.4, rib_col=C2)
    collar_flaps(L, "work")
    # button placket down the middle, buttons every 6 rows
    L.paint(box(53, 20, 55, 23) | box(53, 26, 55, 66), C1)
    for x in (53, 55):
        L.vline(x, 20, 23, C2), L.vline(x, 26, 66, C2)
    for y in range(29, 66, 6):
        L.px(54, y, C4)
    # chest pocket on the wearer's left (viewer's right)
    L.rect(60, 36, 67, 45, C1)
    L.line([(60, 36), (67, 36), (67, 45), (60, 45), (60, 36)], C3)
    L.hline(38, 60, 67, C2), L.hline(39, 60, 67, C3)
    L.rect(63, 39, 64, 39, C4)
    # back yoke seam
    L.hline(35, 112, 138, C2)
    # shoulder seam + cuffs with a button
    for side in ("R", "L"):
        f0, f1 = ROWS[f"forearm_{side}"]
        fa = island(f"forearm_tube_{side}")
        L.paint(fa & (YY >= f1 - 2), C1)
        L.paint(fa & (YY == f1 - 3), C3)
        fac = FACETS[f"forearm_{side}"]["top"]
        L.px((fac[0] + fac[1]) // 2, f1 - 1, C4)
        u0, u1 = ROWS[f"upperarm_{side}"]
        ua = island(f"upperarm_tube_{side}")
        L.paint(ua & (YY == u1), C2)
    return L


@register(SHIRTS, "longsleeve")
def shirt_longsleeve():
    L = shirt_layer(True)
    hem_torso(L, 3)
    side_seams(L)
    crew_neck(L, rx=5.5, ry=6.0, rib=2.2, back_ry=4.2)
    for side in ("R", "L"):
        f0, f1 = ROWS[f"forearm_{side}"]
        fa = island(f"forearm_tube_{side}")
        L.paint(fa & (YY >= f1 - 1), C1)
        L.paint(fa & (YY == f1 - 2), C2)
        u0, u1 = ROWS[f"upperarm_{side}"]
        ua = island(f"upperarm_tube_{side}")
        L.paint(ua & (YY == u0 + 2) & (XX % 2 == 0), C1)      # shoulder seam
    return L


@register(SHIRTS, "tank")
def shirt_tank():
    L = shirt_layer(False)
    for side in ("R", "L"):                                   # no sleeves at all
        L.paint(region(f"upperarm_{side}"), None)
    roof = region("torso_shoulders")
    # straps: only |x - centre| in 6..11 stays on the roofs
    cxs = np.where(XX < 100, FRONT_CX, BACK_CX)
    dx = np.abs(XX - cxs)
    L.paint(roof & ((dx < 5.5) | (dx > 11.5)), None)
    # scooped neckline (front deeper than back) and the armholes
    for cx, depth, panel in ((54, 22.0, region("torso_front")), (125, 11.0, region("torso_back"))):
        e = ((XX - cx) / 8.0) ** 2 + ((YY - 8.0) / depth) ** 2
        L.paint((panel | roof) & (e < 1.0), None)
        L.paint((panel | roof) & (e >= 1.0) & (e < 1.25), C2)
    for cx, panel in ((54, region("torso_front")), (125, region("torso_back"))):
        a = ((np.abs(XX - cx) - 20.0) / 8.0) ** 2 + ((YY - 24.0) / 14.0) ** 2
        L.paint(panel & (a < 1.0), None)
        L.paint(panel & (a >= 1.0) & (a < 1.3) & (np.abs(XX - cx) > 11), C2)
    for sidem in ("torso_side_R", "torso_side_L"):
        L.paint(region(sidem) & (YY < 38), None)
        L.paint(region(sidem) & (YY == 38), C2)
        L.paint(region(sidem) & (YY == 39), C1)
    hem_torso(L)
    side_seams(L, 42, 67)
    return L


@register(SHIRTS, "sweater")
def shirt_sweater():
    L = shirt_layer(True)
    body = region("torso_front", "torso_back", "torso_side_R", "torso_side_L") | island("upperarm_tube_R") | island("upperarm_tube_L") \
        | island("forearm_tube_R") | island("forearm_tube_L")
    # knit: faint diagonal stitches
    L.paint(body & (((XX + YY // 2) % 4) == 0), C1)
    hem_torso(L, 5, "rib")
    side_seams(L, 44, 62)
    crew_neck(L, rx=5.0, ry=5.5, rib=3.0, back_ry=3.8, rib_col=C2, ribbed=True)
    for side in ("R", "L"):
        f0, f1 = ROWS[f"forearm_{side}"]
        fa = island(f"forearm_tube_{side}")
        L.paint(fa & (YY >= f1 - 3), CW)
        L.paint(fa & (YY >= f1 - 3) & (XX % 2 == 0), C2)
        L.paint(fa & (YY == f1 - 4), C3)
        L.paint(island(f"forearm_cap_wrist_{side}"), C2)
    return L


# ======================================================================================================= PANTS
# hips ring: front x44..85 (centre 64.5), L side 86..103, back_L 104..125, back_R 4..25, R side 26..43; rows 73..92.

HIPS = box(2, 73, 127, 92)


def pants_layer(short: bool, base: int = 238) -> Layer:
    L = Layer(zone("pants_short" if short else "pants_long"))
    L.fill(L.allowed, base)
    return L


def leg_parts(side: str):
    th = FACETS[f"thigh_{side}"]
    sh = FACETS[f"shin_{side}"]
    return th, sh, island(f"thigh_tube_{side}"), island(f"shin_tube_{side}")


def cen(f):
    return (f[0] + f[1]) // 2


def belt_loops(L: Layer, xs=(46, 56, 73, 83, 108, 121, 8, 21), col=C3):
    for x in xs:
        L.rect(x, 73, x + 1, 77, col)


def front_pockets(L: Layer, col=C3, dashed=True):
    for pts in ([(46, 76), (48, 81), (52, 85), (56, 86)], [(83, 76), (81, 81), (77, 85), (73, 86)]):
        L.line(pts, col)


def back_pockets(L: Layer, col=C3, flap=False):
    for x0 in (108, 11):
        L.poly([(x0, 78), (x0 + 10, 78), (x0 + 10, 84), (x0 + 5, 87), (x0, 84)], 246 if col != C4 else 232)
        L.line([(x0, 78), (x0 + 10, 78), (x0 + 10, 84), (x0 + 5, 87), (x0, 84), (x0, 78)], col)
        if flap:
            L.hline(80, x0, x0 + 10, col)


def seams_legs(L: Layer, col=C2, inseam=True, rows_thigh=(95, 138), rows_shin=(141, 189)):
    for side in ("R", "L"):
        th, sh, _, _ = leg_parts(side)
        L.vline(cen(th["outer"]), rows_thigh[0], rows_thigh[1], col)
        L.vline(cen(sh["outer"]), rows_shin[0], rows_shin[1], col)
        if inseam:
            L.vline(cen(th["inner"]), rows_thigh[0], rows_thigh[1], col)
            L.vline(cen(sh["inner"]), rows_shin[0], rows_shin[1], col)


def hem_legs(L: Layer, row0=187, row1=189):
    for side in ("R", "L"):
        shin = island(f"shin_tube_{side}")
        L.paint(shin & (YY == row0 - 1), C2)
        L.paint(shin & (YY >= row0) & (YY <= row1), C1)


@register(PANTS, "jeans")
def pants_jeans():
    L = pants_layer(False, 232)
    # light fade on the front of the thighs and the knees, whiskers at the hips
    for side in ("R", "L"):
        th, sh, tm, sm = leg_parts(side)
        L.paint(tm & box(th["front"][0] + 2, 98, th["front"][1] - 2, 122), 244)
        L.paint(tm & box(th["front"][0] + 5, 102, th["front"][1] - 5, 116), 250)
        L.paint(tm & box(th["front"][0], 130, th["front"][1], 138), 244)
        L.paint(sm & box(sh["front"][0] + 2, 141, sh["front"][1] - 2, 152), 244)
        L.paint(sm & box(sh["front"][0] + 5, 143, sh["front"][1] - 5, 149), 250)
        L.paint(sm & box(sh["back"][0], 141, sh["back"][1], 147), 224)       # back of the knee
    for x0, x1 in ((46, 56), (73, 83)):
        for y in (80, 83, 86):
            L.hline(y, x0 + (y % 3), x1 - 2 + (y % 3) % 2, 248)
    # waistband, belt loops, fly, pockets, rivets
    L.rect(2, 73, 127, 75, C1), L.hline(75, 2, 127, C2)
    belt_loops(L)
    front_pockets(L)
    L.vline(64, 77, 87, C2), L.vline(65, 77, 78, C2)
    L.pts([(65, 87), (66, 86), (66, 85)], C2)
    L.pts([(46, 76), (83, 76), (108, 78), (118, 78), (11, 78), (21, 78)], C4)
    back_pockets(L)
    L.px(64, 76, C4)
    seams_legs(L, C2)
    hem_legs(L)
    return L


@register(PANTS, "trousers")
def pants_trousers():
    L = pants_layer(False, 238)
    for side in ("R", "L"):
        th, sh, tm, sm = leg_parts(side)
        cx, cs = cen(th["front"]), cen(sh["front"])
        L.paint(tm & (XX == cx), 252)
        L.paint(tm & (XX == cx + 1), C1)
        L.paint(sm & (XX == cs), 252)
        L.paint(sm & (XX == cs + 1), C1)
        L.paint(sm & box(sh["back"][0], 141, sh["back"][1], 145), C1)
    # belt: a dark band with a buckle, belt loops, pleats, slanted pockets, welt pockets
    L.rect(2, 73, 127, 74, C4)
    L.hline(75, 2, 127, C2)
    L.rect(62, 73, 67, 75, 252)
    L.rect(64, 74, 65, 74, C3)
    belt_loops(L, (46, 52, 77, 83, 108, 121, 8, 21), C3)
    L.vline(57, 77, 86, C1), L.vline(72, 77, 86, C1)
    for pts in ([(47, 76), (51, 82)], [(82, 76), (78, 82)]):
        L.line(pts, C3)
    for x0 in (108, 11):
        L.hline(79, x0, x0 + 8, C3)
        L.hline(80, x0, x0 + 8, C1)
        L.px(x0 + 9, 79, C4)
    seams_legs(L, C1, inseam=True)
    hem_legs(L, 187, 189)
    return L


@register(PANTS, "workpants")
def pants_workpants():
    L = pants_layer(False, 226)
    L.rect(2, 73, 127, 76, C2)
    L.hline(77, 2, 127, C3)
    belt_loops(L, (44, 50, 79, 85, 106, 123, 6, 23), C3)
    L.rect(63, 74, 66, 76, C1)
    L.px(64, 75, C4)
    front_pockets(L, C3)
    back_pockets(L, C3, flap=True)
    L.pts([(46, 77), (83, 77)], C4)
    for side in ("R", "L"):
        th, sh, tm, sm = leg_parts(side)
        # cargo pocket on the outer thigh (flap + box + button), stitched
        a, b = th["outer"][0] + 3, th["outer"][1] - 3
        L.paint(tm & box(a, 108, b, 126), 218)
        L.line([(a, 108), (b, 108), (b, 126), (a, 126), (a, 108)], C4)
        L.paint(tm & box(a, 109, b, 113), 208)
        L.hline(113, a, b, C4)
        L.paint(tm & box(a + 1, 115, b - 1, 125) & (((XX + YY) % 4) == 0), C2)
        L.px((a + b) // 2, 114, 252)
        # knee patches over the thigh end and the shin top (front facets)
        fa, fb = th["front"][0] + 1, th["front"][1] - 1
        L.paint(tm & box(fa, 129, fb, 138), 200)
        L.paint(sm & box(sh["front"][0] + 1, 141, sh["front"][1] - 1, 152), 200)
        L.line([(fa, 129), (fb, 129)], C4)
        L.line([(sh["front"][0] + 1, 152), (sh["front"][1] - 1, 152)], C4)
        L.paint(tm & box(fa, 130, fb, 138) & (XX % 3 == 0), C3)
        L.paint(sm & box(sh["front"][0] + 1, 141, sh["front"][1] - 1, 151) & (XX % 3 == 0), C3)
        # reflective band at the ankle
        L.paint(sm & (YY >= 175) & (YY <= 179), 252)
        L.paint(sm & ((YY == 174) | (YY == 180)), C3)
        # outer seam, inner seam
        L.vline(cen(th["inner"]), 95, 138, C2)
        L.vline(cen(sh["inner"]), 141, 189, C2)
        L.vline(cen(sh["outer"]), 153, 189, C2)
    hem_legs(L, 186, 189)
    return L


@register(PANTS, "shorts")
def pants_shorts():
    L = pants_layer(True, 236)
    END = 126
    for side in ("R", "L"):
        th, _, tm, _ = leg_parts(side)
        L.paint(tm & (YY > END), None)
        L.paint(island(f"thigh_cap_knee_{side}"), None)
        L.paint(tm & (YY == END - 2), C2)
        L.paint(tm & (YY >= END - 1) & (YY <= END), C1)
        L.vline(cen(th["outer"]), 95, END - 3, C2)
        L.paint(tm & box(th["front"][0], 100, th["front"][1], 112) & (((XX + YY) % 4) == 0), 246)
        L.vline(cen(th["inner"]), 95, END - 3, C1)
        a, b = th["outer"][0] + 4, th["outer"][1] - 4         # a small side pocket
        L.line([(a, 100), (b, 100), (b, 110)], C3)
    L.rect(2, 73, 127, 75, C1), L.hline(75, 2, 127, C2)
    belt_loops(L)
    front_pockets(L)
    L.vline(64, 77, 86, C2)
    back_pockets(L, C3)
    L.px(64, 76, C4)
    return L


@register(PANTS, "sweatpants")
def pants_sweatpants():
    L = pants_layer(False, 240)
    # waistband (ribbed) and drawstring
    L.rect(2, 73, 127, 77, CW)
    L.paint(HIPS & (YY >= 73) & (YY <= 76) & (XX % 2 == 0), C1)
    L.hline(77, 2, 127, C2)
    for x in (62, 67):
        L.vline(x, 76, 86, C3)
        L.vline(x + 1, 76, 85, 252)
        L.pts([(x, 87), (x + 1, 87)], C2)
    L.pts([(62, 75), (67, 75)], C4)
    for pts in ([(46, 79), (48, 83), (52, 87)], [(83, 79), (81, 83), (77, 87)]):
        L.line(pts, C2)
    seams_legs(L, C1, inseam=True)
    for side in ("R", "L"):
        th, sh, tm, sm = leg_parts(side)
        L.paint(tm & box(th["front"][0], 125, th["front"][1], 136), 232)     # baggy knee
        L.paint(sm & box(sh["front"][0], 141, sh["front"][1], 146), 232)
        # ribbed ankle cuffs
        L.paint(sm & (YY >= 183), CW)
        L.paint(sm & (YY >= 183) & (XX % 2 == 0), C2)
        L.paint(sm & (YY == 182), C3)
    return L


# ======================================================================================================= SHOES
# foot islands (R): foot_upper x2..18 (rows: 192 toe tip, ~198 toe top, 222..232 the ankle opening, 245 heel), foot_sole x21..37
# (row 192 = toe, 228 = heel), foot_out x40..76 rows 192..205 (x76 toe, x40 heel), foot_in x40..75 rows 208..221 (x40 toe).
# Left foot: upper x93..109, sole x112..128, out x131..167 (x131 toe), in x131..166 (x131 heel).

FEET = {
    "R": dict(upper=(2, 18), sole=(21, 37), out=(40, 76), inn=(40, 75), out_toe=+1, in_toe=-1, out_x0=40, in_x0=40),
    "L": dict(upper=(93, 109), sole=(112, 128), out=(131, 167), inn=(131, 166), out_toe=-1, in_toe=+1, out_x0=131, in_x0=131),
}
UP_Z_ROWS = [192, 197, 202, 207, 212, 217, 222, 227, 232, 237, 242]
UP_Z_CM = [25, 23, 18, 14, 10, 7, 3, -1, -5, -6, -7]


def upper_row_for_z(z_cm: float) -> float:
    return float(np.interp(-z_cm, [-v for v in UP_Z_CM], UP_Z_ROWS))


def strip_x(side: str, kind: str, z_cm: float) -> int:
    """x on the outer / inner side strip of the foot of `side` at foot-length position z (cm, toe = 25, heel = -7)."""
    f = FEET[side]
    if side == "R":
        return int(round(40 + ((z_cm + 7) * 36 / 32 if kind == "out" else (25 - z_cm) * 35 / 32)))
    return int(round(131 + ((25 - z_cm) * 36 / 32 if kind == "out" else (z_cm + 7) * 35 / 32)))


def foot_masks(side: str):
    f = FEET[side]
    up = region(f"foot_{side}") & box(f["upper"][0] - 1, 192, f["upper"][1] + 1, 245)
    sole = region(f"foot_{side}") & box(f["sole"][0], 192, f["sole"][1], 228)
    out = region(f"foot_{side}") & box(f["out"][0], 192, f["out"][1], 205)
    inn = region(f"foot_{side}") & box(f["inn"][0], 208, f["inn"][1], 221)
    return up, sole, out, inn


def toe_dist(side: str, kind: str, x: np.ndarray) -> np.ndarray:
    """Texel distance from the toe along a side strip."""
    f = FEET[side]
    if kind == "out":
        return (f["out"][1] - x) if f["out_toe"] > 0 else (x - f["out"][0])
    return (f["inn"][1] - x) if f["in_toe"] > 0 else (x - f["inn"][0])


def strip_rows(kind: str):
    return (192, 205) if kind == "out" else (208, 221)


def shoes_layer() -> Layer:
    return Layer(zone("shoes"))


def collar_ring(L: Layer, side: str, col=C3, lid=C4):
    up, _, out, inn = foot_masks(side)
    L.paint(up & (YY >= 222) & (YY <= 232), lid)
    L.paint(up & ((YY == 221) | (YY == 233)), col)
    for kind, m in (("out", out), ("in", inn)):
        r0, _ = strip_rows(kind)
        L.paint(m & (YY == r0), col)


@register(SHOES, "sneakers")
def shoes_sneakers():
    L = shoes_layer()
    L.fill(L.allowed, 238)
    for side in ("R", "L"):
        up, sole, out, inn = foot_masks(side)
        f = FEET[side]
        # outsole: light with tread bars
        L.paint(sole, 250)
        L.paint(sole & (YY % 3 == 0), C3)
        L.paint(sole & ((XX == f["sole"][0]) | (XX == f["sole"][1])), C2)
        for kind, m in (("out", out), ("in", inn)):
            r0, r1 = strip_rows(kind)
            xs = XX
            td = toe_dist(side, kind, xs)
            L.paint(m & (YY >= r1 - 2), 252)                 # white midsole band
            L.paint(m & (YY == r1), C3)                       # outsole edge line
            L.paint(m & (YY == r1 - 3), C2)
            L.paint(m & (td <= 9) & (YY < r1 - 3), C1)        # toe cap
            L.paint(m & (td == 10) & (YY < r1 - 3), C2)
            # side stripe (a plain diagonal band, no logo)
            L.paint(m & (YY >= r0 + 3) & (YY <= r1 - 5) & (td >= 14) & (td <= 28)
                    & ((td - 14) // 2 + (YY - r0 - 3)) % 7 < 2, C3)
            L.paint(m & (YY == r0 + 1) & (td >= 22), C2)       # padded collar line at the heel
        # upper: toe cap line, laces, tongue, heel tab
        cx = (f["upper"][0] + f["upper"][1]) // 2
        L.paint(up & (YY >= 192) & (YY <= 196), C1)
        L.paint(up & (YY == 197), C2)
        lace = up & (YY >= 203) & (YY <= 221) & (np.abs(XX - cx) <= 3)
        L.paint(lace, C2)
        L.paint(lace & (YY % 3 == 0), 252)
        L.paint(lace & (np.abs(XX - cx) == 3) & (YY % 3 != 0), C4)
        L.paint(up & (YY >= 236) & (YY <= 244) & (np.abs(XX - cx) <= 3), C1)
        L.paint(up & (YY >= 236) & (YY <= 244) & (np.abs(XX - cx) == 3), C3)
        collar_ring(L, side)
    return L


@register(SHOES, "boots")
def shoes_boots():
    L = shoes_layer()
    L.fill(L.allowed, 226)
    for side in ("R", "L"):
        up, sole, out, inn = foot_masks(side)
        f = FEET[side]
        L.paint(sole, 150)
        L.paint(sole & (((YY // 2) + (XX // 3)) % 2 == 0), 118)        # lug pattern
        for kind, m in (("out", out), ("in", inn)):
            r0, r1 = strip_rows(kind)
            td = toe_dist(side, kind, XX)
            L.paint(m & (YY >= r1 - 3), 140)                   # thick sole
            L.paint(m & (YY >= r1 - 3) & ((XX // 3) % 2 == 0) & (YY == r1), 104)
            L.paint(m & (YY == r1 - 4), C3)                    # welt
            L.paint(m & (YY == r1 - 5) & (XX % 3 != 0), C2)    # stitching
            L.paint(m & (td >= 28) & (YY >= r1 - 8) & (YY < r1 - 3), 206)     # heel counter
            L.paint(m & (YY >= r0) & (YY <= r0 + 2), 244)      # folded collar
            L.paint(m & (YY == r0 + 3), C3)
            L.paint(m & (td <= 11) & (YY < r1 - 5), 214)       # toe cap
            L.paint(m & (td == 12) & (YY < r1 - 5), C3)
        cx = (f["upper"][0] + f["upper"][1]) // 2
        L.paint(up & (YY <= 198), 214)
        L.paint(up & (YY == 199), C3)
        L.paint(up & (YY == 200) & (XX % 2 == 0), C2)
        lace = up & (YY >= 203) & (YY <= 224) & (np.abs(XX - cx) <= 3)
        L.paint(lace, 208)
        L.paint(lace & (YY % 3 == 0), 248)
        L.paint(up & (YY >= 203) & (YY <= 224) & (np.abs(XX - cx) == 4) & (YY % 3 == 1), C5)      # eyelets / hooks
        L.paint(up & (YY >= 236) & (YY <= 242) & (np.abs(XX - cx) <= 1), C3)       # pull tab
        L.paint(up & (YY >= 241), 206)
        collar_ring(L, side, C3, C4)
    return L


@register(SHOES, "dress_shoes")
def shoes_dress():
    L = shoes_layer()
    L.fill(L.allowed, 228)
    for side in ("R", "L"):
        up, sole, out, inn = foot_masks(side)
        f = FEET[side]
        L.paint(sole, 140)
        L.paint(sole & ((XX == f["sole"][0]) | (XX == f["sole"][1])), C5)
        for kind, m in (("out", out), ("in", inn)):
            r0, r1 = strip_rows(kind)
            td = toe_dist(side, kind, XX)
            L.paint(m & (YY >= r1 - 1), 120)                    # thin dark sole
            L.paint(m & (YY == r1 - 2), 190)
            L.paint(m & (td >= 28) & (YY >= r1 - 5) & (YY < r1 - 1), 140)         # stacked heel
            L.paint(m & (YY == r0) | (m & (YY == r0 + 1) & (XX % 2 == 0)), C3)     # dark collar
            L.paint(m & (td >= 5) & (td <= 8) & (YY >= r1 - 8) & (YY <= r1 - 7), 255)      # shine
            L.paint(m & (td == 3) & (YY == r1 - 5), 252)
        cx = (f["upper"][0] + f["upper"][1]) // 2
        L.paint(up & (YY == 199), C3)
        L.paint(up & (YY == 200) & (XX % 2 == 0), C3)             # brogue holes
        L.paint(up & (YY >= 192) & (YY <= 198) & (np.abs(XX - cx) <= 4) & (XX % 2 == 1) & (YY % 2 == 0) & (YY > 193), 252)
        L.pts([(cx - 2, 194), (cx - 1, 194), (cx - 2, 195)], 255)
        for y in (206, 210, 214):
            L.paint(up & (YY == y) & (np.abs(XX - cx) <= 2), C3)
            L.paint(up & (YY == y + 1) & (np.abs(XX - cx) <= 2), 252)
        L.paint(up & (YY >= 203) & (YY <= 216) & (np.abs(XX - cx) <= 3) & (np.abs(XX - cx) >= 3), C1)
        L.paint(up & (YY >= 240), 214)
        collar_ring(L, side, C3, C5)
    return L


@register(SHOES, "sandals")
def shoes_sandals():
    L = shoes_layer()
    for side in ("R", "L"):
        up, sole, out, inn = foot_masks(side)
        f = FEET[side]
        L.paint(sole, 236)
        L.paint(sole & ((XX == f["sole"][0]) | (XX == f["sole"][1]) | (YY == 192) | (YY == 228)), C3)
        L.paint(sole & ((XX + YY) % 7 == 0), 224)
        # a thick footbed edge on the side strips
        for kind, m in (("out", out), ("in", inn)):
            r0, r1 = strip_rows(kind)
            L.paint(m & (YY >= r1 - 1), 224)
            L.paint(m & (YY == r1), C3)
        # straps across the foot (upper rows) and down the sides (matching x positions)
        for a, b in ((203, 207), (214, 217)):
            L.paint(up & (YY >= a) & (YY <= b), 244)
            L.paint(up & ((YY == a) | (YY == b)), C3)
            za, zb = (UP_Z_CM_AT(a), UP_Z_CM_AT(b))
            for kind, m in (("out", out), ("in", inn)):
                r0, r1 = strip_rows(kind)
                x0, x1 = sorted((strip_x(side, kind, za), strip_x(side, kind, zb)))
                L.paint(m & (XX >= x0) & (XX <= x1) & (YY < r1 - 1), 244)
                L.paint(m & ((XX == x0) | (XX == x1)) & (YY < r1 - 1), C3)
        cx = (f["upper"][0] + f["upper"][1]) // 2
        L.paint(up & (YY >= 204) & (YY <= 206) & (np.abs(XX - cx) <= 1) & (np.abs(XX - cx) >= 0) & (XX == cx), 252)     # buckle
        # heel strap
        L.paint(up & (YY >= 236) & (YY <= 239), 244)
        L.paint(up & ((YY == 236) | (YY == 239)), C3)
        z = UP_Z_CM_AT(237.5)
        for kind, m in (("out", out), ("in", inn)):
            r0, r1 = strip_rows(kind)
            x0, x1 = sorted((strip_x(side, kind, z - 1.2), strip_x(side, kind, z + 1.2)))
            L.paint(m & (XX >= x0) & (XX <= x1) & (YY < r1 - 1), 244)
            L.paint(m & ((XX == x0) | (XX == x1)) & (YY < r1 - 1), C3)
    return L


def UP_Z_CM_AT(row: float) -> float:
    return float(np.interp(row, UP_Z_ROWS, UP_Z_CM))


# ======================================================================================================= main

def build(table, layer_dir, finisher):
    for name, fn in table.items():
        save(layer_dir, name, finisher(fn()))


LAYER_TABLES = {
    "skin": (SKINS, finish_opaque),
    "face": (FACES, finish),
    "hair": (HAIRS, finish),
    "shirt": (SHIRTS, finish),
    "pants": (PANTS, finish),
    "shoes": (SHOES, finish),
}


def main(argv):
    wanted = [a for a in argv if a in LAYER_TABLES] or list(LAYER_TABLES)
    for layer in wanted:
        table, fin = LAYER_TABLES[layer]
        print(layer)
        for name, fn in table.items():
            save(layer, name, fin(fn()))


if __name__ == "__main__":
    main(sys.argv[1:])
