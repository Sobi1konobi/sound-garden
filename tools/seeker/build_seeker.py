"""Build the Seeker, Sound Garden's playable character, in Blender.

Run headless:   blender -b -P tools/seeker/build_seeker.py -- --out assets/characters/seeker/seeker.glb
Run in the UI:  in the Scripting workspace's Python console:
                    import sys; sys.path.insert(0, r"<this folder>")
                    import build_seeker; build_seeker.live()
                and watch her get built piece by piece.

Everything is generated from code: body, face, hair, outfit, textures, the
armature and the skin weights. The armature's bones are the joints the game's
procedural animation already drives (scripts/player/character_model.gd), so
walking, running, jumping, the flip, the dash and every instrument pose work
unchanged.
"""
import importlib
import math
import os
import sys

import numpy as np
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import sg_kit as K  # noqa: E402
import sg_tex as TX  # noqa: E402

importlib.reload(K)
importlib.reload(TX)
from sg_kit import Part, sweep, lathe, loft, strand, ribbon, ellipsoid, box, gem, torus, catmull, bez, smooth, lerp, nrm  # noqa

# ===================================================================== rig
# Joint positions in Godot space (metres, facing -z). The upper body matches
# the previous Traveler so the instrument poses still line up.
J = {
    "hips": (0.0, 0.90, 0.0),
    "spine": (0.0, 0.965, 0.0),
    "head": (0.0, 1.282, 0.004),
    "hip_l": (-0.088, 0.875, 0.0), "knee_l": (-0.092, 0.495, -0.006), "ankle_l": (-0.094, 0.088, 0.012),
    "hip_r": (0.088, 0.875, 0.0), "knee_r": (0.092, 0.495, -0.006), "ankle_r": (0.094, 0.088, 0.012),
    "sh_l": (-0.137, 1.152, 0.0), "el_l": (-0.185, 0.965, -0.007), "wr_l": (-0.191, 0.817, -0.014),
    "grip_l": (-0.184, 0.752, -0.029),
    "sh_r": (0.137, 1.152, 0.0), "el_r": (0.185, 0.965, -0.007), "wr_r": (0.191, 0.817, -0.014),
    "grip_r": (0.184, 0.752, -0.029),
}
HC = np.array([0.0, 1.447, -0.004])     # head centre
EYE_C = {"l": HC + [-0.0335, -0.0115, 0.0], "r": HC + [0.0335, -0.0115, 0.0]}
J["eye_l"] = tuple(EYE_C["l"] + [0, 0, -0.08])
J["eye_r"] = tuple(EYE_C["r"] + [0, 0, -0.08])
J["bun"] = tuple(HC + [0.0, 0.12, 0.045])
J["scarf_tail"] = (-0.07, 1.175, 0.125)
J["skirt_back"] = (0.0, 0.96, 0.09)

BONE_PARENT = {
    "hips": None, "spine": "hips", "head": "spine",
    "hip_l": "hips", "knee_l": "hip_l", "ankle_l": "knee_l",
    "hip_r": "hips", "knee_r": "hip_r", "ankle_r": "knee_r",
    "sh_l": "spine", "el_l": "sh_l", "grip_l": "el_l",
    "sh_r": "spine", "el_r": "sh_r", "grip_r": "el_r",
    "eye_l": "head", "eye_r": "head", "bun": "head",
    "scarf_tail": "spine", "skirt_back": "hips",
}
BONE_TAIL = {
    "hips": "spine", "spine": "head", "head": None,
    "hip_l": "knee_l", "knee_l": "ankle_l", "ankle_l": None,
    "hip_r": "knee_r", "knee_r": "ankle_r", "ankle_r": None,
    "sh_l": "el_l", "el_l": "wr_l", "grip_l": None,
    "sh_r": "el_r", "el_r": "wr_r", "grip_r": None,
}

PARTS = []           # (stage, builder)


def part(stage):
    def deco(fn):
        PARTS.append((stage, fn))
        return fn
    return deco


def jv(name):
    return np.asarray(J[name], dtype=np.float64)


# ===================================================================== weights

def seg_t(P, a, b):
    """Parameter of each point projected on segment a->b (unclamped)."""
    a, b = np.asarray(a), np.asarray(b)
    ab = b - a
    return ((P - a) @ ab) / (ab @ ab)


def w_rigid(bone):
    return lambda P: {bone: np.ones(len(P))}


def w_chain(b0, b1, joint, axis_from, width=0.035):
    """Blend from bone b0 to b1 around a joint, along the limb direction."""
    def f(P):
        j = jv(joint)
        d = nrm(jv(joint) - jv(axis_from))
        s = (P - j) @ d
        t = smooth(-width, width, s)
        return {b0: 1 - t, b1: t}
    return f


def w_arm(side):
    sh, el = "sh_" + side, "el_" + side
    return w_chain(sh, el, el, sh, 0.03)


def w_leg(side):
    def f(P):
        hip, knee, ank = "hip_" + side, "knee_" + side, "ankle_" + side
        d1 = nrm(jv("knee_" + side) - jv("hip_" + side))
        s1 = (P - jv("knee_" + side)) @ d1
        t1 = smooth(-0.04, 0.04, s1)
        d2 = nrm(jv("ankle_" + side) - jv("knee_" + side))
        s2 = (P - jv("ankle_" + side)) @ d2
        t2 = smooth(-0.02, 0.02, s2)
        # the very top of the thigh blends into the pelvis
        top = smooth(0.86, 0.95, P[:, 1]) * 0.6
        whip = (1 - t1) * (1 - top)
        return {"hips": (1 - t1) * top, hip: whip, knee: t1 * (1 - t2), ank: t1 * t2}
    return f


def w_torso(P):
    t = smooth(0.93, 1.0, P[:, 1])
    return {"hips": 1 - t, "spine": t}


def w_neck(P):
    t = smooth(1.24, 1.31, P[:, 1])
    return {"spine": 1 - t, "head": t}


def w_skirt(P):
    """Skirt: the pelvis, with the front and back following the thighs a little
    lower down so a lifted knee pushes the cloth instead of poking through it."""
    y = P[:, 1]
    low = smooth(0.92, 0.66, y)
    side_l = smooth(0.03, -0.06, P[:, 0])
    side_r = 1 - side_l
    fb = np.abs(P[:, 2]) / np.maximum(np.linalg.norm(P[:, [0, 2]], axis=1), 1e-6)  # 1 front/back, 0 at the sides
    leg = low * (0.25 + 0.45 * fb)
    return {"hips": 1 - leg, "hip_l": leg * side_l, "hip_r": leg * side_r}


# ===================================================================== materials

MAT = {}


def _principled(m):
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    return nt, bsdf


