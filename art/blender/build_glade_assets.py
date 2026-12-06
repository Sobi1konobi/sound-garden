"""Builds the Sound Garden test-glade assets in Blender and exports them as .glb.

Run from the repository root (or anywhere):

    F:\\Blender\\blender.exe --background --python art/blender/build_glade_assets.py

It writes:
    assets/glade/*.glb             one file per asset, imported by Godot
    art/blender/glade_assets.blend the same assets laid out in a row, to open in Blender

Everything is generated from code with fixed seeds, so the output is the same
every run. Change a seed or a number below and run it again.

Vertex colours carry data for the Godot shaders (not paint):
    R  ambient occlusion (1 open, 0 tucked away)
    G  wind weight (0 rigid, 1 sways fully)
    B  a random value per leaf / blade / frond (colour variation); on the ground,
       the path mask
    A  glow mask (1 = emissive, e.g. mushroom gills, crystal)

Material names matter: Godot swaps each one for a Sound Garden shader by name
(see scripts/test/glade_dresser.gd).
"""

import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT_DIR = os.path.join(ROOT, "assets", "glade")
BLEND_PATH = os.path.join(HERE, "glade_assets.blend")

UP = Vector((0.0, 0.0, 1.0))
TAU = math.tau


# ---------------------------------------------------------------- helpers

def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def fbm(p, octaves=3):
    v, a, f = 0.0, 0.5, 1.0
    for _ in range(octaves):
        v += a * noise.noise(p * f)
        f *= 2.03
        a *= 0.5
    return v


def basis_from(n):
    """Two unit vectors perpendicular to n."""
    ref = Vector((1, 0, 0)) if abs(n.x) < 0.9 else Vector((0, 1, 0))
    a = n.cross(ref).normalized()
    b = n.cross(a).normalized()
    return a, b


def rand_unit(rng):
    z = rng.uniform(-1.0, 1.0)
    a = rng.uniform(0.0, TAU)
    r = math.sqrt(1.0 - z * z)
    return Vector((r * math.cos(a), r * math.sin(a), z))


def hemisphere_dirs(count):
    dirs = []
    golden = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(count):
        z = 1.0 - (i + 0.5) / count  # 1 .. 0
        r = math.sqrt(max(0.0, 1.0 - z * z))
        a = golden * i
        dirs.append(Vector((r * math.cos(a), r * math.sin(a), z)))
    return dirs


