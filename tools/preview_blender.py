"""Blender side of the character texture preview (run by tools/preview_character_textures.py).

    blender -b --python tools/preview_blender.py -- jobs.json

jobs.json: {"out_dir": "...", "glb": "...", "jobs": [{"name": "combo1", "png": "composed.png", "views": ["front", ...]}]}
Views: front, back, left, right, q3 (3/4 from the front right), q3b, head_front, head_q3, head_left, head_right, head_back.
Flat (unlit) Workbench render, nearest filtering, no anti-aliasing, so the texels stay visible.
"""
import json
import math
import sys

import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
cfg = json.load(open(args[0]))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=cfg["glb"])
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o, do_unlink=True)
meshes = [o for o in bpy.data.objects if o.type == "MESH"]

scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "FLAT"
scene.display.shading.color_type = "TEXTURE"
scene.display.render_aa = "OFF"
scene.render.film_transparent = False
scene.view_settings.view_transform = "Standard"
scene.view_settings.look = "None"
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGB"
world = bpy.data.worlds.new("w")
world.color = (0.34, 0.36, 0.40)
scene.world = world

cam_data = bpy.data.cameras.new("cam")
cam_data.type = "ORTHO"
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam


def make_material(png):
    mat = bpy.data.materials.new("m")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(png)
    tex.image.colorspace_settings.name = "sRGB"
    tex.interpolation = "Closest"
    tex.extension = "CLIP"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    nt.nodes.active = tex
    return mat


# name -> (azimuth deg, target z, ortho scale, aspect w/h)
VIEWS = {
    "front": (0, 0.92, 2.0, 1.0),
    "back": (180, 0.92, 2.0, 1.0),
    "left": (90, 0.92, 2.0, 0.6),
    "right": (-90, 0.92, 2.0, 0.6),
    "q3": (-38, 0.92, 2.0, 1.0),
    "q3b": (142, 0.92, 2.0, 1.0),
    "head_front": (0, 1.66, 0.46, 1.0),
    "head_q3": (-40, 1.66, 0.46, 1.0),
    "head_left": (90, 1.66, 0.46, 1.0),
    "head_right": (-90, 1.66, 0.46, 1.0),
    "head_back": (180, 1.66, 0.46, 1.0),
    "head_top": (0, 1.66, 0.46, 1.0),
    "face_close": (0, 1.655, 0.2, 1.0),
    "face_q3": (-35, 1.655, 0.2, 1.0),
    "face_down": (0, 1.655, 0.2, 1.0),
}
H = cfg.get("height", 900)

for job in cfg["jobs"]:
    mat = make_material(job["png"])
    for m in meshes:
        m.data.materials.clear()
        m.data.materials.append(mat)
    for view in job["views"]:
        if view.startswith("c:"):
            # custom camera "c:azimuth:elevation:target_x:target_z:scale"
            _, caz, cel, ctx, ctz, csc = view.split(":")
            az, tz, scale, aspect = float(caz), float(ctz), float(csc), 1.0
            a = math.radians(az)
            el = math.radians(float(cel))
            d = 6.0
            tx = float(ctx)
            # azimuth turns around the target; elevation looks down
            dx, dy, dz = d * math.sin(a) * math.cos(el), -d * math.cos(a) * math.cos(el), d * math.sin(el)
            cam.location = (tx + dx, dy, tz + dz)
            cam.rotation_euler = (math.radians(90) - el, 0, a)
        else:
            az, tz, scale, aspect = VIEWS[view]
            a = math.radians(az)
            d = 6.0
        if view.startswith("c:"):
            pass
        elif view == "head_top":
            ang = math.radians(60)  # looking down 60 degrees
            cam.location = (0, -d * math.cos(ang), tz + d * math.sin(ang))
            cam.rotation_euler = (math.radians(90) - ang, 0, 0)
        else:
            cam.location = (d * math.sin(a), -d * math.cos(a), tz)
            cam.rotation_euler = (math.radians(90), 0, a)
        cam_data.ortho_scale = scale if aspect <= 1 else scale * aspect
        cam_data.clip_end = 50
        scene.render.resolution_y = H
        scene.render.resolution_x = int(H * aspect)
        # ortho_scale applies to the larger dimension
        cam_data.ortho_scale = scale if aspect <= 1 else scale * aspect
        scene.render.filepath = "%s/%s__%s.png" % (cfg["out_dir"], job["name"], view.replace(":", "_"))
        bpy.ops.render.render(write_still=True)
print("PREVIEW DONE")