def make_mat(name, color, rough=0.6, metal=0.0, kind=None, emit=None, emit_strength=0.0,
             alpha_img=None, spec=0.5, seed=1, coat=0.0, sheen=0.0, images=None, transmission=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    nt, bsdf = _principled(m)
    for n in list(nt.nodes):
        if n.type not in ("BSDF_PRINCIPLED", "OUTPUT_MATERIAL"):
            nt.nodes.remove(n)
    c = TX.srgb_to_lin(color)
    bsdf.inputs["Base Color"].default_value = (*c, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = spec
    if coat and "Coat Weight" in bsdf.inputs:
        bsdf.inputs["Coat Weight"].default_value = coat
    if sheen and "Sheen Weight" in bsdf.inputs:
        bsdf.inputs["Sheen Weight"].default_value = sheen
    if transmission and "Transmission Weight" in bsdf.inputs:
        bsdf.inputs["Transmission Weight"].default_value = transmission
    if kind is not None or images is not None:
        ci, ni = images if images is not None else TX.detail_texture(name, color, kind, seed=seed)
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = ci
        tn.location = (-500, 200)
        nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
        nn = nt.nodes.new("ShaderNodeTexImage")
        nn.image = ni
        nn.location = (-700, -200)
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.location = (-300, -200)
        nm.inputs["Strength"].default_value = 0.6
        nt.links.new(nn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    if alpha_img is not None:
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = alpha_img
        tn.location = (-500, 200)
        nt.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(tn.outputs["Alpha"], bsdf.inputs["Alpha"])
        if hasattr(m, "surface_render_method"):
            m.surface_render_method = "BLENDED"
        if hasattr(m, "blend_method"):
            try:
                m.blend_method = "BLEND"
            except Exception:
                pass
    if emit is not None:
        e = TX.srgb_to_lin(emit)
        bsdf.inputs["Emission Color"].default_value = (*e, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_strength
    m.diffuse_color = (*c, 1.0)
    MAT[name] = m
    return m


def build_materials():
    MAT.clear()
    make_mat("skin", (0.99, 0.80, 0.69), 0.5, kind="skin", seed=3)
    make_mat("hair", (0.10, 0.095, 0.115), 0.38, kind="hair", seed=7, spec=0.6)
    make_mat("leggings", (0.15, 0.125, 0.18), 0.45, kind="cloth", seed=11, sheen=0.4)
    make_mat("eye", (1, 1, 1), 0.55, spec=0.25, alpha_img=TX.eye_texture())
    make_mat("face", (1, 1, 1), 0.5, alpha_img=TX.face_texture())
    make_mat("mouth_in", (0.55, 0.22, 0.24), 0.6)
    make_mat("gold", (0.86, 0.66, 0.33), 0.32, metal=1.0, kind="metal", seed=5)
    make_mat("white", (0.94, 0.92, 0.88), 0.7, kind="cloth", seed=13, sheen=0.3)
    make_mat("blue", (0.17, 0.42, 0.82), 0.65, kind="cloth", seed=15, sheen=0.3)
    make_mat("hood", (0.14, 0.35, 0.74), 0.7, kind="cloth", seed=17, sheen=0.5)
    make_mat("navy", (0.11, 0.12, 0.22), 0.5, kind="leather", seed=19)
    make_mat("leather_dk", (0.20, 0.13, 0.10), 0.5, kind="leather", seed=21)
    make_mat("leather", (0.40, 0.24, 0.14), 0.45, kind="leather", seed=23)
    make_mat("leather_lt", (0.66, 0.42, 0.22), 0.5, kind="leather", seed=25)
    make_mat("boot", (0.25, 0.165, 0.13), 0.42, kind="leather", seed=27, coat=0.2)
    make_mat("fur", (0.93, 0.88, 0.80), 0.9, kind="fur", seed=29, sheen=0.6)
    make_mat("toe", (0.95, 0.87, 0.82), 0.45, kind="leather", seed=33)
    make_mat("sole", (0.52, 0.33, 0.18), 0.6, kind="leather", seed=35)
    make_mat("silver", (0.80, 0.82, 0.86), 0.28, metal=1.0, kind="metal", seed=37)
    make_mat("bronze", (0.30, 0.21, 0.15), 0.38, metal=0.8, kind="metal", seed=39)
    make_mat("purple", (0.45, 0.15, 0.34), 0.65, kind="cloth", seed=41)
    make_mat("tassel", (0.80, 0.46, 0.20), 0.7, kind="fur", seed=43)
    make_mat("gem_teal", (0.30, 0.86, 0.93), 0.08, emit=(0.3, 0.9, 1.0), emit_strength=0.6, spec=1.0)
    make_mat("gem_clear", (0.88, 0.95, 1.0), 0.05, emit=(0.7, 0.9, 1.0), emit_strength=0.25, spec=1.0)
    make_mat("gem_amber", (0.95, 0.62, 0.22), 0.1, emit=(1.0, 0.6, 0.2), emit_strength=0.3, spec=1.0)
    make_mat("tunic", (1, 1, 1), 0.7, sheen=0.3, images=TX.tunic_texture())
    make_mat("skirt", (1, 1, 1), 0.7, sheen=0.3, images=TX.skirt_texture())
    make_mat("apron", (1, 1, 1), 0.7, sheen=0.3, images=TX.panel_texture("apron", TX.BLUE, motif="glyph"))
    make_mat("tabard", (0.85, 0.85, 0.85), 0.7, sheen=0.3, images=TX.panel_texture("tabard", TX.PURPLE, motif="tabard"))
    make_mat("backpanel", (1, 1, 1), 0.7, sheen=0.3, images=TX.panel_texture("backpanel", TX.WHITE * 0.97, motif="glyph"))
    make_mat("belt", (1, 1, 1), 0.5, images=TX.belt_texture("belt", np.array([0.40, 0.24, 0.14])))
    make_mat("belt_dk", (1, 1, 1), 0.5, images=TX.belt_texture("belt_dk", np.array([0.26, 0.16, 0.11])))
    make_mat("strap", (1, 1, 1), 0.5, images=TX.belt_texture("strap", np.array([0.66, 0.42, 0.22])))


# ===================================================================== body

def torso_ring(y, hw, df, db, m=40, sq=2.2, bust=0.0, bust_y=1.125, cz=0.0):
    a = np.linspace(0, K.TAU, m, endpoint=False)
    s, c = np.sin(a), np.cos(a)
    se = np.sign(s) * np.abs(s) ** (2 / sq)
    ce = np.sign(c) * np.abs(c) ** (2 / sq)
    x = hw * se
    z = cz - np.where(c > 0, df, db) * ce
    return np.stack([x, np.full(m, y), z], axis=1)


# (y, half-width, front depth, back depth)
TORSO = np.array([
    (0.80, 0.060, 0.050, 0.060), (0.83, 0.120, 0.080, 0.092), (0.87, 0.150, 0.092, 0.110),
    (0.92, 0.148, 0.088, 0.104), (0.97, 0.128, 0.080, 0.088), (1.01, 0.113, 0.074, 0.078),
    (1.05, 0.114, 0.078, 0.076), (1.09, 0.124, 0.088, 0.080), (1.13, 0.132, 0.095, 0.084),
    (1.17, 0.140, 0.086, 0.085), (1.20, 0.142, 0.072, 0.080), (1.225, 0.115, 0.060, 0.066),
    (1.24, 0.060, 0.045, 0.052),
])
_TS = catmull(TORSO, 200)


def torso_dims(y):
    return [float(np.interp(y, _TS[:, 0], _TS[:, k])) for k in (1, 2, 3)]


def torso_shape(y, hw, df, db, m=48, grow=0.0, bust=True):
    r = torso_ring(y, hw + grow, df + grow, db + grow, m)
    if bust:
        for sx in (-1, 1):
            g = np.exp(-(((r[:, 0] - sx * 0.056) / 0.038) ** 2) - (((y - 1.125) / 0.042) ** 2))
            r[:, 2] -= 0.032 * g * (r[:, 2] < 0)
    r[:, 2] -= 0.004 * np.exp(-(r[:, 0] / 0.012) ** 2) * (r[:, 2] > 0) * smooth(0.98, 1.1, y)
    return r


def torso_at(y, m=48, grow=0.0, bust=True):
    hw, df, db = torso_dims(y)
    return torso_shape(y, hw, df, db, m, grow, bust)


@part("body")
def body_torso():
    p = Part("body_torso", MAT["leggings"], w_torso)
    rings = [torso_shape(y, hw, df, db, 48) for y, hw, df, db in catmull(TORSO, 34)]
    loft(p, np.array(rings), cap0=True)
    p.mods = [("subsurf", 1)]
    return p


@part("body")
def body_neck():
    p = Part("body_neck", MAT["skin"], w_neck)
    path = catmull([(0, 1.19, 0.008), (0, 1.27, 0.004), (0, 1.35, 0.0)], 10)
    sweep(p, path, np.linspace(0.045, 0.037, 10), np.linspace(0.043, 0.037, 10), segs=20)
    p.mods = [("subsurf", 1)]
    return p


def arm_path(side):
    s = -1 if side == "l" else 1
    sh, el, wr = jv("sh_" + side), jv("el_" + side), jv("wr_" + side)
    pts = [sh + [s * -0.012, 0.04, 0.002], sh + [s * 0.004, 0.0, 0.0], (sh + el) * 0.5 + [s * 0.004, 0, 0], el,
           (el + wr) * 0.5, wr + (wr - el) * 0.05]
    return catmull(pts, 30)


@part("body")
def body_arms():
    out = []
    for side in ("l", "r"):
        p = Part("body_arm_" + side, MAT["skin"], w_arm(side))
        path = arm_path(side)
        t = np.linspace(0, 1, len(path))
        prof = np.interp(t, [0, 0.12, 0.3, 0.5, 0.58, 0.75, 1.0], [0.036, 0.043, 0.038, 0.031, 0.031, 0.031, 0.0215])
        prof_y = prof * np.interp(t, [0, 0.5, 0.75, 1.0], [1.0, 1.0, 0.92, 0.78])
        sweep(p, path, prof, prof_y, segs=16, cap0=True, out_dirs=(0, 0, -1))
        p.mods = [("subsurf", 1)]
        out.append(p)
    return out


def hand(side):
    s = -1 if side == "l" else 1
    p = Part("hand_" + side, MAT["skin"], w_rigid("el_" + side))
    wr = jv("wr_" + side)
    # palm: palm faces the thigh (-s along x); the hand hangs down, fingers toward -y
    rings = []
    for y, hw, ht in ((0.0, 0.020, 0.012), (-0.02, 0.031, 0.0125), (-0.05, 0.036, 0.0125), (-0.072, 0.035, 0.011), (-0.082, 0.031, 0.009)):
        a = np.linspace(0, K.TAU, 16, endpoint=False)
        z = np.sin(a) * hw
        x = np.cos(a) * ht
        rings.append(np.stack([wr[0] + x - s * 0.002 * (y < -0.01), np.full(16, wr[1] + y), wr[2] - 0.004 + z], axis=1))
    loft(p, np.array(rings), cap0=True, cap1=True)
    # fingers: index (front) .. pinky (back), curled toward the palm
    knuckle_y = wr[1] - 0.078
    specs = [(-0.024, 0.066, 0.0072), (-0.0085, 0.072, 0.0074), (0.0075, 0.068, 0.007), (0.022, 0.054, 0.0062)]
    for i, (dz, ln, r) in enumerate(specs):
        base = np.array([wr[0] - s * 0.001, knuckle_y + abs(dz) * 0.12, wr[2] - 0.004 + dz])
        curl = 0.55 + 0.12 * i
        pts = [base]
        ang = 0.15
        d = np.array([0, -1.0, 0])
        seg = [ln * 0.45, ln * 0.32, ln * 0.23]
        for k, sl in enumerate(seg):
            ang += curl * (0.35 + 0.35 * k)
            d = np.array([-s * math.sin(ang) * 0.9, -math.cos(ang), -0.08 * (1.5 - i)])
            d = d / np.linalg.norm(d)
            pts.append(pts[-1] + d * sl)
        path = catmull(pts, 12)
        rr = np.linspace(r, r * 0.72, 12)
        sweep(p, path, rr, rr * 0.9, segs=8, cap1=True, up=(s, 0, 0))
    # thumb: from the front of the wrist, along the front of the fingers
    tb = np.array([wr[0] - s * 0.008, wr[1] - 0.03, wr[2] - 0.026])
    pts = [tb, tb + [-s * 0.008, -0.026, -0.012], tb + [-s * 0.016, -0.048, -0.012], tb + [-s * 0.02, -0.062, -0.004]]
    path = catmull(pts, 12)
    rr = np.linspace(0.0105, 0.0068, 12)
    sweep(p, path, rr, rr * 0.9, segs=8, cap1=True)
    p.mods = [("subsurf", 1)]
    return p


@part("body")
def body_hands():
    return [hand("l"), hand("r")]


def leg_path(side):
    hip, knee, ank = jv("hip_" + side), jv("knee_" + side), jv("ankle_" + side)
    return catmull([hip + [0, 0.07, 0.0], hip, (hip + knee) * 0.5 + [0, 0, -0.008], knee, (knee + ank) * 0.5 + [0, 0, 0.012], ank], 40)


@part("body")
def body_legs():
    out = []
    for side in ("l", "r"):
        s = -1 if side == "l" else 1
        p = Part("body_leg_" + side, MAT["leggings"], w_leg(side))
        path = leg_path(side)
        t = np.linspace(0, 1, len(path))
        rx = np.interp(t, [0, 0.12, 0.3, 0.45, 0.52, 0.6, 0.72, 0.9, 1.0], [0.085, 0.082, 0.07, 0.054, 0.049, 0.05, 0.052, 0.036, 0.032])
        ry = np.interp(t, [0, 0.12, 0.3, 0.45, 0.52, 0.6, 0.72, 0.9, 1.0], [0.085, 0.08, 0.072, 0.058, 0.052, 0.054, 0.058, 0.04, 0.036])
        sweep(p, path, rx, ry, segs=18, cap1=True, out_dirs=(0, 0, -1))
        P = np.array(p.verts)
        # thigh gap: pull the inner thigh in a touch
        inner = (P[:, 0] * s < np.abs(jv("hip_" + side)[0]) - 0.01) & (P[:, 1] > 0.6)
        P[inner, 0] += s * 0.004
        p.verts = P.tolist()
        p.mods = [("subsurf", 1)]
        out.append(p)
    return out


# ===================================================================== head

HEAD_PROFILE = np.array([
    # y      w       zc       df      db
    [0.110, 0.000, 0.012, 0.000, 0.000],
    [0.101, 0.037, 0.010, 0.040, 0.046],
    [0.087, 0.061, 0.006, 0.066, 0.072],
    [0.059, 0.079, 0.002, 0.084, 0.090],
    [0.028, 0.0855, 0.000, 0.091, 0.095],
    [0.000, 0.086, 0.000, 0.093, 0.095],
    [-0.024, 0.0835, -0.004, 0.090, 0.088],
    [-0.045, 0.077, -0.010, 0.085, 0.076],
    [-0.065, 0.066, -0.017, 0.078, 0.060],
    [-0.082, 0.051, -0.025, 0.068, 0.044],
    [-0.096, 0.035, -0.034, 0.056, 0.030],
    [-0.105, 0.019, -0.043, 0.043, 0.016],
    [-0.110, 0.000, -0.050, 0.000, 0.000],
])


def head_rings(n=44, m=56):
    prof = catmull(HEAD_PROFILE, n)
    rings = []
    a = np.linspace(0, K.TAU, m, endpoint=False)
    s, c = np.sin(a), np.cos(a)
    for y, w, zc, df, db in prof:
        front = c > 0
        sq = np.where(front, 2.5, 2.05)
        se = np.sign(s) * np.abs(s) ** (2 / sq)
        ce = np.sign(c) * np.abs(c) ** (2 / sq)
        x = w * se
        z = zc - np.where(front, df, db) * ce
        r = np.stack([x, np.full(m, y), z], axis=1)
        rings.append(r)
    R = np.array(rings)
    X, Y, Z = R[..., 0], R[..., 1], R[..., 2]
    # nose: a small, soft ridge ending in a little tip
    ridge = np.exp(-(X / 0.0065) ** 2) * smooth(0.0, -0.038, Y) * smooth(-0.056, -0.042, Y) * (Z < 0)
    tip = np.exp(-(X / 0.008) ** 2 - ((Y + 0.043) / 0.007) ** 2) * (Z < 0)
    Z = Z - 0.0055 * ridge - 0.006 * tip
    # cheeks: soft fullness below the eyes
    for sx in (-1, 1):
        g = np.exp(-((X - sx * 0.048) / 0.024) ** 2 - ((Y + 0.042) / 0.024) ** 2) * (Z < 0)
        Z = Z - 0.004 * g
        X = X + sx * 0.002 * g
        # a gentle hollow for the eyes
        e = np.exp(-((X - sx * 0.0335) / 0.016) ** 2 - ((Y + 0.011) / 0.011) ** 2) * (Z < 0)
        Z = Z + 0.0022 * e
    # lips: the faintest pout
    lip = np.exp(-(X / 0.012) ** 2 - ((Y + 0.075) / 0.006) ** 2) * (Z < 0)
    Z = Z - 0.0018 * lip
    R = np.stack([X, Y, Z], axis=-1) + HC
    return R


@part("head")
def head_skull():
    p = Part("head", MAT["skin"], w_rigid("head"))
    R = head_rings(40, 48)
    base = loft(p, R[1:-1])
    m = R.shape[1]
    nr = len(R) - 2
    p.add_fan([base + k for k in range(m)][::-1], R[0].mean(axis=0) + [0, 0.0, 0], mat=None)
    p.add_fan([base + (nr - 1) * m + k for k in range(m)], R[-1].mean(axis=0), mat=None)
    p.mods = [("subsurf", 1)]
    return p


@part("head")
def head_ears():
    out = []
    for s in (-1, 1):
        p = Part("ear_" + ("l" if s < 0 else "r"), MAT["skin"], w_rigid("head"))
        c = HC + [s * 0.077, -0.024, 0.012]

        def deform(P, s=s):
            # flattened, tilted back, thinner at the lobe
            P = P.copy()
            P[..., 0] *= 0.35
            P[..., 2] = P[..., 2] * (0.75 + 0.25 * P[..., 1])
            P[..., 0] -= s * 0.25 * (P[..., 2] > 0) * 0.3
            return P
        ellipsoid(p, c, (0.012, 0.024, 0.017), 14, 10, deform=deform)
        P = np.array(p.verts) - c
        rot = K.rot_x(-0.18) @ K.rot_y(s * 0.25)
        p.verts = (P @ rot.T + c).tolist()
        p.mods = [("subsurf", 1)]
        out.append(p)
    return out


def decal(name, mat, center, half, res=(14, 12), bones=None, mirror=False, push=0.0007):
    """A thin patch laid onto the face: a grid in front of the face, projected
    back onto the head along +z."""
    head = bpy.data.objects.get("head")
    tree = K.bvh_of(head)
    nx, ny = res
    xs = np.linspace(-half[0], half[0], nx)
    ys = np.linspace(-half[1], half[1], ny)
    G = np.array([[center + [x, y, 0] for x in xs] for y in ys])
    G[..., 2] = -0.3
    flat = G.reshape(-1, 3)
    hit, ok = K.project(tree, flat, (0, 0, 1), offset=push, max_dist=0.5)
    P = hit.reshape(G.shape)
    uu = np.linspace(1, 0, nx) if mirror else np.linspace(0, 1, nx)
    vv = np.linspace(0, 1, ny)
    U = np.stack(np.meshgrid(uu, vv), axis=-1)
    p = Part(name, mat, bones)
    p.add_grid(P, U, flip=False)
    return p


@part("face")
def face_decal():
    return decal("face_paint", MAT["face"], HC + [0, -0.03, 0], (0.066, 0.075), res=(40, 44), bones=w_rigid("head"), push=0.0005)


@part("face")
def eye_decals():
    out = []
    for side in ("l", "r"):
        c = EYE_C[side]
        # the texture is the right eye; the left eye mirrors it
        out.append(decal("eye_" + side, MAT["eye"], c, (0.026, 0.021), res=(20, 16), bones=w_rigid("eye_" + side),
                         mirror=(side == "l"), push=0.0011))
    return out


# ===================================================================== hair

_HEAD_TREE = {}


def head_tree():
    o = bpy.data.objects.get("head")
    key = (o.name, len(o.data.vertices))
    if _HEAD_TREE.get("key") != key:
        _HEAD_TREE["key"] = key
        _HEAD_TREE["tree"] = K.bvh_of(o)
    return _HEAD_TREE["tree"]


def on_head(d, off=0.0, center=None):
    """The head's surface in direction d from the head centre, pushed out by off."""
    c = HC if center is None else np.asarray(center)
    d = nrm(np.asarray(d, dtype=np.float64))
    o = c + d * 0.3
    hit, ok = K.project(head_tree(), o[None, :], -d, offset=0.0, max_dist=0.6)
    p = hit[0] if ok[0] else c + d * 0.09
    return p + d * off


def sph(theta, elev):
    """Unit direction: theta 0 = front (-z), +90 = her right (+x); elev up from the horizon."""
    t, e = math.radians(theta), math.radians(elev)
    return np.array([math.sin(t) * math.cos(e), math.sin(e), -math.cos(t) * math.cos(e)])


def slerp(a, b, t):
    a, b = nrm(a), nrm(b)
    om = math.acos(max(-1.0, min(1.0, float(a @ b))))
    if om < 1e-5:
        return a
    return (math.sin((1 - t) * om) * a + math.sin(t * om) * b) / math.sin(om)


def surface_path(d0, d1, n=14, off0=0.006, off1=0.006, bulge=0.004, end=None, end_blend=0.0):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        d = slerp(d0, d1, t)
        p = on_head(d, lerp(off0, off1, t) + bulge * math.sin(math.pi * t))
        if end is not None:
            p = lerp(p, np.asarray(end), smooth(1 - end_blend, 1.0, t))
        pts.append(p)
    return np.array(pts)


BUN_AXIS = nrm(np.array([0.0, 1.0, 0.55]))
BAND_C = HC + np.array([0.0, 0.112, 0.050])
BAND_R = 0.029
BAND_H = 0.034


def hairline(theta):
    """Height (relative to the head centre) where the scalp hair starts, by angle."""
    f = ((1 + math.cos(math.radians(theta))) / 2) ** 1.4
    return lerp(-0.080, 0.052, f)


@part("hair")
def hair_cap():
    p = Part("hair_cap", MAT["hair"], w_rigid("head"))
    R = head_rings(30, 44)
    m = R.shape[1]
    ang = np.linspace(0, 360, m, endpoint=False)
    hl = np.array([hairline(x) for x in ang])
    above = (R[..., 1] - HC[1]) - hl[None, :]
    k = 0.3 + 0.7 * smooth(0.0, 0.035, above)
    R = HC + (R - HC) * (1 + np.array([0.06, 0.045, 0.06]) * k[..., None]) + np.array([0, 0.004, 0.003]) * k[..., None]
    keep = []
    a = np.linspace(0, 360, m, endpoint=False)
    for i in range(len(R) - 1):
        for k in range(m):
            k1 = (k + 1) % m
            c = (R[i, k] + R[i, k1] + R[i + 1, k] + R[i + 1, k1]) / 4 - HC
            if c[1] > hairline(a[k] + 180 / m) - 0.004:
                keep.append((i, k))
    base = len(p.verts)
    p.verts.extend(R.reshape(-1, 3).tolist())
    mi = 0
    for i, k in keep:
        k1 = (k + 1) % m
        f = [base + i * m + k, base + (i + 1) * m + k, base + (i + 1) * m + k1, base + i * m + k1]
        p.faces.append(f)
        p.uvs.append([(k / m * 3, i / len(R)), (k / m * 3, (i + 1) / len(R)), ((k + 1) / m * 3, (i + 1) / len(R)), ((k + 1) / m * 3, i / len(R))])
        p.fmat.append(mi)
    p.mods = [("solidify", 0.004, -1.0), ("subsurf", 1)]
    return p


@part("hair")
def hair_back_sweep():
    """The back and sides are combed up into the bun."""
    p = Part("hair_sweep", MAT["hair"], w_rigid("head"))
    rng = np.random.default_rng(4)
    ring = []
    for i, th in enumerate(np.linspace(62, 298, 26)):
        th = th + rng.uniform(-3, 3)
        e0 = math.degrees(math.asin(max(-0.95, min(0.95, (hairline(th) + 0.004) / 0.1))))
        d0 = sph(th, e0)
        # each clump ends on the band's lower rim, on the side it comes from
        side = nrm(np.array([math.sin(math.radians(th)), 0.0, -math.cos(math.radians(th))]))
        side = side - BUN_AXIS * (side @ BUN_AXIS)
        side = nrm(side)
        end = BAND_C - BUN_AXIS * BAND_H * 0.45 + side * BAND_R * 0.85
        d1 = nrm(end - HC)
        path = surface_path(d0, d1, 12, 0.0045, 0.010, 0.006 + rng.uniform(0, 0.004), end=end, end_blend=0.22)
        w = rng.uniform(0.012, 0.018)
        strand(p, path, w, w * 0.42, out_center=HC, segs=6, taper=3.5, tip=0.55, root_w=0.45)
    p.mods = [("subsurf", 1)]
    return p


@part("hair")
def hair_bangs():
    p = Part("hair_bangs", MAT["hair"], w_rigid("head"))
    rng = np.random.default_rng(9)
    # (root theta, root elev, tip x, tip y, width, sweep)
    locks = [
        (-8, 62, -0.064, 0.002, 0.016, -0.004), (-6, 64, -0.050, 0.010, 0.017, -0.004),
        (-3, 66, -0.036, 0.016, 0.016, -0.002), (0, 66, -0.022, 0.012, 0.015, 0.0),
        (2, 66, -0.008, -0.020, 0.010, 0.002), (4, 66, 0.006, 0.010, 0.016, 0.0),
        (7, 66, 0.020, 0.018, 0.016, 0.002), (9, 64, 0.036, 0.012, 0.017, 0.004),
        (12, 62, 0.052, 0.008, 0.016, 0.004), (16, 60, 0.066, 0.000, 0.015, 0.004),
        (-14, 58, -0.074, -0.012, 0.012, -0.006), (20, 56, 0.076, -0.010, 0.012, 0.006),
        (-24, 52, -0.084, -0.030, 0.016, -0.004), (28, 50, 0.085, -0.030, 0.016, 0.004),
        (-30, 60, -0.086, 0.010, 0.018, -0.002), (34, 58, 0.087, 0.010, 0.018, 0.002),
        # a second, shorter layer for volume
        (-4, 70, -0.042, 0.030, 0.020, 0.0), (6, 70, 0.012, 0.032, 0.020, 0.0), (14, 68, 0.050, 0.028, 0.019, 0.0),
    ]
    for th, el, tx, ty, w, sw in locks:
        d0 = sph(th, el)
        tip_dir = nrm(np.array([tx, ty, -0.09]))
        mid = slerp(d0, tip_dir, 0.55)
        pts = []
        for i in range(12):
            t = i / 11
            d = slerp(d0, tip_dir, t)
            off = 0.008 + 0.010 * math.sin(math.pi * min(1, t * 1.2)) + 0.006 * t * t
            q = on_head(d, off)
            q = q + np.array([sw, 0, 0]) * t * t
            pts.append(q)
        pts = np.array(pts)
        strand(p, pts, w * 0.5, 0.0055, out_center=HC, segs=6, taper=1.2, tip=0.04, curl=0.25)
    p.mods = [("subsurf", 1)]
    return p


@part("hair")
def hair_side_locks():
    p = Part("hair_sides", MAT["hair"], w_rigid("head"))
    for s in (-1, 1):
        # long face-framing locks, in front of the ears, down past the jaw
        for k, (dz, ln, w, bend) in enumerate([(-0.052, 0.155, 0.013, 0.012), (-0.036, 0.170, 0.015, 0.010),
                                               (-0.018, 0.150, 0.014, 0.006), (-0.004, 0.120, 0.012, 0.004)]):
            root = on_head(sph(s * (58 + k * 12), 38), 0.008)
            temple = on_head(sph(s * (72 + k * 10), 2), 0.012 + 0.003 * k)
            x_out = s * (0.088 + 0.004 * k)
            pts = [root, temple,
                   np.array([x_out, HC[1] - 0.05, HC[2] + dz]),
                   np.array([x_out - s * bend, HC[1] + 0.06 - ln, HC[2] + dz - 0.012]),
                   np.array([x_out - s * bend * 2.2, HC[1] + 0.02 - ln, HC[2] + dz - 0.02])]
            path = catmull(pts, 16)
            strand(p, path, w * 0.55, 0.005, out_center=HC + [0, -0.04, 0], segs=6, taper=1.0, tip=0.05, curl=0.2)
        # thin wisps by the ear
        for k in range(2):
            root = on_head(sph(s * (96 + 10 * k), 10), 0.008)
            pts = [root, root + [s * 0.004, -0.04, -0.004], root + [s * 0.002, -0.08, -0.012 + 0.006 * k],
                   root + [-s * 0.006, -0.11 + 0.02 * k, -0.02]]
            strand(p, catmull(pts, 16), 0.0035, 0.0022, out_center=HC, segs=6, taper=1.0, tip=0.1)
    p.mods = [("subsurf", 1)]
    return p


@part("hair")
def hair_bun():
    p = Part("hair_bun", MAT["hair"], w_rigid("bun"))
    rng = np.random.default_rng(21)
    ax = BUN_AXIS
    B = K.basis_from(ax, up=(0, 0, 1))      # columns x, y, z(=axis)
    bx, by = B[:, 0], B[:, 1]
    top = BAND_C + ax * BAND_H * 0.5
    bun_c = top + ax * 0.03
    # the knot: loops of thick clumps wrapped round the top of the band
    for k in range(9):
        a0 = k / 9 * K.TAU + rng.uniform(-0.2, 0.2)
        pts = []
        for i in range(11):
            t = i / 10
            a = a0 + t * 2.4
            r = 0.03 + 0.016 * math.sin(math.pi * t)
            h = 0.004 + 0.03 * t
            pts.append(top + bx * math.cos(a) * r + by * math.sin(a) * r + ax * h)
        strand(p, np.array(pts), 0.016, 0.009, out_center=bun_c - ax * 0.01, segs=6, taper=2.5, tip=0.25)
    # the spiky ends fanning up and back out of the knot
    for k in range(13):
        a = k / 13 * K.TAU + rng.uniform(-0.25, 0.25)
        lean = rng.uniform(0.35, 0.95)
        L = rng.uniform(0.055, 0.085)
        root = bun_c + ax * 0.012 + (bx * math.cos(a) + by * math.sin(a)) * 0.012
        out = nrm(ax * (1 - lean * 0.6) + (bx * math.cos(a) + by * math.sin(a)) * lean)
        pts = [root, root + out * L * 0.4 + ax * 0.01, root + out * L * 0.75 + ax * 0.005,
               root + out * L - ax * 0.012 * lean]
        strand(p, catmull(pts, 12), 0.008, 0.0045, out_dirs=nrm(np.cross(out, np.cross(ax, out)) + 1e-6), segs=6, taper=1.0, tip=0.04)
    p.mods = [("subsurf", 1)]
    return p


@part("hair")
def hair_band():
    p = Part("hair_band", MAT["gold"], w_rigid("bun"))
    ax = BUN_AXIS
    B = K.basis_from(ax, up=(0, 0, 1))
    # an engraved gold cuff: a lathe in the band's frame
    prof = [(BAND_R - 0.001, -BAND_H / 2), (BAND_R + 0.003, -BAND_H / 2 + 0.002), (BAND_R + 0.0035, -BAND_H / 2 + 0.006),
            (BAND_R + 0.002, -0.004), (BAND_R + 0.003, 0.0), (BAND_R + 0.002, 0.004),
            (BAND_R + 0.0035, BAND_H / 2 - 0.006), (BAND_R + 0.003, BAND_H / 2 - 0.002), (BAND_R - 0.001, BAND_H / 2)]
    q = Part("tmp", MAT["gold"])
    lathe(q, prof, 32)
    P = np.array(q.verts)
    # lathe is about +y; rotate into the band's frame (y -> axis)
    Rm = np.stack([B[:, 0], B[:, 2], -B[:, 1]], axis=1)
    q.verts = (P @ Rm.T + BAND_C).tolist()
    p.merge(q)
    # little studs round the middle
    for k in range(10):
        a = k / 10 * K.TAU
        c = BAND_C + (B[:, 0] * math.cos(a) + B[:, 1] * math.sin(a)) * (BAND_R + 0.0045)
        ellipsoid(p, c, 0.0022, 8, 6)
    p.mods = [("subsurf", 1)]
    return p


# ===================================================================== outfit: upper body

def w_sleeve(side):
    arm = w_arm(side)

    def f(P):
        W = arm(P)
        # the top of the sleeve, where it meets the shoulder, rides partly on the chest
        top = smooth(1.12, 1.2, P[:, 1]) * smooth(0.16, 0.11, np.abs(P[:, 0])) * 0.6
        out = {k: v * (1 - top) for k, v in W.items()}
        out["spine"] = top
        return out
    return f


def w_spine_neck(P):
    t = smooth(1.27, 1.33, P[:, 1]) * 0.5
    return {"spine": 1 - t, "head": t}


@part("outfit")
def tunic():
    p = Part("tunic", MAT["tunic"], w_torso)
    ys = np.linspace(0.955, 1.24, 30)
    rings = [torso_at(y, 56, grow=0.0055 + 0.004 * smooth(1.2, 1.24, y)) for y in ys]
    R = np.array(rings)
    # soft folds under the bust and at the waist
    a = np.linspace(0, K.TAU, 56, endpoint=False)
    for i, y in enumerate(ys):
        f = 0.0015 * np.sin(a * 9 + y * 40) * smooth(1.08, 0.97, y)
        R[i, :, 0] += f * np.sin(a)
        R[i, :, 2] -= f * np.cos(a)
    U = np.stack(np.meshgrid(np.linspace(0, 1, 57), np.linspace(0, 1, 30)), axis=-1)
    loft(p, R, U=U)
    p.mods = [("subsurf", 1)]
    return p


@part("outfit")
def sleeves():
    out = []
    for side in ("l", "r"):
        s = -1 if side == "l" else 1
        p = Part("sleeve_" + side, MAT["white"], w_sleeve(side))
        path = arm_path(side)[0:13]
        t = np.linspace(0, 1, len(path))
        # a gathered puff: full at the shoulder, cinched above the elbow
        r = 0.044 + 0.022 * np.sin(np.clip(t * 1.15, 0, 1) * math.pi) ** 0.8
        r[-2:] = [0.043, 0.041]

        def gathers(ang, i, n=len(path)):
            tt = i / (n - 1)
            return 1 + 0.06 * np.sin(ang * 9) * math.sin(math.pi * tt) + 0.03 * np.sin(ang * 5 + 1)
        sweep(p, path, r, r * 0.96, segs=28, shape=gathers, out_dirs=(0, 0, -1))
        p.mods = [("solidify", 0.003, -1), ("subsurf", 1)]
        out.append(p)
        # the blue cuff band and its gold trim
        q = Part("sleeve_cuff_" + side, MAT["blue"], w_sleeve(side))
        cpath = arm_path(side)[10:15]
        sweep(q, catmull(cpath, 6), 0.046, 0.045, segs=32, out_dirs=(0, 0, -1))
        q.mods = [("solidify", 0.003, -1), ("subsurf", 1)]
        out.append(q)
        g = Part("sleeve_trim_" + side, MAT["gold"], w_sleeve(side))
        for k in (10, 14):
            c = arm_path(side)[k]
            d = nrm(arm_path(side)[k + 1] - arm_path(side)[k - 1])
            torus(g, c, 0.047, 0.0022, 40, 6, basis=K.basis_from(d, up=(0, 0, -1)) @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]]))
        out.append(g)
    return out


@part("outfit")
def armband_left():
    """A navy band with a gold plate round the left upper arm, under the sleeve."""
    side = "l"
    path = arm_path(side)
    p = Part("armband", MAT["navy"], w_arm(side))
    seg = catmull(path[14:18], 8)
    sweep(p, seg, 0.037, 0.036, segs=32, out_dirs=(0, 0, -1), cap0=False)
    p.mods = [("solidify", 0.004, 1), ("subsurf", 1)]
    g = Part("armband_gold", MAT["gold"], w_arm(side))
    for k in (14, 17):
        c = path[k]
        d = nrm(path[k + 1] - path[k - 1])
        torus(g, c, 0.040, 0.0018, 36, 6, basis=K.basis_from(d, up=(0, 0, -1)) @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]]))
    # the plate: a gold diamond on the outer side with a teal stone
    c = path[15] + np.array([-0.041, 0, -0.005])
    Bm = K.basis_from(np.array([-1.0, 0, -0.1]))
    gem(g, c, (0.012, 0.018), Bm, facets=4, mat=MAT["gold"], depth=(0.25, 0.3))
    gem(g, c + np.array([-0.003, 0, 0]), (0.005, 0.007), Bm, facets=4, mat=MAT["gem_teal"], depth=(0.5, 0.2))
    return [p, g]


