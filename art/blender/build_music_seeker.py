"""Builds the Music Seeker (the protagonist from the character sheet) in Blender
and exports assets/glade/music_seeker.glb.

    F:\\Blender\\blender.exe --background --python art/blender/build_music_seeker.py

A static, posed figure made from code: sculpted head with big storybook eyes,
dark hair pulled up into a high bun with bangs and side locks, a blue hooded
scarf and short cape with a brooch, white puff-sleeved shirt, brown laced
corset, crossed belts with pouches, a blue front panel with teal trim and
leather tassets, dark leggings, fur-cuffed boots with straps, leather bracers,
and a twisted wooden staff wrapped in a flowering vine, holding a glowing blue
crystal. About 1.65 m tall, facing Blender -Y (Godot +Z).

Vertex colours: R ambient occlusion, A glow mask (the crystal). Material names
are matched by scripts/test/glade_dresser.gd.
"""

import bpy
import math
import os
import random
import sys
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_glade_assets as G  # noqa: E402  (shared mesh helpers)

MB, tube, lathe, ellipsoid, leaf_quad = G.MB, G.tube, G.lathe, G.ellipsoid, G.leaf_quad
smoothstep, basis_from = G.smoothstep, G.basis_from
TAU = math.tau
UP = Vector((0, 0, 1))
OUT = os.path.join(G.OUT_DIR, "music_seeker.glb")
BLEND = os.path.join(HERE, "music_seeker.blend")

W = (1.0, 0.0, 0.0, 0.0)
GLOW = (1.0, 0.0, 0.5, 1.0)

MATS = [
    ("skin", (0.62, 0.42, 0.30), 0.55),
    ("hair", (0.05, 0.04, 0.05), 0.45),
    ("eye_white", (0.92, 0.9, 0.86), 0.2),
    ("iris", (0.35, 0.18, 0.08), 0.2),
    ("eye", (0.02, 0.015, 0.015), 0.2),
    ("lips", (0.62, 0.32, 0.28), 0.45),
    ("cloth_white", (0.85, 0.83, 0.78), 0.9),
    ("cloth_blue", (0.08, 0.2, 0.5), 0.85),
    ("trim_teal", (0.1, 0.45, 0.5), 0.6),
    ("gold", (0.8, 0.6, 0.25), 0.35),
    ("leather", (0.30, 0.17, 0.08), 0.7),
    ("leather_dark", (0.16, 0.09, 0.05), 0.7),
    ("leggings", (0.08, 0.08, 0.12), 0.8),
    ("fur", (0.75, 0.70, 0.62), 1.0),
    ("wood", (0.30, 0.20, 0.10), 0.8),
    ("vine", (0.18, 0.38, 0.12), 0.7),
    ("flower", (0.55, 0.35, 0.8), 0.6),
    ("crystal", (0.4, 0.8, 1.0), 0.1),
]
MI = {name: i for i, (name, _, _) in enumerate(MATS)}

mb = MB()  # the whole figure


def col_fn(c=W):
    return lambda *a: c


# ---------------------------------------------------------------- lofts

def loft(pts, rx, ry, side_ref, sides, mat, shape=None, cap0=False, cap1=False, col=W, flip=False):
    """Elliptical rings along a path. rx runs along side_ref (projected), ry
    along the other axis. shape(a, i) -> radius multiplier (a = ring angle)."""
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        s = (side_ref - t * side_ref.dot(t)).normalized()
        b = t.cross(s)
        ring = []
        for k in range(sides):
            a = TAU * k / sides
            m = shape(a, i) if shape else 1.0
            q = p + s * (math.cos(a) * rx[i] * m) + b * (math.sin(a) * ry[i] * m)
            ring.append(mb.vert(q, col))
        rings.append(ring)
    for i in range(n - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            f = (rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k])
            mb.face(f[::-1] if flip else f, mat)
    for cap, ring, p in ((cap0, rings[0], pts[0]), (cap1, rings[-1], pts[-1])):
        if cap:
            c = mb.vert(p, col)
            for k in range(sides):
                f = (ring[k], ring[(k + 1) % sides], c)
                mb.face(f[::-1] if (ring is rings[0]) != flip else f, mat)
    return rings


def segment(a, b, ra, rb, sides, mat, n=6, side_ref=Vector((1, 0, 0)), bulge=None, flatten=1.0, **kw):
    pts, rx, ry = [], [], []
    for i in range(n):
        t = i / (n - 1)
        pts.append(a.lerp(b, t))
        r = ra + (rb - ra) * t
        if bulge:
            r += bulge(t)
        rx.append(r)
        ry.append(r * flatten)
    return loft(pts, rx, ry, side_ref, sides, mat, **kw)


def sheet(fn, nu, nv, mat, thick=0.004, col=W):
    """A two-sided cloth sheet. fn(u, v) -> (point, outward normal), u, v in 0..1."""
    front, back = [], []
    for j in range(nv + 1):
        rf, rb = [], []
        for i in range(nu + 1):
            p, n = fn(i / nu, j / nv)
            rf.append(mb.vert(p + n * thick * 0.5, col))
            rb.append(mb.vert(p - n * thick * 0.5, col))
        front.append(rf)
        back.append(rb)
    for j in range(nv):
        for i in range(nu):
            mb.face((front[j][i], front[j + 1][i], front[j + 1][i + 1], front[j][i + 1]), mat)
            mb.face((back[j][i], back[j][i + 1], back[j + 1][i + 1], back[j + 1][i]), mat)
    # close the edges
    for j in range(nv):
        for i in (0, nu):
            f = (front[j][i], back[j][i], back[j + 1][i], front[j + 1][i])
            mb.face(f if i == 0 else f[::-1], mat)
    for i in range(nu):
        for j in (0, nv):
            f = (front[j][i], front[j][i + 1], back[j][i + 1], back[j][i])
            mb.face(f if j == 0 else f[::-1], mat)


