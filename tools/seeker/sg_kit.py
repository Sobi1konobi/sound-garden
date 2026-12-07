"""Geometry kit for the Seeker build script.

Everything here works in GODOT coordinates (x right, y up, the character
faces -z) and is converted to Blender's z-up space only when an object is
created, so the exported glTF lands in Godot already facing forward.

Only numpy and Blender's own modules are used, so this runs inside any stock
Blender 4.x install.
"""
import math
import numpy as np
import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

TAU = math.tau


def g2b(p):
    """Godot (x, y, z) -> Blender (x, -z, y)."""
    p = np.asarray(p, dtype=np.float64)
    return np.stack([p[..., 0], -p[..., 2], p[..., 1]], axis=-1)


def b2g(p):
    p = np.asarray(p, dtype=np.float64)
    return np.stack([p[..., 0], p[..., 2], -p[..., 1]], axis=-1)


def nrm(v):
    v = np.asarray(v, dtype=np.float64)
    n = np.linalg.norm(v, axis=-1, keepdims=True)
    return v / np.maximum(n, 1e-12)


def smooth(e0, e1, x):
    t = np.clip((np.asarray(x, dtype=np.float64) - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def bez(p0, p1, p2, n, p3=None):
    """Quadratic (or cubic, with p3) Bezier sampled at n points."""
    t = np.linspace(0.0, 1.0, n)[:, None]
    p0, p1, p2 = (np.asarray(p, dtype=np.float64) for p in (p0, p1, p2))
    if p3 is None:
        return (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2
    p3 = np.asarray(p3, dtype=np.float64)
    return (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3


def catmull(pts, n):
    """A smooth Catmull-Rom curve through pts, n samples."""
    pts = np.asarray(pts, dtype=np.float64)
    P = np.vstack([2 * pts[0] - pts[1], pts, 2 * pts[-1] - pts[-2]])
    seg = len(pts) - 1
    out = []
    for i in range(n):
        u = i / (n - 1) * seg
        k = min(int(u), seg - 1)
        t = u - k
        p0, p1, p2, p3 = P[k], P[k + 1], P[k + 2], P[k + 3]
        out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                          + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    return np.array(out)


def resample(path, n):
    path = np.asarray(path, dtype=np.float64)
    d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    s = np.linspace(0, d[-1], n)
    return np.stack([np.interp(s, d, path[:, k]) for k in range(3)], axis=1)


# ------------------------------------------------------------------ the Part

class Part:
    """A mesh under construction: verts (Godot space), quad/tri faces, a UV per
    face corner, one material slot per face, and how it is weighted."""

    def __init__(self, name, mat, bones=None, smooth_shade=True):
        self.name = name
        self.verts = []
        self.faces = []
        self.uvs = []
        self.fmat = []
        self.mats = [mat] if mat else []
        self.bones = bones          # str (rigid), dict, or callable(P)->dict
        self.smooth = smooth_shade
        self.mods = []              # ("subsurf", lvl) / ("solidify", t, off) / ("bevel", w, segs)
        self.sharp = False

    # internal
    def _mat_index(self, mat):
        if mat is None:
            return 0
        if mat not in self.mats:
            self.mats.append(mat)
        return self.mats.index(mat)

    def add_grid(self, P, U=None, closed_u=False, mat=None, flip=False):
        """P: (rows, cols, 3) points. Rows run along v, cols along u."""
        P = np.asarray(P, dtype=np.float64)
        R, C = P.shape[:2]
        base = len(self.verts)
        self.verts.extend(P.reshape(-1, 3).tolist())
        if U is None:
            uu = np.linspace(0, 1, C + (1 if closed_u else 0))
            vv = np.linspace(0, 1, R)
            U = np.stack(np.meshgrid(uu, vv), axis=-1)
        mi = self._mat_index(mat)
        cols = C if closed_u else C - 1
        for r in range(R - 1):
            for c in range(cols):
                c1 = (c + 1) % C
                a, b, cc, d = base + r * C + c, base + r * C + c1, base + (r + 1) * C + c1, base + (r + 1) * C + c
                uv = [U[r, c], U[r, c + 1], U[r + 1, c + 1], U[r + 1, c]]
                f = [a, b, cc, d]
                if flip:
                    f = f[::-1]
                    uv = uv[::-1]
                self.faces.append(f)
                self.uvs.append([tuple(x) for x in uv])
                self.fmat.append(mi)
        return base

    def add_fan(self, ring_idx, center, uvc=(0.5, 0.5), mat=None, flip=False, uv_ring=None):
        """Close a ring of existing vertex indices with a fan to a new centre vertex."""
        ci = len(self.verts)
        self.verts.append(list(center))
        mi = self._mat_index(mat)
        n = len(ring_idx)
        for i in range(n):
            a, b = ring_idx[i], ring_idx[(i + 1) % n]
            f = [a, b, ci]
            if uv_ring is not None:
                uv = [uv_ring[i], uv_ring[(i + 1) % n], uvc]
            else:
                ang0, ang1 = i / n * TAU, (i + 1) / n * TAU
                uv = [(0.5 + 0.5 * math.cos(ang0), 0.5 + 0.5 * math.sin(ang0)),
                      (0.5 + 0.5 * math.cos(ang1), 0.5 + 0.5 * math.sin(ang1)), uvc]
            if flip:
                f = f[::-1]
                uv = uv[::-1]
            self.faces.append(f)
            self.uvs.append(uv)
            self.fmat.append(mi)

    def add_poly(self, pts, uvs, mat=None):
        base = len(self.verts)
        self.verts.extend([list(p) for p in pts])
        self.faces.append(list(range(base, base + len(pts))))
        self.uvs.append([tuple(u) for u in uvs])
        self.fmat.append(self._mat_index(mat))

    def merge(self, other):
        base = len(self.verts)
        self.verts.extend(other.verts)
        for f, uv, m in zip(other.faces, other.uvs, other.fmat):
            self.faces.append([i + base for i in f])
            self.uvs.append(uv)
            self.fmat.append(self._mat_index(other.mats[m]))
        return self


# ------------------------------------------------------------------ builders

def frames_along(path, up=None, out_center=None, out_dirs=None):
    """Tangent / normal / binormal frames along a path. The normal is taken
    from out_dirs, from away-from out_center, from an up vector, or by
    parallel transport, in that order of preference."""
    path = np.asarray(path, dtype=np.float64)
    n = len(path)
    T = np.zeros_like(path)
    T[1:-1] = path[2:] - path[:-2]
    T[0] = path[1] - path[0]
    T[-1] = path[-1] - path[-2]
    T = nrm(T)
    N = np.zeros_like(path)
    if out_dirs is not None:
        ref = np.broadcast_to(np.asarray(out_dirs, dtype=np.float64), path.shape)
    elif out_center is not None:
        ref = path - np.asarray(out_center)
    elif up is not None:
        ref = np.broadcast_to(np.asarray(up, dtype=np.float64), path.shape)
    else:
        ref = None
    if ref is not None:
        for i in range(n):
            r = ref[i] - T[i] * np.dot(ref[i], T[i])
            if np.linalg.norm(r) < 1e-8:
                r = np.cross(T[i], [1, 0, 0]) if abs(T[i][0]) < 0.9 else np.cross(T[i], [0, 1, 0])
            N[i] = nrm(r)
    else:
        a = np.array([0, 0, -1.0]) if abs(T[0][2]) < 0.9 else np.array([1.0, 0, 0])
        N[0] = nrm(a - T[0] * np.dot(a, T[0]))
        for i in range(1, n):
            v = N[i - 1] - T[i] * np.dot(N[i - 1], T[i])
            N[i] = nrm(v)
    B = nrm(np.cross(T, N))
    return T, N, B


def sweep(part, path, rx, ry=None, segs=12, mat=None, cap0=False, cap1=False, up=None,
          out_center=None, out_dirs=None, shape=None, u_scale=1.0, v_scale=1.0, phase=0.0, flip=False):
    """An elliptical (or custom) tube along path. rx/ry: scalars or per-point arrays.
    rx runs along the frame's binormal B, ry along its normal N.
    shape(a, i) may return a radius multiplier per angle (e.g. folds)."""
    path = np.asarray(path, dtype=np.float64)
    n = len(path)
    rx = np.broadcast_to(np.asarray(rx, dtype=np.float64), (n,))
    ry = rx if ry is None else np.broadcast_to(np.asarray(ry, dtype=np.float64), (n,))
    T, N, B = frames_along(path, up, out_center, out_dirs)
    ang = np.linspace(0, TAU, segs, endpoint=False) + phase
    P = np.zeros((n, segs, 3))
    for i in range(n):
        m = np.ones(segs) if shape is None else shape(ang, i)
        P[i] = path[i] + (np.outer(np.cos(ang) * rx[i] * m, B[i]) + np.outer(np.sin(ang) * ry[i] * m, N[i]))
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    vv = L / max(L[-1], 1e-9) * v_scale
    uu = np.linspace(0, 1, segs + 1) * u_scale
    U = np.stack(np.meshgrid(uu, vv), axis=-1)
    base = part.add_grid(P, U, closed_u=True, mat=mat, flip=not flip)
    if cap0:
        part.add_fan([base + k for k in range(segs)][::-1], path[0], mat=mat, flip=flip)
    if cap1:
        part.add_fan([base + (n - 1) * segs + k for k in range(segs)], path[-1], mat=mat, flip=flip)
    return P


def lathe(part, profile, segs=24, center=(0, 0, 0), mat=None, cap0=False, cap1=False, flip=False,
          shape=None, scale_xz=(1.0, 1.0), u_scale=1.0, arc=TAU, ang0=0.0):
    """Revolve profile [(r, y), ...] around a vertical axis through center."""
    profile = np.asarray(profile, dtype=np.float64)
    n = len(profile)
    closed = abs(arc - TAU) < 1e-6
    k = segs if closed else segs + 1
    ang = ang0 + np.linspace(0, arc, segs, endpoint=False) if closed else ang0 + np.linspace(0, arc, segs + 1)
    c = np.asarray(center, dtype=np.float64)
    P = np.zeros((n, k, 3))
    for i in range(n):
        r = profile[i, 0] * (np.ones(k) if shape is None else shape(ang, i))
        P[i, :, 0] = c[0] + np.sin(ang) * r * scale_xz[0]
        P[i, :, 1] = c[1] + profile[i, 1]
        P[i, :, 2] = c[2] - np.cos(ang) * r * scale_xz[1]
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(profile, axis=0), axis=1))]
    vv = L / max(L[-1], 1e-9)
    uu = np.linspace(0, 1, (segs + 1) if closed else k) * u_scale
    U = np.stack(np.meshgrid(uu, vv), axis=-1)
    base = part.add_grid(P, U, closed_u=closed, mat=mat, flip=flip)
    if cap0 and closed:
        part.add_fan([base + j for j in range(k)], c + [0, profile[0, 1], 0], mat=mat, flip=not flip)
    if cap1 and closed:
        part.add_fan([base + (n - 1) * k + j for j in range(k)], c + [0, profile[-1, 1], 0], mat=mat, flip=flip)
    return P


def loft(part, rings, mat=None, closed=True, flip=False, cap0=False, cap1=False, U=None):
    """Rings: (n, m, 3). Closed loops by default."""
    rings = np.asarray(rings, dtype=np.float64)
    n, m = rings.shape[:2]
    if U is None:
        L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rings.mean(axis=1), axis=0), axis=1))]
        vv = L / max(L[-1], 1e-9)
        uu = np.linspace(0, 1, m + (1 if closed else 0))
        U = np.stack(np.meshgrid(uu, vv), axis=-1)
    base = part.add_grid(rings, U, closed_u=closed, mat=mat, flip=flip)
    if cap0:
        part.add_fan([base + j for j in range(m)][::-1], rings[0].mean(axis=0), mat=mat, flip=flip)
    if cap1:
        part.add_fan([base + (n - 1) * m + j for j in range(m)], rings[-1].mean(axis=0), mat=mat, flip=flip)
    return base