@part("outfit")
def pauldron_right():
    """An ornate bronze shoulder guard with gold rims over the right shoulder."""
    sh = jv("sh_r")
    out = []
    p = Part("pauldron", MAT["bronze"], w_rigid("sh_r"))
    g = Part("pauldron_gold", MAT["gold"], w_rigid("sh_r"))
    c = sh + np.array([0.0, 0.03, 0.0])
    for k, (rad, lo, hi, dy) in enumerate([(0.085, 18, 70, 0.0), (0.078, 50, 95, -0.028)]):
        rows = []
        for el in np.linspace(math.radians(hi), math.radians(lo), 8):
            row = []
            for az in np.linspace(math.radians(-80), math.radians(80), 18):
                # a cap centred on +x (outward), spanning front to back
                d = np.array([math.cos(el), math.sin(el), 0.0])
                d = K.rot_y(az) @ d if False else np.array([math.cos(el) * math.cos(az), math.sin(el), -math.cos(el) * math.sin(az)])
                d = np.array([d[0] * 0.95, d[1], d[2] * 1.05])
                row.append(c + np.array([0, dy, 0]) + d * rad)
            rows.append(row)
        R = np.array(rows)
        p.add_grid(R, flip=True)
        # gold rim round the lower edge and the two sides
        sweep(g, catmull(R[-1], 30), 0.0035, 0.0035, segs=6, cap0=True, cap1=True)
        sweep(g, catmull(R[:, 0], 12), 0.0028, 0.0028, segs=6, cap0=True, cap1=True)
        sweep(g, catmull(R[:, -1], 12), 0.0028, 0.0028, segs=6, cap0=True, cap1=True)
    # a gold swirl medallion on top
    top = c + np.array([0.05, 0.065, 0.0])
    Bm = K.basis_from(np.array([0.6, 1.0, 0.0]))
    torus(g, top, 0.016, 0.003, 24, 6, basis=Bm @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]]))
    gem(g, top + np.array([0.003, 0.004, 0]), (0.008, 0.008), Bm, facets=8, mat=MAT["gem_amber"], depth=(0.4, 0.3))
    p.mods = [("solidify", 0.004, 1), ("subsurf", 1)]
    g.mods = [("subsurf", 1)]
    return [p, g]


