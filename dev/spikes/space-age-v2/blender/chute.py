# The Diggy rocket chute: a 19x19-tile concrete-and-steel collar around a
# 13x13 opening where the cave ceiling was cut for a rocket silo.
#
#   blender -b -P chute.py -- <out_dir> [pass ...]
#   passes: back front shadow anim shaft icon   (default: all)
#   env CHUTE_SAMPLES (default 160), CHUTE_SS (supersample, default 2)
#
# 1 Blender unit = 1 tile, ground at z=0, chute centre at the origin,
# Blender +Y = Factorio north. The camera is orthographic, tilted 45 deg; raw
# renders are squashed vertically by cos 45 and post_chute.py stretches them
# back (Factorio's oblique look: ground tiles square, heights 1:1).
#
# Passes (all share one canvas, so sprites line up):
#   back    everything except the south rim; drawn under the silo
#   front   the south rim, its arms, stairs, beacons; drawn over the silo
#   shadow  shadow catcher only (sun shadow of everything) -> draw_as_shadow
#   anim    per moving part (winch drums, beacon domes), 16 frames each,
#           everything else held out, cropped to a render border
#   shaft   the light shaft with dust motes, 32 frames, black world
#   icon    item icon + technology icon
import bpy, bmesh, math, sys, os, json, random
from mathutils import Vector, Matrix, Euler
from bpy_extras.object_utils import world_to_camera_view

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "/data/src/mts-promo-media/diggy-space-age-v2/chute/renders"
PASSES = set(argv[1:]) or {"back", "front", "shadow", "anim", "shaft", "icon"}
os.makedirs(OUT, exist_ok=True)
SAMPLES = int(os.environ.get("CHUTE_SAMPLES", "160"))
SS = int(os.environ.get("CHUTE_SS", "2"))
PX = 64
T = math.radians(45)
SQ2 = math.sqrt(2)

O = 6.5    # half opening (13x13 clear for a 9x9 silo plus a service margin)
R = 9.5    # half footprint (19x19)
WALL = 8.75  # outer face of the collar wall (apron outside it)
CAP = 1.45   # top of the collar cap
GIRD = CAP + 0.5  # top of the ring girder

# Canvas, in screen tiles: x right, "up" = world Y + Z.
CANVAS = {"x0": -13.5, "x1": 13.5, "u0": -10.75, "u1": 19.25}

FD0, FD1 = 3.2, 8.0     # darkening with height (into the cave dark)
FA0, FA1 = 4.5, 9.8    # alpha fade with height

rng = random.Random(7)
CUR = {"layer": "back", "anim": None}


# ── scene ───────────────────────────────────────────────────────────────────
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA"):
        try:
            prefs.compute_device_type = kind
            prefs.get_devices()
            if any(d.type == kind for d in prefs.devices):
                for d in prefs.devices:
                    d.use = d.type == kind
                sc.cycles.device = "GPU"
                break
        except Exception:
            pass
    sc.cycles.samples = SAMPLES
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 6
    sc.render.film_transparent = True
    sc.render.use_persistent_data = True
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    world = bpy.data.worlds.new("w")
    sc.world = world
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.35, 0.34, 0.33, 1)
    bg.inputs[1].default_value = 0.27
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.9
    sun.angle = math.radians(3)
    so = bpy.data.objects.new("sun", sun)
    sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(20), math.radians(-42), math.radians(-10))
    so["layer"] = "light"
    return sc


# ── node helpers ────────────────────────────────────────────────────────────
class NB:
    def __init__(self, name):
        self.m = bpy.data.materials.new(name)
        self.nt = self.m.node_tree
        self.nt.nodes.clear()
        self.out = self.n("ShaderNodeOutputMaterial")
        self._geo = None

    def n(self, kind, **kw):
        node = self.nt.nodes.new(kind)
        for k, v in kw.items():
            setattr(node, k, v)
        return node

    def L(self, a, b):
        self.nt.links.new(a, b)

    def put(self, node, key, v):
        sock = node.inputs[key]
        if hasattr(v, "is_linked") or hasattr(v, "links"):
            self.L(v, sock)
        else:
            sock.default_value = v

    def geo(self):
        if not self._geo:
            self._geo = self.n("ShaderNodeNewGeometry")
        return self._geo

    def pos(self):
        return self.geo().outputs["Position"]

    def z(self):
        s = self.n("ShaderNodeSeparateXYZ")
        self.L(self.pos(), s.inputs[0])
        return s.outputs["Z"]

    def math(self, op, a, b=0.0, clamp=False):
        m = self.n("ShaderNodeMath", operation=op, use_clamp=clamp)
        self.put(m, 0, a)
        self.put(m, 1, b)
        return m.outputs[0]

    def vmath(self, op, a, b):
        m = self.n("ShaderNodeVectorMath", operation=op)
        self.put(m, 0, a)
        self.put(m, 1, b)
        return m.outputs[0] if op != "DOT_PRODUCT" else m.outputs["Value"]

    def mr(self, v, a, b, c=0.0, d=1.0, clamp=True, smooth=False):
        m = self.n("ShaderNodeMapRange", clamp=clamp)
        if smooth:
            m.interpolation_type = "SMOOTHSTEP"
        self.put(m, "Value", v)
        m.inputs["From Min"].default_value = a
        m.inputs["From Max"].default_value = b
        m.inputs["To Min"].default_value = c
        m.inputs["To Max"].default_value = d
        return m.outputs[0]

    def noise(self, vec, scale, detail=4.0, rough=0.55, dist=0.0, out="Fac"):
        t = self.n("ShaderNodeTexNoise")
        if vec is not None:
            self.L(vec, t.inputs["Vector"])
        t.inputs["Scale"].default_value = scale
        t.inputs["Detail"].default_value = detail
        t.inputs["Roughness"].default_value = rough
        t.inputs["Distortion"].default_value = dist
        return t.outputs[out]

    def voronoi(self, vec, scale, feature="F1", out="Distance", rand=1.0):
        t = self.n("ShaderNodeTexVoronoi", feature=feature)
        if vec is not None:
            self.L(vec, t.inputs["Vector"])
        t.inputs["Scale"].default_value = scale
        t.inputs["Randomness"].default_value = rand
        return t.outputs[out]

    def mixc(self, fac, a, b):
        m = self.n("ShaderNodeMix", data_type="RGBA")
        self.put(m, 0, fac)
        self.put(m, 6, a if not isinstance(a, tuple) else (*a[:3], 1.0))
        self.put(m, 7, b if not isinstance(b, tuple) else (*b[:3], 1.0))
        return m.outputs[2]

    def mixf(self, fac, a, b):
        m = self.n("ShaderNodeMix", data_type="FLOAT")
        self.put(m, 0, fac)
        self.put(m, 2, a)
        self.put(m, 3, b)
        return m.outputs[0]

    def ao(self, dist):
        a = self.n("ShaderNodeAmbientOcclusion", samples=8)
        a.inputs["Distance"].default_value = dist
        return a.outputs["AO"]

    def edge(self, radius=0.02, lo=0.985, hi=0.85):
        """1 on bevelled/convex edges, 0 on flat faces (Cycles bevel trick)."""
        b = self.n("ShaderNodeBevel", samples=6)
        b.inputs["Radius"].default_value = radius
        d = self.vmath("DOT_PRODUCT", b.outputs["Normal"], self.geo().outputs["Normal"])
        return self.mr(d, lo, hi, 0.0, 1.0)

    def scaled(self, vec, s):
        return self.vmath("MULTIPLY", vec, s)

    def bump(self, height, strength, dist=0.02, normal=None):
        b = self.n("ShaderNodeBump")
        b.inputs["Strength"].default_value = strength
        b.inputs["Distance"].default_value = dist
        self.put(b, "Height", height)
        if normal is not None:
            self.L(normal, b.inputs["Normal"])
        return b.outputs["Normal"]

    def bsdf(self, color, rough, metal=0.0, normal=None, emit=None, estr=0.0, coat=0.0):
        p = self.n("ShaderNodeBsdfPrincipled")
        self.put(p, "Base Color", color if not isinstance(color, tuple) else (*color[:3], 1.0))
        self.put(p, "Roughness", rough)
        self.put(p, "Metallic", metal)
        if normal is not None:
            self.L(normal, p.inputs["Normal"])
        if emit is not None:
            self.put(p, "Emission Color", emit if not isinstance(emit, tuple) else (*emit[:3], 1.0))
            self.put(p, "Emission Strength", estr)
        if coat:
            p.inputs["Coat Weight"].default_value = coat
        return p.outputs[0]

    def finish(self, shader, fade=True):
        if fade:
            z = self.z()
            dark = self.mr(z, FD0, FD1, 0.0, 0.92, smooth=True)
            alpha = self.mr(z, FA0, FA1, 0.0, 1.0, smooth=True)
            black = self.bsdf((0.004, 0.004, 0.005), 1.0)
            m1 = self.n("ShaderNodeMixShader")
            self.put(m1, 0, dark)
            self.L(shader, m1.inputs[1])
            self.L(black, m1.inputs[2])
            tr = self.n("ShaderNodeBsdfTransparent")
            m2 = self.n("ShaderNodeMixShader")
            self.put(m2, 0, alpha)
            self.L(m1.outputs[0], m2.inputs[1])
            self.L(tr.outputs[0], m2.inputs[2])
            shader = m2.outputs[0]
        self.L(shader, self.out.inputs["Surface"])
        return self.m


def rgb(c, k):
    return tuple(min(1.0, x * k) for x in c)


MATS = {}


def cached(key, fn):
    if key not in MATS:
        MATS[key] = fn()
    return MATS[key]


