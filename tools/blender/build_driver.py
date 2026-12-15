"""Bras et jambes du chauffeur (vue à la première personne) : jambes de pantalon et bottes
d'hiver, mains gantées refermées en prise, manche de manteau.

    blender -b -P tools/blender/build_driver.py -- models/driver.glb [dossier_apercus]

Repère : on écrit en coordonnées Godot (x droite, y haut, -z devant), converties par G().
Objets exportés, chacun avec son origine au point d'attache utilisé par player.gd :
  Leg_L, Leg_R : origine à la hanche, la jambe pend vers -y (semelle à y = -0.915).
  Hand_R, Hand_L : origine au creux de la paume, doigts vers -z, dos de la main vers +y.
  Coat : bas du manteau (origine au sol), qu'on voit en baissant les yeux.
  Sleeve : manche de longueur 1 le long de z (de -0.5 poignet à +0.5 épaule), étirée par le jeu.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "models/driver.glb"
PREVIEW_DIR = argv[1] if len(argv) > 1 else ""


def G(x, y, z):
    return Vector((x, -z, y))


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def material(name, rgb, rough=0.85, metal=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]   # couleurs données en sRGB
    bsdf.inputs["Base Color"].default_value = (*lin, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


TROUSERS = material("Trousers", (0.055, 0.055, 0.06), 0.9)
SEAM = material("TrouserSeam", (0.03, 0.03, 0.033), 0.9)
BOOT = material("Boot", (0.42, 0.26, 0.13), 0.55)
BOOT_DARK = material("BootDark", (0.26, 0.15, 0.07), 0.6)
SOLE = material("Sole", (0.04, 0.04, 0.04), 0.9)
LACE = material("Lace", (0.55, 0.5, 0.4), 0.8)
SNOW = material("Snow", (0.78, 0.8, 0.87), 0.6)
GLOVE = material("Glove", (0.45, 0.29, 0.16), 0.6)
GLOVE_SEAM = material("GloveSeam", (0.3, 0.19, 0.1), 0.6)
COAT = material("Coat", (0.045, 0.045, 0.05), 0.85)
COAT_CUFF = material("CoatCuff", (0.02, 0.02, 0.022), 0.85)


class Builder:
    """Accumule sommets et faces (coordonnées Godot), puis crée l'objet Blender."""

    def __init__(self):
        self.verts, self.faces, self.mats, self.materials = [], [], [], []

    def mat(self, m):
        if m not in self.materials:
            self.materials.append(m)
        return self.materials.index(m)

    def add_rings(self, rings, m, cap_start=True, cap_end=True):
        """Rings : liste d'anneaux (même nombre de points), reliés en tube."""
        mi = self.mat(m)
        n = len(rings[0])
        base = len(self.verts)
        for r in rings:
            self.verts.extend(r)
        for k in range(len(rings) - 1):
            for i in range(n):
                a = base + k * n + i
                b = base + k * n + (i + 1) % n
                c = base + (k + 1) * n + (i + 1) % n
                d = base + (k + 1) * n + i
                self.faces.append((a, b, c, d))
                self.mats.append(mi)
        for cap, idx in ((cap_start, 0), (cap_end, len(rings) - 1)):
            if not cap:
                continue
            ring = rings[idx]
            ctr = sum(ring, Vector()) / n
            ci = len(self.verts)
            self.verts.append(ctr)
            off = base + idx * n
            for i in range(n):
                f = (off + i, off + (i + 1) % n, ci) if idx else (off + (i + 1) % n, off + i, ci)
                self.faces.append(f)
                self.mats.append(mi)

    def tube(self, path, radii, m, ref=Vector((1, 0, 0)), segs=8, flat=1.0, caps=True):
        """Tube le long d'un chemin (points Godot) ; flat < 1 aplatit la section (doigts)."""
        rings = []
        for k, p in enumerate(path):
            if k == 0:
                t = path[1] - path[0]
            elif k == len(path) - 1:
                t = path[-1] - path[-2]
            else:
                t = path[k + 1] - path[k - 1]
            t.normalize()
            x = ref - t * ref.dot(t)
            if x.length < 1e-4:
                x = Vector((0, 1, 0)) - t * t.y
            x.normalize()
            y = t.cross(x)
            r = radii[k]
            rings.append([p + x * (math.cos(a) * r) + y * (math.sin(a) * r * flat)
                          for a in (2 * math.pi * i / segs for i in range(segs))])
        self.add_rings(rings, m, caps, caps)

    def loft_y(self, sections, m, segs=14, caps=True, top_cap=None):
        """Sections horizontales : (y, cx, cz, rx, rz, puissance superellipse)."""
        rings = []
        for (y, cx, cz, rx, rz, pw) in sections:
            ring = []
            for i in range(segs):
                a = 2 * math.pi * i / segs
                c, s = math.cos(a), math.sin(a)
                ex = math.copysign(abs(c) ** (2 / pw), c)
                ez = math.copysign(abs(s) ** (2 / pw), s)
                ring.append(Vector((cx + rx * ex, y, cz + rz * ez)))
            rings.append(ring)
        self.add_rings(rings, m, caps if top_cap is None else top_cap, caps)

    def loft_z(self, sections, m, segs=14, caps=True):
        """Sections verticales le long de z : (z, cx, cy, rx, ry, puissance, bas_plat)."""
        rings = []
        for (z, cx, cy, rx, ry, pw, flat_bottom) in sections:
            ring = []
            for i in range(segs):
                a = 2 * math.pi * i / segs
                c, s = math.cos(a), math.sin(a)
                ex = math.copysign(abs(c) ** (2 / pw), c)
                ey = math.copysign(abs(s) ** (2 / pw), s)
                yy = cy + ry * ey
                if flat_bottom is not None:
                    yy = max(yy, flat_bottom)
                ring.append(Vector((cx + rx * ex, yy, z)))
            rings.append(ring)
        self.add_rings(rings, m, caps, caps)

    def box(self, center, size, m, rot_x=0.0):
        cx, cy, cz = center
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        ca, sa = math.cos(rot_x), math.sin(rot_x)
        pts = []
        for (x, y, z) in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)):
            px, py, pz = x * hx, y * hy, z * hz
            py, pz = py * ca - pz * sa, py * sa + pz * ca
            pts.append(Vector((cx + px, cy + py, cz + pz)))
        base = len(self.verts)
        self.verts.extend(pts)
        mi = self.mat(m)
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (0, 4, 7, 3)):
            self.faces.append(tuple(base + i for i in f))
            self.mats.append(mi)

    def build(self, name, mirror=False, smooth_angle=50):
        verts = [G(-v.x if mirror else v.x, v.y, v.z) for v in self.verts]
        faces = [tuple(reversed(f)) if mirror else f for f in self.faces]
        me = bpy.data.meshes.new(name)
        me.from_pydata(verts, [], faces)
        me.update()
        for m in self.materials:
            me.materials.append(m)
        for f, mi in zip(me.polygons, self.mats):
            f.material_index = mi
            f.use_smooth = True
        me.use_auto_smooth = True
        me.auto_smooth_angle = math.radians(smooth_angle)
        me.validate()
        ob = bpy.data.objects.new(name, me)
        scene.collection.objects.link(ob)
        # normales vers l'extérieur
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        ob.select_set(False)
        return ob