@part("outfit")
def hood_cowl():
    """The hood, down: a soft rolled cowl round the neck and shoulders, opening
    to a V at the front, with the hood itself folded at the back."""
    p = Part("hood", MAT["hood"], w_spine_neck)
    m = 64
    rows = 14
    ang = np.linspace(-math.pi, math.pi, m)            # open at the front centre
    R = np.zeros((rows, m, 3))
    for j, a in enumerate(ang):
        fa = abs(a)
        front = math.cos(a)                              # 1 front, -1 back
        hem = np.interp(fa, [0, 0.35, 0.8, 1.57, 2.4, math.pi], [1.205, 1.185, 1.16, 1.15, 1.10, 1.075])
        top_y = 1.288 - 0.04 * max(0, front) ** 2
        for i in range(rows):
            t = i / (rows - 1)
            y = lerp(top_y, hem, t) + 0.012 * math.sin(math.pi * t)
            hw, df, db = torso_dims(min(y, 1.24))
            neck_r = 0.054
            if y > 1.22:
                k = smooth(1.22, 1.288, y)
                hw, df, db = lerp(hw, neck_r, k), lerp(df, neck_r, k), lerp(db, neck_r + 0.01, k)
            bulge = 0.016 + 0.02 * math.sin(math.pi * t) ** 0.7 + 0.012 * t
            sx = abs(math.sin(a)) ** 3 * smooth(1.24, 1.16, y) * 0.035   # over the sleeve tops
            x = math.sin(a) * (hw + bulge + sx)
            z = -math.cos(a) * ((df if front > 0 else db) + bulge)
            fold = 0.006 * math.sin(a * 11 + t * 2.5) * t
            x += fold * math.sin(a)
            z -= fold * math.cos(a)
            R[i, j] = (x, y, z)
    # pull the two front edges in toward the brooch
    for j, a in enumerate(ang):
        fa = abs(a)
        k = smooth(0.55, 0.0, fa)
        for i in range(rows):
            t = i / (rows - 1)
            tgt = np.array([0.0, R[i, j, 1], R[i, j, 2]])
            R[i, j] = lerp(R[i, j], tgt, k * 0.55 * smooth(0.2, 1.0, t))
    U = np.stack(np.meshgrid(np.linspace(0, 4, m), np.linspace(0, 1, rows)), axis=-1)
    p.add_grid(R, U, flip=False)
    p.mods = [("solidify", 0.007, 1), ("subsurf", 1)]
    out = [p]
    # the hood itself, lying folded behind the neck
    h = Part("hood_back", MAT["hood"], w_rigid("spine"))

    def sag(P):
        P = P.copy()
        P[..., 1] = np.where(P[..., 1] < 0, P[..., 1] * 0.55, P[..., 1])
        P[..., 2] = P[..., 2] + 0.25 * (P[..., 1] < 0) * P[..., 1] ** 2
        return P
    ellipsoid(h, (0.0, 1.235, 0.118), (0.085, 0.07, 0.05), 28, 16, deform=sag)
    h.mods = [("subsurf", 1)]
    out.append(h)
    # its gold-trimmed front edges
    g = Part("hood_trim", MAT["gold"], w_spine_neck)
    for j in (1, m - 2):
        edge = R[:, j] + np.array([0, 0, -0.004])
        sweep(g, catmull(edge, 20), 0.0025, 0.0025, segs=6, cap0=True, cap1=True)
    # little gold corner ornaments, as in the reference
    for s in (-1, 1):
        c = R[rows // 2, 3 if s < 0 else m - 4] + np.array([0, 0, -0.006])
        gem(g, c, (0.007, 0.012), K.basis_from(np.array([0, 0, -1.0])), facets=4, mat=MAT["gold"], depth=(0.3, 0.2))
    out.append(g)
    return out


@part("outfit")
def scarf_tails():
    out = []
    # one down the front of the left shoulder (rides on the chest), one down the back (swings)
    for name, bones, pts, w in (
            ("scarf_front", w_rigid("spine"), [(-0.095, 1.215, -0.055), (-0.12, 1.12, -0.088), (-0.125, 1.02, -0.09), (-0.118, 0.94, -0.085)], 0.022),
            ("scarf_back", w_rigid("scarf_tail"), [(-0.07, 1.17, 0.125), (-0.09, 1.05, 0.13), (-0.10, 0.93, 0.13), (-0.105, 0.83, 0.125)], 0.024)):
        p = Part(name, MAT["hood"], bones)
        path = catmull(pts, 20)
        n = len(path)
        ww = np.linspace(w, w * 0.8, n)
        ribbon(p, path, ww, out_center=np.array([0.0, 1.0, 0.0]), twist=np.linspace(0, 0.5, n))
        p.mods = [("solidify", 0.003, 0), ("subsurf", 1)]
        out.append(p)
    return out


@part("outfit")
def choker():
    p = Part("choker", MAT["navy"], w_neck)
    y = 1.302
    a = np.linspace(0, K.TAU, 41)
    path = np.stack([np.sin(a) * 0.0405, np.full(41, y), -np.cos(a) * 0.0395 + 0.001], axis=1)
    sweep(p, path, 0.0065, 0.0024, segs=10, out_center=np.array([0, y, 0.0]))
    g = Part("choker_charm", MAT["silver"], w_neck)
    c = np.array([0.0, y - 0.012, -0.043])
    torus(g, c + [0, 0.008, 0], 0.003, 0.0011, 12, 5, basis=np.eye(3) @ np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]]), mat=MAT["gold"])
    gem(g, c - [0, 0.002, 0], (0.0055, 0.011), K.basis_from(np.array([0, 0.15, -1.0])), facets=4, mat=MAT["gem_clear"], depth=(0.45, 0.45))
    return [p, g]


