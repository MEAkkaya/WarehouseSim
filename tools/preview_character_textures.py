#!/usr/bin/env python3
"""Preview of the layered character textures (assets/textures/character/<layer>/<name>.png).

Composites the layers exactly like assets/shaders/character_layers.gdshader does (bottom to top: skin, face, hair, pants,
shoes, shirt; `rgb * tint`, mixed by alpha, in linear colour), with palette colours read from
scripts/character/character_library.gd, then renders the result on assets/models/human_male.glb in Blender
(tools/preview_blender.py) and writes contact sheets of every option per layer.

    python tools/preview_character_textures.py [out_dir]

Needs Pillow + numpy, and Blender (path below) for the 3D renders (skipped with --no-blender).
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
CHAR = ROOT / "assets" / "textures" / "character"
LAYERS = ["skin", "face", "hair", "pants", "shoes", "shirt"]
BLENDER = Path(r"C:/Program Files/Blender Foundation/Blender 5.2/blender.exe")
GLB = ROOT / "assets" / "models" / "human_male.glb"
DEFAULT_OUT = Path(tempfile.gettempdir()) / "character_tex_preview"


# ---------------------------------------------------------------- palettes from the game's library

def read_palettes() -> dict[str, list[tuple[float, float, float]]]:
    text = (ROOT / "scripts" / "character" / "character_library.gd").read_text(encoding="utf-8")
    out = {}
    for name, body in re.findall(r"const (\w+): Array\[Color\] = \[(.*?)\]", text, re.S):
        out[name] = [tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)) for h in re.findall(r'Color\("([0-9a-fA-F]{6})', body)]
    return {"skin": out["SKIN_TONES"], "hair": out["HAIR_COLORS"], "pants": out["CLOTH_COLORS"], "shirt": out["CLOTH_COLORS"],
            "shoes": out["SHOE_COLORS"], "face": [(1.0, 1.0, 1.0)]}


def srgb_to_lin(c):
    c = np.asarray(c, dtype=np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def lin_to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def load_layer(layer: str, name: str) -> np.ndarray | None:
    if not name:
        return None
    return np.asarray(Image.open(CHAR / layer / f"{name}.png").convert("RGBA"), dtype=np.float64) / 255.0


def compose(look: dict[str, tuple[str, tuple[float, float, float]]]) -> np.ndarray:
    """look: layer -> (texture name, tint rgb 0..1 sRGB). Returns a 256x256x3 uint8 sRGB image like the shader would draw it."""
    skin = load_layer("skin", look["skin"][0])
    colour = srgb_to_lin(skin[..., :3]) * srgb_to_lin(look["skin"][1])
    for layer in LAYERS[1:]:
        tex = load_layer(layer, look.get(layer, ("", None))[0])
        if tex is None:
            continue
        tint = srgb_to_lin(look[layer][1])
        c = srgb_to_lin(tex[..., :3]) * tint
        a = tex[..., 3:4]
        colour = colour * (1 - a) + c * a
    return (lin_to_srgb(colour) * 255 + 0.5).astype(np.uint8)


# ---------------------------------------------------------------- the combinations to look at

def combos(pal):
    def t(layer, i):
        return pal[layer][i % len(pal[layer])]
    spec = [
        # name: skin, face, hair, shirt, pants, shoes  (each: (texture, palette index))
        ("c1", dict(skin=("plain", 1), face=("neutral", 0), hair=("short", 1), shirt=("tshirt", 8), pants=("jeans", 9), shoes=("sneakers", 0))),
        ("c2", dict(skin=("freckled", 0), face=("smile", 0), hair=("messy", 4), shirt=("polo", 3), pants=("trousers", 1), shoes=("dress_shoes", 1))),
        ("c3", dict(skin=("weathered", 4), face=("tired", 0), hair=("receding", 0), shirt=("workshirt", 6), pants=("workpants", 12), shoes=("boots", 2))),
        ("c4", dict(skin=("pale", 7), face=("hollow", 0), hair=("long", 5), shirt=("sweater", 2), pants=("sweatpants", 2), shoes=("sandals", 1))),
        ("c5", dict(skin=("plain", 6), face=("stern", 0), hair=("buzz", 0), shirt=("tshirt_striped", 3), pants=("shorts", 7), shoes=("sneakers", 4))),
        ("c6", dict(skin=("plain", 3), face=("stubble", 0), hair=("parted", 2), shirt=("longsleeve", 10), pants=("jeans", 1), shoes=("boots", 1))),
        ("c7", dict(skin=("freckled", 2), face=("neutral", 0), hair=("short", 3), shirt=("tank", 4), pants=("shorts", 0), shoes=("sandals", 1))),
    ]
    out = []
    for name, d in spec:
        look = {}
        for layer, (tex, idx) in d.items():
            look[layer] = (tex, t(layer, idx))
        out.append((name, look))
    return out


# ---------------------------------------------------------------- contact sheets

def label(img: Image.Image, text: str) -> Image.Image:
    d = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype("arial.ttf", 16)
    except OSError:
        font = ImageFont.load_default()
    d.rectangle([0, 0, 8 * len(text) + 8, 20], fill=(0, 0, 0))
    d.text((4, 2), text, fill=(255, 255, 255), font=font)
    return img


def contact_sheet(layer: str, pal, out_dir: Path, scale: int = 2, cols: int = 4):
    names = sorted(p.stem for p in (CHAR / layer).glob("*.png"))
    if not names:
        return None
    # what to show under / around the layer: plain skin, and (for the others) a fixed tint
    tints = {"shirt": pal["shirt"][8], "pants": pal["pants"][9], "shoes": pal["shoes"][0], "hair": pal["hair"][2], "face": (1, 1, 1),
             "skin": pal["skin"][1]}
    tiles = []
    for n in names:
        look = {"skin": ("plain" if (CHAR / "skin" / "plain.png").exists() else n, pal["skin"][1])}
        if layer == "skin":
            look["skin"] = (n, pal["skin"][2])
        elif layer in ("shirt", "pants", "hair", "shoes", "face"):
            look[layer] = (n, tints[layer])
            if layer in ("hair", "shirt", "pants", "shoes") and (CHAR / "face" / "neutral.png").exists():
                look["face"] = ("neutral", (1, 1, 1))
        img = Image.fromarray(compose(look)).resize((256 * scale, 256 * scale), Image.NEAREST)
        tiles.append(label(img, n))
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * 256 * scale, rows * 256 * scale), (40, 40, 48))
    for i, t in enumerate(tiles):
        sheet.paste(t, ((i % cols) * 256 * scale, (i // cols) * 256 * scale))
    path = out_dir / f"sheet_{layer}.png"
    sheet.save(path)
    return path


def tint_swatches(layer: str, name: str, pal, out_dir: Path):
    """One option painted with every palette colour of its layer (to check the light textures tint well)."""
    cols = pal[layer]
    tiles = []
    for c in cols:
        look = {"skin": ("plain", pal["skin"][1]), layer: (name, c)}
        if layer == "skin":
            look["skin"] = (name, c)
        tiles.append(Image.fromarray(compose(look)))
    sheet = Image.new("RGB", (256 * len(tiles), 256))
    for i, t in enumerate(tiles):
        sheet.paste(t, (256 * i, 0))
    sheet.save(out_dir / f"tints_{layer}_{name}.png")


# ---------------------------------------------------------------- main

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out_dir = Path(args[0]) if args else DEFAULT_OUT
    out_dir.mkdir(parents=True, exist_ok=True)
    pal = read_palettes()
    for layer in LAYERS:
        contact_sheet(layer, pal, out_dir)
    jobs = []
    for name, look in combos(pal):
        look = {layer: v for layer, v in look.items() if (CHAR / layer / f"{v[0]}.png").exists()}
        if "skin" not in look:
            print("skip combo", name, "(no skin texture)")
            continue
        png = out_dir / f"composed_{name}.png"
        Image.fromarray(compose(look)).save(png)
        jobs.append({"name": name, "png": str(png).replace("\\", "/"),
                     "views": ["front", "back", "left", "q3", "head_front", "head_q3", "head_left", "head_back"]})
    if "--no-blender" in sys.argv or not jobs:
        return
    cfg = {"out_dir": str(out_dir).replace("\\", "/"), "glb": str(GLB).replace("\\", "/"), "height": 900, "jobs": jobs}
    cfg_path = out_dir / "jobs.json"
    cfg_path.write_text(json.dumps(cfg, indent=1))
    subprocess.run([str(BLENDER), "-b", "--python", str(ROOT / "tools" / "preview_blender.py"), "--", str(cfg_path)],
                   check=True, stdout=subprocess.DEVNULL)
    # body sheets (front, back, 3/4, left) and head sheets
    for job in jobs:
        n = job["name"]
        for sheet_name, views in (("body", ["front", "back", "q3", "left"]), ("head", ["head_front", "head_q3", "head_left", "head_back"])):
            ims = [Image.open(out_dir / f"{n}__{v}.png") for v in views]
            w = sum(i.width for i in ims)
            sheet = Image.new("RGB", (w, ims[0].height))
            x = 0
            for i in ims:
                sheet.paste(i, (x, 0))
                x += i.width
            sheet.save(out_dir / f"{n}_{sheet_name}.png")
    print("preview written to", out_dir)


if __name__ == "__main__":
    main()