def strand(part, path, w, th, mat=None, out_center=None, out_dirs=None, up=None, segs=8,
           taper=1.4, tip=0.06, root_w=None, curl=0.0, u0=0.0, u1=1.0):
    """A hair clump / ribbon: a flattened, tapering lens-shaped tube.
    w: half-width at the root, th: half-thickness at the root."""
    path = np.asarray(path, dtype=np.float64)
    n = len(path)
    t = np.linspace(0, 1, n)
    wr = w * ((1 - t) ** (1.0 / taper) * (1 - tip) + tip) if np.isscalar(w) else np.asarray(w)
    if root_w is not None:
        wr = wr * lerp(root_w, 1.0, smooth(0.0, 0.25, t))
    thr = th * (1 - 0.55 * t) if np.isscalar(th) else np.asarray(th)

    def lens(a, i):
        # a lens / almond section: thick in the middle, thin at the edges
        return np.ones_like(a)

    T, N, B = frames_along(path, up, out_center, out_dirs)
    ang = np.linspace(0, TAU, segs, endpoint=False)
    P = np.zeros((n, segs, 3))
    for i in range(n):
        ca, sa = np.cos(ang), np.sin(ang)
        bend = curl * (ca ** 2) * wr[i]
        P[i] = path[i] + np.outer(ca * wr[i], B[i]) + np.outer(sa * thr[i] * (0.35 + 0.65 * np.abs(sa) ** 0.5) - bend, N[i])
    uu = np.linspace(u0, u1, segs + 1)
    U = np.stack(np.meshgrid(uu, t), axis=-1)
    base = part.add_grid(P, U, closed_u=True, mat=mat, flip=True)
    # pointed tip
    part.add_fan([base + (n - 1) * segs + k for k in range(segs)], path[-1] + (path[-1] - path[-2]) * 0.6,
                 uvc=((u0 + u1) * 0.5, 1.0), mat=mat, flip=True,
                 uv_ring=[(uu[k], 1.0) for k in range(segs)])
    return P


