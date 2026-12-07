"""Procedural textures for the Seeker, painted with numpy into Blender images
(packed, so they travel inside the .blend and the exported .glb)."""
import math
import numpy as np
import bpy

_cache = {}


def _rng(seed):
    return np.random.default_rng(seed)


def noise(res, scale, seed=0):
    """Tileable smooth noise in [0, 1]: band-limited white noise via FFT."""
    h, w = (res, res) if np.isscalar(res) else res
    r = _rng(seed).standard_normal((h, w))
    fy = np.fft.fftfreq(h)[:, None] * h
    fx = np.fft.fftfreq(w)[None, :] * w
    f = np.sqrt(fx * fx + fy * fy)
    spec = np.fft.fft2(r) * np.exp(-(f / scale) ** 2)
    n = np.real(np.fft.ifft2(spec))
    n -= n.min()
    return n / max(n.max(), 1e-9)


def fbm(res, base=4, octaves=5, seed=0, gain=0.5):
    out = 0
    amp = 1.0
    tot = 0
    for o in range(octaves):
        out = out + noise(res, base * 2 ** o, seed + o * 17) * amp
        tot += amp
        amp *= gain
    return out / tot


def streaks(res, density, seed=0, stretch=40.0):
    """Noise stretched along v (rows): hair / fur / brushed metal."""
    h, w = (res, res) if np.isscalar(res) else res
    r = _rng(seed).standard_normal((h, w))
    fy = np.fft.fftfreq(h)[:, None] * h
    fx = np.fft.fftfreq(w)[None, :] * w
    spec = np.fft.fft2(r) * np.exp(-(fx / density) ** 2 - (fy * stretch / density) ** 2)
    n = np.real(np.fft.ifft2(spec))
    n -= n.min()
    return n / max(n.max(), 1e-9)


def height_to_normal(hgt, strength=2.0):
    gy, gx = np.gradient(hgt)
    nx = -gx * strength * hgt.shape[1] / 256
    ny = gy * strength * hgt.shape[0] / 256
    nz = np.ones_like(hgt)
    l = np.sqrt(nx * nx + ny * ny + nz * nz)
    return np.stack([nx / l * 0.5 + 0.5, ny / l * 0.5 + 0.5, nz / l * 0.5 + 0.5], axis=-1)


def srgb_to_lin(c):
    c = np.asarray(c, dtype=np.float64)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def make_image(name, rgba, non_color=False):
    """rgba: (h, w, 3|4) float array in sRGB 0..1 (row 0 = top)."""
    if name in _cache and _cache[name].name in bpy.data.images:
        img = _cache[name]
        bpy.data.images.remove(img)
    rgba = np.clip(np.asarray(rgba, dtype=np.float32), 0, 1)
    h, w = rgba.shape[:2]
    if rgba.shape[2] == 3:
        rgba = np.concatenate([rgba, np.ones((h, w, 1), np.float32)], axis=2)
    img = bpy.data.images.new(name, width=w, height=h, alpha=True)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    # Blender rows run bottom-up
    img.pixels.foreach_set(np.flipud(rgba).reshape(-1).tolist())
    has_alpha = bool((rgba[..., 3] < 0.999).any())
    img.file_format = "PNG" if has_alpha else "JPEG"
    img.pack()
    _cache[name] = img
    return img


# ------------------------------------------------------------------ helpers for painting

def grid(h, w, x0, x1, y0, y1):
    """Pixel centre coordinates mapped to a metric box (y up)."""
    xs = np.linspace(x0, x1, w)
    ys = np.linspace(y1, y0, h)
    return np.meshgrid(xs, ys)


def seg_dist(X, Y, pts):
    """Distance from each pixel to a polyline; also returns the parameter along it (0..1)."""
    pts = np.asarray(pts, dtype=np.float64)
    best = np.full(X.shape, 1e9)
    tpar = np.zeros(X.shape)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ab = b - a
        l2 = max(ab @ ab, 1e-12)
        t = np.clip(((X - a[0]) * ab[0] + (Y - a[1]) * ab[1]) / l2, 0, 1)
        dx = X - (a[0] + t * ab[0])
        dy = Y - (a[1] + t * ab[1])
        d = np.sqrt(dx * dx + dy * dy)
        m = d < best
        best = np.where(m, d, best)
        tpar = np.where(m, (L[i] + t * math.sqrt(l2)) / L[-1], tpar)
    return best, tpar