# ── materials ───────────────────────────────────────────────────────────────
def concrete(name="concrete", tint=(0.355, 0.34, 0.315)):
    def make():
        nb = NB(name)
        P = nb.pos()
        v = nb.noise(P, 0.9, 8, 0.6)
        col = nb.mixc(nb.mr(v, 0.3, 0.7), rgb(tint, 0.8), rgb(tint, 1.08))
        # broad stains and damp patches
        st = nb.mr(nb.noise(P, 0.22, 4, 0.5), 0.52, 0.68)
        col = nb.mixc(nb.math("MULTIPLY", st, 0.55), col, (0.17, 0.155, 0.13))
        # vertical water streaks
        sv = nb.noise(nb.scaled(P, (5.0, 5.0, 0.35)), 1.4, 3, 0.5)
        col = nb.mixc(nb.math("MULTIPLY", nb.mr(sv, 0.55, 0.72), 0.35), col, (0.2, 0.19, 0.17))
        # formwork tie holes
        tie = nb.voronoi(nb.scaled(P, (1.0, 1.0, 1.6)), 1.7)
        tie = nb.mr(tie, 0.035, 0.02)
        # cracks: voronoi edges, only in places
        cr = nb.voronoi(nb.scaled(P, (1.0, 1.0, 1.0)), 0.8, "DISTANCE_TO_EDGE")
        crm = nb.math("MULTIPLY", nb.mr(cr, 0.012, 0.0), nb.mr(nb.noise(P, 0.45, 2), 0.6, 0.66))
        dmg = nb.math("MAXIMUM", crm, tie)
        col = nb.mixc(nb.math("MULTIPLY", dmg, 0.8), col, (0.06, 0.055, 0.05))
        # grime in crevices and at the foot
        grime = nb.mr(nb.ao(0.55), 0.95, 0.35)
        foot = nb.mr(nb.z(), 0.55, 0.0)
        g = nb.math("MAXIMUM", grime, nb.math("MULTIPLY", foot, 0.6), clamp=True)
        col = nb.mixc(nb.math("MULTIPLY", g, 0.75), col, (0.09, 0.075, 0.06))
        # tiny pores and the cracks in the bump
        h = nb.math("ADD", nb.math("MULTIPLY", nb.noise(P, 38, 2, 0.6), 0.6), nb.math("MULTIPLY", dmg, -0.8))
        nrm = nb.bump(h, 0.35, 0.02)
        rough = nb.mr(v, 0.0, 1.0, 0.82, 0.96)
        return nb.finish(nb.bsdf(col, rough, 0.0, nrm))
    return cached(name, make)


def paint(name, color, metal=0.25, rough=0.48, wear=1.0, rust=1.0, color_fn=None, dirt=1.0, tread=False):
    def make():
        nb = NB(name)
        P = nb.pos()
        v = nb.noise(P, 3.0, 5, 0.55)
        if color_fn:
            base = color_fn(nb)
        else:
            base = nb.mixc(nb.mr(v, 0.3, 0.7), rgb(color, 0.86), rgb(color, 1.05))
        # dust and oily dirt
        d = nb.math("MULTIPLY", nb.mr(nb.noise(P, 0.9, 6, 0.6), 0.45, 0.7), 0.4 * dirt)
        col = nb.mixc(d, base, (0.12, 0.105, 0.085))
        # chipped edges: bare metal
        chip = nb.mr(nb.noise(P, 16, 6, 0.65), 0.42, 0.55)
        e = nb.math("MULTIPLY", nb.edge(0.025), chip, clamp=True)
        scratches = nb.mr(nb.noise(nb.scaled(P, (1.0, 1.0, 9.0)), 6.0, 3, 0.5), 0.74, 0.8)
        w = nb.math("MULTIPLY", nb.math("MAXIMUM", e, nb.math("MULTIPLY", scratches, 0.6)), wear, clamp=True)
        col = nb.mixc(w, col, (0.52, 0.51, 0.5))
        met = nb.mixf(w, metal, 0.95)
        rgh = nb.mixf(w, nb.mr(v, 0, 1, rough - 0.08, rough + 0.1), 0.3)
        # rust blooms in crevices, streaks under them
        crev = nb.mr(nb.ao(0.3), 0.9, 0.4)
        rn = nb.mr(nb.noise(P, 4.5, 6, 0.6), 0.45, 0.65)
        streak = nb.mr(nb.noise(nb.scaled(P, (6.0, 6.0, 0.5)), 2.0, 3), 0.6, 0.75)
        r = nb.math("MULTIPLY", nb.math("MAXIMUM", nb.math("MULTIPLY", crev, rn), nb.math("MULTIPLY", streak, 0.45)), rust, clamp=True)
        rc = nb.mixc(nb.noise(P, 9, 3), (0.24, 0.09, 0.03), (0.38, 0.17, 0.06))
        col = nb.mixc(r, col, rc)
        met = nb.mixf(r, met, 0.2)
        rgh = nb.mixf(r, rgh, 0.85)
        h = nb.math("ADD", nb.math("MULTIPLY", nb.noise(P, 70, 2), 0.25), nb.math("MULTIPLY", w, -0.5))
        h = nb.math("ADD", h, nb.math("MULTIPLY", r, 0.4))
        if tread:
            for ax in ((5.0, 5.0, 0.0), (5.0, -5.0, 0.0)):
                d = nb.vmath("DOT_PRODUCT", P, ax)
                h = nb.math("ADD", h, nb.math("GREATER_THAN", nb.math("FRACT", d), 0.82))
        nrm = nb.bump(h, 0.3 if tread else 0.12, 0.01)
        return nb.finish(nb.bsdf(col, rgh, met, nrm))
    return cached(name, make)


def hazard_color(scale=1.4, a=(0.82, 0.56, 0.04), b=(0.025, 0.025, 0.025), axis=(0.7071, 0.7071, 0.35)):
    def fn(nb):
        P = nb.pos()
        d = nb.vmath("DOT_PRODUCT", P, axis)
        f = nb.math("FRACT", nb.math("MULTIPLY", d, scale))
        m = nb.math("GREATER_THAN", f, 0.5)
        return nb.mixc(m, a, b)
    return fn


def chrome():
    def make():
        nb = NB("chrome")
        P = nb.pos()
        sm = nb.mr(nb.noise(P, 7, 4), 0.4, 0.7, 0.08, 0.3)
        oil = nb.math("MULTIPLY", nb.mr(nb.noise(nb.scaled(P, (4, 4, 0.6)), 3), 0.55, 0.7), 0.6)
        col = nb.mixc(oil, (0.86, 0.86, 0.88), (0.25, 0.22, 0.17))
        return nb.finish(nb.bsdf(col, sm, 1.0))
    return cached("chrome", make)


def rubber():
    def make():
        nb = NB("rubber")
        P = nb.pos()
        c = nb.mixc(nb.noise(P, 6, 3), (0.02, 0.02, 0.022), (0.05, 0.048, 0.045))
        return nb.finish(nb.bsdf(c, 0.65, 0.0, nb.bump(nb.noise(P, 50, 2), 0.1)))
    return cached("rubber", make)


def cable():
    def make():
        nb = NB("cable")
        P = nb.pos()
        c = nb.mixc(nb.noise(P, 20, 3), (0.08, 0.08, 0.085), (0.2, 0.19, 0.18))
        return nb.finish(nb.bsdf(c, 0.45, 0.85))
    return cached("cable", make)


def emissive(name, color, strength, base=(0.05, 0.05, 0.05)):
    def make():
        nb = NB(name)
        P = nb.pos()
        s = nb.mr(nb.noise(P, 4, 2), 0.3, 0.7, strength * 0.85, strength * 1.1)
        return nb.finish(nb.bsdf(base, 0.3, 0.0, None, color, s))
    return cached(name, make)


def rock():
    def make():
        nb = NB("rock")
        P = nb.pos()
        v = nb.noise(P, 2.2, 8, 0.65)
        col = nb.mixc(nb.mr(v, 0.3, 0.7), (0.07, 0.06, 0.055), (0.2, 0.18, 0.16))
        nrm = nb.bump(nb.noise(P, 9, 6, 0.6), 0.6, 0.05)
        return nb.finish(nb.bsdf(col, 0.95, 0.0, nrm))
    return cached("rock", make)


def beacon_dome(name, phase):
    """Amber dome lit by a rotating reflector: a bright lobe sweeps around."""
    nb = NB(name)
    ang = nb.n("ShaderNodeValue")
    ang.name = "beam"
    ang.outputs[0].default_value = phase
    cx = nb.math("COSINE", ang.outputs[0])
    sx = nb.math("SINE", ang.outputs[0])
    dirv = nb.n("ShaderNodeCombineXYZ")
    nb.L(cx, dirv.inputs[0])
    nb.L(sx, dirv.inputs[1])
    dirv.inputs[2].default_value = 0.15
    d = nb.vmath("DOT_PRODUCT", nb.geo().outputs["Normal"], dirv.outputs[0])
    lobe = nb.math("POWER", nb.math("MAXIMUM", d, 0.0), 5.0)
    s = nb.math("ADD", nb.math("MULTIPLY", lobe, 9.0), 1.1)
    out = nb.bsdf((0.6, 0.25, 0.02), 0.15, 0.0, None, (1.0, 0.4, 0.03), s, coat=1.0)
    return nb.finish(out)


# ── geometry kit ────────────────────────────────────────────────────────────
def tag(o):
    o["layer"] = CUR["layer"]
    if CUR["anim"]:
        o["anim"] = CUR["anim"]
    return o


def place(o, m=None):
    bpy.context.scene.collection.objects.link(o)
    if m is not None and o.type in ("MESH", "CURVE") and len(o.data.materials) == 0:
        o.data.materials.append(m)
    return tag(o)