def ring_band(center, rx, ry, z0, z1, mat, sides=32, tilt=None, shape=None):
    """A short closed band (belt, trim, strap) around a vertical axis."""
    pts = [center + Vector((0, 0, z0)), center + Vector((0, 0, (z0 + z1) / 2)), center + Vector((0, 0, z1))]
    if tilt:
        pts = [center + tilt @ (p - center) for p in pts]
    loft(pts, [rx] * 3, [ry] * 3, Vector((1, 0, 0)), sides, mat, shape=shape, cap0=False, cap1=False)


# ---------------------------------------------------------------- torso

# (z, half width, half depth, y offset)
TORSO = [
    (0.84, 0.120, 0.080, 0.000),
    (0.88, 0.140, 0.090, 0.000),
    (0.92, 0.147, 0.092, 0.002),
    (0.97, 0.132, 0.084, 0.004),
    (1.02, 0.106, 0.072, 0.004),
    (1.07, 0.103, 0.070, 0.002),
    (1.12, 0.112, 0.074, 0.000),
    (1.165, 0.120, 0.080, -0.002),
    (1.21, 0.126, 0.083, -0.004),
    (1.26, 0.130, 0.083, -0.002),
    (1.31, 0.138, 0.078, 0.004),
    (1.355, 0.150, 0.068, 0.008),
    (1.395, 0.105, 0.058, 0.008),
    (1.425, 0.058, 0.048, 0.008),
]
CORSET_TOP = 1.165


def bust(a, z):
    front_l = math.exp(-((a - math.radians(240)) / 0.42) ** 2)
    front_r = math.exp(-((a - math.radians(300)) / 0.42) ** 2)
    return 1.0 + 0.24 * (front_l + front_r) * math.exp(-((z - 1.235) / 0.035) ** 2)


def torso_shape(a, z):
    m = bust(a, z)
    if math.sin(a) > 0:  # flatter back
        m *= 1.0 - 0.08 * math.sin(a)
    return m


def torso_at(z):
    """Interpolated (rx, ry, yoff) of the torso at height z."""
    for (z0, rx0, ry0, y0), (z1, rx1, ry1, y1) in zip(TORSO, TORSO[1:]):
        if z0 <= z <= z1:
            t = (z - z0) / (z1 - z0)
            return rx0 + (rx1 - rx0) * t, ry0 + (ry1 - ry0) * t, y0 + (y1 - y0) * t
    z0, rx0, ry0, y0 = TORSO[0] if z < TORSO[0][0] else TORSO[-1]
    return rx0, ry0, y0


def torso_point(a, z, extra=0.0):
    rx, ry, yo = torso_at(z)
    m = torso_shape(a, z)
    return Vector((math.cos(a) * (rx * m + extra), yo + math.sin(a) * (ry * m + extra), z))


def build_torso():
    # corset part and shirt part as two lofts sharing the seam height
    for lo, hi, mat in ((0.0, CORSET_TOP, "leather"), (CORSET_TOP, 9.0, "cloth_white")):
        rows = [r for r in TORSO if lo <= r[0] <= hi]
        if mat == "leather":
            rows = rows + [(CORSET_TOP,) + tuple(torso_at(CORSET_TOP))]
        else:
            rows = [(CORSET_TOP,) + tuple(torso_at(CORSET_TOP))] + rows
        rows = sorted(set(rows))
        pts = [Vector((0, r[3], r[0])) for r in rows]
        zs = [r[0] for r in rows]
        loft(pts, [r[1] for r in rows], [r[2] for r in rows], Vector((1, 0, 0)), 40, MI[mat],
             shape=lambda a, i, zs=zs: torso_shape(a, zs[i]), cap0=(mat == "leather"))
    # corset edge piping (top and bottom) and a slight outward flare at the top
    for z in (CORSET_TOP, 0.955):
        rx, ry, yo = torso_at(z)
        pts = [Vector((0, yo, z - 0.006)), Vector((0, yo, z)), Vector((0, yo, z + 0.006))]
        loft(pts, [rx + 0.006] * 3, [ry + 0.006] * 3, Vector((1, 0, 0)), 40, MI["trim_teal"],
             shape=lambda a, i, z=z: torso_shape(a, z) * (1.0 + (0.012 if i == 1 else 0.0)))
    # front lacing: criss-cross cord and gold eyelets
    zs = [0.975 + 0.022 * k for k in range(9)]
    for k, z in enumerate(zs[:-1]):
        for s in (-1, 1):
            a0 = math.radians(270 + s * 4)
            a1 = math.radians(270 - s * 4)
            p0 = torso_point(a0, z, 0.006)
            p1 = torso_point(a1, zs[k + 1], 0.006)
            tube(mb, [p0, (p0 + p1) / 2 - Vector((0, 0.002, 0)), p1], [0.0022] * 3, 5, col_fn(), MI["leather_dark"], cap=False)
    for z in zs:
        for s in (-1, 1):
            p = torso_point(math.radians(270 + s * 4.5), z, 0.006)
            ellipsoid(mb, p, (0.0035, 0.002, 0.0035), W, MI["gold"], 6, 4)
    # corset stitched panels: subtle vertical seams
    for adeg in (230, 310, 200, 340):
        a = math.radians(adeg)
        pts = [torso_point(a, z, 0.003) for z in (0.97, 1.03, 1.09, 1.15)]
        tube(mb, pts, [0.0018] * 4, 4, col_fn(), MI["leather_dark"], cap=False)


# ---------------------------------------------------------------- legs, boots

HIP = 0.098
KNEE = (0.097, -0.012, 0.47)
ANKLE = (0.10, 0.012, 0.085)