@part("outfit")
def brooch():
    g = Part("brooch", MAT["gold"], w_rigid("spine"))
    c = np.array([0.0, 1.198, -0.106])
    Bm = K.basis_from(np.array([0, 0.25, -1.0]))
    # a rounded gold rhombus frame with a stone
    prof = np.array([[0, 0.019], [0.016, 0], [0, -0.019], [-0.016, 0]])
    loop = catmull(np.vstack([prof, prof[:1]]), 40)
    loop3 = c + np.stack([loop[:, 0], loop[:, 1], np.zeros(len(loop))], axis=1) @ Bm.T
    sweep(g, loop3, 0.0032, 0.0026, segs=8, out_center=c)
    gem(g, c, (0.010, 0.013), Bm, facets=4, mat=MAT["gold"], depth=(0.15, 0.25))
    gem(g, c - Bm[:, 2] * 0.002, (0.0065, 0.009), Bm, facets=8, mat=MAT["gem_amber"], depth=(0.5, 0.3))
    g.mods = [("subsurf", 1)]
    return g


@part("outfit")
def chest_gem():
    """The big teal gem at the sternum in its gold setting, and its drop."""
    g = Part("chest_gem", MAT["gold"], w_rigid("spine"))
    y = 1.118
    z = -torso_dims(y)[1] - 0.012 - 0.015
    c = np.array([0.0, y, z])
    Bm = K.basis_from(np.array([0, -0.1, -1.0]))
    prof = np.array([[0, 0.026], [0.017, 0], [0, -0.026], [-0.017, 0]])
    loop = np.vstack([prof, prof[:1]])
    loop = np.vstack([np.linspace(loop[i], loop[i + 1], 8, endpoint=False) for i in range(4)] + [loop[:1]])
    loop3 = c + np.stack([loop[:, 0], loop[:, 1], np.zeros(len(loop))], axis=1) @ Bm.T
    sweep(g, loop3, 0.0028, 0.0028, segs=6, out_center=c)
    gem(g, c, (0.016, 0.024), Bm, facets=4, mat=MAT["gem_teal"], depth=(0.35, 0.3))
    # prongs and a small drop below
    d = c + np.array([0, -0.04, 0.004])
    sweep(g, np.array([c + [0, -0.026, 0], d + [0, 0.008, 0]]), 0.0012, segs=5)
    gem(g, d, (0.006, 0.011), Bm, facets=4, mat=MAT["gem_teal"], depth=(0.4, 0.4))
    return g


# ===================================================================== outfit: waist

def hip_ring(y, grow, m=64, tilt_x=0.0):
    r = torso_at(y, m, grow=grow, bust=False)
    return r