def bevel(o, width, segs=2, angle=40):
    if width <= 0:
        return o
    b = o.modifiers.new("bev", "BEVEL")
    b.width = width
    b.segments = segs
    b.limit_method = "ANGLE"
    b.angle_limit = math.radians(angle)
    b.harden_normals = True
    b.use_clamp_overlap = True
    for p in o.data.polygons:
        p.use_smooth = True
    return o


class MB:
    """Accumulates primitives into one mesh (one object, one material)."""

    def __init__(self):
        self.bm = bmesh.new()

    def box(self, size, loc, rot=(0, 0, 0)):
        M = Matrix.LocRotScale(Vector(loc), Euler(rot), Vector(size))
        bmesh.ops.create_cube(self.bm, size=1.0, matrix=M)
        return self

    def boxm(self, size, M):
        bmesh.ops.create_cube(self.bm, size=1.0, matrix=M @ Matrix.Diagonal((*size, 1.0)))
        return self

    def cyl(self, r, h, loc, rot=(0, 0, 0), seg=24, r2=None):
        M = Matrix.LocRotScale(Vector(loc), Euler(rot), None)
        bmesh.ops.create_cone(self.bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h, matrix=M)
        return self

    def cylm(self, r, h, M, seg=24, r2=None):
        bmesh.ops.create_cone(self.bm, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h, matrix=M)
        return self

    def between(self, p1, p2, r, seg=16, r2=None):
        p1, p2 = Vector(p1), Vector(p2)
        d = p2 - p1
        q = d.to_track_quat("Z", "Y")
        M = Matrix.LocRotScale((p1 + p2) / 2, q, None)
        return self.cylm(r, d.length, M, seg, r2)

    def torus(self, R_, r, loc, rot=(0, 0, 0), seg=32, rseg=10):
        M = Matrix.LocRotScale(Vector(loc), Euler(rot), None)
        verts = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            ring = []
            for j in range(rseg):
                b = 2 * math.pi * j / rseg
                p = Vector(((R_ + r * math.cos(b)) * math.cos(a), (R_ + r * math.cos(b)) * math.sin(a), r * math.sin(b)))
                ring.append(self.bm.verts.new(M @ p))
            verts.append(ring)
        for i in range(seg):
            for j in range(rseg):
                a, b = verts[i][j], verts[(i + 1) % seg][j]
                c, d = verts[(i + 1) % seg][(j + 1) % rseg], verts[i][(j + 1) % rseg]
                self.bm.faces.new((a, b, c, d))
        return self

    def build(self, name, m, bev=0.0, segs=2, smooth=False, angle=40):
        me = bpy.data.meshes.new(name)
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=1e-5)
        self.bm.to_mesh(me)
        self.bm.free()
        o = bpy.data.objects.new(name, me)
        place(o, m)
        if bev:
            bevel(o, bev, segs, angle)
        elif smooth:
            for p in me.polygons:
                p.use_smooth = True
        return o


def box(name, size, loc, m, bev=0.03, rot=(0, 0, 0), segs=2):
    return MB().box(size, loc, rot).build(name, m, bev, segs)


def cyl(name, r, h, loc, m, rot=(0, 0, 0), seg=32, bev=0.0, r2=None):
    o = MB().cyl(r, h, loc, rot, seg, r2).build(name, m, bev, smooth=True)
    return o


def between(name, p1, p2, r, m, seg=20, bev=0.0):
    return MB().between(p1, p2, r, seg).build(name, m, bev, smooth=True)


def curve_tube(name, pts, r, m, res=6):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 3
    cu.use_fill_caps = True
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(len(pts) - 1)
    for bp, p in zip(sp.bezier_points, pts):
        bp.co = p
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    sp.resolution_u = res
    o = bpy.data.objects.new(name, cu)
    return place(o, m)


_BOLT = {}


def bolt_mesh(r):
    key = round(r, 3)
    if key not in _BOLT:
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6, radius1=r, radius2=r, depth=r * 0.9,
                              matrix=Matrix.Translation((0, 0, r * 0.45)))
        bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=r * 0.55, radius2=r * 0.4, depth=r * 0.5,
                              matrix=Matrix.Translation((0, 0, r * 1.1)))
        me = bpy.data.meshes.new("bolt%.3f" % r)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(paint("boltsteel", (0.3, 0.3, 0.31), 0.7, 0.4, rust=1.4))
        for p in me.polygons:
            p.use_smooth = False
        _BOLT[key] = me
    return _BOLT[key]