def build_legs():
    for s in (-1, 1):
        hip = Vector((s * HIP, 0.0, 0.93))
        knee = Vector((s * KNEE[0], KNEE[1], KNEE[2]))
        ankle = Vector((s * ANKLE[0], ANKLE[1], ANKLE[2]))
        segment(hip, knee, 0.074, 0.05, 20, MI["leggings"], n=8, bulge=lambda t: 0.006 * math.sin(math.pi * t) - 0.0)
        segment(knee + Vector((0, 0, 0.02)), ankle, 0.05, 0.033, 20, MI["leggings"], n=8,
                bulge=lambda t: 0.009 * math.exp(-((t - 0.3) / 0.22) ** 2))
        build_boot(s, ankle)


def build_boot(s, ankle):
    x = s * ANKLE[0]
    # shaft: a lathe around the leg axis, gently flared at the top
    prof = [(0.042, 0.05), (0.047, 0.09), (0.05, 0.16), (0.058, 0.26), (0.061, 0.34), (0.063, 0.4)]
    lathe(mb, prof, 24, col_fn(), MI["leather"], center=Vector((x, ANKLE[1], 0.0)), sy=1.08)
    # the foot: heel to rounded toe, flat underneath
    pts, rx, ry = [], [], []
    for i in range(9):
        t = i / 8
        pts.append(Vector((x - s * 0.004 * t, 0.045 - 0.2 * t, 0.045 - 0.018 * t)))
        rx.append(0.042 - 0.004 * t - 0.022 * t ** 6)
        ry.append(0.046 - 0.016 * t - 0.02 * t ** 6)
    loft(pts, rx, ry, Vector((1, 0, 0)), 20, MI["leather"],
         shape=lambda a, i: 0.72 if math.sin(a) < -0.6 else 1.0, cap0=True, cap1=True)
    # sole and heel
    sole = [Vector((x, 0.05 - 0.205 * i / 6, 0.012)) for i in range(7)]
    loft(sole, [0.044, 0.045, 0.044, 0.043, 0.04, 0.032, 0.016], [0.012] * 7, Vector((1, 0, 0)), 16,
         MI["leather_dark"], cap0=True, cap1=True)
    # straps and buckles
    for z in (0.14, 0.25):
        ring_band(Vector((x, ANKLE[1], 0)), 0.052 + (z - 0.14) * 0.07, 0.056 + (z - 0.14) * 0.07, z, z + 0.018,
                  MI["leather_dark"], 24)
        ellipsoid(mb, Vector((x + s * 0.045, ANKLE[1] - 0.03, z + 0.009)), (0.008, 0.004, 0.011), W, MI["gold"], 6, 4)
    # fluffy fur cuff
    rng = random.Random(7 if s > 0 else 9)
    off = Vector((rng.uniform(0, 9), rng.uniform(0, 9), rng.uniform(0, 9)))
    sides, rings = 36, 9
    rows = []
    for j in range(rings + 1):
        ph = -math.pi / 2 + math.pi * j / rings
        row = []
        for k in range(sides):
            a = TAU * k / sides
            d = Vector((math.cos(a), math.sin(a) * 1.08, 0))
            fluff = 1.0 + 0.35 * max(0.0, noise.noise(Vector((math.cos(a) * 3, math.sin(a) * 3, ph * 1.5)) + off))
            r_major = 0.064
            r_minor = 0.024 * fluff
            p = Vector((x, ANKLE[1], 0.42)) + d * (r_major + math.cos(ph) * r_minor) + UP * (math.sin(ph) * r_minor * 1.5)
            row.append(mb.vert(p, W))
        rows.append(row)
    for j in range(rings):
        for k in range(sides):
            k2 = (k + 1) % sides
            mb.face((rows[j][k], rows[j][k2], rows[j + 1][k2], rows[j + 1][k]), MI["fur"])


# ---------------------------------------------------------------- arms, hands

SHOULDER = Vector((0.172, 0.006, 1.352))
ARMS = {
    # side: (elbow, wrist)
    1: (Vector((0.238, 0.03, 1.115)), Vector((0.272, 0.0, 0.895))),      # her left, relaxed
    -1: (Vector((-0.24, -0.03, 1.11)), Vector((-0.30, -0.15, 0.95))),   # her right, holding the staff
}
STAFF_X, STAFF_Y = -0.318, -0.178


def build_arms():
    for s in (-1, 1):
        sh = Vector((s * SHOULDER.x, SHOULDER.y, SHOULDER.z))
        el, wr = ARMS[s]
        segment(sh, el, 0.043, 0.033, 16, MI["skin"], n=7, bulge=lambda t: 0.004 * math.sin(math.pi * t))
        segment(el, wr, 0.033, 0.024, 16, MI["skin"], n=7, bulge=lambda t: 0.005 * math.exp(-((t - 0.25) / 0.2) ** 2))
        # puffed shirt sleeve, gathered into a teal cuff
        axis = (el - sh).normalized()
        rot = Vector((0, 0, 1)).rotation_difference(axis).to_matrix()
        prof = [(0.038, -0.01), (0.056, 0.01), (0.064, 0.04), (0.062, 0.07), (0.052, 0.095), (0.043, 0.108)]

        def gather(j, p):
            return W

        rows = lathe(mb, prof, 28, gather, MI["cloth_white"], center=sh, tilt=rot)
        for j, row in enumerate(rows):  # gathers: ripple the radius
            for k, vi in enumerate(row):
                a = TAU * k / 28
                c = sh + axis * (axis.dot(mb.v[vi] - sh))
                d = mb.v[vi] - c
                mb.v[vi] = c + d * (1.0 + 0.07 * math.sin(a * 9) * math.sin(math.pi * j / (len(rows) - 1)))
        cuff_c = sh + axis * 0.108
        lathe(mb, [(0.044, -0.006), (0.047, 0.0), (0.044, 0.006)], 24, col_fn(), MI["trim_teal"], center=cuff_c, tilt=rot)
        # leather bracer with straps and rivets
        faxis = (wr - el).normalized()
        frot = Vector((0, 0, 1)).rotation_difference(faxis).to_matrix()
        L = (wr - el).length
        bprof = [(0.03, L * 0.35), (0.035, L * 0.42), (0.034, L * 0.7), (0.03, L * 0.97), (0.028, L * 1.0)]
        lathe(mb, bprof, 20, col_fn(), MI["leather"], center=el, tilt=frot)
        for f in (0.5, 0.8):
            lathe(mb, [(0.0345, L * f - 0.007), (0.0365, L * f), (0.034, L * f + 0.007)], 20, col_fn(),
                  MI["trim_teal" if f < 0.6 else "leather_dark"], center=el, tilt=frot)
        build_hand(s, wr, faxis)