@part("outfit")
def corset():
    p = Part("corset", MAT["leather_dk"], w_torso)
    ys = np.linspace(0.952, 1.032, 8)
    R = np.array([torso_at(y, 64, grow=0.011, bust=False) for y in ys])
    # the top edge rises a little at the sides
    a = np.linspace(0, K.TAU, 64, endpoint=False)
    R[-1, :, 1] += 0.012 * np.sin(a) ** 2
    R[-2, :, 1] += 0.008 * np.sin(a) ** 2
    loft(p, R)
    p.mods = [("solidify", 0.003, 1), ("subsurf", 1)]
    g = Part("corset_trim", MAT["gold"], w_torso)
    sweep(g, np.vstack([R[-1], R[-1][:1]]) * [1.015, 1, 1.015], 0.0022, segs=6, out_center=np.array([0, 1.04, 0]))
    # lacing studs down the front
    for y in np.linspace(0.96, 1.03, 5):
        z = -torso_dims(y)[1] - 0.014
        for s in (-1, 1):
            ellipsoid(g, (s * 0.012, y, z), 0.0025, 8, 6)
    return [p, g]


def belt_loop(y_front, y_back, tilt, grow, m=72):
    """A closed belt path round the hips: y at front/back and a left-right tilt."""
    a = np.linspace(0, K.TAU, m, endpoint=False)
    pts = []
    for ai in a:
        y = lerp(y_front, y_back, (1 - math.cos(ai)) / 2) + tilt * math.sin(ai)
        hw, df, db = torso_dims(y)
        x = math.sin(ai) * (hw + grow)
        z = -math.cos(ai) * ((df if math.cos(ai) > 0 else db) + grow)
        pts.append((x, y, z))
    P = np.array(pts)
    return np.vstack([P, P[:1]])


@part("outfit")
def belts():
    out = []
    specs = [("belt_upper", MAT["belt"], 0.978, 0.985, 0.0, 0.024, 0.016),
             ("belt_lower", MAT["belt_dk"], 0.935, 0.955, 0.03, 0.030, 0.014)]
    for name, mat, yf, yb, tilt, grow, hw in specs:
        p = Part(name, mat, w_rigid("hips"))
        path = belt_loop(yf, yb, tilt, grow)
        ribbon(p, path, hw, out_center=np.array([0, (yf + yb) / 2, 0]))
        p.mods = [("solidify", 0.0045, 1), ("subsurf", 1)]
        out.append(p)
    # upper belt: a big gold ring buckle and diamond studs
    g = Part("belt_gold", MAT["gold"], w_rigid("hips"))
    path = belt_loop(0.978, 0.985, 0.0, 0.03)
    front = path[0] + np.array([0, 0, -0.006])
    Bf = K.basis_from(np.array([0, 0, -1.0]))
    rot = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]])
    torus(g, front, 0.019, 0.0035, 32, 8, basis=Bf @ rot)
    torus(g, front, 0.010, 0.0022, 24, 6, basis=Bf @ rot)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        d = Bf @ np.array([math.cos(a), math.sin(a), 0])
        sweep(g, np.array([front + d * 0.011, front + d * 0.018]), 0.0015, segs=5)
    gem(g, front + np.array([0, 0, -0.002]), (0.0055, 0.0055), Bf, facets=8, mat=MAT["gem_amber"], depth=(0.5, 0.2))
    for k in (-10, -6, 6, 10, 18, 26, 34, 46, 54, 62):
        q = path[k % 72]
        n = nrm(np.array([q[0], 0, q[2]]))
        gem(g, q + n * 0.004, (0.0045, 0.0065), K.basis_from(n), facets=4, mat=MAT["gold"], depth=(0.3, 0.2))
    # lower belt: a square buckle at her right front
    path2 = belt_loop(0.935, 0.955, 0.03, 0.036)
    q = path2[10]
    n = nrm(np.array([q[0], 0, q[2]]))
    Bq = K.basis_from(n)
    loop = np.array([[-0.014, -0.017], [0.014, -0.017], [0.014, 0.017], [-0.014, 0.017], [-0.014, -0.017]])
    loop = np.vstack([np.linspace(loop[i], loop[i + 1], 6, endpoint=False) for i in range(4)] + [loop[:1]])
    sweep(g, q + np.stack([loop[:, 0], loop[:, 1], np.zeros(len(loop))], axis=1) @ Bq.T, 0.0028, segs=6, out_center=q)
    sweep(g, np.array([q + Bq @ [0, -0.015, 0.002], q + Bq @ [0, 0.015, 0.002]]), 0.0016, segs=5)
    out.append(g)
    return out


@part("outfit")
def pouches():
    out = []
    # the big pouch on her left hip, with a gold-framed lens on the flap
    for name, c, size, side, emblem in (("pouch_big", np.array([-0.168, 0.9, -0.05]), (0.042, 0.10, 0.085), -1, "lens"),
                                         ("pouch_small", np.array([0.158, 0.915, -0.03]), (0.03, 0.062, 0.058), 1, "diamond")):
        Bm = K.rot_y(side * -0.35)
        p = Part(name, MAT["leather"], w_rigid("hips"))
        box(p, c, size, basis=Bm)
        p.mods = [("bevel", 0.006, 3), ("subsurf", 1)]
        f = Part(name + "_flap", MAT["leather_dk"], w_rigid("hips"))
        fc = c + Bm @ np.array([side * 0.004, size[1] * 0.22, 0])
        box(f, fc, (size[0] + 0.008, size[1] * 0.55, size[2] + 0.006), basis=Bm)
        f.mods = [("bevel", 0.005, 3), ("subsurf", 1)]
        g = Part(name + "_gold", MAT["gold"], w_rigid("hips"))
        out_n = Bm @ np.array([side * 1.0, 0, 0])
        ec = fc + out_n * (size[0] / 2 + 0.006) + np.array([0, -0.006, 0])
        Be = K.basis_from(out_n)
        rot = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]])
        if emblem == "lens":
            torus(g, ec, 0.017, 0.0035, 32, 8, basis=Be @ rot)
            torus(g, ec, 0.022, 0.0016, 32, 6, basis=Be @ rot)
            lens = Part(name + "_lens", MAT["gem_clear"], w_rigid("hips"))
            ellipsoid(lens, ec, (0.014, 0.014, 0.014), 20, 10,
                      deform=lambda P: np.concatenate([P[..., :2], P[..., 2:] * 0.3], axis=-1) @ Be.T if False else P)
            Pl = np.array(lens.verts) - ec
            Pl = Pl - out_n * (Pl @ out_n)[:, None] * 0.7
            lens.verts = (Pl + ec).tolist()
            out.append(lens)
        else:
            gem(g, ec, (0.012, 0.016), Be, facets=4, mat=MAT["gold"], depth=(0.2, 0.2))
            gem(g, ec + out_n * 0.002, (0.005, 0.007), Be, facets=4, mat=MAT["gem_teal"], depth=(0.5, 0.2))
        # a strap and buckle down the front of the flap
        sb = fc + out_n * (size[0] / 2 + 0.005) + np.array([0, -size[1] * 0.3, 0])
        out += [p, f, g]
    return out


@part("outfit")
def belt_charms():
    """The gold knot, the teal crystal and the tassel hanging at the front."""
    g = Part("charms", MAT["gold"], w_rigid("hips"))
    base = np.array([-0.045, 0.955, -torso_dims(0.955)[1] - 0.04])
    Bf = K.basis_from(np.array([0, 0, -1.0]))
    rot = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]])
    for k in range(5):
        a = k / 5 * K.TAU
        c = base + Bf @ np.array([math.cos(a) * 0.008, math.sin(a) * 0.008, 0])
        torus(g, c, 0.0065, 0.0022, 16, 6, basis=Bf @ rot)
    # crystal on a gold cap
    cr = base + np.array([0.012, -0.045, -0.004])
    sweep(g, np.array([base + [0.006, -0.008, 0], cr + [0, 0.02, 0]]), 0.0012, segs=5)
    lathe(g, [(0.001, 0.026), (0.006, 0.02), (0.0065, 0.016), (0.004, 0.012)], 10, center=cr, cap0=True)
    c = Part("crystal", MAT["gem_teal"], w_rigid("hips"))
    gem(c, cr - [0, 0.008, 0], (0.007, 0.024), K.basis_from(np.array([0, 0, -1.0])), facets=6, depth=(0.6, 0.6))
    # tassel
    t = Part("tassel", MAT["tassel"], w_rigid("hips"))
    tb = base + np.array([-0.018, -0.015, 0.002])
    lathe(g, [(0.0015, 0.0), (0.0055, -0.004), (0.006, -0.012), (0.0045, -0.016)], 12, center=tb, cap0=True, cap1=True)
    rng = np.random.default_rng(3)
    for k in range(14):
        a = k / 14 * K.TAU
        r0 = 0.0045
        p0 = tb + [math.cos(a) * r0, -0.014, math.sin(a) * r0]
        p1 = p0 + [math.cos(a) * 0.004, -0.045 - rng.uniform(0, 0.01), math.sin(a) * 0.004]
        strand(t, catmull([p0, (p0 + p1) / 2 + [0, 0, 0], p1], 6), 0.0016, 0.0012, segs=5, out_center=tb + [0, -0.02, 0], tip=0.4)
    return [g, c, t]


# ===================================================================== outfit: skirt and panels

SKIRT_TOP = 0.985
SKIRT_PLEATS = 24


def skirt_point(t, a, y_hem_off=0.0, grow=0.0):
    """A point on the skirt surface: t 0 at the waistband, 1 at the hem."""
    y_top = SKIRT_TOP
    hem = 0.655 - 0.03 * (1 - math.cos(a)) / 2       # a little longer at the back
    y = lerp(y_top, hem + y_hem_off, t)
    hy = max(y, 0.86)
    hw, df, db = torso_dims(hy)
    flare = 0.07 * smooth(0.0, 1.0, t) ** 1.2
    flare_z = 0.04 * smooth(0.0, 1.0, t) ** 1.2
    x = math.sin(a) * (hw + 0.026 + flare + grow)
    z = -math.cos(a) * ((df if math.cos(a) > 0 else db) + 0.026 + flare_z + grow)
    return np.array([x, y, z])


@part("outfit")
def skirt():
    p = Part("skirt", MAT["skirt"], w_skirt)
    n_a = SKIRT_PLEATS * 6
    rows = 20
    R = np.zeros((rows, n_a + 1, 3))
    U = np.zeros((rows, n_a + 1, 2))
    for j in range(n_a + 1):
        u = j / n_a
        a = u * K.TAU
        pu = (u * SKIRT_PLEATS) % 1.0
        # knife pleats: a sawtooth depth; pointed hem per panel
        saw = (pu - 0.5)
        tri = 1 - abs(2 * pu - 1)
        for i in range(rows):
            t = i / (rows - 1)
            depth = 0.010 * smooth(0.0, 0.5, t) * saw
            q = skirt_point(t, a, y_hem_off=-0.035 * tri * smooth(0.8, 1.0, t), grow=depth)
            R[i, j] = q
            U[i, j] = (u, t)
    p.add_grid(R, U, flip=False)
    p.mods = [("solidify", 0.003, 1)]
    return p