def bolt(loc, r=0.035, normal=(0, 0, 1)):
    o = bpy.data.objects.new("bolt", bolt_mesh(r))
    o.location = loc
    o.rotation_euler = Vector(normal).to_track_quat("Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(o)
    return tag(o)


class layer:
    def __init__(self, layer_name=None, anim=None):
        self.l, self.a = layer_name, anim

    def __enter__(self):
        self.saved = dict(CUR)
        if self.l:
            CUR["layer"] = self.l
        CUR["anim"] = self.a

    def __exit__(self, *a):
        CUR.update(self.saved)


def side_layer(y):
    return "front" if y < -O + 0.01 else "back"


# ── materials in use ────────────────────────────────────────────────────────
def M():
    return {
        "conc": concrete(),
        "conc2": concrete("concrete_dark", (0.27, 0.26, 0.245)),
        "checker": paint("checker", (0.2, 0.2, 0.21), 0.75, 0.38, rust=1.2, tread=True),
        "girder": paint("girder", (0.2, 0.24, 0.27), 0.35, 0.45),
        "yellow": paint("yellow", (0.78, 0.5, 0.05), 0.2, 0.42),
        "orange": paint("orange", (0.6, 0.17, 0.04), 0.2, 0.45),
        "dark": paint("darksteel", (0.1, 0.105, 0.11), 0.55, 0.45, rust=0.8),
        "lining": paint("lining", (0.17, 0.18, 0.18), 0.5, 0.5, rust=1.3),
        "hazard": paint("hazard", None, 0.15, 0.55, wear=1.2, color_fn=hazard_color(1.4)),
        "hazard_c": paint("hazard_conc", None, 0.0, 0.8, wear=1.5, rust=0.0, color_fn=hazard_color(1.1, axis=(0.7071, -0.7071, 0.0))),
        "rusty": paint("rusty", (0.3, 0.13, 0.05), 0.3, 0.8, wear=0.3, rust=2.0),
        "pipe": paint("pipe", (0.36, 0.38, 0.36), 0.4, 0.45),
        "pipe_red": paint("pipe_red", (0.45, 0.06, 0.04), 0.2, 0.5),
        "green": paint("green", (0.16, 0.27, 0.19), 0.2, 0.5),
        "chrome": chrome(),
        "rubber": rubber(),
        "cable": cable(),
        "window": emissive("window", (0.55, 0.78, 1.0), 2.6, (0.02, 0.03, 0.04)),
        "lamp": emissive("lamp", (1.0, 0.9, 0.7), 14.0),
        "red_lamp": emissive("redlamp", (1.0, 0.12, 0.05), 10.0),
        "green_lamp": emissive("greenlamp", (0.2, 1.0, 0.3), 6.0),
        "rock": rock(),
    }


# ── the structure ───────────────────────────────────────────────────────────
def strips(inner, outer, z0, z1, n_ns, n_ew, gap=0.035):
    """Square ring as boxes: N and S full width, E and W in between, each
    split into segments with expansion joints. Yields (size, centre)."""
    h = z1 - z0
    zc = (z0 + z1) / 2
    out = []
    for sy in (1, -1):
        L = 2 * outer
        for i in range(n_ns):
            a = -outer + L * i / n_ns
            b = -outer + L * (i + 1) / n_ns
            out.append(((b - a - gap, outer - inner, h), ((a + b) / 2, sy * (inner + outer) / 2, zc)))
    for sx in (1, -1):
        L = 2 * inner
        for i in range(n_ew):
            a = -inner + L * i / n_ew
            b = -inner + L * (i + 1) / n_ew
            out.append(((outer - inner, b - a - gap, h), (sx * (inner + outer) / 2, (a + b) / 2, zc)))
    return out


def ring_boxes(name, inner, outer, z0, z1, m, n_ns, n_ew, bev=0.04, gap=0.035):
    back, front = MB(), MB()
    for size, c in strips(inner, outer, z0, z1, n_ns, n_ew, gap):
        (front if side_layer(c[1]) == "front" else back).box(size, c)
    with layer("back"):
        back.build(name + "_b", m, bev)
    with layer("front"):
        front.build(name + "_f", m, bev)


def collar(m):
    ring_boxes("apron", O, R, 0.0, 0.16, m["conc2"], 5, 4, 0.03)
    ring_boxes("wall", O, WALL, 0.16, CAP - 0.15, m["conc"], 4, 3, 0.05, 0.05)
    ring_boxes("cap", O - 0.08, WALL + 0.12, CAP - 0.15, CAP, m["conc"], 4, 3, 0.03, 0.03)
    # hazard band along the inner edge of the cap, and round the apron edge
    ring_boxes("haz_in", O - 0.06, O + 0.3, CAP, CAP + 0.012, m["hazard_c"], 1, 1, 0.0, 0.0)
    ring_boxes("haz_out", R - 0.2, R - 0.02, 0.16, 0.172, m["hazard_c"], 1, 1, 0.0, 0.0)
    # chamfered kerb at the apron's outer edge
    ring_boxes("kerb", WALL, WALL + 0.22, 0.16, 0.34, m["conc2"], 6, 5, 0.06, 0.04)


def lining(m):
    """Steel plates bolted to the visible inner faces (N, E, W)."""
    mb = MB()
    W, H, z0 = 1.45, 1.0, 0.22
    for side in ("N", "E", "W"):
        n = 9
        for i in range(n):
            t = -O + 0.05 + (2 * O - 0.1) * (i + 0.5) / n
            w = (2 * O - 0.1) / n - 0.05
            if side == "N":
                c, size, nrm = (t, O - 0.03, z0 + H / 2), (w, 0.06, H), (0, -1, 0)
            elif side == "E":
                c, size, nrm = (O - 0.03, t, z0 + H / 2), (0.06, w, H), (-1, 0, 0)
            else:
                c, size, nrm = (-O + 0.03, t, z0 + H / 2), (0.06, w, H), (1, 0, 0)
            mb.box(size, c)
            for du in (-0.42, 0.42):
                for dz in (-0.4, 0.4):
                    off = Vector(nrm).cross(Vector((0, 0, 1))) * du * w
                    p = Vector(c) + off + Vector((0, 0, dz)) + Vector(nrm) * 0.03
                    bolt(p, 0.03, nrm)
    with layer("back"):
        mb.build("lining", m["lining"], 0.012)
    # a yellow-black kick band at floor level on the plates
    hb = MB()
    for side in ("N", "E", "W"):
        if side == "N":
            hb.box((2 * O - 0.1, 0.07, 0.16), (0, O - 0.035, 0.3))
        else:
            sx = 1 if side == "E" else -1
            hb.box((0.07, 2 * O - 0.1, 0.16), (sx * (O - 0.035), 0, 0.3))
    with layer("back"):
        hb.build("kickband", m["hazard"], 0.01)


def ibeam_into(mb, p1, p2, h, w, tf=0.055, tw=0.05, zc=None):
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    L = d.length
    along = d.normalized()
    up = Vector((0, 0, 1))
    side = along.cross(up)
    if side.length < 1e-6:
        side = Vector((1, 0, 0))
    side.normalize()
    upv = side.cross(along).normalized()
    R3 = Matrix((side, along, upv)).transposed().to_4x4()
    c = (p1 + p2) / 2
    for size, off in (((w, L, tf), (0, 0, h / 2 - tf / 2)), ((w, L, tf), (0, 0, -h / 2 + tf / 2)), ((tw, L, h - 2 * tf), (0, 0, 0))):
        Mx = Matrix.Translation(c) @ R3 @ Matrix.Translation(off)
        mb.boxm(size, Mx)
    return R3, c


def ring_girder(m):
    zc = CAP + 0.25
    g = O + 0.3
    for side, (p1, p2) in {
        "N": ((-g - 0.18, g, zc), (g + 0.18, g, zc)),
        "S": ((-g - 0.18, -g, zc), (g + 0.18, -g, zc)),
        "E": ((g, -g + 0.18, zc), (g, g - 0.18, zc)),
        "W": ((-g, -g + 0.18, zc), (-g, g - 0.18, zc)),
    }.items():
        lay = "front" if side == "S" else "back"
        with layer(lay):
            mb = MB()
            ibeam_into(mb, p1, p2, 0.5, 0.38)
            # web stiffeners and bolts on the top flange
            P1, P2 = Vector(p1), Vector(p2)
            n = int((P2 - P1).length / 0.62)
            along = (P2 - P1).normalized()
            perp = Vector((-along.y, along.x, 0))
            for i in range(1, n):
                p = P1 + (P2 - P1) * i / n
                for s in (-1, 1):
                    q = p + perp * s * 0.1
                    if abs(along.x) > 0.5:
                        mb.box((0.03, 0.15, 0.38), q)
                    else:
                        mb.box((0.15, 0.03, 0.38), q)
                for s in (-1, 1):
                    bolt(p + perp * s * 0.13 + Vector((0, 0, 0.25)), 0.026)
            mb.build("girder_" + side, m["girder"], 0.012)
            # crane rail on the E and W girders
            if side in ("E", "W"):
                rb = MB().box((0.09, (P2 - P1).length, 0.08), (p1[0], 0, zc + 0.29))
                rb.build("rail_" + side, m["dark"], 0.015)
    # base plates where the girders sit on the cap
    with layer("back"):
        bp = MB()
        for sx in (-1, 1):
            for sy in (-1, 1):
                bp.box((0.7, 0.7, 0.06), (sx * g, sy * g, CAP + 0.03))
        bp.build("girder_feet_b", m["dark"], 0.01)


def railing(m):
    zc = CAP
    e = WALL - 0.05
    for side in ("N", "S", "E", "W"):
        lay = "front" if side == "S" else "back"
        with layer(lay):
            mb = MB()
            if side in ("N", "S"):
                sy = 1 if side == "N" else -1
                spans = [(-e, e)] if side == "N" else [(-e, -3.6), (-2.1, e)]
                for a, b in spans:
                    n = max(1, int((b - a) / 1.1))
                    for i in range(n + 1):
                        x = a + (b - a) * i / n
                        mb.cyl(0.035, 1.0, (x, sy * e, zc + 0.5), seg=10)
                    for hgt in (0.5, 0.97):
                        mb.between((a, sy * e, zc + hgt), (b, sy * e, zc + hgt), 0.03, 10)
                    mb.box((b - a, 0.02, 0.12), ((a + b) / 2, sy * e, zc + 0.07))
            else:
                sx = 1 if side == "E" else -1
                a, b = -e + 0.0, e
                n = int((b - a) / 1.1)
                for i in range(n + 1):
                    y = a + (b - a) * i / n
                    mb.cyl(0.035, 1.0, (sx * e, y, zc + 0.5), seg=10)
                for hgt in (0.5, 0.97):
                    mb.between((sx * e, a, zc + hgt), (sx * e, b, zc + hgt), 0.03, 10)
                mb.box((0.02, b - a, 0.12), (sx * e, 0, zc + 0.07))
            mb.build("rail_" + side, m["yellow"], 0.0, smooth=True)


def hydraulic_leg(name, base, head, m, r=0.27):
    base, head = Vector(base), Vector(head)
    d = head - base
    L = d.length
    u = d.normalized()
    # barrel (painted), gland, rod (chrome)
    b0 = base + u * 0.35
    b1 = base + u * (L * 0.55)
    mb = MB().between(b0, b1, r, 28)
    for t in (0.12, 0.93):
        p = b0 + (b1 - b0) * t
        mb.between(p - u * 0.06, p + u * 0.06, r + 0.05, 28)
    mb.build(name + "_barrel", m["yellow"], 0.0, smooth=True)
    gl = MB().between(b1 - u * 0.05, b1 + u * 0.18, r * 0.75, 24)
    gl.between(b0 - u * 0.25, b0 + u * 0.02, r * 0.8, 24)
    gl.build(name + "_gland", m["dark"], 0.0, smooth=True)
    between(name + "_rod", b1, head - u * 0.25, r * 0.5, m["chrome"], 24)
    # black stripes on the barrel
    sb = MB()
    for t in (0.25, 0.3, 0.35):
        p = b0 + (b1 - b0) * t
        sb.between(p - u * 0.025, p + u * 0.025, r + 0.006, 28)
    sb.build(name + "_stripes", m["dark"], 0.0, smooth=True)
    # head knuckle
    cyl(name + "_knuckle", r * 0.9, 0.5, head - u * 0.15, m["dark"], rot=u.to_track_quat("Z", "Y").to_euler(), seg=20)
    # hydraulic hoses along the barrel
    side = u.cross(Vector((0, 0, 1))).normalized()
    for s, off in ((1, 0.0), (-1, 0.12)):
        p0 = base + side * s * 0.45 + Vector((0, 0, 0.12))
        p1 = b0 + u * (0.4 + off) + side * s * (r + 0.07)
        p2 = b0 + u * (L * 0.3) + side * s * (r + 0.07)
        p3 = b1 - u * 0.25 + side * s * (r + 0.05)
        curve_tube(name + "_hose%d" % s, [p0, p0 + Vector((0, 0, 0.3)), p1, p2, p3], 0.035, m["rubber"])
    return u


def clevis(name, c, m, facing):
    c = (c[0], c[1], 0.0)
    mb = MB().box((0.9, 0.9, 0.22), (c[0], c[1], CAP + 0.11))
    f = Vector(facing)
    perp = Vector((-f.y, f.x, 0)).normalized()
    for s in (-1, 1):
        p = Vector(c) + perp * s * 0.24
        mb.box((0.08 if abs(perp.x) > 0.5 else 0.5, 0.5 if abs(perp.x) > 0.5 else 0.08, 0.5), (p.x, p.y, CAP + 0.45))
    mb.build(name, m["dark"], 0.02)
    box(name + "_haz", (0.92, 0.92, 0.02), (c[0], c[1], CAP + 0.225), m["hazard"], 0.0)
    pin = Vector(c) + Vector((0, 0, CAP + 0.55))
    between(name + "_pin", pin - perp * 0.34, pin + perp * 0.34, 0.07, m["chrome"], 16)
    for dx, dy in ((-0.36, -0.36), (0.36, -0.36), (-0.36, 0.36), (0.36, 0.36)):
        bolt((c[0] + dx, c[1] + dy, CAP + 0.235), 0.04)
    return pin


def corner_arms(m):
    heads = {}
    for sx in (-1, 1):
        for sy in (-1, 1):
            lay = "front" if sy < 0 else "back"
            with layer(lay):
                H = Vector((sx * 10.4, sy * 10.4, 9.0))
                heads[(sx, sy)] = H
                for k, (bx, by) in enumerate(((8.15, 7.25), (7.25, 8.15))):
                    c = (sx * bx, sy * by)
                    pin = clevis("clevis_%d%d%d" % (sx, sy, k), c, m, (sx * 0.7, sy * 0.7, 0))
                    hydraulic_leg("arm_%d%d%d" % (sx, sy, k), pin, H, m)
                # cross tie between the two legs, low down
                a = Vector((sx * 8.15, sy * 7.25, CAP + 0.55))
                b = Vector((sx * 7.25, sy * 8.15, CAP + 0.55))
                ua, ub = (H - a).normalized(), (H - b).normalized()
                between("tie_%d%d" % (sx, sy), a + ua * 2.6, b + ub * 2.6, 0.08, m["dark"], 12)
                # head plate pressing into the rock
                hp = MB().box((1.9, 1.9, 0.3), (H.x, H.y, H.z + 0.3), (sx * sy * 0.0, 0, math.radians(45)))
                hp.box((1.2, 1.2, 0.5), (H.x, H.y, H.z), (0, 0, math.radians(45)))
                hp.build("head_%d%d" % (sx, sy), m["dark"], 0.04)
                # manifold box with valves at the foot
                mc = (sx * 8.25, sy * 8.25)
                box("manifold_%d%d" % (sx, sy), (0.42, 0.42, 0.3), (mc[0], mc[1], CAP + 0.15), m["green"], 0.03)
                cyl("gauge_%d%d" % (sx, sy), 0.07, 0.04, (mc[0], mc[1], CAP + 0.32), m["chrome"], seg=16)
    return heads


def ceiling_cut(m, heads):
    """The rim of the cut in the cave ceiling: a ring beam held by the arm
    heads, ragged rock beyond it; all of it fading into the dark."""
    with layer("back"):
        z = 8.7
        g = O + 0.7
        mb = MB()
        for p1, p2 in (((-g - 0.3, g, z), (g + 0.3, g, z)), ((g, -g, z), (g, g, z)), ((-g, -g, z), (-g, g, z))):
            ibeam_into(mb, p1, p2, 0.8, 0.6, 0.08, 0.08)
        mb.build("ceiling_ring", m["girder"], 0.02)
        for (sx, sy), H in heads.items():
            if sy < 0:
                continue
            between("brace_%d%d" % (sx, sy), H, Vector((sx * g, sy * g, z)), 0.18, m["dark"], 12)


def winch(name, c, axis, m, drum_r=0.4, length=1.1, flange_r=0.6, z=None, cable_to=None):
    """Cable winch: skid, side frames, motor and gearbox; the drum (flanges,
    windings, bolts, painted marks) is its own animation group."""
    ax = Vector(axis).normalized()
    perp = Vector((-ax.y, ax.x, 0))
    cz = z if z is not None else CAP + flange_r + 0.18
    C = Vector((c[0], c[1], cz))
    rot = ax.to_track_quat("Z", "Y").to_euler()
    # static frame
    fr = MB()
    skid_len = length + 1.3
    fr.box((abs(ax.x) * skid_len + abs(perp.x) * 1.3, abs(ax.y) * skid_len + abs(perp.y) * 1.3, 0.14), (c[0] + ax.x * 0.3, c[1] + ax.y * 0.3, CAP + 0.07))
    for s in (-1, 1):
        p = C + ax * s * (length / 2 + 0.16)
        fr.box((abs(ax.x) * 0.12 + abs(perp.x) * 1.0, abs(ax.y) * 0.12 + abs(perp.y) * 1.0, cz - CAP - 0.1), (p.x, p.y, (CAP + cz) / 2 + 0.05))
        # bearing housing
        fr.cylm(0.18, 0.2, Matrix.LocRotScale(p, rot, None), 20)
    fr.build(name + "_frame", m["orange"], 0.02)
    # motor + gearbox at one end
    gp = C + ax * (length / 2 + 0.45)
    box(name + "_gearbox", (abs(ax.x) * 0.4 + abs(perp.x) * 0.8, abs(ax.y) * 0.4 + abs(perp.y) * 0.8, 0.7), (gp.x, gp.y, CAP + 0.5), m["dark"], 0.04)
    mp = gp + perp * 0.0 + Vector((0, 0, 0.0))
    mo = MB()
    motor_c = C + ax * (length / 2 + 0.95)
    mo.cylm(0.28, 0.7, Matrix.LocRotScale(motor_c - Vector((0, 0, cz - CAP - 0.42)), rot, None), 28)
    for k in range(7):
        q = motor_c - Vector((0, 0, cz - CAP - 0.42)) + ax * (-0.28 + k * 0.09)
        mo.cylm(0.31, 0.025, Matrix.LocRotScale(q, rot, None), 28)
    mo.build(name + "_motor", m["girder"], 0.0, smooth=True)
    # drum: animation group
    with layer(None, CUR.get("anim_name_override") or name):
        pivot = bpy.data.objects.new(name + "_pivot", None)
        bpy.context.scene.collection.objects.link(pivot)
        pivot.location = C
        pivot.rotation_euler = rot
        pivot["layer"] = CUR["layer"]
        pivot["pivot_of"] = name
        parts = []
        dr = MB().cyl(drum_r, length, (0, 0, 0), seg=40)
        dr.build(name + "_core", m["dark"], 0.0, smooth=True)
        parts.append(bpy.data.objects[name + "_core"])
        wind = MB()
        nw = int(length / 0.085)
        for k in range(nw):
            zz = -length / 2 + 0.06 + k * (length - 0.12) / max(1, nw - 1)
            wind.torus(drum_r + 0.05, 0.042, (0, 0, zz), seg=40, rseg=8)
        wind.torus(drum_r + 0.13, 0.042, (0, 0, -length / 4), seg=40, rseg=8)
        wind.torus(drum_r + 0.13, 0.042, (0, 0, length / 6), seg=40, rseg=8)
        parts.append(wind.build(name + "_wind", m["cable"], 0.0, smooth=True))
        fl = MB()
        for s in (-1, 1):
            fl.cyl(flange_r, 0.08, (0, 0, s * (length / 2 + 0.04)), seg=48)
            fl.cyl(0.16, 0.2, (0, 0, s * (length / 2 + 0.12)), seg=20)
        parts.append(fl.build(name + "_flange", m["orange"], 0.012))
        mk = MB()
        for s in (-1, 1):
            for k in range(8):
                a = 2 * math.pi * k / 8
                p = (math.cos(a) * (flange_r - 0.08), math.sin(a) * (flange_r - 0.08), s * (length / 2 + 0.09))
                mk.cyl(0.035, 0.05, p, seg=6)
                # ribs between hub and rim
                a2 = a + math.pi / 8
                rr = (0.18 + flange_r - 0.14) / 2
                mk.box((flange_r - 0.32, 0.05, 0.05), (math.cos(a2) * rr, math.sin(a2) * rr, s * (length / 2 + 0.1)), (0, 0, a2))
            # yellow position marks on the rim
        parts.append(mk.build(name + "_marks", m["dark"], 0.0))
        ym = MB()
        for s in (-1, 1):
            for k in range(8):
                a = 2 * math.pi * k / 8 + math.pi / 8
                ym.box((0.12, 0.06, 0.09), (math.cos(a) * (flange_r - 0.01), math.sin(a) * (flange_r - 0.01), s * (length / 2 + 0.04)), (0, 0, a + math.pi / 2))
        parts.append(ym.build(name + "_ymarks", m["yellow"], 0.0))
        for p in parts:
            p.parent = pivot
    # cable running up from the top of the drum into the dark
    if cable_to:
        top = C + Vector((0, 0, drum_r + 0.08)) + ax * (length * 0.1)
        between(name + "_cable", top, Vector(cable_to), 0.032, m["cable"], 10)
        between(name + "_cable2", top + ax * 0.25, Vector(cable_to) + ax * 0.25, 0.032, m["cable"], 10)
    return pivot


def beacon(name, c, m, phase):
    with layer(None):
        post = MB().box((0.26, 0.26, 0.08), (c[0], c[1], c[2] + 0.04))
        post.cyl(0.05, 0.32, (c[0], c[1], c[2] + 0.2), seg=12)
        post.cyl(0.13, 0.08, (c[0], c[1], c[2] + 0.38), seg=24)
        post.build(name + "_post", m["dark"], 0.01)
    with layer(None, name):
        me = bpy.data.meshes.new(name + "_dome")
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=16, radius=0.21)
        for v in bm.verts:
            if v.co.z < 0:
                v.co.z = 0
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bm.to_mesh(me)
        bm.free()
        for p in me.polygons:
            p.use_smooth = True
        o = bpy.data.objects.new(name + "_dome", me)
        o.location = (c[0], c[1], c[2] + 0.42)
        o.scale = (1, 1, 1.15)
        dm = beacon_dome(name + "_mat", phase)
        place(o, dm)
        o["beam_mat"] = dm.name
        cap = MB().cyl(0.08, 0.05, (c[0], c[1], c[2] + 0.665), seg=16)
        cap.build(name + "_cap", m["dark"], 0.0, smooth=True)