def build_hand(s, wr, faxis):
    side = Vector((s, 0, 0))
    fwd = faxis.cross(side).normalized()
    palm_c = wr + faxis * 0.045
    if s > 0:
        # relaxed open hand, fingers gently curled toward the thigh
        ellipsoid(mb, palm_c, (0.012, 0.028, 0.04), W, MI["skin"], 10, 7,
                  rot=Vector((0, 0, 1)).rotation_difference(faxis).to_matrix() @ Matrix.Rotation(math.pi / 2, 3, 'Z'))
        for k, (dx, ln) in enumerate(((-0.018, 0.05), (-0.006, 0.056), (0.006, 0.054), (0.017, 0.045))):
            base = palm_c + faxis * 0.034 + fwd * dx
            pts = [base + faxis * ln * t - side * (0.012 * t * t) for t in (0, 0.35, 0.7, 1.0)]
            tube(mb, pts, [0.0075, 0.007, 0.0062, 0.0055], 8, col_fn(), MI["skin"])
        tb = palm_c + fwd * -0.024 + faxis * 0.004
        tube(mb, [tb, tb + fwd * -0.012 + faxis * 0.02 - side * 0.008, tb + fwd * -0.012 + faxis * 0.038 - side * 0.016],
             [0.008, 0.007, 0.006], 8, col_fn(), MI["skin"])
    else:
        # fist wrapped round the staff
        staff_axis = UP
        grip = Vector((STAFF_X, STAFF_Y, wr.z - 0.05))
        ellipsoid(mb, (wr + grip) / 2 + Vector((0.006, 0.0, 0.0)), (0.026, 0.024, 0.036), W, MI["skin"], 10, 7)
        to_hand = (wr - grip)
        to_hand.z = 0
        to_hand.normalize()
        for k in range(4):
            z = grip.z + 0.022 - k * 0.014
            pts = []
            for i in range(6):
                a = math.atan2(to_hand.y, to_hand.x) + (i / 5) * math.radians(250)
                pts.append(Vector((STAFF_X + math.cos(a) * 0.026, STAFF_Y + math.sin(a) * 0.026, z - i * 0.001)))
            tube(mb, pts, [0.0078, 0.0075, 0.0072, 0.007, 0.0066, 0.006], 8, col_fn(), MI["skin"])
        a = math.atan2(to_hand.y, to_hand.x) - math.radians(70)
        tb = Vector((STAFF_X + math.cos(a) * 0.028, STAFF_Y + math.sin(a) * 0.028, grip.z + 0.03))
        tube(mb, [wr + Vector((0, -0.01, -0.02)), tb], [0.009, 0.007], 8, col_fn(), MI["skin"])


# ---------------------------------------------------------------- neck, head, face

HEAD_C = Vector((0.0, -0.004, 1.535))
head_bvh = None


def head_vertex(d):
    x, y, z = d.x * 0.081, d.y * 0.093, d.z * 0.112
    if d.z < 0:
        t = -d.z
        x *= 1.0 - 0.30 * t ** 1.4
        y *= (1.0 - 0.12 * t) if d.y < 0 else (1.0 - 0.5 * t)
    if d.y > 0:
        y *= 1.06 + 0.06 * max(0.0, d.z)
    if y < -0.072:
        y = -0.072 + (y + 0.072) * 0.75

    def bump(cx, cz, sx, sz):
        return math.exp(-(((x - cx) / sx) ** 2 + ((z - cz) / sz) ** 2))

    front = smoothstep(0.2, 0.8, -d.y)
    y -= 0.006 * (bump(0.042, -0.025, 0.02, 0.018) + bump(-0.042, -0.025, 0.02, 0.018)) * front  # cheeks
    y += 0.005 * (bump(0.032, 0.012, 0.014, 0.01) + bump(-0.032, 0.012, 0.014, 0.01)) * front    # eye sockets
    y -= 0.007 * bump(0.0, -0.03, 0.007, 0.013) * front                                          # nose
    y -= 0.0045 * bump(0.0, -0.041, 0.006, 0.006) * front                                        # nose tip
    y += 0.0025 * bump(0.0, -0.064, 0.014, 0.0025) * front                                       # mouth line
    y -= 0.003 * bump(0.0, -0.088, 0.018, 0.01) * front                                          # chin
    return HEAD_C + Vector((x, y, z))


def build_head():
    global head_bvh
    head = MB()
    seg, rings = 48, 32
    rows = []
    for j in range(rings + 1):
        ph = -math.pi / 2 + math.pi * j / rings
        row = []
        for k in range(seg):
            a = TAU * k / seg
            d = Vector((math.cos(ph) * math.cos(a), math.cos(ph) * math.sin(a), math.sin(ph)))
            row.append(head.vert(head_vertex(d), W))
        rows.append(row)
    for j in range(rings):
        for k in range(seg):
            k2 = (k + 1) % seg
            head.face((rows[j][k], rows[j][k2], rows[j + 1][k2], rows[j + 1][k]))
    head_bvh = BVHTree.FromPolygons(head.v, head.f)
    mb.merge(head, mat=MI["skin"])
    # neck
    segment(Vector((0, 0.01, 1.38)), Vector((0, 0.004, 1.47)), 0.037, 0.035, 16, MI["skin"], n=4)
    build_face()