def ribbon(part, path, w, mat=None, up=None, out_dirs=None, out_center=None, u0=0.0, u1=1.0, flip=False, twist=None):
    """A flat strip of half-width w (scalar or per point) along path, normal = frame N."""
    path = np.asarray(path, dtype=np.float64)
    n = len(path)
    w = np.broadcast_to(np.asarray(w, dtype=np.float64), (n,))
    T, N, B = frames_along(path, up, out_center, out_dirs)
    if twist is not None:
        tw = np.broadcast_to(np.asarray(twist, dtype=np.float64), (n,))
        B = B * np.cos(tw)[:, None] + N * np.sin(tw)[:, None]
    P = np.stack([path - B * w[:, None], path + B * w[:, None]], axis=1)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    vv = L / max(L[-1], 1e-9)
    U = np.stack(np.meshgrid([u0, u1], vv), axis=-1)
    part.add_grid(P, U, mat=mat, flip=flip)
    return P


def ellipsoid(part, c, r, segs=16, rings=10, mat=None, deform=None):
    c = np.asarray(c, dtype=np.float64)
    r = np.broadcast_to(np.asarray(r, dtype=np.float64), (3,))
    th = np.linspace(0, math.pi, rings + 1)[1:-1]
    ph = np.linspace(0, TAU, segs, endpoint=False)
    P = np.zeros((len(th), segs, 3))
    for i, t in enumerate(th):
        P[i, :, 0] = np.sin(t) * np.sin(ph)
        P[i, :, 1] = np.cos(t)
        P[i, :, 2] = -np.sin(t) * np.cos(ph)
    if deform is not None:
        P = deform(P)
    P = c + P * r
    uu = np.linspace(0, 1, segs + 1)
    vv = th / math.pi
    U = np.stack(np.meshgrid(uu, vv), axis=-1)
    base = part.add_grid(P, U, closed_u=True, mat=mat, flip=True)
    top = c + (deform(np.array([[[0, 1.0, 0]]]))[0, 0] if deform else np.array([0, 1.0, 0])) * r
    bot = c + (deform(np.array([[[0, -1.0, 0]]]))[0, 0] if deform else np.array([0, -1.0, 0])) * r
    part.add_fan([base + k for k in range(segs)], top, uvc=(0.5, 0.0), mat=mat, flip=False)
    part.add_fan([base + (len(th) - 1) * segs + k for k in range(segs)][::-1], bot, uvc=(0.5, 1.0), mat=mat, flip=False)
    return P