# ---------------------------------------------------------------- jambe (origine à la hanche)

def build_leg(name, side):
    b = Builder()
    # jambe de pantalon : cuisse, genou, mollet, bas qui tombe sur la botte
    b.loft_y([
        (0.06, 0.0, 0.0, 0.088, 0.092, 2.4),
        (-0.12, 0.004 * side, 0.005, 0.083, 0.088, 2.3),
        (-0.33, 0.0, -0.012, 0.071, 0.076, 2.2),     # genou, un peu en avant
        (-0.4, 0.0, -0.004, 0.068, 0.072, 2.2),
        (-0.55, 0.0, 0.008, 0.068, 0.07, 2.2),       # mollet
        (-0.67, 0.0, 0.0, 0.074, 0.078, 2.3),
        (-0.71, 0.0, -0.004, 0.078, 0.082, 2.3),     # le bas s'évase sur la botte
    ], TROUSERS, segs=16)
    # revers
    b.loft_y([(-0.695, 0.0, -0.004, 0.081, 0.085, 2.3), (-0.735, 0.0, -0.004, 0.081, 0.085, 2.3)], SEAM, segs=16)
    # couture latérale
    b.box((0.083 * side, -0.38, 0.0), (0.006, 0.66, 0.012), SEAM)
    # botte : tige, puis le pied qui avance vers -z
    b.loft_y([
        (-0.7, 0.0, 0.0, 0.066, 0.07, 2.4),
        (-0.8, 0.0, -0.004, 0.068, 0.074, 2.4),
    ], BOOT, segs=16)
    b.loft_y([(-0.692, 0.0, 0.0, 0.07, 0.074, 2.4), (-0.712, 0.0, 0.0, 0.07, 0.074, 2.4)], BOOT_DARK, segs=16)  # col rembourré
    b.loft_z([
        (0.085, 0.0, -0.835, 0.062, 0.055, 2.6, -0.885),    # talon
        (0.05, 0.0, -0.82, 0.068, 0.07, 2.6, -0.885),
        (-0.02, 0.0, -0.81, 0.07, 0.075, 2.6, -0.885),
        (-0.09, 0.0, -0.835, 0.069, 0.05, 2.6, -0.885),      # cou-de-pied
        (-0.15, 0.0, -0.85, 0.064, 0.038, 2.6, -0.885),
        (-0.195, 0.0, -0.857, 0.05, 0.03, 2.2, -0.885),      # bout rond
        (-0.215, 0.0, -0.862, 0.028, 0.018, 2.0, -0.885),
    ], BOOT, segs=16)
    # semelle crantée
    b.loft_z([
        (0.095, 0.0, -0.9, 0.066, 0.016, 4.0, None),
        (0.0, 0.0, -0.9, 0.077, 0.016, 4.0, None),
        (-0.15, 0.0, -0.9, 0.074, 0.016, 4.0, None),
        (-0.205, 0.0, -0.9, 0.055, 0.016, 3.0, None),
        (-0.228, 0.0, -0.9, 0.025, 0.014, 2.0, None),
    ], SOLE, segs=12)
    for i in range(5):
        b.box((0.0, -0.917, 0.06 - i * 0.06), (0.11, 0.006, 0.018), SOLE)
    # lacets croisés entre deux rangées d'œillets, sur le cou-de-pied
    slope = math.radians(-32)
    for i in range(4):
        z = -0.03 - i * 0.03
        y = -0.737 - i * 0.019
        for sx in (-1, 1):
            b.box((sx * 0.028, y + 0.001, z), (0.009, 0.006, 0.009), BOOT_DARK, rot_x=slope)
        if i < 3:
            for sx in (-1, 1):             # deux brins en X jusqu'à la rangée suivante
                p0 = Vector((-0.028 * sx, y + 0.004, z))
                p1 = Vector((0.028 * sx, y - 0.019 + 0.004, z - 0.03))
                b.tube([p0, (p0 + p1) / 2, p1], [0.0032] * 3, LACE, ref=Vector((0, 1, 0)), segs=6)
    b.tube([Vector((-0.012, -0.729, -0.03)), Vector((-0.03, -0.722, -0.012)), Vector((-0.02, -0.74, 0.0))], [0.0035] * 3, LACE, segs=6)
    b.tube([Vector((0.012, -0.729, -0.03)), Vector((0.03, -0.722, -0.012)), Vector((0.02, -0.74, 0.0))], [0.0035] * 3, LACE, segs=6)
    # neige sur la pointe
    b.loft_y([(-0.84, 0.008 * side, -0.165, 0.04, 0.035, 2.0), (-0.828, 0.008 * side, -0.165, 0.028, 0.024, 2.0)], SNOW, segs=10)
    return b.build(name, mirror=False)