def face_point(x, z, out=0.0):
    """The face surface seen from the front at (x, z), pushed out by `out`."""
    hit = head_bvh.ray_cast(Vector((x, -1.0, z)), Vector((0, 1, 0)), 2.0)
    p = hit[0] if hit[0] is not None else Vector((x, HEAD_C.y - 0.07, z))
    return p + Vector((0, -out, 0))


def build_face():
    ez = HEAD_C.z + 0.008
    for s in (-1, 1):
        ex = s * 0.031
        c = face_point(ex, ez, -0.0045)
        ellipsoid(mb, c, (0.0195, 0.008, 0.0145), W, MI["eye_white"], 14, 9)
        iris_c = c + Vector((-s * 0.0015, -0.0062, -0.0004))
        ellipsoid(mb, iris_c, (0.0112, 0.003, 0.0124), W, MI["iris"], 14, 8)
        ellipsoid(mb, iris_c + Vector((0, -0.0016, 0.0003)), (0.0048, 0.0015, 0.0055), W, MI["eye"], 10, 6)
        ellipsoid(mb, iris_c + Vector((s * 0.0035, -0.0028, 0.0042)), (0.0022, 0.001, 0.0022), W, MI["eye_white"], 6, 4)
        # upper lash line with a flick at the outer corner, a softer lower line
        pts = []
        for i in range(8):
            t = i / 7
            px = ex + s * 0.0185 * (t * 2 - 1)  # inner corner -> outer corner
            pz = ez + 0.0128 * math.sin(math.pi * (0.1 + 0.85 * t)) + (0.004 * smoothstep(0.75, 1.0, t))
            pts.append(face_point(px, pz, 0.0015) + Vector((s * 0.004 * smoothstep(0.8, 1.0, t), 0, 0)))
        tube(mb, pts, [0.0016, 0.0022, 0.0027, 0.003, 0.0031, 0.0032, 0.003, 0.0015], 6, col_fn(), MI["eye"])
        low = [face_point(ex + s * 0.017 * (t * 2 - 1), ez - 0.0125 * math.sin(math.pi * (0.15 + 0.7 * t)), 0.001)
               for t in (0.2, 0.45, 0.7, 0.95)]
        tube(mb, low, [0.0005, 0.0009, 0.0009, 0.0005], 5, col_fn(), MI["eye"])
        # eyelid crease
        crease = [face_point(ex + s * 0.016 * (t * 2 - 1), ez + 0.0195 + 0.003 * math.sin(math.pi * t), 0.0004)
                  for t in (0.1, 0.4, 0.7, 0.95)]
        tube(mb, crease, [0.0006] * 4, 4, col_fn(), MI["lips"])
        # brows: soft arcs, thicker at the inner end
        brow = [face_point(s * (0.013 + 0.03 * t), ez + 0.032 + 0.006 * math.sin(math.pi * (0.15 + 0.75 * t)) - 0.004 * t, 0.002)
                for t in (0.0, 0.3, 0.6, 1.0)]
        tube(mb, brow, [0.0032, 0.0028, 0.0022, 0.0012], 6, col_fn(), MI["hair"])
        # ears, mostly hidden by the side locks
        ellipsoid(mb, HEAD_C + Vector((s * 0.079, 0.012, -0.006)), (0.008, 0.017, 0.024), W, MI["skin"], 10, 6,
                  rot=Matrix.Rotation(s * 0.25, 3, 'Z'))
    # lips and nostrils
    mz = HEAD_C.z - 0.062
    ellipsoid(mb, face_point(0, mz + 0.0035, -0.0022), (0.0125, 0.0038, 0.0034), W, MI["lips"], 14, 7)
    ellipsoid(mb, face_point(0, mz - 0.0035, -0.0026), (0.0105, 0.0042, 0.0042), W, MI["lips"], 14, 7)
    for s in (-1, 1):
        ellipsoid(mb, face_point(s * 0.005, HEAD_C.z - 0.044, -0.001), (0.0022, 0.0015, 0.0013), W, MI["lips"], 6, 4)


# ---------------------------------------------------------------- hair

HAIR_OUT = 0.009


def on_head(d, out=HAIR_OUT):
    d = d.normalized()
    hit = head_bvh.ray_cast(HEAD_C + d * 0.4, -d, 0.5)
    p = hit[0] if hit[0] is not None else HEAD_C + d * 0.1
    return p + d * out


def slerp_dirs(a, b, n):
    a, b = a.normalized(), b.normalized()
    out = []
    for i in range(n):
        t = i / (n - 1)
        out.append(a.slerp(b, t) if hasattr(a, "slerp") else a.lerp(b, t).normalized())
    return out


def clump(pts, width, thick, sides=8, taper=0.92, mat="hair", root_taper=0.6):
    """A flattened, tapering lock of hair along pts; flat side faces away from the head."""
    n = len(pts)
    rings = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        out = p - HEAD_C
        out = (out - t * out.dot(t)).normalized()
        side = t.cross(out)
        u = i / (n - 1)
        w = width * (1 - taper * u ** 1.3) * (root_taper + (1 - root_taper) * smoothstep(0.0, 0.15, u))
        th = thick * (1 - 0.7 * u)
        ring = [mb.vert(p + side * math.cos(TAU * k / sides) * w + out * math.sin(TAU * k / sides) * th, W)
                for k in range(sides)]
        rings.append(ring)
    for i in range(n - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            mb.face((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]), MI[mat])
    tip = mb.vert(pts[-1] + (pts[-1] - pts[-2]).normalized() * 0.004, W)
    for k in range(sides):
        mb.face((rings[-1][k], rings[-1][(k + 1) % sides], tip), MI[mat])