class MB:
    """A tiny mesh builder: vertices with colour and optional custom normal."""

    def __init__(self):
        self.v, self.c, self.n = [], [], []
        self.f, self.fm = [], []

    def vert(self, p, col=(1.0, 0.0, 0.0, 0.0), n=None):
        self.v.append(Vector(p))
        self.c.append(tuple(col))
        self.n.append(n.normalized() if n is not None else None)
        return len(self.v) - 1

    def face(self, idx, mat=0):
        self.f.append(tuple(idx))
        self.fm.append(mat)

    def merge(self, other, mat_offset=0, mat=None):
        base = len(self.v)
        self.v += other.v
        self.c += other.c
        self.n += other.n
        for f, m in zip(other.f, other.fm):
            self.f.append(tuple(i + base for i in f))
            self.fm.append(mat if mat is not None else m + mat_offset)

    def vertex_normals(self):
        acc = [Vector() for _ in self.v]
        for f in self.f:
            pts = [self.v[i] for i in f]
            n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
            for i in f:
                acc[i] += n
        return [a.normalized() if a.length > 1e-9 else UP.copy() for a in acc]

    def bake_ao(self, rays=14, dist=1.2, strength=1.0, verts=None, occluders=None):
        """Ray-traced ambient occlusion into the red channel."""
        occ = occluders if occluders is not None else self
        bvh = BVHTree.FromPolygons(occ.v, occ.f, all_triangles=False)
        normals = self.vertex_normals()
        dirs = hemisphere_dirs(rays)
        idx = range(len(self.v)) if verts is None else verts
        for i in idx:
            n = normals[i]
            a, b = basis_from(n)
            o = self.v[i] + n * 0.004
            hits = 0
            for d in dirs:
                w = a * d.x + b * d.y + n * d.z
                hit = bvh.ray_cast(o, w, dist)
                if hit[0] is not None:
                    hits += 1
            ao = 1.0 - strength * hits / rays
            r, g, bb, al = self.c[i]
            self.c[i] = (r * ao, g, bb, al)

    def build(self, name, mats, smooth=True):
        me = bpy.data.meshes.new(name)
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        me.update()
        for m in mats:
            me.materials.append(m)
        if len(me.polygons) == len(self.fm):
            me.polygons.foreach_set("material_index", self.fm)
        me.polygons.foreach_set("use_smooth", [smooth] * len(me.polygons))
        attr = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
        flat = []
        for c in self.c:
            flat.extend(c)
        attr.data.foreach_set("color", flat)
        try:
            me.color_attributes.active_color = attr
            me.color_attributes.render_color_index = me.color_attributes.active_color_index
        except Exception:
            pass
        if any(n is not None for n in self.n):
            vn = [v.normal.copy() for v in me.vertices]
            custom = [tuple(self.n[i]) if self.n[i] is not None else tuple(vn[i]) for i in range(len(vn))]
            try:
                me.normals_split_custom_set_from_vertices(custom)
            except Exception as e:  # older/newer API: fall back to plain normals
                print("custom normals skipped:", e)
        me.update()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def tube(mb, pts, radii, sides, col_fn, mat=0, ridges=0, ridge_amp=0.0, spiral=0.0, cap=True):
    """A tube along a polyline. col_fn(t, point) -> RGBA. Returns the rings."""
    count = len(pts)
    t0 = (pts[1] - pts[0]).normalized()
    nrm, _ = basis_from(t0)
    rings = []
    for i, p in enumerate(pts):
        if i == 0:
            t = pts[1] - pts[0]
        elif i == count - 1:
            t = pts[-1] - pts[-2]
        else:
            t = pts[i + 1] - pts[i - 1]
        t.normalize()
        nrm = (nrm - t * nrm.dot(t)).normalized()
        bi = t.cross(nrm)
        frac = i / (count - 1)
        ring = []
        for k in range(sides):
            a = TAU * k / sides
            r = radii[i]
            if ridges:
                r *= 1.0 + ridge_amp * math.sin(ridges * a + i * spiral)
            d = nrm * math.cos(a) + bi * math.sin(a)
            ring.append(mb.vert(p + d * r, col_fn(frac, p)))
        rings.append(ring)
    for i in range(count - 1):
        r0, r1 = rings[i], rings[i + 1]
        for k in range(sides):
            k2 = (k + 1) % sides
            mb.face((r0[k], r0[k2], r1[k2], r1[k]), mat)
    if cap:
        tip = mb.vert(pts[-1] + (pts[-1] - pts[-2]).normalized() * radii[-1] * 0.6, col_fn(1.0, pts[-1]))
        last = rings[-1]
        for k in range(sides):
            mb.face((last[k], last[(k + 1) % sides], tip), mat)
    return rings


def lathe(mb, profile, sides, col_fn, mat=0, center=Vector(), sy=1.0, arc=(0.0, TAU), closed=True, tilt=None):
    """Revolves (radius, z) points around Z. col_fn(index, point) -> RGBA."""
    a0, a1 = arc
    steps = sides if closed else sides + 1
    rows = []
    for j, (r, z) in enumerate(profile):
        row = []
        for k in range(steps):
            a = a0 + (a1 - a0) * k / sides
            p = Vector((r * math.cos(a), r * math.sin(a) * sy, z))
            if tilt is not None:
                p = tilt @ p
            p = p + center
            row.append(mb.vert(p, col_fn(j, p)))
        rows.append(row)
    for j in range(len(rows) - 1):
        for k in range(sides):
            k2 = (k + 1) % steps if closed else k + 1
            mb.face((rows[j][k], rows[j][k2], rows[j + 1][k2], rows[j + 1][k]), mat)
    return rows