# ---------------------------------------------------------------- main gantée refermée en prise

FINGERS = [  # x (pouce à +x pour la main droite), longueurs des 3 phalanges, rayon
    (0.031, (0.026, 0.017, 0.014), 0.0098),   # index
    (0.011, (0.029, 0.019, 0.015), 0.0102),   # majeur
    (-0.009, (0.027, 0.018, 0.014), 0.0098),  # annulaire
    (-0.028, (0.021, 0.014, 0.012), 0.0088),  # auriculaire
]


def finger_path(x, lens, start, curl):
    p = Vector((x, 0.0, start))
    path = [p.copy()]
    ang = 0.0
    for ln, c in zip(lens, curl):
        ang += c
        d = Vector((0.0, -math.sin(ang), -math.cos(ang)))   # vers -z, se replie vers la paume (-y)
        for k in (0.5, 1.0):
            path.append(p + d * (ln * k))
        p = path[-1].copy()
    return path


def build_hand(name, mirror):
    b = Builder()
    # paume + dos de la main (bloc arrondi)
    b.loft_z([
        (0.05, 0.0, 0.0, 0.039, 0.019, 2.8, None),
        (0.02, 0.0, 0.001, 0.044, 0.02, 3.0, None),
        (-0.02, 0.0, 0.0, 0.046, 0.019, 3.0, None),
        (-0.045, 0.0, -0.002, 0.044, 0.016, 2.8, None),
        (-0.052, 0.0, -0.003, 0.04, 0.012, 2.4, None),
    ], GLOVE, segs=16)
    # coutures du dos
    for x in (-0.02, 0.0, 0.02):
        b.box((x, 0.0195, -0.012), (0.0025, 0.002, 0.05), GLOVE_SEAM)
    # doigts refermés (prise d'une poignée / d'un objet)
    curl = (math.radians(30), math.radians(55), math.radians(45))
    for (x, lens, r) in FINGERS:
        path = finger_path(x, lens, -0.042, curl)
        radii = [r, r, r * 0.97, r * 0.95, r * 0.9, r * 0.85, r * 0.75]
        b.tube(path, radii, GLOVE, segs=8, flat=0.9)
    # pouce : part du côté de la paume, vers l'avant et vers l'intérieur
    tp = [Vector((0.04, -0.008, 0.012)), Vector((0.05, -0.012, -0.008)), Vector((0.052, -0.016, -0.03)),
          Vector((0.045, -0.02, -0.048)), Vector((0.034, -0.024, -0.06))]
    b.tube(tp, [0.013, 0.0125, 0.0115, 0.0105, 0.009], GLOVE, ref=Vector((0, 1, 0)), segs=8)
    # manchette du gant, évasée
    b.loft_z([
        (0.04, 0.0, 0.0, 0.041, 0.022, 2.2, None),
        (0.075, 0.0, 0.0, 0.046, 0.032, 2.2, None),
        (0.095, 0.0, 0.0, 0.05, 0.036, 2.2, None),
    ], GLOVE, segs=16)
    b.loft_z([(0.094, 0.0, 0.0, 0.051, 0.037, 2.2, None), (0.1, 0.0, 0.0, 0.051, 0.037, 2.2, None)], GLOVE_SEAM, segs=16)
    return b.build(name, mirror=mirror, smooth_angle=60)