def build_hair():
    rng = random.Random(11)
    # scalp cap: the head pushed out a little, leaving the face open
    cap = MB()
    seg, rings = 48, 28
    rows = []
    for j in range(rings + 1):
        ph = -math.pi / 2 + math.pi * j / rings
        row = []
        for k in range(seg):
            a = TAU * k / seg
            d = Vector((math.cos(ph) * math.cos(a), math.cos(ph) * math.sin(a), math.sin(ph)))
            row.append((cap.vert(on_head(d, 0.006), W), d))
        rows.append(row)
    for j in range(rings):
        for k in range(seg):
            k2 = (k + 1) % seg
            quad = (rows[j][k], rows[j][k2], rows[j + 1][k2], rows[j + 1][k])
            d = sum((q[1] for q in quad), Vector()) / 4
            face_open = d.y < -0.25 and d.z < 0.55
            below = d.z < (-0.62 if d.y > 0.2 else (-0.15 if abs(d.x) > 0.5 else 0.2))
            if face_open or below:
                continue
            cap.face(tuple(q[0] for q in quad))
    mb.merge(cap, mat=MI["hair"])

    top = Vector((0.0, 0.25, 1.0))  # where everything is pulled up to (the bun's base)
    # bangs: locks from the front of the crown falling over the forehead
    # side-swept bangs: broad locks from the crown, ending around the brows
    for i in range(11):
        u = i / 10 * 2 - 1
        start = Vector((u * 0.3 - 0.05, -0.15, 1.0))
        length = 0.42 + 0.1 * u + 0.12 * abs(u)  # longer toward her left, swept aside
        end = Vector((u * 0.85 + 0.18 * (1 - abs(u)), -1.0, length))
        dirs = slerp_dirs(start, end, 8)
        pts = [on_head(d, HAIR_OUT + 0.009 * (k / 7) ** 1.5) for k, d in enumerate(dirs)]
        pts.append(pts[-1] + Vector((0.006 * u + 0.004, -0.006, -0.012)))
        clump(pts, 0.024 + rng.uniform(-0.003, 0.004), 0.0075, taper=0.85, root_taper=0.9)
    # side locks framing the face, down past the jaw, curling in a little
    for s in (-1, 1):
        for k in range(4):
            start = Vector((s * (0.45 + 0.12 * k), -0.5 + 0.18 * k, 0.8))
            end = Vector((s * 0.9, -0.5 + 0.2 * k, -0.1))
            dirs = slerp_dirs(start, end, 7)
            pts = [on_head(d, HAIR_OUT + 0.005 * k) for d in dirs]
            last = pts[-1]
            for i in range(1, 6):
                pts.append(last + Vector((s * (0.006 * i - 0.0016 * i * i), -0.007 * i, -0.02 * i)))
            clump(pts, 0.032 - 0.003 * k, 0.009, taper=0.8, root_taper=0.9)
    # surface locks swept up from the hairline into the bun
    for i in range(26):
        a = TAU * i / 26
        if math.sin(a) < -0.55:
            continue  # the front is covered by the bangs
        start = Vector((math.cos(a), math.sin(a), -0.25 if math.sin(a) > 0 else 0.15))
        dirs = slerp_dirs(start, top, 8)
        pts = [on_head(d, HAIR_OUT * 0.8) for d in dirs]
        clump(pts, 0.022, 0.005, taper=0.6, root_taper=0.9)
    # the bun: a coiled roll on top of the head, tied with a teal band
    bc = on_head(top, 0.0) + Vector((0, 0.0, 0.035))
    pts, radii = [], []
    turns = 2.6
    for i in range(60):
        t = i / 59
        a = t * turns * TAU
        r = 0.05 * (1 - 0.7 * t)
        pts.append(bc + Vector((math.cos(a) * r, math.sin(a) * r * 0.95, 0.04 * t - 0.012 + 0.01 * math.sin(a * 0.5))))
        radii.append(0.024 * (1 - 0.35 * t))
    tube(mb, pts, radii, 12, col_fn(), MI["hair"])
    ellipsoid(mb, bc + Vector((0, 0, 0.014)), (0.048, 0.046, 0.036), W, MI["hair"], 16, 10)
    lathe(mb, [(0.034, -0.036), (0.039, -0.028), (0.037, -0.02)], 20, col_fn(), MI["trim_teal"], center=bc)
    # a few messy locks escaping the bun
    for k in range(0):
        a = TAU * k / 6 + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), 0))
        p0 = bc + d * 0.035 + UP * 0.03
        pts = [p0 + d * (0.01 * i) + UP * (0.012 * i - 0.005 * i * i) for i in range(5)]
        clump(pts, 0.011, 0.005, taper=0.9, root_taper=1.0)
    for s in (-1, 1):
        p0 = on_head(Vector((s * 0.75, -0.55, 0.45)), HAIR_OUT)
        pts = [p0 + Vector((s * 0.003 * i, -0.006 * i, -0.02 * i)) for i in range(6)]
        tube(mb, pts, [0.0035, 0.003, 0.0026, 0.002, 0.0015, 0.0008], 5, col_fn(), MI["hair"])


# ---------------------------------------------------------------- scarf, hood, cape