def ellipsoid(mb, center, radii, col, mat=0, seg=12, rings=8, rot=None):
    prof = []
    for j in range(rings + 1):
        ph = -math.pi / 2 + math.pi * j / rings
        prof.append((math.cos(ph), math.sin(ph)))
    rows = []
    for j, (cr, sz) in enumerate(prof):
        row = []
        for k in range(seg):
            a = TAU * k / seg
            p = Vector((cr * math.cos(a) * radii[0], cr * math.sin(a) * radii[1], sz * radii[2]))
            if rot is not None:
                p = rot @ p
            row.append(mb.vert(p + Vector(center), col))
        rows.append(row)
    for j in range(rings):
        for k in range(seg):
            k2 = (k + 1) % seg
            mb.face((rows[j][k], rows[j][k2], rows[j + 1][k2], rows[j + 1][k]), mat)


def leaf_quad(mb, c, axis, normal, length, width, col, mat=0, fold=0.25, custom_n=None):
    side = normal.cross(axis).normalized()
    base = c - axis * length * 0.5 + normal * width * fold
    tip = c + axis * length * 0.5 + normal * width * fold * 0.5
    left = c - axis * length * 0.08 + side * width * 0.5
    right = c - axis * length * 0.08 - side * width * 0.5
    n = custom_n if custom_n is not None else normal
    i0 = mb.vert(base, col, n)
    i1 = mb.vert(right, col, n)
    i2 = mb.vert(tip, col, n)
    i3 = mb.vert(left, col, n)
    mb.face((i0, i1, i2), mat)
    mb.face((i0, i2, i3), mat)


# ---------------------------------------------------------------- materials