# ---------------------------------------------------------------- bas du manteau (origine au sol)

def build_coat():
    b = Builder()
    b.loft_y([
        (1.36, 0.0, 0.015, 0.13, 0.08, 2.2),
        (1.3, 0.0, 0.01, 0.19, 0.12, 2.4),
        (1.15, 0.0, 0.0, 0.205, 0.13, 2.5),
        (0.95, 0.0, 0.0, 0.215, 0.14, 2.6),
        (0.8, 0.0, 0.0, 0.225, 0.15, 2.6),
    ], COAT, segs=20, caps=False, top_cap=True)
    b.loft_y([(0.81, 0.0, 0.0, 0.228, 0.153, 2.6), (0.78, 0.0, 0.0, 0.228, 0.153, 2.6)], COAT_CUFF, segs=20, caps=False)
    b.box((0.0, 1.05, -0.142), (0.012, 0.5, 0.008), COAT_CUFF)               # patte de boutonnage
    for i in range(3):
        b.loft_z([(-0.146, 0.015, 1.22 - i * 0.16, 0.012, 0.012, 2.0, None),
                  (-0.152, 0.015, 1.22 - i * 0.16, 0.01, 0.01, 2.0, None)], SOLE, segs=8)
    for sx in (-1, 1):                                                       # poches à rabat
        b.box((sx * 0.12, 0.98, -0.143), (0.11, 0.035, 0.01), COAT_CUFF)
    return b.build("Coat", smooth_angle=60)


