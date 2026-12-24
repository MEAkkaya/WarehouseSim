#!/usr/bin/env python3
"""The old farmer's layer textures (the man asleep in the hammock): drawn from the reference drawing in
RAW/phantoss-refs/assets/ref/farmer.png (weathered tanned face, grey-white beard and heavy brows, open-collared brown work
shirt with the sleeves rolled up, dark bib overalls with straps, a belt, dark trousers).

    python tools/make_farmer_textures.py

It writes four PNGs in the same 256x256 atlas format as the rest (see tools/make_character_textures.py and docs/CHARACTERS.md):
    face/npc_farmer.png     (real colours)   shirt/npc_farmer_overalls.png   (light, tinted)
    hair/npc_farmer.png     (light, tinted)  pants/npc_farmer_trousers.png   (light, tinted)
The "npc_" prefix keeps them out of the creator and out of the random looks (CharacterLibrary only offers the others). The
farmer's look (tints, skin, shoes, hat) is made in `scripts/npc/farmer.gd`.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_character_textures as M  # noqa: E402
from make_character_textures import (  # noqa: E402
    XX, YY, Layer, box, region, island, zone, rng_for, finish, save, ROWS, FACETS,
    EYE_L_X, EYE_R_X, EYE_Y, BROW, LASH, EYE_WHITE, PUPIL, LIP_LINE, NOSE_SH, mouth_px, C1, C2, C3, C4, C5,
)

# ---- face (real colours) ----------------------------------------------------------------------------------------------
WRINKLE = (126, 84, 62)          # creases in tanned skin
WRINKLE_DEEP = (96, 62, 48)
BEARD_LIGHT = (222, 218, 208)    # a grey-white beard, salt and pepper
BEARD_MID = (178, 172, 162)
BEARD_DARK = (110, 96, 84)
BROW_GREY = (156, 150, 140)
BROW_DARK = (96, 84, 72)
HAZEL = (112, 82, 52)


def face_farmer() -> Layer:
    L = Layer(zone("face"))
    rng = rng_for(2024)
    face = region("head_face")
    mouth = region("head_mouth")

    # the forehead: three long creases (broken, as in the drawing)
    for y, x0, x1 in ((34, 210, 226), (36, 211, 225)):
        for x in range(x0, x1 + 1):
            if (x + y) % 5 != 0:
                L.px(x, y, WRINKLE)
    L.pts([(216, 35), (217, 35), (219, 35), (220, 35)], WRINKLE_DEEP)

    # heavy grey brows that draw together over a squint
    for side in ("L", "R"):
        x0, x1 = EYE_L_X if side == "L" else EYE_R_X
        outer = x0 if side == "L" else x1
        inner = x1 if side == "L" else x0
        step = 1 if inner > outer else -1
        for i in range(x1 - x0 + 1):
            x = outer + step * i
            y = EYE_Y - 4 + (i * 2) // 4          # slopes down to the nose
            L.px(x, y, BROW_GREY)
            L.px(x, y + 1, BROW_DARK if i % 2 else BROW_GREY)
        L.px(outer - step, EYE_Y - 4, BROW_GREY)
        L.px(inner, EYE_Y - 3, BROW_DARK)

    # narrowed eyes under heavy lids
    for side in ("L", "R"):
        M.draw_eye(L, side, "narrow")
        x0, x1 = EYE_L_X if side == "L" else EYE_R_X
        cx = (x0 + x1) // 2
        L.hline(EYE_Y + 1, cx - 1, cx + 1, HAZEL)
        L.px(cx, EYE_Y + 1, PUPIL)
        L.hline(EYE_Y - 2, x0, x1, WRINKLE)                       # the fold of the lid
        L.dither(box(x0, EYE_Y + 3, x1, EYE_Y + 3), WRINKLE, 0)   # bags
    # crow's feet
    for pts in ([(209, 42), (208, 41)], [(209, 44), (208, 45)], [(209, 43), (208, 43)],
                [(227, 42), (228, 41)], [(227, 44), (228, 45)], [(227, 43), (228, 43)]):
        L.pts(pts, WRINKLE)

    # nose (a long, weathered one) and the folds from it to the mouth
    L.vline(218, 44, 48, WRINKLE)
    L.pts([(217, 49), (219, 49)], NOSE_SH)
    M.draw_nose(L)
    for x, y0, y1 in ((213, 47, 53), (223, 47, 53)):
        L.vline(x, y0, y1, WRINKLE)
        L.px(x + (1 if x < 218 else -1), y1 + 1, WRINKLE_DEEP)
    L.pts([(211, 48), (225, 48)], WRINKLE)

    # the moustache: grey, over the mouth, drooping at the ends
    for x in range(211, 226):
        sag = 0 if 214 <= x <= 222 else 1
        for y in (52 + sag, 53 + sag):
            if face[y, x]:
                L.px(x, y, BEARD_LIGHT if (x + y) % 3 else BEARD_MID)
    # the beard: the lower cheeks and the whole chin shell, with dark and light flecks; the sides come up as sideburns
    cheeks = face & (YY >= 49) & ((XX <= 211) | (XX >= 225) | (YY >= 54))
    sideburns = face & (YY >= 40) & ((XX <= 208) | (XX >= 228))
    ys, xs = np.nonzero(cheeks | sideburns | mouth)
    for x, y in zip(xs, ys):
        x, y = int(x), int(y)
        r = rng.random()
        if mouth[y, x] and abs(x - 217.5) <= 3 and y in (62, 63):
            continue                                   # (the gap where the mouth is)
        if (cheeks | sideburns)[y, x] and r > 0.8 and y < 52:
            continue                                   # a thinner edge towards the cheekbones
        colour = BEARD_LIGHT if r < 0.55 else BEARD_MID if r < 0.9 else BEARD_DARK
        L.px(x, y, colour)
    # the mouth: a thin dark line in the beard, one corner down
    for x in range(215, 221):
        mouth_px(L, x, 21 - (1 if x >= 219 else 0), LIP_LINE)
    return L


# ---- hair (light, tinted brown) -----------------------------------------------------------------------------------------

def hair_farmer() -> Layer:
    """Short at the top (it is under the hat), long over the ears and down the nape: flat strands, a few lighter ones."""
    L = M.hair_layer()
    rng = rng_for(2026)
    cover = M.top_all()
    face, back = region("head_face"), region("head_back")
    M.cover_columns(cover, back, range(228, 245), lambda x: (2, 27 + int(rng.integers(0, 3))))
    M.cover_sides(cover, lambda u: [(32, 47 if u >= 3 else 41)] + ([(48, 51 + int(rng.integers(0, 2)))] if u >= 10 else []))
    M.cover_columns(cover, face, range(207, 230), lambda x: (32, 33 + (1 if x % 4 == 0 else 0)
                                                             + (4 if x <= 209 or x >= 227 else 0)))
    field = M.strand_field(331, slant=0.25, chunk=1, run=(3, 8))
    # streaks of grey (lighter strands) running down the sides
    grey = rng.random((M.SIZE, M.SIZE)) < 0.22
    field = np.where(grey & (YY > 36), 252, field)
    M.hair_finish(L, cover, field)
    return L


# ---- the work shirt with the bib of the overalls on top ------------------------------------------------------------------
STRAP = 92          # the overalls' dark cloth (the shirt layer is tinted brown: this comes out almost black-brown)
STRAP_EDGE = 128
BUCKLE = 214


def shirt_farmer() -> Layer:
    L = M.shirt_layer(True)
    rng = rng_for(77)
    front, back = region("torso_front"), region("torso_back")
    roofs = region("torso_shoulders")
    sides = region("torso_side_R", "torso_side_L")
    M.hem_torso(L, 3)
    M.side_seams(L, 40, 65, C2)

    # an open collar: a wide neck, and a V down the front that shows the chest
    M.crew_neck(L, rx=6.5, ry=7.0, rib=1.4, back_ry=3.6, rib_col=C2)
    M.collar_flaps(L, "work")
    for y in range(24, 41):
        half = max(0.0, (41 - y) * 0.34)
        L.paint(front & (YY == y) & (np.abs(XX - 54) <= half), None)
    L.line([(54 - 5, 24), (54, 41)], C3)
    L.line([(54 + 5, 24), (54, 41)], C3)

    # the sleeves: rolled up past the elbow (the forearm is bare below a thick roll)
    for side in ("R", "L"):
        f0, f1 = ROWS[f"forearm_{side}"]
        fa = island(f"forearm_tube_{side}")
        roll = 6
        L.paint(fa & (YY > f0 + roll), None)
        L.paint(island(f"forearm_cap_wrist_{side}"), None)
        L.paint(fa & (YY >= f0 + roll - 2) & (YY <= f0 + roll), C1)         # the folded cuff
        L.paint(fa & (YY == f0 + roll + 0), C3)
        L.paint(fa & (YY == f0 + 2) & (XX % 3 != 0), C2)
        u0, u1 = ROWS[f"upperarm_{side}"]
        ua = island(f"upperarm_tube_{side}")
        # creases: short dark dashes across the sleeves, like in the drawing
        for _ in range(9):
            y = int(rng.integers(u0 + 3, u1 - 2))
            x = int(rng.integers(0, M.SIZE))
            L.paint(ua & (YY == y) & (XX >= x) & (XX <= x + 3), C3)
    for _ in range(26):          # creases on the body too
        y = int(rng.integers(30, 66))
        x = int(rng.integers(0, M.SIZE))
        L.paint((front | back | sides) & (YY == y) & (XX >= x) & (XX <= x + 3), C2)

    # the bib: a dark panel on the chest with a stitched edge, one pocket and two buttons at the corners
    bib = front & (YY >= 40) & (XX >= 43) & (XX <= 65)
    L.paint(bib, STRAP)
    L.paint(bib & ((YY == 40) | (XX == 43) | (XX == 65)), STRAP_EDGE)
    L.paint(front & (YY >= 66) & (YY <= 70) & (XX >= 41) & (XX <= 67), STRAP)      # it widens a little at the waist
    L.rect(48, 50, 60, 58, 70)
    L.line([(48, 50), (60, 50), (60, 58), (48, 58), (48, 50)], STRAP_EDGE)
    for x in (46, 62):
        L.rect(x, 40, x + 1, 42, BUCKLE)                                              # the metal buttons
    # the straps: over the front roofs, over the shoulders, down the back to the waist
    for x0 in (44, 62):
        L.paint(front & (XX >= x0) & (XX <= x0 + 3) & (YY >= 24) & (YY < 40), STRAP)
        L.paint(roofs & (XX >= x0) & (XX <= x0 + 3) & (XX < 100), STRAP)
    for x0 in (116, 131):
        L.paint(roofs & (XX >= x0) & (XX <= x0 + 3) & (XX > 100), STRAP)
        L.paint(back & (XX >= x0) & (XX <= x0 + 3) & (YY >= 24) & (YY <= 70), STRAP)
    L.paint(back & (YY >= 58) & (YY <= 70) & (XX >= 115) & (XX <= 135), STRAP)
    for x in (46, 63):
        L.rect(x, 36, x + 1, 38, BUCKLE)                                               # the sliding buckles
    return L


# ---- the trousers ----------------------------------------------------------------------------------------------------------

def span(facets: dict) -> tuple[int, int]:
    """The x range of a limb tube (its facets are in a different order on the left leg)."""
    return min(v[0] for v in facets.values()), max(v[1] for v in facets.values())


def pants_farmer() -> Layer:
    L = M.pants_layer(False, 232)
    rng = rng_for(55)
    L.rect(2, 73, 127, 77, 84)                       # the belt: dark leather, darker than the cloth
    L.hline(73, 2, 127, 104)
    L.hline(77, 2, 127, 104)
    M.belt_loops(L, (44, 50, 79, 85, 106, 123, 6, 23), C3)
    L.rect(62, 73, 67, 77, 208)                      # the buckle
    L.rect(63, 74, 66, 76, 84)
    L.px(64, 75, 220)
    M.front_pockets(L, C3)                           # the hands go in the front pockets
    M.back_pockets(L, C4)
    for side in ("R", "L"):
        th, sh, tm, sm = M.leg_parts(side)
        # patched, dirty knees and smudges of earth
        fa, fb = th["front"][0] + 1, th["front"][1] - 1
        L.paint(tm & box(fa, 129, fb, 138), 206)
        L.line([(fa, 129), (fb, 129)], C4)
        L.paint(sm & box(sh["front"][0] + 1, 141, sh["front"][1] - 1, 150), 206)
        L.line([(sh["front"][0] + 1, 150), (sh["front"][1] - 1, 150)], C4)
        for _ in range(16):
            x = int(rng.integers(*span(th)))
            y = int(rng.integers(98, 138))
            L.paint(tm & box(x, y, x + int(rng.integers(1, 4)), y + int(rng.integers(1, 3))), 196)
        for _ in range(14):
            x = int(rng.integers(*span(sh)))
            y = int(rng.integers(141, 185))
            L.paint(sm & box(x, y, x + int(rng.integers(1, 4)), y + int(rng.integers(1, 3))), 192)
        # a turned-up cuff at the boots
        L.paint(sm & (YY >= 172) & (YY <= 177), 244)
        L.paint(sm & (YY == 171), C3)
        L.paint(sm & (YY == 178), C3)
        L.vline(M.cen(th["inner"]), 95, 138, C2)
        L.vline(M.cen(sh["inner"]), 141, 189, C2)
    return L


def main() -> None:
    save("face", "npc_farmer", finish(face_farmer()))
    save("hair", "npc_farmer", finish(hair_farmer()))
    save("shirt", "npc_farmer_overalls", finish(shirt_farmer()))
    save("pants", "npc_farmer_trousers", finish(pants_farmer()))


if __name__ == "__main__":
    main()