def material(name, color, rough=0.8, emit=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except Exception:
        pass
    m.diffuse_color = (*color, 1.0)
    if m.node_tree:
        for node in m.node_tree.nodes:
            if node.type == 'BSDF_PRINCIPLED':
                node.inputs["Base Color"].default_value = (*color, 1.0)
                node.inputs["Roughness"].default_value = rough
                if emit is not None:
                    for key in ("Emission Color", "Emission"):
                        if key in node.inputs:
                            node.inputs[key].default_value = (*emit, 1.0)
                    if "Emission Strength" in node.inputs:
                        node.inputs["Emission Strength"].default_value = 3.0
    return m


# Linear-ish preview colours. The real look comes from the Godot shaders.
M = {}


def make_materials():
    M["ground"] = material("ground", (0.20, 0.30, 0.10))
    M["rock"] = material("rock", (0.42, 0.40, 0.36), 0.9)
    M["bark"] = material("bark", (0.22, 0.15, 0.10), 0.9)
    M["leaf"] = material("leaf", (0.18, 0.42, 0.10), 0.7)
    M["grass"] = material("grass", (0.25, 0.48, 0.12), 0.7)
    M["fern"] = material("fern", (0.16, 0.40, 0.12), 0.7)
    M["glow"] = material("glow", (1.0, 0.8, 0.4), 0.4, emit=(1.0, 0.75, 0.35))
    M["cap"] = material("cap", (0.55, 0.35, 0.65), 0.6, emit=(0.4, 0.7, 1.0))
    M["stem"] = material("stem", (0.85, 0.80, 0.70), 0.7)
    # the Music Seeker
    M["skin"] = material("skin", (0.62, 0.42, 0.30), 0.6)
    M["hair"] = material("hair", (0.06, 0.05, 0.06), 0.5)
    M["cloth_white"] = material("cloth_white", (0.85, 0.83, 0.78), 0.9)
    M["cloth_blue"] = material("cloth_blue", (0.08, 0.20, 0.50), 0.85)
    M["leather"] = material("leather", (0.30, 0.17, 0.08), 0.7)
    M["leggings"] = material("leggings", (0.08, 0.08, 0.12), 0.8)
    M["fur"] = material("fur", (0.75, 0.70, 0.62), 1.0)
    M["wood"] = material("wood", (0.30, 0.20, 0.10), 0.8)
    M["crystal"] = material("crystal", (0.40, 0.80, 1.0), 0.1, emit=(0.35, 0.85, 1.0))
    M["eye"] = material("eye", (0.03, 0.02, 0.02), 0.3)


# ---------------------------------------------------------------- rocks

def make_rock(name, seed, size, facets=5, facet_pull=0.85, bury=0.18):
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=5, radius=1.0)
    off = Vector((rng.uniform(0, 50), rng.uniform(0, 50), rng.uniform(0, 50)))
    planes = []
    for _ in range(facets):
        d = rand_unit(rng)
        d.z = abs(d.z) * 0.8 + 0.1  # facets mostly on the upper half
        planes.append((d.normalized(), rng.uniform(0.62, 0.82)))
    for v in bm.verts:
        n = v.co.normalized()
        p = n * (1.0 + 0.30 * fbm(n * 1.2 + off, 3) + 0.05 * fbm(n * 4.5 + off, 2))
        for pn, dist in planes:
            s = p.dot(pn)
            if s > dist:
                p -= pn * (s - dist) * facet_pull
        p = Vector((p.x * size[0], p.y * size[1], p.z * size[2]))
        floor = -0.45 * size[2]
        if p.z < floor:
            p.z = floor + (p.z - floor) * 0.12
        v.co = p
    for _ in range(2):
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    mb = MB()
    lookup = {}
    for v in bm.verts:
        p = v.co + Vector((0, 0, 0.45 * size[2] - bury * size[2]))
        b = 0.5 + 0.5 * noise.noise(v.co * 0.8 + off)
        lookup[v.index] = mb.vert(p, (1.0, 0.0, b, 0.0))
    for f in bm.faces:
        mb.face([lookup[v.index] for v in f.verts])
    bm.free()
    mb.bake_ao(rays=16, dist=max(size) * 0.9, strength=0.9)
    # darken where the rock meets the ground
    for i, p in enumerate(mb.v):
        r, g, b, a = mb.c[i]
        mb.c[i] = (r * (0.45 + 0.55 * smoothstep(-0.05, 0.35, p.z)), g, b, a)
    return mb.build(name, [M["rock"]])


# ---------------------------------------------------------------- ground

GROUND_SIZE = 48.0
GROUND_RES = 120


def path_center_x(y):
    """The path enters from the south (Blender -Y) and winds to the glade's heart."""
    return 2.6 * math.sin(y * 0.11) - 1.0


def ground_height(x, y):
    r = math.hypot(x, y)
    rim = smoothstep(11.0, 23.0, r) * 2.4
    hum = 0.45 * fbm(Vector((x * 0.07, y * 0.07, 3.1)), 3) + 0.08 * fbm(Vector((x * 0.45, y * 0.45, 7.7)), 2)
    pm = path_mask(x, y)
    return rim + hum - pm * 0.07


def path_mask(x, y):
    if y > 3.5:
        fade = 1.0 - smoothstep(3.5, 6.5, y)
    else:
        fade = 1.0
    d = abs(x - path_center_x(y))
    w = 1.0 + 0.25 * noise.noise(Vector((x * 0.3, y * 0.3, 1.7)))
    return (1.0 - smoothstep(w * 0.55, w * 1.1, d)) * fade