def panel_sheet(name, mat, a_center, width_top, width_bot, y_top, length, grow, bones, point=0.03, slant=0.0, rows=18, cols=8):
    """A flat panel hanging over the skirt: centred at angle a_center on the
    skirt's surface (pushed out by grow), pointed at the bottom."""
    p = Part(name, mat, bones)
    R = np.zeros((rows, cols, 3))
    U = np.zeros((rows, cols, 2))
    for i in range(rows):
        t = i / (rows - 1)
        for j in range(cols):
            u = j / (cols - 1)
            w = lerp(width_top, width_bot, t)
            # angular half-width from metric width at this radius
            q0 = skirt_point(0.5, a_center)
            rad = max(np.linalg.norm(q0[[0, 2]]), 0.1)
            a = a_center + (u - 0.5) * 2 * w / rad
            y_off = -point * (1 - abs(2 * u - 1)) * smooth(0.85, 1.0, t) + slant * (u - 0.5) * t
            y = y_top - length * t
            tt = (SKIRT_TOP - y) / (SKIRT_TOP - 0.655)
            q = skirt_point(max(tt, 0.0), a, grow=grow + 0.004 * math.sin(u * math.pi))
            q[1] = y + y_off
            R[i, j] = q
            U[i, j] = (u, t)
    p.add_grid(R, U, flip=False)
    p.mods = [("solidify", 0.0025, 1), ("subsurf", 1)]
    return p


@part("outfit")
def apron_and_tabard():
    return [
        panel_sheet("apron", MAT["apron"], 0.16, 0.058, 0.064, 0.965, 0.33, 0.016, w_skirt, point=0.0, slant=-0.06),
        panel_sheet("tabard", MAT["tabard"], -0.30, 0.028, 0.028, 0.95, 0.33, 0.024, w_skirt, point=0.035),
    ]


def w_back_panel(P):
    W = w_skirt(P)
    sway = smooth(0.9, 0.7, P[:, 1]) * 0.6
    out = {k: v * (1 - sway) for k, v in W.items()}
    out["skirt_back"] = sway
    return out


@part("outfit")
def back_panels():
    return [
        panel_sheet("backpanel_l", MAT["backpanel"], -2.0, 0.034, 0.04, 0.95, 0.44, 0.012, w_back_panel, point=0.05),
        panel_sheet("backpanel_r", MAT["backpanel"], 2.0, 0.034, 0.04, 0.95, 0.44, 0.012, w_back_panel, point=0.05),
    ]


# ===================================================================== outfit: arms

@part("outfit")
def bracers():
    out = []
    for side in ("l", "r"):
        s = -1 if side == "l" else 1
        el, wr = jv("el_" + side), jv("wr_" + side)
        d = nrm(wr - el)
        path = catmull([el + d * 0.035, el + d * 0.09, wr + d * 0.005], 12)
        p = Part("bracer_" + side, MAT["leather_dk"], w_rigid("el_" + side))
        rr = np.linspace(0.037, 0.029, 12)
        sweep(p, path, rr, rr * 0.92, segs=24, out_dirs=(0, 0, -1), cap0=False)
        p.mods = [("solidify", 0.004, 1), ("subsurf", 1)]
        out.append(p)
        # three silver plates over the outer forearm, each edged in gold
        sv = Part("bracer_plates_" + side, MAT["silver"], w_rigid("el_" + side))
        gd = Part("bracer_gold_" + side, MAT["gold"], w_rigid("el_" + side))
        for k, (t0, t1) in enumerate(((0.05, 0.33), (0.36, 0.64), (0.67, 0.92))):
            seg = path[int(t0 * 11):int(t1 * 11) + 2]
            rows = []
            for q in catmull(seg, 5):
                row = []
                for az in np.linspace(-1.5, 1.7, 14):
                    # centred on the outer side (+s x), wrapping front and back
                    v = np.array([s * math.cos(az), 0, -math.sin(az)])
                    row.append(q + v * (0.041 - 0.0025 * k))
                rows.append(row)
            Rg = np.array(rows)
            sv.add_grid(Rg, flip=(s < 0))
            sweep(gd, catmull(Rg[0], 16), 0.0015, segs=5, cap0=True, cap1=True)
            sweep(gd, catmull(Rg[-1], 16), 0.0015, segs=5, cap0=True, cap1=True)
        sv.mods = [("solidify", 0.003, 1), ("subsurf", 1)]
        # the gem in a gold setting at the outer wrist
        gc = wr + np.array([s * 0.036, 0.022, -0.006])
        Bg = K.basis_from(np.array([s * 1.0, 0, -0.25]))
        rot = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]])
        torus(gd, gc, 0.011, 0.0025, 20, 6, basis=Bg @ rot)
        gem(gd, gc, (0.0095, 0.0095), Bg, facets=8, mat=MAT["gem_teal"], depth=(0.5, 0.3))
        for k in range(4):
            a = k * math.pi / 2
            v = Bg @ np.array([math.cos(a), math.sin(a), 0])
            gem(gd, gc + v * 0.014, (0.003, 0.005), K.basis_from(Bg[:, 2], up=v), facets=4, mat=MAT["gold"], depth=(0.3, 0.2))
        out += [sv, gd]
        # a leather guard over the back of the hand
        hg = Part("hand_guard_" + side, MAT["leather_dk"], w_rigid("el_" + side))
        rows = []
        for y in np.linspace(0.0, -0.07, 6):
            row = []
            for az in np.linspace(-1.1, 1.1, 9):
                w = 0.034 - 0.06 * abs(y) * 0.15
                row.append(wr + np.array([s * (0.0145 + 0.004 * math.cos(az)), y, -0.004 + math.sin(az) * w]))
            rows.append(row)
        hg.add_grid(np.array(rows), flip=(s < 0))
        hg.mods = [("solidify", 0.003, 1), ("subsurf", 1)]
        out.append(hg)
    return out


# ===================================================================== boots

LEG_T = [0, 0.12, 0.3, 0.45, 0.52, 0.6, 0.72, 0.9, 1.0]
LEG_RX = [0.085, 0.082, 0.07, 0.054, 0.049, 0.05, 0.052, 0.036, 0.032]
LEG_RY = [0.085, 0.08, 0.072, 0.058, 0.052, 0.054, 0.058, 0.04, 0.036]


def leg_at(side, y):
    """Centre and radii of the leg (leggings) at height y."""
    path = leg_path(side)
    t = np.linspace(0, 1, len(path))
    order = np.argsort(path[:, 1])
    tt = float(np.interp(y, path[order, 1], t[order]))
    c = np.array([np.interp(tt, t, path[:, k]) for k in range(3)])
    return c, float(np.interp(tt, LEG_T, LEG_RX)), float(np.interp(tt, LEG_T, LEG_RY))


def shaft_point(side, y, phi, off=0.0):
    """A point on the boot shaft at height y; phi 0 = front, + toward her outside."""
    s = -1 if side == "l" else 1
    c, rx, ry = leg_at(side, y)
    rx += 0.008 + off
    ry += 0.008 + off
    return c + np.array([s * math.sin(phi) * rx, 0.0, -math.cos(phi) * ry])


FOOT = np.array([
    # z (from the ankle), bottom y, top y, half-width
    [0.052, 0.034, 0.090, 0.022],
    [0.046, 0.031, 0.118, 0.032],
    [0.030, 0.029, 0.135, 0.037],
    [0.000, 0.026, 0.140, 0.039],
    [-0.040, 0.021, 0.110, 0.041],
    [-0.080, 0.016, 0.080, 0.043],
    [-0.112, 0.014, 0.062, 0.042],
    [-0.142, 0.013, 0.051, 0.037],
    [-0.163, 0.014, 0.043, 0.027],
    [-0.174, 0.018, 0.034, 0.013],
])


def foot_section(side, z, b, t, w, m=20, grow=0.0):
    a = np.linspace(0, K.TAU, m, endpoint=False)
    sq = 2.6
    s_, c_ = np.sin(a), np.cos(a)
    se = np.sign(s_) * np.abs(s_) ** (2 / sq)
    ce = np.sign(c_) * np.abs(c_) ** (2 / sq)
    ank = jv("ankle_" + side)
    cy = (b + t) / 2
    hh = (t - b) / 2 + grow
    return np.stack([ank[0] + se * (w + grow), cy + ce * hh, np.full(m, ank[2] + z)], axis=1)


