"""Turntable-style preview renders of the Seeker (Cycles, CPU-friendly).

blender -b seeker.blend -P tools/seeker/render_views.py -- --out renders/ [--views front,face] [--samples 32] [--res 900]
"""
import math
import os
import sys

import bpy
from mathutils import Vector

VIEWS = {
    # name: (target (godot x,y,z), yaw degrees (0 = looking at her face), pitch, distance, lens)
    "front": ((0, 0.86, 0), 0, 4, 3.6, 50),
    "back": ((0, 0.86, 0), 180, 4, 3.6, 50),
    "three_q": ((0, 0.86, 0), 35, 6, 3.6, 50),
    "side": ((0, 0.86, 0), 90, 3, 3.6, 50),
    "face": ((0, 1.44, -0.01), 0, 2, 0.75, 85),
    "face_3q": ((0, 1.45, -0.01), 30, 4, 0.8, 85),
    "head_side": ((0, 1.47, 0.0), 95, 2, 0.95, 85),
    "head_back": ((0, 1.47, 0.0), 160, 6, 1.0, 85),
    "torso": ((0, 1.15, 0), 15, 4, 1.4, 70),
    "waist": ((0, 0.86, 0), 20, 3, 1.3, 70),
    "boots": ((0, 0.3, 0), 25, 6, 1.4, 70),
    "skirt_back": ((0, 0.8, 0), 180, 6, 1.4, 70),
}


def g2b(x, y, z):
    return Vector((x, -z, y))


def setup_world():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    try:
        sc.cycles.use_denoising = True
    except Exception:
        pass
    sc.view_settings.view_transform = "AgX" if "AgX" in [v for v in ("AgX",)] else "Filmic"
    try:
        sc.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    w = bpy.data.worlds.get("SeekerWorld") or bpy.data.worlds.new("SeekerWorld")
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.045, 0.05, 0.055, 1)
    bg.inputs["Strength"].default_value = 1.0
    for name in [o.name for o in bpy.data.objects if o.name.startswith("_rig_")]:
        bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)

    def light(name, kind, loc, energy, size, color=(1, 1, 1)):
        ld = bpy.data.lights.new(name, kind)
        ld.energy = energy
        ld.color = color
        if kind == "AREA":
            ld.size = size
        o = bpy.data.objects.new("_rig_" + name, ld)
        sc.collection.objects.link(o)
        o.location = loc
        d = Vector((0, 0, 1.1)) - o.location
        o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        return o
    # key from front-left-above, fill from the right, rim from behind
    light("key", "AREA", g2b(-1.6, 2.4, -2.2), 230, 2.0, (1.0, 0.96, 0.9))
    light("fill", "AREA", g2b(2.2, 1.3, -1.4), 80, 3.0, (0.85, 0.9, 1.0))
    light("rim", "AREA", g2b(0.8, 2.2, 2.4), 220, 2.0, (0.9, 0.95, 1.0))
    light("rim2", "AREA", g2b(-1.6, 1.2, 2.0), 90, 2.0, (1.0, 0.95, 0.9))
    # floor
    if "_rig_floor" not in bpy.data.objects:
        me = bpy.data.meshes.new("_rig_floor")
        s = 6
        me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
        o = bpy.data.objects.new("_rig_floor", me)
        sc.collection.objects.link(o)
        m = bpy.data.materials.new("_floor")
        m.use_nodes = True
        b = m.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (0.02, 0.022, 0.025, 1)
        b.inputs["Roughness"].default_value = 0.8
        me.materials.append(m)


def camera_for(view):
    tgt, yaw, pitch, dist, lens = VIEWS[view]
    t = g2b(*tgt)
    yr, pr = math.radians(yaw), math.radians(pitch)
    # yaw 0: camera in front of her (godot -z)
    off_g = (math.sin(yr) * math.cos(pr) * dist, math.sin(pr) * dist, -math.cos(yr) * math.cos(pr) * dist)
    loc = t + g2b(*off_g)
    cd = bpy.data.cameras.get("_cam") or bpy.data.cameras.new("_cam")
    cd.lens = lens
    cam = bpy.data.objects.get("_rig_cam")
    if cam is None:
        cam = bpy.data.objects.new("_rig_cam", cd)
        bpy.context.scene.collection.objects.link(cam)
    cam.location = loc
    cam.rotation_euler = (t - loc).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam


def render(views, out, samples=32, res=900):
    setup_world()
    sc = bpy.context.scene
    sc.cycles.samples = samples
    os.makedirs(out, exist_ok=True)
    for v in views:
        camera_for(v)
        tall = v in ("front", "back", "three_q", "side")
        sc.render.resolution_x = int(res * (0.62 if tall else 1.0))
        sc.render.resolution_y = res
        sc.render.filepath = os.path.join(out, v + ".png")
        bpy.ops.render.render(write_still=True)
        print("rendered", sc.render.filepath)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = "renders"
    views = ["front", "face"]
    samples = 32
    res = 900
    for i, a in enumerate(argv):
        if a == "--out":
            out = argv[i + 1]
        elif a == "--views":
            views = argv[i + 1].split(",")
        elif a == "--samples":
            samples = int(argv[i + 1])
        elif a == "--res":
            res = int(argv[i + 1])
    render(views, out, samples, res)