def lamp_post(name, base, aim, m):
    base = Vector(base)
    mb = MB().cyl(0.05, 1.6, base + Vector((0, 0, 0.8)), seg=12)
    mb.box((0.22, 0.22, 0.1), base + Vector((0, 0, 0.05)))
    mb.build(name + "_pole", m["dark"], 0.01)
    head = base + Vector((0, 0, 1.65))
    a = Vector(aim).normalized()
    rot = (-a).to_track_quat("Z", "Y").to_euler()
    hb = MB().cylm(0.17, 0.22, Matrix.LocRotScale(head, rot, None), 20, 0.2)
    hb.build(name + "_head", m["girder"], 0.0, smooth=True)
    cyl(name + "_glass", 0.16, 0.02, head - a * 0.12, m["lamp"], rot=rot, seg=20)


def control_cab(c, m):
    x, y = c
    z = CAP
    mb = MB().box((1.5, 2.0, 0.12), (x, y, z + 0.06))
    mb.box((1.4, 1.9, 1.25), (x, y, z + 0.75))
    mb.build("cab", m["green"], 0.04)
    box("cab_roof", (1.6, 2.1, 0.08), (x, y, z + 1.42), m["dark"], 0.02)
    # windows towards the opening (west) and the camera (south)
    box("cab_win_w", (0.03, 1.5, 0.45), (x - 0.71, y, z + 0.95), m["window"], 0.0)
    box("cab_win_s", (1.0, 0.03, 0.45), (x - 0.1, y - 0.96, z + 0.95), m["window"], 0.0)
    fr = MB()
    for t in (-0.75, -0.25, 0.25, 0.75):
        fr.box((0.05, 0.05, 0.5), (x - 0.73, y + t, z + 0.95))
    fr.box((0.05, 1.55, 0.05), (x - 0.73, y, z + 1.19))
    fr.box((0.05, 1.55, 0.05), (x - 0.73, y, z + 0.71))
    fr.build("cab_frame", m["dark"], 0.0)
    # AC unit, antenna, warning light
    box("cab_ac", (0.5, 0.6, 0.3), (x + 0.2, y + 0.4, z + 1.61), m["pipe"], 0.03)
    cyl("cab_fan", 0.17, 0.02, (x + 0.2, y + 0.4, z + 1.77), m["dark"], seg=20)
    cyl("cab_ant", 0.015, 0.9, (x + 0.55, y - 0.7, z + 1.9), m["dark"], seg=6)
    cyl("cab_redlamp", 0.05, 0.06, (x + 0.55, y - 0.7, z + 2.37), m["red_lamp"], seg=10)
    # door on the east side, a small step
    box("cab_door", (0.03, 0.6, 1.0), (x + 0.71, y - 0.3, z + 0.62), m["dark"], 0.01)