@part("boots")
def boots():
    out = []
    for side in ("l", "r"):
        s = -1 if side == "l" else 1
        wl = w_leg(side)
        ank = jv("ankle_" + side)
        # foot
        p = Part("boot_foot_" + side, MAT["boot"], wl)
        F = catmull(FOOT, 22)
        R = np.array([foot_section(side, z, b, t, w) for z, b, t, w in F])
        base = loft(p, R, cap0=True, cap1=True)
        # the toe cap: faces in front of a curved seam get the cream leather
        P = np.array(p.verts)
        for fi, f in enumerate(p.faces):
            c = P[f].mean(axis=0)
            zr = c[2] - ank[2]
            if zr < -0.112 + 0.25 * (c[1] - 0.02) ** 1.0 * 0.0 - 0.6 * (c[1] - 0.03) * 0.15:
                p.fmat[fi] = p._mat_index(MAT["toe"])
        p.mods = [("subsurf", 1)]
        out.append(p)
        # sole and heel block
        q = Part("boot_sole_" + side, MAT["sole"], wl)
        Fs = catmull(FOOT, 22)
        rows = []
        for z, b, t, w in Fs:
            bb = 0.0 if z < 0.0 else 0.0
            rows.append(foot_section(side, z, b - 0.012, b + 0.004, w + 0.003, 16))
        loft(q, np.array(rows), cap0=True, cap1=True)
        box(q, ank + np.array([0, 0.016, 0.03]), (0.056, 0.032, 0.046))
        q.mods = [("bevel", 0.003, 2)]
        out.append(q)
        # shaft
        sh = Part("boot_shaft_" + side, MAT["boot"], wl)
        ys = np.linspace(0.105, 0.43, 22)
        rings = []
        for y in ys:
            c, rx, ry = leg_at(side, y)
            a = np.linspace(0, K.TAU, 28, endpoint=False)
            rr = 1 + 0.012 * np.sin(a * 5 + y * 30) * smooth(0.3, 0.15, y)  # a few creases at the ankle
            rings.append(c + np.stack([np.sin(a) * (rx + 0.008) * rr, np.zeros(28), -np.cos(a) * (ry + 0.008) * rr], axis=1))
        loft(sh, np.array(rings))
        sh.mods = [("subsurf", 1)]
        out.append(sh)
        # fur cuff
        fc = Part("boot_fur_" + side, MAT["fur"], wl)
        c, rx, ry = leg_at(side, 0.43)
        rng = np.random.default_rng(7 if s < 0 else 8)
        jag = rng.uniform(-1, 1, 64)

        def furshape(ang, i, jag=jag):
            k = np.interp((ang % K.TAU) / K.TAU * 64, np.arange(64), jag)
            return 1 + (0.035 * k if i < 2 else 0.012 * np.sin(ang * 17 + i))
        prof = [(0.030, -0.06), (0.036, -0.058), (0.040, -0.045), (0.042, -0.02), (0.041, 0.01),
                (0.038, 0.032), (0.031, 0.04), (0.024, 0.036)]
        prof = [(r + max(rx, ry) - 0.012, y) for r, y in prof]
        lathe(fc, prof, 48, center=c + [0, 0.0, 0.002], shape=furshape, scale_xz=(1.0, ry / rx), u_scale=4)
        # pull the bottom edge into ragged tufts
        P = np.array(fc.verts)
        low = P[:, 1] < c[1] - 0.05
        angs = np.arctan2(P[:, 0] - c[0], -(P[:, 2] - c[2]))
        P[low, 1] -= 0.012 * (0.5 + 0.5 * np.sin(angs[low] * 13)) + 0.004 * np.sin(angs[low] * 29)
        fc.verts = P.tolist()
        fc.mods = [("subsurf", 1)]
        out.append(fc)
        # strap bands with silver buckles
        st = Part("boot_straps_" + side, MAT["strap"], wl)
        sv = Part("boot_metal_" + side, MAT["silver"], wl)
        for y in (0.335, 0.215):
            a = np.linspace(0, K.TAU, 41)
            path = np.array([shaft_point(side, y, ai, 0.004) for ai in a])
            ribbon(st, path, 0.0115, out_center=leg_at(side, y)[0])
            bq = shaft_point(side, y, math.pi / 2, 0.009)
            n = nrm(bq - leg_at(side, y)[0])
            Bb = K.basis_from(n)
            loop = np.array([[-0.009, -0.013], [0.009, -0.013], [0.009, 0.013], [-0.009, 0.013], [-0.009, -0.013]])
            loop = np.vstack([np.linspace(loop[i], loop[i + 1], 5, endpoint=False) for i in range(4)] + [loop[:1]])
            sweep(sv, bq + np.stack([loop[:, 0], loop[:, 1], np.zeros(len(loop))], axis=1) @ Bb.T, 0.0022, segs=6, out_center=bq)
        # crossed straps between the bands
        for y0, y1 in ((0.322, 0.232), (0.2, 0.15)):
            for sgn in (-1, 1):
                ph = np.linspace(-1.25 * sgn, 1.25 * sgn, 18)
                yy = np.linspace(y0, y1, 18)
                path = np.array([shaft_point(side, y, phv, 0.003) for y, phv in zip(yy, ph)])
                ribbon(st, path, 0.0055, out_dirs=np.array([nrm(path[i] - leg_at(side, yy[i])[0]) for i in range(18)]))
        st.mods = [("solidify", 0.0025, 1), ("subsurf", 1)]
        out += [st]
        # the blue wrap above the ankle
        bw = Part("boot_wrap_" + side, MAT["hood"], wl)
        for k, y in enumerate((0.142, 0.128)):
            a = np.linspace(0, K.TAU, 41)
            path = np.array([shaft_point(side, y + 0.003 * math.sin(ai * 2 + k), ai, 0.006) for ai in a])
            sweep(bw, path, 0.0075, 0.0045, segs=8, out_center=leg_at(side, y)[0])
        bw.mods = [("subsurf", 1)]
        out.append(bw)
        # silver plate over the instep with its strap
        rows = []
        for z in np.linspace(-0.015, -0.07, 7):
            zz, b, t, w = [np.interp(z, FOOT[::-1, 0], FOOT[::-1, k]) for k in range(4)]
            sec = foot_section(side, z, b, t, w, 20, grow=0.004)
            top = sec[np.abs(sec[:, 1] - (b + t) / 2) < 1e9]
            sel = [i for i in range(20) if (sec[i, 1] - b) / (t - b) > 0.55]
            rows.append(sec[sel[:]])
        n_min = min(len(r) for r in rows)
        Rp = np.array([r[:n_min] for r in rows])
        sv.add_grid(Rp, flip=True)
        sv.mods = [("solidify", 0.002, 1), ("subsurf", 1)]
        out.append(sv)
        # a gold charm hanging at the front of the cuff
        gd = Part("boot_charm_" + side, MAT["gold"], wl)
        cq = shaft_point(side, 0.355, 0.0, 0.006)
        Bf = K.basis_from(np.array([0, 0, -1.0]))
        gem(gd, cq, (0.008, 0.014), Bf, facets=4, mat=MAT["gold"], depth=(0.3, 0.3))
        gem(gd, cq + [0, -0.024, -0.001], (0.005, 0.009), Bf, facets=4, mat=MAT["gem_clear"], depth=(0.5, 0.3))
        sweep(gd, np.array([cq + [0, -0.012, 0], cq + [0, -0.016, 0]]), 0.001, segs=5)
        out.append(gd)
    return out


# ===================================================================== building

def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.images, bpy.data.cameras, bpy.data.lights):
        for d in list(coll):
            if d.users == 0:
                coll.remove(d)


def seeker_collection():
    c = bpy.data.collections.get("Seeker")
    if c is None:
        c = bpy.data.collections.new("Seeker")
        bpy.context.scene.collection.children.link(c)
    return c


def assign_weights(obj, bones):
    if bones is None:
        return
    P = K.obj_positions(obj)
    W = bones(P) if callable(bones) else ({bones: np.ones(len(P))} if isinstance(bones, str) else bones)
    tot = sum(W.values())
    tot = np.where(np.asarray(tot) <= 1e-9, 1.0, tot)
    for b, w in W.items():
        w = np.asarray(w, dtype=np.float64) / tot
        g = obj.vertex_groups.get(b) or obj.vertex_groups.new(name=b)
        idx = np.nonzero(w > 1e-4)[0]
        for i in idx:
            g.add([int(i)], float(w[i]), "REPLACE")


def make_parts(fn):
    res = fn()
    if res is None:
        return []
    return res if isinstance(res, list) else [res]


# parts that keep their smoothing subdivision; everything else relies on smooth
# shading alone, which keeps the game mesh light
SUBSURF_KEEP = ("head", "body_", "hand_", "ear_", "hair_cap", "hair_bangs", "hair_sides", "hair_bun", "hood",
                "tunic", "sleeve_l", "sleeve_r", "boot_foot", "boot_fur", "pauldron", "pouch_", "scarf",
                "crystal", "apron", "tabard", "backpanel")


def lighten(p):
    if not any(p.name.startswith(k) for k in SUBSURF_KEEP) or p.name.endswith("_gold"):
        p.mods = [m for m in p.mods if m[0] != "subsurf"]
    return p


def build_part_objects(stage_filter=None):
    coll = seeker_collection()
    made = []
    for stage, fn in PARTS:
        if stage_filter and stage not in stage_filter:
            continue
        for p in make_parts(fn):
            o = K.to_object(lighten(p), coll)
            assign_weights(o, p.bones)
            made.append(o)
    return made


STAGES = ["body", "head", "face", "hair", "outfit", "boots", "gear"]
BONE_ORDER = ["hips", "spine", "head", "eye_l", "eye_r", "bun", "scarf_tail",
              "sh_l", "el_l", "grip_l", "sh_r", "el_r", "grip_r",
              "hip_l", "knee_l", "ankle_l", "hip_r", "knee_r", "ankle_r", "skirt_back"]


def _ctx(obj):
    return bpy.context.temp_override(object=obj, active_object=obj, selected_objects=[obj],
                                     selected_editable_objects=[obj])


def build_rig():
    """The armature: one bone per animation joint. Every bone points straight
    up with no roll, so in Godot each bone's rest is a plain translation and the
    game's joint rotations copy straight across."""
    coll = seeker_collection()
    old = bpy.data.objects.get("SeekerRig")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    ad = bpy.data.armatures.new("SeekerRig")
    rig = bpy.data.objects.new("SeekerRig", ad)
    coll.objects.link(rig)
    rig.show_in_front = True
    ad.display_type = "STICK"
    bpy.context.view_layer.objects.active = rig
    with _ctx(rig):
        bpy.ops.object.mode_set(mode="EDIT")
    for name in BONE_ORDER:
        eb = ad.edit_bones.new(name)
        h = K.g2b(np.array(J[name]))
        eb.head = h.tolist()
        eb.tail = (h + np.array([0, 0, 0.06 if name in ("hips", "spine", "head") else 0.03])).tolist()
        eb.roll = 0.0
        par = BONE_PARENT.get(name)
        if par:
            eb.parent = ad.edit_bones[par]
            eb.use_connect = False
    with _ctx(rig):
        bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def join_and_skin(rig):
    coll = seeker_collection()
    meshes = [o for o in coll.objects if o.type == "MESH"]
    target = meshes[0]
    with bpy.context.temp_override(object=target, active_object=target, selected_objects=meshes,
                                   selected_editable_objects=meshes):
        bpy.ops.object.join()
    target.name = "Seeker"
    target.data.name = "Seeker"
    # four influences at most, normalised
    with _ctx(target):
        bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
        bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    target.parent = rig
    mod = target.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    return target


def export_glb(path, mesh, rig):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    for o in bpy.data.objects:
        o.select_set(False)
    mesh.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False,
                              export_animations=False, export_skins=True, export_yup=True,
                              export_materials="EXPORT", export_image_format="WEBP", export_image_quality=88, export_tangents=True)


def finish(out_glb=None, out_blend=None):
    rig = build_rig()
    mesh = join_and_skin(rig)
    if out_glb:
        export_glb(out_glb, mesh, rig)
    if out_blend:
        bpy.ops.wm.save_as_mainfile(filepath=out_blend)
    return mesh, rig


def build_all(out_glb=None, out_blend=None, rig=True):
    clear_scene()
    build_materials()
    for st in STAGES:
        build_part_objects({st})
    if rig:
        finish(out_glb, out_blend)
    elif out_blend:
        bpy.ops.wm.save_as_mainfile(filepath=out_blend)


def frame_views(target=(0.0, 0.85, 0.0), dist=3.2, shading="MATERIAL"):
    """Point every 3D viewport at her, in material preview."""
    from mathutils import Vector, Euler
    for scr in bpy.data.screens:
        for area in scr.areas:
            if area.type != "VIEW_3D":
                continue
            sp = area.spaces[0]
            sp.shading.type = shading
            r3 = sp.region_3d
            r3.view_perspective = "PERSP"
            r3.view_location = Vector(K.g2b(np.array(target)).tolist())
            r3.view_rotation = Euler((math.radians(84), 0, math.radians(22))).to_quaternion()
            r3.view_distance = dist
            area.tag_redraw()


def live(interval=0.15, rig=True, out_glb=None):
    """Build in the open Blender UI one part at a time, so it can be watched."""
    clear_scene()
    build_materials()
    frame_views()
    queue = [fn for st in STAGES for (s, fn) in PARTS if s == st]
    coll = seeker_collection()

    def step():
        if not queue:
            if out_glb is not None or rig:
                finish(out_glb)
            print("Seeker: done")
            return None
        fn = queue.pop(0)
        for p in make_parts(fn):
            o = K.to_object(lighten(p), coll)
            assign_weights(o, p.bones)
        return interval
    bpy.app.timers.register(step, first_interval=0.5)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out_blend = None
    out_glb = None
    for i, a in enumerate(argv):
        if a == "--blend":
            out_blend = argv[i + 1]
        if a == "--out":
            out_glb = argv[i + 1]
    build_all(out_glb, out_blend)