def make_ground():
    mb = MB()
    n = GROUND_RES
    step = GROUND_SIZE / n
    half = GROUND_SIZE / 2.0
    grid = []
    for j in range(n + 1):
        row = []
        for i in range(n + 1):
            x = -half + i * step
            y = -half + j * step
            z = ground_height(x, y)
            pm = path_mask(x, y)
            row.append(mb.vert((x, y, z), (1.0 - 0.15 * pm, 0.0, pm, 0.0)))
        grid.append(row)
    for j in range(n):
        for i in range(n):
            mb.face((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    return mb.build("glade_ground", [M["ground"]])


# ---------------------------------------------------------------- trees

def grow_branch(bark, start, direction, length, radius, depth, max_depth, rng, tips, pods, tree_h):
    segs = max(4, int(length / 0.3))
    pts = [start.copy()]
    radii = [radius]
    d = direction.normalized()
    p = start.copy()
    for i in range(1, segs + 1):
        wander = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))) * (0.10 + 0.04 * depth)
        lift = UP * (0.07 if depth < max_depth else -0.03)
        d = (d + wander + lift).normalized()
        p = p + d * (length / segs)
        pts.append(p.copy())
        radii.append(radius * (1.0 - 0.72 * (i / segs) ** 0.9))
    ridges = 7 if depth == 0 else 4
    amp = 0.10 if depth == 0 else 0.06

    def col(t, q):
        return (1.0, 0.15 * depth, rng.random(), 0.0)

    tube(bark, pts, radii, 12 if depth == 0 else (8 if depth == 1 else 6), col, 0, ridges, amp, 0.35)
    if depth >= max_depth:
        tips.append((pts[-1], radius))
        return
    children = 3 if depth == 0 else rng.choice((2, 3))
    for c in range(children):
        t = rng.uniform(0.55, 0.95) if depth == 0 else rng.uniform(0.35, 0.9)
        j = min(len(pts) - 2, max(1, int(t * segs)))
        axis = (pts[j + 1] - pts[j]).normalized()
        a, b = basis_from(axis)
        az = c * 2.399 + rng.uniform(-0.4, 0.4)
        spread = math.radians(rng.uniform(35, 58))
        out = (a * math.cos(az) + b * math.sin(az))
        nd = (axis * math.cos(spread) + out * math.sin(spread)).normalized()
        grow_branch(bark, pts[j], nd, length * rng.uniform(0.55, 0.7), radii[j] * 0.72,
                    depth + 1, max_depth, rng, tips, pods, tree_h)
        if depth + 1 == max_depth and rng.random() < 0.18:
            pods.append(pts[j].copy())
    # the main stem carries on as a leading branch, ending in a tip too
    if depth >= 1:
        tips.append((pts[-1], radius))


def leaf_puff(leaf, center, radius, count, rng, tree_h):
    for _ in range(count):
        u = rand_unit(rng)
        u.z = u.z * 0.7 + 0.25
        u.normalize()
        depth = rng.uniform(0.55, 1.0) ** 0.6
        c = center + Vector((u.x, u.y, u.z * 0.75)) * radius * depth
        tilt = rand_unit(rng)
        ln = (u * 0.6 + tilt * 0.4).normalized()
        axis, _ = basis_from(ln)
        rot = Matrix.Rotation(rng.uniform(0, TAU), 3, ln)
        axis = rot @ axis
        size = rng.uniform(0.17, 0.27)
        ao = (0.3 + 0.7 * depth ** 1.5) * (0.65 + 0.35 * smoothstep(0.3, 1.0, c.z / tree_h))
        soft_n = (u * 0.85 + ln * 0.15).normalized()
        leaf_quad(leaf, c, axis, ln, size, size * 0.55, (ao, 1.0, rng.random(), 0.0), 0, 0.3, soft_n)


def pod(mb, attach, rng):
    drop = rng.uniform(0.25, 0.55)
    top = attach
    bottom = attach - UP * drop

    def sc(t, q):
        return (1.0, 1.0, 0.5, 0.0)

    tube(mb, [top, (top + bottom) * 0.5 + Vector((0.02, 0, 0)), bottom], [0.012, 0.01, 0.008], 4, sc, 0, cap=False)
    s = rng.uniform(0.07, 0.11)
    prof = [(0.001, 0.0), (0.45, -0.25), (0.75, -0.7), (0.7, -1.2), (0.4, -1.6), (0.001, -1.8)]
    prof = [(r * s, z * s) for r, z in prof]
    lathe(mb, prof, 8, lambda j, p: (1.0, 1.0, 0.5, 1.0), 1, center=bottom)