def box(part, c, size, mat=None, basis=None):
    """An axis-aligned (or basis-oriented) box; give it a bevel/subsurf for softness."""
    c = np.asarray(c, dtype=np.float64)
    h = np.asarray(size, dtype=np.float64) * 0.5
    Bm = np.eye(3) if basis is None else np.asarray(basis, dtype=np.float64)
    corners = np.array([[sx, sy, sz] for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)], dtype=np.float64) * h
    W = c + corners @ Bm.T
    idx = lambda sx, sy, sz: ((sx > 0) * 4 + (sy > 0) * 2 + (sz > 0))
    quads = [
        [idx(-1, -1, -1), idx(-1, -1, 1), idx(-1, 1, 1), idx(-1, 1, -1)],  # -x
        [idx(1, -1, -1), idx(1, 1, -1), idx(1, 1, 1), idx(1, -1, 1)],      # +x
        [idx(-1, -1, -1), idx(1, -1, -1), idx(1, -1, 1), idx(-1, -1, 1)],  # -y
        [idx(-1, 1, -1), idx(-1, 1, 1), idx(1, 1, 1), idx(1, 1, -1)],      # +y
        [idx(-1, -1, -1), idx(-1, 1, -1), idx(1, 1, -1), idx(1, -1, -1)],  # -z
        [idx(-1, -1, 1), idx(1, -1, 1), idx(1, 1, 1), idx(-1, 1, 1)],      # +z
    ]
    base = len(part.verts)
    part.verts.extend(W.tolist())
    mi = part._mat_index(mat)
    for q in quads:
        part.faces.append([base + i for i in q])
        part.uvs.append([(0, 0), (1, 0), (1, 1), (0, 1)])
        part.fmat.append(mi)
    return W