def bezier_pts(p0, p1, p2, n=24, p3=None):
    t = np.linspace(0, 1, n)[:, None]
    p0, p1, p2 = map(np.asarray, (p0, p1, p2))
    if p3 is None:
        return (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2
    p3 = np.asarray(p3)
    return (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3


def aa(d, w, soft):
    """1 inside a stroke of half-width w, soft edge."""
    return np.clip((w - d) / soft + 0.5, 0, 1)


def mix(base, col, a):
    a = np.asarray(a)[..., None]
    return base * (1 - a) + np.asarray(col) * a


# ------------------------------------------------------------------ the eye

def eye_texture(res=512):
    """One anime eye (the character's right eye, outer corner at +x), with the
    lashes, lids, iris and highlights; transparent outside. Metric box:
    x -0.026..0.026, y -0.021..0.021."""
    W = H = res
    X, Y = grid(H, W, -0.026, 0.026, -0.021, 0.021)
    col = np.zeros((H, W, 3))
    alpha = np.zeros((H, W))
    soft = 0.052 / W * 1.2

    up = bezier_pts((-0.0175, -0.0015), (-0.006, 0.0145), (0.0205, 0.0035), 40, p3=(0.0195, 0.0035))
    up = bezier_pts((-0.0175, -0.0020), (-0.008, 0.0140), (0.012, 0.0125), 40, p3=(0.0215, 0.0015))
    lo = bezier_pts((-0.0155, -0.0045), (-0.002, -0.0125), (0.0175, -0.0045), 30)
    # inside the eye: below the upper lid and above the lower lid
    yu = np.interp(X, up[:, 0], up[:, 1], left=-1, right=-1)
    yl = np.interp(X, lo[:, 0], lo[:, 1], left=1, right=1)
    inside = np.clip((yu - Y) / soft + 0.5, 0, 1) * np.clip((Y - yl) / soft + 0.5, 0, 1)
    inside *= (X > -0.018) * (X < 0.0215)

    # sclera: warm white, shadowed under the upper lid
    sclera = np.array([0.97, 0.95, 0.94])
    shadow = np.clip((yu - Y) / 0.0045, 0, 1)
    eye = sclera[None, None, :] * (0.72 + 0.28 * shadow[..., None])
    eye = mix(eye, [0.82, 0.78, 0.82], np.clip(1 - (yu - Y) / 0.0022, 0, 1) * 0.5)

    # iris: an upright oval, dark ring, amber at the bottom
    cx, cy = 0.0012, -0.0008
    rx, ry = 0.0102, 0.0118
    r = np.sqrt(((X - cx) / rx) ** 2 + ((Y - cy) / ry) ** 2)
    iris_a = np.clip((1 - r) / 0.03, 0, 1)
    vgrad = np.clip((cy + ry - Y) / (2 * ry), 0, 1)          # 0 top -> 1 bottom
    ang = np.arctan2(Y - cy, X - cx)
    fib = 0.85 + 0.15 * np.sin(ang * 38 + np.sin(ang * 7) * 2) * np.clip(r * 1.5, 0, 1)
    top_c = np.array([0.20, 0.09, 0.045])
    mid_c = np.array([0.50, 0.25, 0.10])
    bot_c = np.array([0.93, 0.60, 0.26])
    ic = np.where(vgrad[..., None] < 0.55, top_c + (mid_c - top_c) * (vgrad / 0.55)[..., None],
                  mid_c + (bot_c - mid_c) * ((vgrad - 0.55) / 0.45)[..., None])
    ic = ic * fib[..., None]
    ring = np.clip((r - 0.82) / 0.18, 0, 1)
    ic = mix(ic, [0.13, 0.06, 0.035], ring * 0.9)
    pupil = np.clip((0.4 - np.sqrt(((X - cx) / (rx * 0.95)) ** 2 + ((Y - cy - 0.0008) / (ry * 0.95)) ** 2)) / 0.04, 0, 1)
    ic = mix(ic, [0.07, 0.03, 0.02], pupil)
    # lid shadow over the iris
    ic = ic * (0.55 + 0.45 * shadow[..., None])
    eye = mix(eye, ic, iris_a)
    # highlights
    for hx, hy, hr, a in ((-0.0035, 0.0038, 0.0029, 1.0), (0.0048, -0.0052, 0.0014, 0.9), (0.0058, 0.0015, 0.0008, 0.6)):
        d = np.sqrt((X - hx) ** 2 + ((Y - hy) * 0.9) ** 2)
        eye = mix(eye, [1, 1, 1], np.clip((hr - d) / soft + 0.5, 0, 1) * a)
    col = eye
    alpha = inside.copy()

    # upper lash line: thick, thickest and flicked at the outer corner
    d, t = seg_dist(X, Y, up)
    w = 0.0009 + 0.0016 * np.clip((t - 0.25) / 0.75, 0, 1) ** 1.3 + 0.0004 * np.clip(1 - t / 0.12, 0, 1)
    lash = aa(d, w, soft)
    # lean the line upward so it sits on top of the lid edge
    lash *= np.clip((Y - np.interp(X, up[:, 0], up[:, 1]) + w * 0.6) / soft + 0.5, 0, 1) * 0.0 + 1
    # wing and a few outer lashes
    for p0, p1, p2, ww in (((0.0195, 0.0022), (0.0235, 0.0035), (0.0258, 0.0068), 0.0009),
                           ((0.0165, 0.0075), (0.0200, 0.0100), (0.0222, 0.0130), 0.0006),
                           ((0.0110, 0.0110), (0.0130, 0.0140), (0.0150, 0.0165), 0.0005),
                           ((0.0205, 0.0010), (0.0240, -0.0005), (0.0255, -0.0012), 0.0006)):
        dd, tt = seg_dist(X, Y, bezier_pts(p0, p1, p2, 12))
        lash = np.maximum(lash, aa(dd, ww * (1 - 0.8 * tt), soft))
    lash_c = np.array([0.08, 0.05, 0.05])
    col = mix(col, lash_c, lash)
    alpha = np.maximum(alpha, lash)
    # lower lid: a thin soft line, darker at the outer end
    d, t = seg_dist(X, Y, lo)
    ll = aa(d, 0.00028 + 0.0005 * t, soft) * (0.35 + 0.5 * t)
    col = mix(col, [0.35, 0.18, 0.14], ll)
    alpha = np.maximum(alpha, ll)
    # double-eyelid crease
    crease = bezier_pts((-0.012, 0.0085), (0.0, 0.0175), (0.016, 0.0115), 24)
    d, t = seg_dist(X, Y, crease)
    cr = aa(d, 0.00035, soft) * 0.55 * np.sin(np.clip(t, 0, 1) * math.pi)
    col = mix(col, [0.55, 0.32, 0.27], cr)
    alpha = np.maximum(alpha, cr)
    rgba = np.concatenate([col, alpha[..., None]], axis=2)
    return make_image("seeker_eye", rgba)


def face_texture(res=1024):
    """Brows, nose shading, mouth and blush, for the face decal.
    Metric box x -0.066..0.066, y -0.105..0.045 (relative to the head centre)."""
    H = int(res * 0.15 / 0.132)
    W = res
    X, Y = grid(H, W, -0.066, 0.066, -0.105, 0.045)
    soft = 0.132 / W * 1.3
    col = np.zeros((H, W, 3)) + np.array([0.96, 0.78, 0.68])
    alpha = np.zeros((H, W))
    # brows: slim, slightly arched, thicker toward the nose
    for s in (-1, 1):
        pts = bezier_pts((s * 0.0105, 0.0225), (s * 0.026, 0.0335), (s * 0.052, 0.0265), 30)
        d, t = seg_dist(X, Y, pts)
        b = aa(d, 0.0015 * (1 - 0.65 * t) + 0.0003, soft) * (0.95 - 0.25 * t)
        col = mix(col, [0.14, 0.09, 0.08], b)
        alpha = np.maximum(alpha, b)
    # blush
    for s in (-1, 1):
        d = np.sqrt(((X - s * 0.040) / 0.017) ** 2 + ((Y + 0.036) / 0.009) ** 2)
        b = np.clip(1 - d, 0, 1) ** 1.6 * 0.38
        col = mix(col, [0.98, 0.58, 0.55], b / np.maximum(alpha + b, 1e-6) * (alpha < 0.01) + 0)
        alpha = np.maximum(alpha, b)
    # nose: a soft shadow under the tip and a tiny nostril tick
    d = np.sqrt(((X - 0.0015) / 0.0045) ** 2 + ((Y + 0.0495) / 0.0016) ** 2)
    n = np.clip(1 - d, 0, 1) * 0.55
    col = mix(col, [0.78, 0.52, 0.45], n)
    alpha = np.maximum(alpha, n)
    # mouth: a short line with a soft pink lower lip
    lip_line = bezier_pts((-0.0095, -0.0735), (0.0, -0.0718), (0.0095, -0.0735), 20)
    d, t = seg_dist(X, Y, lip_line)
    m = aa(d, 0.00045 + 0.0004 * np.sin(t * math.pi), soft) * 0.9
    low = np.sqrt((X / 0.0085) ** 2 + ((Y + 0.0775) / 0.0032) ** 2)
    lowl = np.clip((1 - low) * 2.5, 0, 1) * 0.55
    upl = np.sqrt((X / 0.0095) ** 2 + ((Y + 0.0722) / 0.0017) ** 2)
    upl = np.clip((1 - upl) * 2.5, 0, 1) * 0.45
    col = mix(col, [0.93, 0.55, 0.55], np.maximum(lowl, upl))
    alpha = np.maximum(alpha, np.maximum(lowl, upl))
    col = mix(col, [0.55, 0.25, 0.25], m)
    alpha = np.maximum(alpha, m)
    rgba = np.concatenate([col, alpha[..., None]], axis=2)
    return make_image("seeker_face", rgba)


# ------------------------------------------------------------------ material detail

def detail_texture(name, color, kind, res=256, seed=1, extra=None):
    """A base-colour texture: the material's colour modulated by a detail
    pattern, and a matching normal map. Returns (color_img, normal_img)."""
    c = np.asarray(color, dtype=np.float64)
    if kind == "cloth":
        h = np.indices((res, res)).astype(np.float64)
        f = 2 * math.pi * 96 / res
        weave = 0.5 + 0.25 * np.sin(h[0] * f) * np.sign(np.sin(h[1] * f * 0.5)) + 0.25 * np.sin(h[1] * f) * np.sign(np.sin(h[0] * f * 0.5))
        lo = fbm(res, 3, 4, seed)
        hgt = weave * 0.5 + lo * 0.5
        val = 0.96 + 0.04 * weave + 0.1 * (lo - 0.5)
    elif kind == "leather":
        grain = fbm(res, 24, 4, seed)
        big = fbm(res, 3, 3, seed + 5)
        scratch = streaks(res, 60, seed + 9, 25)
        hgt = grain * 0.6 + big * 0.4
        val = 0.82 + 0.22 * (big - 0.5) + 0.12 * (grain - 0.5) + 0.12 * np.clip((scratch - 0.75) * 4, 0, 1)
    elif kind == "fur":
        s = streaks((res, res), 90, seed, 18)
        s2 = streaks((res, res), 30, seed + 3, 10)
        hgt = s * 0.7 + s2 * 0.3
        val = 0.78 + 0.3 * (hgt - 0.4)
    elif kind == "hair":
        s = streaks((res, res), 120, seed, 30)
        s2 = streaks((res, res), 40, seed + 3, 20)
        hgt = s * 0.6 + s2 * 0.4
        v = np.linspace(0, 1, res)[:, None]
        val = (0.75 + 0.55 * (hgt - 0.45)) * (0.85 + 0.25 * v)
    elif kind == "metal":
        s = streaks((res, res), 140, seed, 12)
        big = fbm(res, 4, 3, seed + 2)
        hgt = s * 0.3 + big * 0.7
        val = 0.85 + 0.15 * (s - 0.5) + 0.2 * (big - 0.5)
    elif kind == "skin":
        pores = fbm(res, 60, 3, seed)
        big = fbm(res, 3, 3, seed + 4)
        hgt = pores
        val = 0.97 + 0.06 * (big - 0.5) + 0.02 * (pores - 0.5)
    else:
        hgt = fbm(res, 6, 4, seed)
        val = 0.9 + 0.2 * (hgt - 0.5)
    rgb = np.clip(c[None, None, :] * val[..., None], 0, 1)
    if extra is not None:
        rgb = extra(rgb)
    ci = make_image(name + "_col", rgb)
    ni = make_image(name + "_nrm", height_to_normal(hgt, 1.4 if kind != "fur" else 2.5), non_color=True)
    return ci, ni


# ------------------------------------------------------------------ painted garments

GOLD = np.array([0.88, 0.68, 0.34])
GOLD_DK = np.array([0.55, 0.38, 0.16])
WHITE = np.array([0.94, 0.92, 0.88])
BLUE = np.array([0.17, 0.42, 0.82])
BLUE_DK = np.array([0.10, 0.27, 0.60])
PURPLE = np.array([0.40, 0.12, 0.30])
TEAL = np.array([0.30, 0.85, 0.92])


def painted(name, rgb, kind="cloth", res=None, seed=3, alpha=None):
    """Multiply painted colours by a fabric/leather detail and build a normal map."""
    h, w = rgb.shape[:2]
    if kind == "cloth":
        yy, xx = np.indices((h, w)).astype(np.float64)
        f = 2 * math.pi * 180 / max(h, w)
        weave = 0.5 + 0.25 * np.sin(yy * f) * np.sign(np.sin(xx * f * 0.5)) + 0.25 * np.sin(xx * f) * np.sign(np.sin(yy * f * 0.5))
        lo = fbm((h, w), 3, 4, seed)
        hgt = weave * 0.4 + lo * 0.6
        val = 0.965 + 0.035 * weave + 0.08 * (lo - 0.5)
    else:
        grain = fbm((h, w), 24, 4, seed)
        big = fbm((h, w), 3, 3, seed + 5)
        hgt = grain * 0.6 + big * 0.4
        val = 0.84 + 0.22 * (big - 0.5) + 0.12 * (grain - 0.5)
    col = np.clip(rgb * val[..., None], 0, 1)
    if alpha is not None:
        col = np.concatenate([col, alpha[..., None]], axis=2)
    ci = make_image(name + "_col", col)
    ni = make_image(name + "_nrm", height_to_normal(hgt, 1.2), non_color=True)
    return ci, ni


def _line(d, w, soft):
    return np.clip((w - np.abs(d)) / soft + 0.5, 0, 1)


def tunic_texture(res=768):
    """u: around the body (0 = front centre), v: waist (0) to neck (1).
    White bodice, a blue V panel down the front edged in gold, gold chevrons,
    gold princess-seam piping, and bare skin in the neckline."""
    h, w = res, res
    V, U = np.meshgrid(np.linspace(1, 0, h), np.linspace(0, 1, w), indexing="ij")
    du = np.minimum(U, 1 - U)          # distance round from the front centre (0..0.5)
    y = 0.955 + V * (1.24 - 0.955)
    P = 0.62                            # rough girth in metres
    x = du * P
    col = np.zeros((h, w, 3)) + WHITE
    soft = P / w * 1.5
    half = 0.016 + 0.07 * np.clip((y - 0.96) / 0.22, 0, 1) ** 1.2
    panel = np.clip((half - x) / soft + 0.5, 0, 1)
    col = col * (1 - panel[..., None]) + BLUE * panel[..., None]
    # gold edging on the panel
    col = col * (1 - _line(x - half, 0.0028, soft)[..., None]) + GOLD * _line(x - half, 0.0028, soft)[..., None]
    col = col * (1 - _line(x - half - 0.007, 0.0009, soft)[..., None]) + GOLD * _line(x - half - 0.007, 0.0009, soft)[..., None]
    # chevrons on the lower panel
    for k, yy in enumerate((0.985, 1.005, 1.025)):
        d = (y - yy) - x * 0.9
        a = _line(d, 0.0022 - k * 0.0004, soft) * (x < half - 0.004)
        col = col * (1 - a[..., None]) + GOLD * a[..., None]
    # a vertical gold seam down the panel's centre to the gem
    a = _line(x, 0.0012, soft) * (y < 1.11) * (y > 0.96)
    col = col * (1 - a[..., None]) + GOLD * a[..., None]
    # princess seams on the white
    for sx in (0.105, 0.135):
        d = x - (sx + 0.02 * np.sin((y - 0.96) * 9))
        a = _line(d, 0.0016, soft) * (y > 0.97) * (y < 1.2)
        col = col * (1 - a[..., None]) + GOLD * a[..., None]
    # neckline: skin above a V
    neck = (y - (1.175 + x * 1.1))
    sk = np.clip(neck / soft + 0.5, 0, 1) * (du < 0.2)
    col = col * (1 - sk[..., None]) + np.array([0.99, 0.80, 0.69]) * sk[..., None]
    a = _line(neck, 0.0016, soft) * (du < 0.2)
    col = col * (1 - a[..., None]) + GOLD * a[..., None]
    # a fine white-on-white damask
    dam = (np.sin(U * 220) * np.sin(V * 160) > 0.92) * (panel < 0.5) * 0.04
    col = col - dam[..., None]
    return painted("tunic", col, "cloth", seed=31)


def skirt_texture(res=(768, 1536), pleats=24):
    """u: round the skirt (0 = front centre), v: waistband (0) to hem (1).
    Pleat panels, blue at the back and front and white at the sides, every
    panel edged in gold, and an ornamental gold band above the hem."""
    h, w = res
    V, U = np.meshgrid(np.linspace(0, 1, h), np.linspace(0, 1, w), indexing="ij")
    du = np.minimum(U, 1 - U)
    pu = (U * pleats) % 1.0
    pidx = np.floor(U * pleats)
    soft = 1.5 / w * pleats
    # which panels are blue: centre back and centre front, alternating near the edges
    ang = np.abs(du - 0.5)          # 0 at back centre
    blue = ((ang < 0.17) | (du < 0.1)) | (((pidx % 2) == 0) & ((ang < 0.26) | (du < 0.16)))
    col = np.where(blue[..., None], BLUE, WHITE).astype(np.float64)
    # soft shading in the pleat folds
    col = col * (0.82 + 0.18 * np.sin(pu * math.pi)[..., None])
    # gold edges on every panel
    e = np.minimum(pu, 1 - pu)
    a = np.clip((0.035 - e) / soft + 0.5, 0, 1)
    col = col * (1 - a[..., None]) + GOLD * a[..., None]
    # ornamental band: a meander of Ls and diamonds between two rules
    band0, band1 = 0.74, 0.88
    for vv, ww in ((band0, 0.006), (band1, 0.006), (0.965, 0.008)):
        a = _line(V - vv, ww, 1.5 / h)
        col = col * (1 - a[..., None]) + GOLD * a[..., None]
    inband = (V > band0 + 0.01) & (V < band1 - 0.01)
    bv = (V - band0) / (band1 - band0)
    # a key pattern: two hooks per panel
    kx = (pu * 2) % 1.0
    hook = ((np.abs(kx - 0.5) < 0.09) & (bv > 0.2) & (bv < 0.8)) | ((np.abs(bv - 0.25) < 0.07) & (kx > 0.2) & (kx < 0.62)) | \
           ((np.abs(bv - 0.75) < 0.07) & (kx > 0.38) & (kx < 0.8))
    dia = (np.abs(kx - 0.5) + np.abs(bv - 0.5) * 0.6) < 0.07
    pat = (hook | dia) & inband & (e > 0.06)
    col = np.where(pat[..., None], GOLD, col)
    # gold trefoils on the white panels just above the band
    tre = (np.sqrt((pu - 0.5) ** 2 + ((V - 0.68) * 4) ** 2) < 0.06) & (~blue)
    col = np.where(tre[..., None], GOLD, col)
    # pointed hem: the hem geometry is pointed; the last few % are a darker turn-up
    col = col * (1 - 0.25 * smooth01((V - 0.975) / 0.025))[..., None]
    return painted("skirt", col, "cloth", seed=41)


def smooth01(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def panel_texture(name, base, res=(512, 256), motif="glyph"):
    """A hanging panel (apron / tabard): u across (0..1), v top (0) to bottom (1)."""
    h, w = res
    V, U = np.meshgrid(np.linspace(0, 1, h), np.linspace(0, 1, w), indexing="ij")
    col = np.zeros((h, w, 3)) + base
    soft = 1.5 / w
    # border
    e = np.minimum(np.minimum(U, 1 - U) * w / h * 2.0, 1 - V)
    for off, ww in ((0.03, 0.012), (0.065, 0.004)):
        a = _line(e - off, ww, 1.5 / h)
        col = col * (1 - a[..., None]) + GOLD * a[..., None]
    cu = U - 0.5
    if motif == "glyph":
        # three gold glyphs stacked near the bottom: a diamond, Vs and hooks
        for cy, kind in ((0.62, 0), (0.74, 1), (0.86, 2)):
            if kind == 0:
                d = np.abs(cu) * 1.0 + np.abs(V - cy) * 1.4
                a = np.clip((0.012 - np.abs(d - 0.09)) / soft, 0, 1)
            elif kind == 1:
                d = (V - cy) + np.abs(cu) * 0.5
                a = np.clip((0.012 - np.abs(d)) / (1.5 / h), 0, 1) * (np.abs(cu) < 0.3)
            else:
                a = (((np.abs(np.abs(cu) - 0.18) < 0.025) & (np.abs(V - cy) < 0.04)) |
                     ((np.abs(V - cy - 0.04) < 0.008) & (np.abs(cu) < 0.2) & (np.abs(cu) > 0.08))).astype(np.float64)
            col = col * (1 - a[..., None]) + GOLD * a[..., None]
    else:
        # tabard: a column of gold diamonds and one teal stone
        for cy in (0.25, 0.45, 0.82):
            d = np.abs(cu) * 1.0 + np.abs(V - cy) * 2.2
            a = np.clip((0.02 - np.abs(d - 0.14)) / soft, 0, 1)
            col = col * (1 - a[..., None]) + GOLD * a[..., None]
        d = np.abs(cu) * 1.0 + np.abs(V - 0.62) * 2.2
        a = np.clip((0.11 - d) / soft, 0, 1)
        col = col * (1 - a[..., None]) + TEAL * a[..., None]
        a = np.clip((0.018 - np.abs(d - 0.12)) / soft, 0, 1)
        col = col * (1 - a[..., None]) + GOLD * a[..., None]
    return painted(name, col, "cloth", seed=hash(name) % 97)


def belt_texture(name, base, res=(512, 64)):
    """u across the strap, v along it: leather with stitched edges and wear."""
    h, w = res
    V, U = np.meshgrid(np.linspace(0, 1, h), np.linspace(0, 1, w), indexing="ij")
    col = np.zeros((h, w, 3)) + base
    edge = np.minimum(U, 1 - U)
    col = col * (0.75 + 0.25 * smooth01(edge / 0.12))[..., None]
    stitch = (np.abs(edge - 0.16) < 0.025) & (((V * 140) % 1.0) < 0.6)
    col = np.where(stitch[..., None], base * 1.6 + 0.08, col)
    return painted(name, np.clip(col, 0, 1), "leather", seed=hash(name) % 89)