def build_cape():
    # scarf: a soft roll around the neck
    # a soft wide wrap: a flattened loft round the neck with gentle fabric folds
    zs = [1.378, 1.395, 1.41, 1.424, 1.436]
    rx = [0.122, 0.114, 0.1, 0.082, 0.058]
    ry = [0.102, 0.096, 0.086, 0.07, 0.052]
    loft([Vector((0, 0.012, z)) for z in zs], rx, ry, Vector((1, 0, 0)), 48, MI["cloth_blue"],
         shape=lambda a, i: 1.0 + 0.045 * math.sin(a * 7 + i * 0.8) * (1 - abs(i - 2) / 3))
    # the hood, bunched behind the neck and shoulders, with folds
    hood = MB()
    ellipsoid(hood, Vector((0, 0.08, 1.415)), (0.11, 0.06, 0.055), W, 0, 20, 12)
    for i, p in enumerate(hood.v):
        d = p - Vector((0, 0.08, 1.415))
        a = math.atan2(d.y, d.x)
        hood.v[i] = p + d.normalized() * 0.006 * math.sin(a * 7 + d.z * 40)
    mb.merge(hood, mat=MI["cloth_blue"])
    # hood rim in teal
    rim = [Vector((math.cos(a) * 0.104, 0.085 + math.sin(a) * 0.052, 1.44 + 0.02 * math.sin(a))) for a in
           [math.radians(15 + 150 * i / 12) for i in range(13)]]
    tube(mb, rim, [0.005] * 13, 6, col_fn(), MI["trim_teal"], cap=False)

    # short cape over the shoulders and back, split into pointed tails
    a0, a1 = math.radians(-35), math.radians(215)

    def cape(u, v):
        a = a0 + (a1 - a0) * u
        top_z, bot_z = 1.42, 1.04 - 0.05 * max(0.0, math.cos(3 * (a - math.pi / 2)))
        z = top_z + (bot_z - top_z) * v
        base = torso_point(a, min(z, 1.38), 0.03) if z > 1.2 else torso_point(a, 1.2, 0.03)
        r_extra = 0.035 * v + 0.012 * v * math.sin(a * 9)
        d = Vector((math.cos(a), math.sin(a), 0))
        if z > 1.36:  # pull the top in around the scarf
            base = Vector((math.cos(a) * 0.13, 0.01 + math.sin(a) * 0.1, z))
        p = Vector((base.x, base.y, z)) + d * r_extra
        n = (d * 0.9 + UP * 0.3).normalized()
        return p, n

    sheet(cape, 40, 12, MI["cloth_blue"], thick=0.006)
    # teal trim along the cape's hem
    hem = []
    for i in range(41):
        p, n = cape(i / 40, 1.0)
        hem.append(p + n * 0.004)
    tube(mb, hem, [0.0045] * len(hem), 5, col_fn(), MI["trim_teal"], cap=False)
    # brooch at the throat
    bp = Vector((0.035, -0.103, 1.398))
    lathe(mb, [(0.012, -0.003), (0.016, 0.0), (0.012, 0.003)], 16, col_fn(), MI["gold"], center=bp,
          tilt=Matrix.Rotation(math.pi / 2, 3, 'X'))
    ellipsoid(mb, bp + Vector((0, -0.004, 0)), (0.009, 0.006, 0.011), GLOW, MI["crystal"], 8, 6)
    # choker with a small teal stone
    pts = [Vector((math.cos(a) * 0.04, 0.006 + math.sin(a) * 0.04, 1.452)) for a in [TAU * i / 24 for i in range(25)]]
    tube(mb, pts, [0.0045] * 25, 6, col_fn(), MI["leather_dark"], cap=False)


# ---------------------------------------------------------------- belts, skirt panel, tassets, pouches

def build_belts_and_skirt():
    # waist belt and a hip belt slung lower on her right
    for z0, tilt_deg, w in ((0.985, 0.0, 0.026), (0.915, 7.0, 0.03)):
        tilt = Matrix.Rotation(math.radians(tilt_deg), 3, 'Y')
        rx, ry, yo = torso_at(z0)
        pts = [Vector((0, yo, z0 - w / 2)), Vector((0, yo, z0)), Vector((0, yo, z0 + w / 2))]
        pts = [Vector((0, yo, z0)) + tilt @ (p - Vector((0, yo, z0))) for p in pts]
        loft(pts, [rx + 0.012] * 3, [ry + 0.012] * 3, Vector((1, 0, 0)), 40, MI["leather_dark"],
             shape=lambda a, i, z=z0: torso_shape(a, z))
        bk = torso_point(math.radians(275), z0, 0.017)
        if tilt_deg:
            bk.z -= 0.004
        lathe(mb, [(0.012, -0.004), (0.016, 0.0), (0.012, 0.004)], 4, col_fn(), MI["gold"], center=bk,
              tilt=Matrix.Rotation(math.pi / 2, 3, 'X') @ Matrix.Rotation(math.pi / 4, 3, 'Z'))
    # pouches on the hips
    for a_deg, z, size in ((205, 0.895, 1.0), (335, 0.905, 0.85), (150, 0.9, 0.9)):
        a = math.radians(a_deg)
        p = torso_point(a, z, 0.035 * size)
        d = Vector((math.cos(a), math.sin(a), 0))
        rot = Matrix.Rotation(a + math.pi / 2, 3, 'Z')
        ellipsoid(mb, p, (0.032 * size, 0.02 * size, 0.038 * size), W, MI["leather"], 12, 8, rot=rot)
        ellipsoid(mb, p + d * 0.006 + UP * 0.022 * size, (0.034 * size, 0.022 * size, 0.012 * size), W,
                  MI["leather_dark"], 12, 6, rot=rot)
        ellipsoid(mb, p + d * 0.022 * size + UP * 0.012 * size, (0.005, 0.003, 0.005), W, MI["gold"], 6, 4)

    # blue front panel with teal trim, hanging from the hip belt
    def panel(u, v, back=False):
        sgn = 1 if back else -1
        x = (u * 2 - 1) * (0.085 + 0.045 * v)
        z = 0.95 - (0.3 if not back else 0.26) * v
        rx, ry, yo = torso_at(0.92)
        y = yo + sgn * (ry + 0.018 + 0.03 * v) - sgn * 0.035 * ((u * 2 - 1) ** 2) * (1 - 0.3 * v)
        y += 0.004 * math.sin((u * 2 - 1) * math.pi * 3) * v
        n = Vector((0, sgn, 0))
        return Vector((x, y, z)), n

    sheet(lambda u, v: panel(u, v), 10, 10, MI["cloth_blue"], thick=0.005)
    sheet(lambda u, v: panel(u, v, True), 10, 8, MI["cloth_blue"], thick=0.005)
    for back in (False, True):
        edge = [panel(0.0, t / 8, back)[0] for t in range(9)] + [panel(t / 10, 1.0, back)[0] for t in range(1, 11)] + \
               [panel(1.0, 1 - t / 8, back)[0] for t in range(1, 9)]
        n = Vector((0, 1 if back else -1, 0))
        tube(mb, [p + n * 0.004 for p in edge], [0.0042] * len(edge), 5, col_fn(), MI["trim_teal"], cap=False)
    # a small gold emblem on the panel: a diamond with a ring (a nod to a note head)
    ec, _ = panel(0.5, 0.42)
    ec = ec + Vector((0, -0.005, 0))
    lathe(mb, [(0.01, -0.002), (0.014, 0.0), (0.01, 0.002)], 4, col_fn(), MI["gold"], center=ec,
          tilt=Matrix.Rotation(math.pi / 2, 3, 'X'))
    ellipsoid(mb, ec + Vector((0, -0.002, 0)), (0.005, 0.003, 0.005), W, MI["gold"], 8, 4)

    # leather tassets on the hips
    for a_deg in (195, 230, 310, 345, 20, 160):
        ac = math.radians(a_deg)

        def tasset(u, v, ac=ac):
            half = 0.24 * (1 - 0.55 * v ** 2)
            a = ac + (u * 2 - 1) * half
            z = 0.955 - 0.2 * v
            p = torso_point(a, 0.92, 0.02 + 0.035 * v)
            d = Vector((math.cos(a), math.sin(a), 0))
            return Vector((p.x, p.y, z)), (d * 0.95 + UP * 0.2).normalized()

        sheet(tasset, 6, 6, MI["leather"], thick=0.006)
        stitch = [tasset(t / 8, 0.9)[0] for t in range(9)]
        tube(mb, stitch, [0.0018] * 9, 4, col_fn(), MI["leather_dark"], cap=False)