def make_tree(name, seed, trunk_len, trunk_r, max_depth, puff_r, puff_leaves, roots=5):
    rng = random.Random(seed)
    bark = MB()
    tips, pods = [], []
    lean = Vector((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), 1.0)).normalized()
    tree_h = trunk_len * 1.6
    grow_branch(bark, Vector((0, 0, -0.3)), lean, trunk_len, trunk_r, 0, max_depth, rng, tips, pods, tree_h)
    # flared roots
    for k in range(roots):
        az = TAU * k / roots + rng.uniform(-0.3, 0.3)
        out = Vector((math.cos(az), math.sin(az), 0.0))
        pts, radii = [], []
        for i in range(7):
            t = i / 6
            pts.append(out * (trunk_r * 0.4 + t * trunk_r * 3.4) + UP * (trunk_r * 1.3 * (1 - t) ** 1.6 - 0.18 * t))
            radii.append(trunk_r * (0.55 * (1 - t) + 0.08))

        tube(bark, pts, radii, 8, lambda t, q: (1.0, 0.0, 0.5, 0.0), 0, 3, 0.08, 0.5)
    bark.bake_ao(rays=12, dist=trunk_r * 4.0, strength=0.85)
    for i, p in enumerate(bark.v):
        r, g, b, a = bark.c[i]
        bark.c[i] = (r * (0.5 + 0.5 * smoothstep(-0.2, 1.0, p.z)), g, b, a)
    leaves = MB()
    for p, r in tips:
        leaf_puff(leaves, p + UP * 0.15, puff_r * rng.uniform(0.8, 1.2), puff_leaves, rng, tree_h)
    glow = MB()
    for p in pods[:8]:
        pod(glow, p, rng)
    mb = MB()
    mb.merge(bark, mat=0)
    mb.merge(leaves, mat=1)
    # pod strings use bark, pod bulbs glow
    mb.merge(glow, mat_offset=0)
    # glow faces were authored with mat 0 (string) / 1 (bulb): remap to bark / glow
    start = len(mb.fm) - len(glow.fm)
    for i in range(start, len(mb.fm)):
        mb.fm[i] = 0 if mb.fm[i] == 0 else 2
    print(f"{name}: {len(mb.v)} verts, {len(tips)} leaf puffs, {min(len(pods), 8)} pods")
    return mb.build(name, [M["bark"], M["leaf"], M["glow"]])


# ---------------------------------------------------------------- ferns