def power_pack(c, m):
    """Hydraulic power unit on the north rim: tank, pumps, cooler."""
    x, y = c
    z = CAP
    box("hpu_skid", (2.6, 1.3, 0.12), (x, y, z + 0.06), m["dark"], 0.02)
    tk = MB().cylm(0.42, 1.5, Matrix.LocRotScale(Vector((x - 0.4, y, z + 0.6)), Euler((0, math.pi / 2, 0)), None), 32)
    tk.build("hpu_tank", m["green"], 0.0, smooth=True)
    bands = MB()
    for k in range(3):
        bands.torus(0.43, 0.025, (x - 0.95 + k * 0.55, y, z + 0.6), rot=(0, math.pi / 2, 0), seg=32, rseg=6)
    bands.build("hpu_bands", m["dark"], 0.0, smooth=True)
    box("hpu_cooler", (0.8, 1.0, 0.9), (x + 0.85, y, z + 0.57), m["pipe"], 0.04)
    gr = MB()
    for k in range(8):
        gr.box((0.02, 0.9, 0.7), (x + 0.45 - 0.01, y - 0.0, z + 0.57))
    for k in range(9):
        gr.box((0.03, 0.03, 0.75), (x + 0.44, y - 0.4 + k * 0.1, z + 0.57))
    gr.build("hpu_grille", m["dark"], 0.0)
    for k in range(2):
        cyl("hpu_pump%d" % k, 0.17, 0.55, (x - 0.5 + k * 0.6, y - 0.45, z + 0.3), m["girder"], rot=(math.pi / 2, 0, 0), seg=20)
    curve_tube("hpu_hose1", [(x - 0.5, y - 0.7, z + 0.3), (x - 1.5, y - 1.0, z + 0.2), (x - 4.0, y - 0.5, z + 0.12), (x - 6.3, y - 0.7, z + 0.2), (x - 7.2, y - 1.2, z + 0.4)], 0.04, m["rubber"])
    curve_tube("hpu_hose2", [(x + 0.1, y - 0.7, z + 0.3), (x + 1.4, y - 1.0, z + 0.2), (x + 4.0, y - 0.55, z + 0.12), (x + 6.3, y - 0.7, z + 0.2), (x + 7.2, y - 1.2, z + 0.4)], 0.04, m["rubber"])


def pipes(m):
    """Service pipes on the east and west aprons: flanges, pipe shoes, a
    valve; two vent stacks that puff steam (in game)."""
    with layer("back"):
        for sx in (-1, 1):
            x = sx * (WALL + 0.42)
            for k, (dx, zz, r, mat) in enumerate(((0.0, 0.36, 0.14, m["pipe"]), (sx * 0.2, 0.72, 0.09, m["pipe_red"]))):
                y0, y1 = -O + 0.3, R - 0.9
                mb = MB().between((x + dx, y0, zz), (x + dx, y1, zz), r, 20)
                mb.build("pipe_%d_%d" % (sx, k), mat, 0.0, smooth=True)
                fl = MB()
                for i in range(9):
                    yy = y0 + 0.5 + i * 1.6
                    fl.between((x + dx, yy - 0.03, zz), (x + dx, yy + 0.03, zz), r + 0.045, 16)
                fl.build("flanges_%d_%d" % (sx, k), m["dark"], 0.0, smooth=True)
                # elbows dive into the floor at both ends
                between("pipe_drop_%d_%d_a" % (sx, k), (x + dx, y0, zz), (x + dx, y0, -0.2), r, mat, 20)
                between("pipe_drop_%d_%d_b" % (sx, k), (x + dx, y1, zz), (x + dx, y1, -0.2), r, mat, 20)
            sh = MB()
            for i in range(6):
                yy = -O + 0.9 + i * 2.6
                sh.box((0.5, 0.12, 0.24), (x, yy, 0.12))
                sh.box((0.5, 0.12, 0.05), (x, yy, 0.56))
            sh.build("pipe_shoes_%d" % sx, m["dark"], 0.01)
        # valve with a handwheel on the west line
        vx, vy = -(WALL + 0.42), -2.0
        box("valve_body", (0.36, 0.42, 0.36), (vx, vy, 0.36), m["pipe_red"], 0.04)
        cyl("valve_stem", 0.025, 0.4, (vx, vy, 0.74), m["chrome"], seg=8)
        wheel = MB().torus(0.17, 0.022, (vx, vy, 0.95), seg=24, rseg=6)
        for k in range(3):
            a = k * 2 * math.pi / 3
            wheel.between((vx, vy, 0.95), (vx + math.cos(a) * 0.17, vy + math.sin(a) * 0.17, 0.95), 0.015, 6)
        wheel.build("valve_wheel", m["pipe_red"], 0.0, smooth=True)
        # vent stacks
        for sx in (-1, 1):
            vx, vy = sx * (WALL + 0.42), 4.8
            cyl("vent_%d" % sx, 0.24, 2.4, (vx, vy, 1.2), m["pipe"], seg=24, bev=0.0)
            cyl("vent_ring_%d" % sx, 0.28, 0.08, (vx, vy, 0.9), m["dark"], seg=24)
            cyl("vent_ring2_%d" % sx, 0.28, 0.08, (vx, vy, 1.9), m["dark"], seg=24)
            hood = MB().cyl(0.36, 0.08, (vx, vy, 2.62), seg=24).cyl(0.2, 0.18, (vx, vy, 2.5), seg=16)
            hood.build("vent_hood_%d" % sx, m["rusty"], 0.0, smooth=True)
            box("vent_bracket_%d" % sx, (0.1, 0.5, 0.1), (vx - sx * 0.2, vy, 1.2), m["dark"], 0.01)


def anchors(m):
    """Rock anchors round the apron: these are the ceiling supports."""
    pts = [(sx * 9.1, sy * 9.1) for sx in (-1, 1) for sy in (-1, 1)] + [(0, 9.1), (0, -9.1), (9.1, 0), (-9.1, 0)]
    for i, (x, y) in enumerate(pts):
        with layer("front" if y < -O else "back"):
            mb = MB().box((0.62, 0.62, 0.07), (x, y, 0.2))
            mb.cyl(0.13, 0.32, (x, y, 0.38), seg=16)
            mb.cyl(0.19, 0.1, (x, y, 0.5), seg=6)
            mb.build("anchor%d" % i, m["dark"], 0.012)
            for dx, dy in ((-0.22, -0.22), (0.22, -0.22), (-0.22, 0.22), (0.22, 0.22)):
                bolt((x + dx, y + dy, 0.235), 0.04)
            box("anchor%d_haz" % i, (0.64, 0.64, 0.01), (x, y, 0.168), m["hazard"], 0.0)
            # tension rods from the corner anchors up to the arm feet
            if abs(x) > 1 and abs(y) > 1:
                sx, sy = (1 if x > 0 else -1), (1 if y > 0 else -1)
                for bx, by in ((8.15, 7.25), (7.25, 8.15)):
                    tgt = Vector((sx * bx, sy * by, CAP + 0.2))
                    src = Vector((x, y, 0.55))
                    between("tierod", src, tgt, 0.035, m["dark"], 8)
                    midp = src.lerp(tgt, 0.5)
                    u = (tgt - src).normalized()
                    between("turnbuckle", midp - u * 0.12, midp + u * 0.12, 0.06, m["yellow"], 10)


def stairs(m):
    """Stairs up the outside of the south wall (front layer)."""
    with layer("front"):
        y = -(WALL + 0.38)
        x0, x1 = -7.4, -3.6
        n = 8
        st = MB()
        for i in range(n):
            t = (i + 1) / n
            x = x0 + (x1 - x0) * t
            z = CAP * t
            st.box((0.45, 0.62, 0.05), (x, y, z - 0.025))
        st.box((0.9, 0.66, 0.05), (x1 + 0.4, y, CAP - 0.025))
        st.build("treads", m["dark"], 0.01)
        sg = MB()
        for s in (-1, 1):
            sg.between((x0, y + s * 0.32, 0.0), (x1 + 0.2, y + s * 0.32, CAP - 0.1), 0.045, 8)
        sg.build("stringers", m["yellow"], 0.0, smooth=True)
        hr = MB()
        for i in range(0, n + 1, 2):
            t = i / n
            x = x0 + (x1 - x0) * t
            hr.cyl(0.025, 0.9, (x, y - 0.32, CAP * t + 0.45), seg=8)
        hr.between((x0, y - 0.32, 0.9), (x1, y - 0.32, CAP + 0.9), 0.028, 8)
        hr.build("stair_rail", m["yellow"], 0.0, smooth=True)