# ---------------------------------------------------------------- the staff

def build_staff():
    rng = random.Random(21)
    x, y = STAFF_X, STAFF_Y
    top = 1.78
    # two strands of wood twisted round each other
    for strand in range(2):
        pts, radii = [], []
        for i in range(60):
            t = i / 59
            z = -0.005 + top * t
            a = t * 3.2 * TAU + strand * math.pi
            r = 0.0075
            pts.append(Vector((x + math.cos(a) * r, y + math.sin(a) * r, z)))
            radii.append(0.0135 - 0.003 * t)
        tube(mb, pts, radii, 8, col_fn(), MI["wood"], ridges=3, ridge_amp=0.12, spiral=0.6)
    # three prongs curling up round the crystal
    tipc = Vector((x, y, top))
    for k in range(3):
        a = TAU * k / 3 + 0.3
        d = Vector((math.cos(a), math.sin(a), 0))
        pts = []
        for i in range(10):
            t = i / 9
            r = 0.012 + 0.04 * math.sin(math.pi * min(1.0, t * 0.85))
            pts.append(tipc + d * r + UP * (0.15 * t) + d.cross(UP) * 0.012 * math.sin(t * 3))
        pts[-1] = pts[-2] + (tipc + UP * 0.16 - pts[-2]) * 0.6
        tube(mb, pts, [0.01 - 0.0065 * i / 9 for i in range(10)], 6, col_fn(), MI["wood"])
    # the crystal
    cc = tipc + UP * 0.065
    lathe(mb, [(0.001, -0.045), (0.024, 0.0), (0.021, 0.055), (0.001, 0.1)], 6, lambda j, p: GLOW,
          MI["crystal"], center=cc)
    # a flowering vine spiralling up the staff
    vine = []
    for i in range(80):
        t = i / 79
        z = 0.25 + 1.45 * t
        a = t * 5.5 * TAU
        vine.append(Vector((x + math.cos(a) * 0.017, y + math.sin(a) * 0.017, z)))
    tube(mb, vine, [0.0035] * 80, 5, col_fn(), MI["vine"], cap=False)
    for i in range(3, 79, 4):
        p = vine[i]
        out = (p - Vector((x, y, p.z))).normalized()
        axis = (out + UP * rng.uniform(0.2, 0.8) + out.cross(UP) * rng.uniform(-0.5, 0.5)).normalized()
        n = axis.cross(out.cross(UP)).normalized()
        sz = rng.uniform(0.018, 0.028)
        leaf_quad(mb, p + axis * sz * 0.55, axis, n, sz, sz * 0.55, W, MI["vine"], 0.25)
    for i in (12, 31, 47, 63, 74):
        p = vine[i]
        out = (p - Vector((x, y, p.z))).normalized()
        c = p + out * 0.008
        for k in range(5):
            a = TAU * k / 5
            s1, s2 = basis_from(out)
            ax = (s1 * math.cos(a) + s2 * math.sin(a)).normalized()
            leaf_quad(mb, c + ax * 0.007, ax, out, 0.013, 0.009, W, MI["flower"], 0.1)
        ellipsoid(mb, c + out * 0.002, (0.003, 0.003, 0.003), W, MI["gold"], 6, 4)


# ---------------------------------------------------------------- build and export

def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    mats = [G.material(n, c, r, emit=(0.35, 0.85, 1.0) if n == "crystal" else None) for n, c, r in MATS]
    build_head()
    build_hair()
    build_torso()
    build_legs()
    build_arms()
    build_cape()
    build_belts_and_skirt()
    build_staff()
    mb.bake_ao(rays=12, dist=0.12, strength=0.75)
    print(f"music_seeker: {len(mb.v)} verts, {len(mb.f)} faces")
    ob = mb.build("music_seeker", mats)
    os.makedirs(G.OUT_DIR, exist_ok=True)
    G.export(ob, "music_seeker.glb")
    bpy.ops.wm.save_as_mainfile(filepath=BLEND)


if __name__ == "__main__":
    main()