def gem(part, c, size, axis_basis=None, facets=6, mat=None, depth=(0.6, 1.0)):
    """A cut gemstone: a ring girdle, a flat table on top and a pointed pavilion."""
    c = np.asarray(c, dtype=np.float64)
    Bm = np.eye(3) if axis_basis is None else np.asarray(axis_basis, dtype=np.float64)
    sx, sy = size if not np.isscalar(size) else (size, size)
    a = np.linspace(0, TAU, facets, endpoint=False) + math.pi / facets * 0
    gird = np.stack([np.sin(a) * sx, np.cos(a) * sy, np.zeros(facets)], axis=1)
    table = np.stack([np.sin(a) * sx * 0.55, np.cos(a) * sy * 0.55, -np.full(facets, depth[0] * min(sx, sy) * 0.6)], axis=1)
    pav = np.array([0, 0, depth[1] * min(sx, sy) * 0.9])
    base = len(part.verts)
    pts = np.vstack([gird, table, pav[None], np.array([[0, 0, -depth[0] * min(sx, sy) * 0.6]])])
    part.verts.extend((c + pts @ Bm.T).tolist())
    mi = part._mat_index(mat)
    for i in range(facets):
        j = (i + 1) % facets
        for f in ([base + i, base + facets + i, base + facets + j, base + j],
                  [base + j, base + 2 * facets, base + i],
                  [base + facets + i, base + 2 * facets + 1, base + facets + j]):
            part.faces.append(f)
            part.uvs.append([(0.5, 0.5)] * len(f))
            part.fmat.append(mi)
    part.sharp = True


def torus(part, c, R, r, segs=24, rsegs=8, basis=None, mat=None, ry=None, arc=TAU):
    c = np.asarray(c, dtype=np.float64)
    Bm = np.eye(3) if basis is None else np.asarray(basis, dtype=np.float64)
    closed = abs(arc - TAU) < 1e-6
    a = np.linspace(0, arc, segs, endpoint=False) if closed else np.linspace(0, arc, segs)
    path = np.stack([np.cos(a) * R, np.zeros_like(a), np.sin(a) * R], axis=1)
    if closed:
        path = np.vstack([path, path[:1]])
    path = c + path @ Bm.T
    return sweep(part, path, r, ry if ry is not None else r, segs=rsegs, mat=mat,
                 out_center=c, cap0=not closed, cap1=not closed)