# ---------------------------------------------------------------- manche du manteau (longueur 1, étirée)

def build_sleeve():
    b = Builder()
    secs = []
    for k in range(13):
        z = 0.5 - k / 12.0                    # +0.5 épaule -> -0.5 poignet
        t = k / 12.0
        r = 0.062 - 0.016 * t                 # s'affine vers le poignet
        fold = 0.004 * math.sin(t * math.pi * 5.0)   # plis
        secs.append((z, 0.0, 0.0, r + fold, r * 0.9 + fold, 2.2, None))
    b.loft_z(secs, COAT, segs=14, caps=False)
    b.loft_z([(-0.44, 0.0, 0.0, 0.05, 0.046, 2.2, None), (-0.5, 0.0, 0.0, 0.05, 0.046, 2.2, None)], COAT_CUFF, segs=14)
    return b.build("Sleeve", smooth_angle=70)


objs = [build_leg("Leg_L", -1), build_leg("Leg_R", 1), build_hand("Hand_R", False), build_hand("Hand_L", True), build_sleeve(), build_coat()]
tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
print("TRIANGLES", tris)

for o in scene.objects:
    o.select_set(True)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_apply=True)
print("EXPORTED", OUT)

# ---------------------------------------------------------------- aperçus

if PREVIEW_DIR:
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    # présentation : jambes côte à côte, mains et manche posées à côté
    layout = {"Leg_L": G(-0.11, 0.92, 0), "Leg_R": G(0.11, 0.92, 0), "Hand_R": G(0.45, 0.6, 0), "Hand_L": G(0.3, 0.6, 0),
              "Sleeve": G(0.62, 0.62, 0), "Coat": G(-0.6, 0, 0)}
    for nm, loc in layout.items():
        scene.objects[nm].location = loc
    scene.objects["Sleeve"].scale = (1, 0.5, 1)
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.52, 0.56, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.15
    scene.world = world
    for loc, energy in (((-2, 3, -2), 120), ((2, 2, -3), 60), ((0, 4, 1), 50)):
        ld = bpy.data.lights.new("L", "AREA")
        ld.energy = energy
        ld.size = 2
        lo = bpy.data.objects.new("L", ld)
        scene.collection.objects.link(lo)
        lo.location = G(*loc)
        lo.rotation_mode = "QUATERNION"
        lo.rotation_quaternion = (G(0.2, 0.5, 0) - lo.location).to_track_quat("-Z", "Y")
    cam = bpy.data.objects.new("C", bpy.data.cameras.new("C"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = int(os.environ.get("DRIVER_SAMPLES", "32"))
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    for nm, pos, at, lens in (("ensemble", (0.6, 0.9, -2.2), (0.25, 0.45, 0), 40),
                              ("bottes", (0.35, 0.25, -0.75), (0.0, 0.08, -0.05), 40),
                              ("mains", (0.5, 0.85, -0.45), (0.38, 0.6, 0.0), 45)):
        cam.data.lens = lens
        cam.location = G(*pos)
        cam.rotation_mode = "QUATERNION"
        cam.rotation_quaternion = (G(*at) - cam.location).to_track_quat("-Z", "Y")
        scene.render.filepath = os.path.join(PREVIEW_DIR, "chauffeur_" + nm + ".png")
        bpy.ops.render.render(write_still=True)
        print("RENDERED", scene.render.filepath)