def make_fern(name, seed, fronds=7, length=1.0):
    """Seven fronds, one per note of the scale. One is still a fiddlehead:
    a curled scroll like the head of a violin."""
    rng = random.Random(seed)
    mb = MB()
    curled = rng.randrange(fronds)
    for k in range(fronds):
        az = TAU * k / fronds + rng.uniform(-0.25, 0.25)
        out = Vector((math.cos(az), math.sin(az), 0.0))
        tone = rng.random()
        if k == curled:
            pts, radii = [], []
            h = length * 0.45
            for i in range(10):
                t = i / 9
                pts.append(out * 0.04 * t + UP * h * t)
            # a log spiral scroll at the top, curling outward and down
            top = pts[-1]
            for i in range(1, 18):
                a = i * 0.42
                rr = 0.09 * math.exp(-0.11 * i)
                pts.append(top + out * (rr * math.sin(a)) + UP * (rr * (math.cos(a) - 1.0) + 0.02))
            radii = [0.016 * (1 - 0.6 * i / len(pts)) for i in range(len(pts))]
            tube(mb, pts, radii, 5, lambda t, q: (0.55 + 0.45 * t, 0.6 * t, tone, 0.0), 0)
            continue
        L = length * rng.uniform(0.8, 1.15)
        rise = math.radians(rng.uniform(55, 70))
        droop = rng.uniform(0.75, 1.0)
        side = UP.cross(out).normalized()

        def at(t):
            return out * (math.cos(rise) * t * L * 1.1) + UP * (math.sin(rise) * t * L - droop * t * t * L * 0.9) + UP * 0.02

        steps = 14
        prev_l = prev_r = None
        for i in range(steps + 1):
            t = i / steps
            p = at(t)
            w = 0.012 * (1 - t) + 0.003
            col = (0.45 + 0.55 * t, t, tone, 0.0)
            l = mb.vert(p + side * w, col, UP)
            r = mb.vert(p - side * w, col, UP)
            if prev_l is not None:
                mb.face((prev_l, prev_r, r, l))
            prev_l, prev_r = l, r
        for i in range(2, 22):
            t = i / 22
            p = at(t)
            tangent = (at(min(1.0, t + 0.02)) - at(max(0.0, t - 0.02))).normalized()
            plen = 0.2 * L * math.sin(math.pi * min(1.0, t * 1.05)) ** 0.8 + 0.02
            n = tangent.cross(side).normalized()
            if n.z < 0:
                n = -n
            for s in (-1, 1):
                ax = (side * s * 0.8 + tangent * 0.55 - n * 0.15).normalized()
                c = p + ax * plen * 0.5
                col = (0.45 + 0.55 * t, t, tone, 0.0)
                leaf_quad(mb, c, ax, n, plen, plen * 0.32, col, 0, 0.15, (n * 0.6 + UP * 0.4).normalized())
    return mb.build(name, [M["fern"]])


# ---------------------------------------------------------------- grass

def make_grass(name, seed, blades, h_range, radius):
    rng = random.Random(seed)
    mb = MB()
    for _ in range(blades):
        a = rng.uniform(0, TAU)
        rr = radius * math.sqrt(rng.random())
        base = Vector((math.cos(a) * rr, math.sin(a) * rr, -0.02))
        h = rng.uniform(*h_range)
        face_az = rng.uniform(0, TAU)
        side = Vector((math.cos(face_az), math.sin(face_az), 0.0))
        lean_dir = Vector((math.cos(a), math.sin(a), 0.0)) * 0.6 + rand_unit(rng) * 0.4
        lean_dir.z = 0
        lean = rng.uniform(0.15, 0.45)
        w = rng.uniform(0.025, 0.045)
        tone = rng.random()
        n = side.cross(UP).normalized()
        segs = 4
        prev = None
        for i in range(segs + 1):
            t = i / segs
            p = base + UP * h * t + lean_dir * (lean * h * t * t)
            col = (0.35 + 0.65 * t, t * t, tone, 0.0)
            soft = (UP * 0.65 + n * 0.35).normalized()
            if i == segs:
                tip = mb.vert(p, col, soft)
                mb.face((prev[0], prev[1], tip))
            else:
                ww = w * (1 - t * 0.85)
                l = mb.vert(p + side * ww * 0.5, col, soft)
                r = mb.vert(p - side * ww * 0.5, col, soft)
                if prev is not None:
                    mb.face((prev[0], prev[1], r, l))
                prev = (l, r)
    return mb.build(name, [M["grass"]])


# ---------------------------------------------------------------- mushrooms

CAP_PROFILE = [  # (radius, height) of a bell: apex, shoulder, flared rim, then the underside
    (0.001, 1.00), (0.25, 0.97), (0.45, 0.88), (0.60, 0.70), (0.70, 0.46),
    (0.78, 0.22), (0.90, 0.06), (0.97, 0.00),
    (0.86, 0.03), (0.60, 0.13), (0.32, 0.20), (0.06, 0.24),
]
UNDERSIDE_FROM = 8