def basis_from(z_axis, up=(0, 1, 0)):
    """Columns x, y, z with z along z_axis."""
    z = nrm(np.asarray(z_axis, dtype=np.float64))
    up = np.asarray(up, dtype=np.float64)
    x = np.cross(up, z)
    if np.linalg.norm(x) < 1e-6:
        x = np.cross([1, 0, 0], z)
    x = nrm(x)
    y = np.cross(z, x)
    return np.stack([x, y, z], axis=1)


def rot_y(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def rot_x(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


def rot_z(a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


# ------------------------------------------------------------------ to Blender

def to_object(part, collection=None):
    mesh = bpy.data.meshes.new(part.name)
    V = g2b(np.asarray(part.verts, dtype=np.float64))
    mesh.from_pydata(V.tolist(), [], part.faces)
    mesh.update()
    uvl = mesh.uv_layers.new(name="UVMap")
    k = 0
    flat = []
    for uv in part.uvs:
        flat.extend(uv)
    uv_arr = np.asarray(flat, dtype=np.float64)
    if len(uv_arr) == len(uvl.data):
        uvl.data.foreach_set("uv", uv_arr.reshape(-1).tolist())
    obj = bpy.data.objects.new(part.name, mesh)
    (collection or bpy.context.scene.collection).objects.link(obj)
    for m in part.mats:
        obj.data.materials.append(m)
    if part.fmat:
        mesh.polygons.foreach_set("material_index", part.fmat)
    # weld coincident verts from closed seams, recompute normals outward-consistent
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = part.smooth and not part.sharp
    for mod in part.mods:
        kind = mod[0]
        if kind == "subsurf":
            m = obj.modifiers.new("subsurf", "SUBSURF")
            m.levels = mod[1]
            m.render_levels = mod[1]
            m.uv_smooth = 'PRESERVE_BOUNDARIES'
            m.boundary_smooth = 'PRESERVE_CORNERS' if len(mod) > 2 and mod[2] else 'ALL'
        elif kind == "solidify":
            m = obj.modifiers.new("solidify", "SOLIDIFY")
            m.thickness = mod[1]
            m.offset = mod[2] if len(mod) > 2 else -1.0
            m.use_even_offset = True
            m.use_quality_normals = True
        elif kind == "bevel":
            m = obj.modifiers.new("bevel", "BEVEL")
            m.width = mod[1]
            m.segments = mod[2] if len(mod) > 2 else 2
            m.limit_method = 'ANGLE'
        elif kind == "weld":
            m = obj.modifiers.new("weld", "WELD")
            m.merge_threshold = mod[1]
    if part.mods:
        bpy.context.view_layer.objects.active = obj
        for m in list(obj.modifiers):
            with bpy.context.temp_override(object=obj, active_object=obj):
                bpy.ops.object.modifier_apply(modifier=m.name)
    return obj


def obj_positions(obj):
    n = len(obj.data.vertices)
    co = np.zeros(n * 3)
    obj.data.vertices.foreach_get("co", co)
    return b2g(co.reshape(-1, 3))


def set_positions(obj, P):
    obj.data.vertices.foreach_set("co", g2b(P).reshape(-1).tolist())
    obj.data.update()


def bvh_of(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.transform(obj.matrix_world)
    t = BVHTree.FromBMesh(bm)
    bm.free()
    return t


def project(tree, pts, direction, offset=0.0006, max_dist=0.2):
    """Cast each Godot-space point along direction (Godot) onto tree; returns
    hit points pushed out along the hit normal by offset (None where missed)."""
    d = Vector(g2b(np.asarray(direction, dtype=np.float64)).tolist())
    out = np.zeros_like(pts)
    ok = np.ones(len(pts), dtype=bool)
    for i, p in enumerate(pts):
        o = Vector(g2b(p).tolist())
        hit, nrm_, _, _ = tree.ray_cast(o, d, max_dist)
        if hit is None:
            ok[i] = False
            out[i] = p
        else:
            out[i] = b2g(np.array(hit + nrm_ * offset))
    return out, ok