def greebles(m):
    # junction boxes and cable trays on the inner lining top (north)
    with layer("back"):
        tr = MB().box((2 * O - 0.6, 0.18, 0.06), (0, O + 0.12, CAP - 0.25))
        tr.build("tray_n", m["dark"], 0.01)
        for k in range(4):
            box("jbox%d" % k, (0.32, 0.14, 0.4), (-4.5 + k * 3.0, O - 0.12, 0.75), m["green"], 0.02)
            cyl("jlamp%d" % k, 0.03, 0.02, (-4.5 + k * 3.0 + 0.08, O - 0.2, 0.86), m["green_lamp"], rot=(math.pi / 2, 0, 0), seg=8)
        # crates and drums on the north-east rim
        for k, (x, y) in enumerate(((5.0, 8.1), (5.75, 8.0))):
            box("crate%d" % k, (0.62, 0.62, 0.5), (x, y, CAP + 0.25), m["orange"], 0.03)
        for k, (x, y) in enumerate(((-5.3, 7.9), (-5.65, 8.25), (-4.95, 8.3))):
            cyl("drum%d" % k, 0.2, 0.55, (x, y, CAP + 0.28), m["pipe_red"] if k % 2 else m["green"], seg=20)
    with layer("front"):
        # bollards and a sign on the south rim
        for k, x in enumerate((-1.5, 0.5, 2.5, 4.5)):
            cyl("bollard%d" % k, 0.09, 0.45, (x, -(O + 1.6), CAP + 0.22), m["yellow"], seg=12)
        sg = MB().box((0.9, 0.04, 0.6), (1.5, -(WALL + 0.02), 0.85))
        sg.build("sign", m["yellow"], 0.01)
        box("sign_band", (0.7, 0.045, 0.12), (1.5, -(WALL + 0.025), 0.75), m["dark"], 0.0)
        # anchors along south kerb are in anchors()


def gantry(m):
    """A portal crane riding the E/W girder rails, parked over the north
    half of the opening, its hook block hanging."""
    with layer("back"):
        y = 3.6
        g = O + 0.3
        zt = 4.4
        for sx in (-1, 1):
            tb = MB().box((0.42, 1.4, 0.35), (sx * g, y, GIRD + 0.25))
            for s in (-1, 1):
                tb.cyl(0.12, 0.1, (sx * g + 0.22, y + s * 0.45, GIRD + 0.12), rot=(0, math.pi / 2, 0), seg=16)
            tb.build("truck_%d" % sx, m["dark"], 0.02)
            leg = MB()
            for s in (-1, 1):
                leg.between((sx * g, y + s * 0.55, GIRD + 0.4), (sx * (g - 0.25), y + s * 0.3, zt - 0.1), 0.11, 12)
            leg.build("leg_%d" % sx, m["yellow"], 0.0, smooth=True)
        br = MB()
        ibeam_into(br, (-g - 0.3, y - 0.35, zt + 0.25), (g + 0.3, y - 0.35, zt + 0.25), 0.55, 0.32)
        ibeam_into(br, (-g - 0.3, y + 0.35, zt + 0.25), (g + 0.3, y + 0.35, zt + 0.25), 0.55, 0.32)
        for k in range(12):
            x = -g + k * (2 * g) / 11
            br.box((0.08, 0.7, 0.06), (x, y, zt + 0.5))
        br.build("bridge", m["yellow"], 0.015)
        tx = -1.6
        tr = MB().box((0.9, 1.0, 0.45), (tx, y, zt + 0.75))
        tr.build("trolley", m["orange"], 0.03)
        cyl("trolley_drum", 0.18, 0.7, (tx, y, zt + 0.75), m["dark"], rot=(0, math.pi / 2, 0), seg=20)
        hz = 2.9
        for s in (-1, 1):
            between("hookcable%d" % s, (tx + s * 0.12, y, zt + 0.5), (tx + s * 0.12, y, hz + 0.3), 0.018, m["cable"], 6)
        hb = MB().box((0.36, 0.22, 0.42), (tx, y, hz + 0.1))
        hb.build("hookblock", m["yellow"], 0.03)
        hk = MB().torus(0.11, 0.035, (tx, y, hz - 0.22), rot=(math.pi / 2, 0, 0), seg=20, rseg=8)
        hk.build("hook", m["dark"], 0.0, smooth=True)


def build_all():
    m = M()
    collar(m)
    lining(m)
    ring_girder(m)
    railing(m)
    heads = corner_arms(m)
    ceiling_cut(m, heads)
    anchors(m)
    pipes(m)
    stairs(m)
    greebles(m)
    gantry(m)
    with layer("back"):
        cp = MB()
        for (x, y, w, d) in ((7.75, 1.4, 1.75, 3.6), (-7.75, 1.4, 1.75, 3.6), (-3.4, 7.7, 2.6, 1.7), (3.4, 7.7, 2.6, 1.7), (7.75, -3.6, 1.75, 2.4), (-7.75, -3.6, 1.75, 2.4)):
            cp.box((w, d, 0.03), (x, y, CAP + 0.015))
        cp.build("checker_plates", m["checker"], 0.008)
        control_cab((7.85, -3.6), m)
        power_pack((0.0, 8.0), m)
        winch("winch_e", (7.9, 1.2), (0, 1, 0), m, cable_to=(7.0, 1.6, 9.5))
        winch("winch_w", (-7.9, 1.2), (0, 1, 0), m, cable_to=(-7.0, 1.6, 9.5))
        winch("winch_n1", (-3.6, 7.75), (1, 0, 0), m, 0.3, 0.8, 0.46, cable_to=(-3.2, 7.0, 9.6))
        winch("winch_n2", (3.6, 7.75), (-1, 0, 0), m, 0.3, 0.8, 0.46, cable_to=(3.2, 7.0, 9.6))
        lamp_post("lamp_e", (8.2, 4.7, CAP), (-1, -0.3, -0.8), m)
        lamp_post("lamp_w", (-8.2, 4.7, CAP), (1, -0.3, -0.8), m)
        lamp_post("lamp_w2", (-8.2, -4.2, CAP), (1, 0.3, -0.8), m)
        beacon("beacon_nw", (-(O + 0.3), O + 0.3, GIRD), m, 0.0)
        beacon("beacon_ne", (O + 0.3, O + 0.3, GIRD), m, 2.1)
    with layer("front"):
        beacon("beacon_sw", (-(O + 0.3), -(O + 0.3), GIRD), m, 4.2)
        beacon("beacon_se", (O + 0.3, -(O + 0.3), GIRD), m, 1.0)
    # ground for bounce light and the shadow catcher
    g = MB().box((60, 60, 0.02), (0, 0, -0.01)).build("ground", None, 0.0)
    g["layer"] = "ground"
    gm = bpy.data.materials.new("groundmat")
    p = gm.node_tree.nodes.get("Principled BSDF")
    if p:
        p.inputs["Base Color"].default_value = (0.25, 0.23, 0.21, 1)
    g.data.materials.append(gm)
    # daylight from the cut above
    l = bpy.data.lights.new("sky", "AREA")
    l.shape = "SQUARE"
    l.size = 11.0
    l.energy = 1400
    l.spread = math.radians(25)
    l.color = (1.0, 0.95, 0.84)
    lo = bpy.data.objects.new("sky", l)
    lo.location = (0, 0, 12.0)
    bpy.context.scene.collection.objects.link(lo)
    lo["layer"] = "skylight"


# ── camera and passes ───────────────────────────────────────────────────────
def camera(sc, c=CANVAS, px=PX * SS):
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    co = bpy.data.objects.new("cam", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    co.rotation_euler = (T, 0, 0)
    up = Vector((0, math.cos(T), math.sin(T)))
    fwd = Vector((0, math.sin(T), -math.cos(T)))
    right = Vector((1, 0, 0))
    w = c["x1"] - c["x0"]
    h = c["u1"] - c["u0"]
    cu = (c["u0"] + c["u1"]) / 2 / SQ2
    cx = (c["x0"] + c["x1"]) / 2
    co.location = up * cu + right * cx - fwd * 60
    cam.ortho_scale = max(w, h / SQ2)
    cam.clip_end = 200
    sc.render.resolution_x = int(round(w * px))
    sc.render.resolution_y = int(round(h / SQ2 * px))
    sc.render.resolution_percentage = 100
    return co


def objs():
    return [o for o in bpy.context.scene.objects if o.type in ("MESH", "CURVE")]


def set_vis(fn):
    """fn(o) -> 'show' | 'hide' (invisible to camera, still casts) | 'holdout'."""
    for o in objs():
        mode = fn(o)
        o.visible_camera = mode != "hide"
        o.is_holdout = mode == "holdout"
        o.is_shadow_catcher = False


def render_to(sc, path):
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path, flush=True)


def lights(sky=True):
    for o in bpy.context.scene.objects:
        if o.get("layer") == "skylight":
            o.hide_render = not sky


def pass_layer(sc, which):
    lights(True)
    set_vis(lambda o: "show" if o.get("layer") == which else "hide")
    sc.render.use_border = False
    render_to(sc, os.path.join(OUT, which + "_raw.png"))


def pass_shadow(sc):
    lights(False)
    set_vis(lambda o: "hide")
    g = bpy.data.objects["ground"]
    g.visible_camera = True
    g.is_shadow_catcher = True
    sc.render.use_border = False
    render_to(sc, os.path.join(OUT, "shadow_raw.png"))
    g.is_shadow_catcher = False
    g.visible_camera = False