def bellcap(mb, base, height, cap_r, cap_h, lean, rng):
    tone = rng.random()
    tilt = Matrix.Rotation(lean, 3, Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)).normalized())
    stem_prof = []
    for i in range(7):
        t = i / 6
        r = cap_r * (0.26 * (1 - t) + 0.17 * t) * (1 + 0.5 * (1 - t) ** 4)
        stem_prof.append((r, height * t - 0.03))

    lathe(mb, stem_prof, 10, lambda j, p: (0.55 + 0.45 * j / 6, 0.0, tone, 0.0), 1, center=base, tilt=tilt)
    top = base + tilt @ Vector((0, 0, height - cap_h * 0.25))
    prof = [(r * cap_r, z * cap_h) for r, z in CAP_PROFILE]

    def cc(j, p):
        under = j >= UNDERSIDE_FROM
        return (0.6 if under else 1.0, 0.0, tone, 1.0 if under else (0.5 if j == UNDERSIDE_FROM - 1 else 0.0))

    lathe(mb, prof, 16, cc, 0, center=top, tilt=tilt)


def make_mushrooms(name, seed, specs):
    rng = random.Random(seed)
    mb = MB()
    for (x, y, h, r, lean) in specs:
        bellcap(mb, Vector((x, y, 0.0)), h, r, r * 1.05, lean, rng)
    mb.bake_ao(rays=10, dist=0.6, strength=0.6)
    return mb.build(name, [M["cap"], M["stem"]])


# ---------------------------------------------------------------- export

def export(ob, filename):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    path = os.path.join(OUT_DIR, filename)
    base = dict(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True)
    attempts = [
        dict(export_vertex_color='ACTIVE', export_all_vertex_colors=False),
        dict(export_vertex_color='ACTIVE'),
        dict(export_colors=True),
        {},
    ]
    for extra in attempts:
        try:
            bpy.ops.export_scene.gltf(**base, **extra)
            print("exported", filename, extra)
            return
        except TypeError as e:
            print("retrying export:", e)
    raise RuntimeError("glTF export failed for " + filename)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT_DIR, exist_ok=True)
    make_materials()
    assets = [
        (make_ground(), "glade_ground.glb"),
        (make_rock("rock_boulder", 11, (2.1, 1.7, 1.45)), "rock_boulder.glb"),
        (make_rock("rock_mid", 23, (1.15, 0.95, 0.8), facets=4), "rock_mid.glb"),
        (make_rock("rock_slab", 37, (1.4, 1.1, 0.38), facets=3, facet_pull=0.95, bury=0.3), "rock_slab.glb"),
        (make_tree("songwood_hero", 5, 5.2, 0.5, 3, 1.4, 300), "songwood_hero.glb"),
        (make_tree("songwood_small", 17, 3.6, 0.26, 2, 1.2, 240, roots=4), "songwood_small.glb"),
        (make_fern("scrollfern", 3, length=1.4), "scrollfern.glb"),
        (make_grass("grass_short", 41, 34, (0.18, 0.42), 0.22), "grass_short.glb"),
        (make_grass("grass_tall", 43, 22, (0.45, 0.9), 0.2), "grass_tall.glb"),
        (make_mushrooms("bellcap_cluster", 61, [
            (0.0, 0.0, 0.42, 0.22, 0.05), (0.2, 0.08, 0.26, 0.13, 0.25),
            (-0.12, 0.17, 0.17, 0.09, 0.35), (0.09, -0.17, 0.12, 0.07, 0.3)]), "bellcap_cluster.glb"),
        (make_mushrooms("bellcap_giant", 67, [(0.0, 0.0, 1.7, 0.85, 0.06)]), "bellcap_giant.glb"),
    ]
    for ob, fn in assets:
        export(ob, fn)
    # lay the assets out in a row for browsing in Blender (exports are at the origin)
    x = 0.0
    for ob, fn in assets:
        if ob.name == "glade_ground":
            ob.location = (0, -40, 0)
            continue
        ob.location = (x, 0, 0)
        x += max(ob.dimensions.x, 1.0) + 1.5
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    print("done:", OUT_DIR)


if __name__ == "__main__":
    main()