def screen_bbox(sc, cam, group):
    xs, ys = [], []
    for o in objs():
        if o.get("anim") != group:
            continue
        for corner in o.bound_box:
            p = world_to_camera_view(sc, cam, o.matrix_world @ Vector(corner))
            xs.append(p.x)
            ys.append(p.y)
    pad = 0.006
    return max(0, min(xs) - pad), min(1, max(xs) + pad), max(0, min(ys) - pad), min(1, max(ys) + pad)


ANIM_FRAMES = 16


def pass_anim(sc, cam):
    lights(True)
    groups = sorted({o["anim"] for o in objs() if o.get("anim")})
    meta = {}
    for gname in groups:
        layer_of = next(o["layer"] for o in objs() if o.get("anim") == gname)
        bpy.context.view_layer.update()
        x0, x1, y0, y1 = screen_bbox(sc, cam, gname)
        set_vis(lambda o, g=gname: "show" if o.get("anim") == g else ("holdout" if o.get("layer") in ("back", "front") else "hide"))
        sc.render.use_border = True
        sc.render.use_crop_to_border = False
        sc.render.border_min_x, sc.render.border_max_x = x0, x1
        sc.render.border_min_y, sc.render.border_max_y = y0, y1
        pivot = bpy.data.objects.get(gname + "_pivot")
        dome = bpy.data.objects.get(gname + "_dome")
        base_rot = pivot.rotation_euler.copy() if pivot else None
        phase0 = None
        if dome:
            node = bpy.data.materials[dome["beam_mat"]].node_tree.nodes["beam"]
            phase0 = node.outputs[0].default_value
        for f in range(ANIM_FRAMES):
            if pivot:
                # 8-fold symmetric drum: 1/8 turn per loop
                q = base_rot.to_quaternion()
                spin = Matrix.Rotation(2 * math.pi / 8 * f / ANIM_FRAMES, 4, "Z")
                pivot.rotation_euler = (q.to_matrix().to_4x4() @ spin).to_euler()
            if dome:
                node.outputs[0].default_value = phase0 + 2 * math.pi * f / ANIM_FRAMES
            bpy.context.view_layer.update()
            render_to(sc, os.path.join(OUT, "anim_%s_%02d_raw.png" % (gname, f)))
        if pivot:
            pivot.rotation_euler = base_rot
        if dome:
            node.outputs[0].default_value = phase0
        meta[gname] = {"layer": layer_of, "frames": ANIM_FRAMES}
    sc.render.use_border = False
    json.dump(meta, open(os.path.join(OUT, "anim_meta.json"), "w"), indent=1)


SHAFT_FRAMES = 32
SHAFT_PX = 32
SHAFT_CANVAS = {"x0": -8.0, "x1": 8.0, "u0": -7.5, "u1": 20.5}


def pass_shaft(sc):
    """Light shaft: a lit haze column with drifting dust motes, on black."""
    lights(True)
    set_vis(lambda o: "holdout" if o.get("layer") in ("back", "front") else "hide")
    sc.render.use_border = False
    cam = camera(sc, SHAFT_CANVAS, SHAFT_PX * SS)
    # haze column
    hz = 11.0
    me = bpy.data.meshes.new("haze")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.LocRotScale(Vector((0, 0, hz / 2)), None, Vector((2 * O - 0.6, 2 * O - 0.6, hz))))
    bm.to_mesh(me)
    bm.free()
    haze = bpy.data.objects.new("haze", me)
    sc.collection.objects.link(haze)
    hm = bpy.data.materials.new("hazemat")
    nt = hm.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Color"].default_value = (1.0, 0.93, 0.78, 1)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    off = nt.nodes.new("ShaderNodeCombineXYZ")
    add = nt.nodes.new("ShaderNodeVectorMath")
    add.operation = "ADD"
    nt.links.new(geo.outputs["Position"], add.inputs[0])
    nt.links.new(off.outputs[0], add.inputs[1])
    mul = nt.nodes.new("ShaderNodeVectorMath")
    mul.operation = "MULTIPLY"
    mul.inputs[1].default_value = (1.0, 1.0, 0.35)
    nt.links.new(add.outputs[0], mul.inputs[0])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 0.35
    nz.inputs["Detail"].default_value = 3
    nt.links.new(mul.outputs[0], nz.inputs["Vector"])
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Position"], sep.inputs[0])
    zr = nt.nodes.new("ShaderNodeMapRange")  # thicker low, fading into the cut
    zr.inputs["From Min"].default_value = 0.0
    zr.inputs["From Max"].default_value = hz
    zr.inputs["To Min"].default_value = 1.0
    zr.inputs["To Max"].default_value = 0.15
    nt.links.new(sep.outputs["Z"], zr.inputs["Value"])
    nr = nt.nodes.new("ShaderNodeMapRange")
    nr.inputs["From Min"].default_value = 0.35
    nr.inputs["From Max"].default_value = 0.7
    nr.inputs["To Min"].default_value = 0.25
    nr.inputs["To Max"].default_value = 1.4
    nt.links.new(nz.outputs["Fac"], nr.inputs["Value"])
    dm = nt.nodes.new("ShaderNodeMath")
    dm.operation = "MULTIPLY"
    nt.links.new(nr.outputs[0], dm.inputs[0])
    nt.links.new(zr.outputs[0], dm.inputs[1])
    dd = nt.nodes.new("ShaderNodeMath")
    dd.operation = "MULTIPLY"
    dd.inputs[1].default_value = 0.03
    nt.links.new(dm.outputs[0], dd.inputs[0])
    nt.links.new(dd.outputs[0], vol.inputs["Density"])
    nt.links.new(vol.outputs[0], out.inputs["Volume"])
    haze.data.materials.append(hm)
    haze["layer"] = "shaft"
    # dust motes: each drifts down 1.6 tiles over the loop, fading in and out
    mote_me = bpy.data.meshes.new("mote")
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
    bm.to_mesh(mote_me)
    bm.free()
    motes = []
    mr = random.Random(11)
    for i in range(170):
        mm = bpy.data.materials.new("mote%d" % i)
        mm.node_tree.nodes.clear()
        o2 = mm.node_tree.nodes.new("ShaderNodeOutputMaterial")
        em = mm.node_tree.nodes.new("ShaderNodeEmission")
        em.inputs["Color"].default_value = (1.0, 0.9, 0.7, 1)
        mm.node_tree.links.new(em.outputs[0], o2.inputs["Surface"])
        me2 = mote_me.copy()
        me2.materials.append(mm)
        o = bpy.data.objects.new("mote", me2)
        sc.collection.objects.link(o)
        o["layer"] = "shaft"
        s = mr.uniform(0.014, 0.034)
        o.scale = (s, s, s)
        motes.append((o, em, mr.uniform(-O + 0.5, O - 0.5), mr.uniform(-O + 0.5, O - 0.5),
                      mr.uniform(0.3, 9.5), mr.random(), mr.uniform(0.6, 2.2), mr.uniform(1.2, 4.5), mr.random() * 6.28))
    for f in range(SHAFT_FRAMES):
        t = f / SHAFT_FRAMES
        a = 2 * math.pi * t
        off.inputs[0].default_value = math.cos(a) * 1.3
        off.inputs[1].default_value = math.sin(a) * 1.3
        off.inputs[2].default_value = 0.0
        for o, em, x, y, z, ph, drop, bright, sway in motes:
            p = (t + ph) % 1.0
            o.location = (x + 0.25 * math.sin(2 * math.pi * p + sway), y, z - drop * p)
            em.inputs["Strength"].default_value = bright * math.sin(math.pi * p) ** 2
        bpy.context.view_layer.update()
        set_vis(lambda o: "show" if o.get("layer") == "shaft" else ("holdout" if o.get("layer") in ("back", "front") else "hide"))
        render_to(sc, os.path.join(OUT, "shaft_%02d_raw.png" % f))
    json.dump({"canvas": SHAFT_CANVAS, "px": SHAFT_PX, "frames": SHAFT_FRAMES}, open(os.path.join(OUT, "shaft_meta.json"), "w"))


def pass_icon(sc):
    lights(True)
    skip = ("ceiling_ring", "brace_", "head_", "hookcable")
    set_vis(lambda o: "show" if o.get("layer") in ("back", "front") and "cable" not in o.name
            and not o.name.startswith(skip) else "hide")
    pit = MB().box((2 * O, 2 * O, 0.02), (0, 0, 0.01)).build("pit", None, 0.0)
    pm = bpy.data.materials.new("pitmat")
    pp = pm.node_tree.nodes.get("Principled BSDF")
    pp.inputs["Base Color"].default_value = (0.02, 0.018, 0.016, 1)
    pit.data.materials.append(pm)
    pit.visible_camera = True
    sc.render.use_border = False
    cam = bpy.data.cameras.new("icam")
    cam.type = "ORTHO"
    co = bpy.data.objects.new("icam", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    tilt = math.radians(38)
    co.rotation_euler = (tilt, 0, math.radians(-28))
    d = Vector((0, 0, -1))
    d.rotate(co.rotation_euler)
    co.location = Vector((0, 0, 3.0)) - d * 60
    cam.ortho_scale = 22.0
    sc.render.resolution_x = sc.render.resolution_y = 512
    render_to(sc, os.path.join(OUT, "icon_raw.png"))


def main():
    sc = reset()
    build_all()
    cam = camera(sc)
    meta = {"canvas": CANVAS, "px": PX, "ss": SS}
    json.dump(meta, open(os.path.join(OUT, "canvas.json"), "w"))
    for name in ("back", "front"):
        if name in PASSES:
            pass_layer(sc, name)
    if "shadow" in PASSES:
        pass_shadow(sc)
    if "anim" in PASSES:
        pass_anim(sc, cam)
    if "icon" in PASSES:
        pass_icon(sc)
        sc.camera = cam
        camera(sc)  # restore resolution
    if "shaft" in PASSES:
        pass_shaft(sc)
    if "save" in PASSES:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "chute.blend"))


main()
