"""Kit de la ville : pavillons enneigés, garage, lampadaire à crosse, sapins, arbre mort, haie,
clôture, boîte aux lettres, congère, voiture garée, tombes.

    blender -b -P tools/blender/build_city_kit.py -- models/city_kit.glb [dossier_apercus]

Repère : on écrit en coordonnées Godot (x droite, y haut, +z vers la rue), converties par G().
Chaque pièce a son origine au sol ; les maisons à leur façade (centre, z = 0), façade vers +z.
Repères (objets vides enfants, lus par scripts/city.gd) :
  Win*    : vitre d'une fenêtre (quad 1.1 x 1.3 du jeu, échelle éventuelle), face vers son +z local ;
  Porch   : lampe de porche ;  Door : milieu de la porte (allée) ;
  Col*    : boîte de collision (position = centre, échelle = dimensions) ;
  LightPos: source du lampadaire.
Matériaux remplacés par le jeu : Wall (crépi / bardage), Snow (neige), Door, Shutter, LampLens,
PorchLamp, Paint (voitures, boîtes aux lettres).
"""
import math
import os
import random
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else "models/city_kit.glb"
PREVIEW_DIR = argv[1] if len(argv) > 1 else ""

rnd = random.Random(7)


def G(x, y, z):
    return Vector((x, -z, y))


bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def material(name, rgb, rough=0.85, metal=0.0, emit=None):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]
    bsdf.inputs["Base Color"].default_value = (*lin, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if emit:
        bsdf.inputs["Emission Color"].default_value = (*lin, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit
    return m


WALL = material("Wall", (0.62, 0.56, 0.47))
TRIM = material("Trim", (0.84, 0.83, 0.79), 0.7)
ROOF = material("Roof", (0.17, 0.15, 0.15), 0.8)
SNOW = material("Snow", (0.93, 0.95, 0.98), 0.6)
FOUND = material("Foundation", (0.4, 0.4, 0.41), 0.95)
DOOR = material("Door", (0.32, 0.12, 0.08), 0.6)
SHUTTER = material("Shutter", (0.15, 0.22, 0.2), 0.7)
BRICK = material("Brick", (0.42, 0.2, 0.15), 0.95)
METAL = material("Metal", (0.24, 0.25, 0.27), 0.5, 0.4)
ICE = material("Ice", (0.78, 0.88, 0.97), 0.08)
PORCH = material("PorchLamp", (1.0, 0.62, 0.3), 0.5, 0.0, 4.0)
LENS = material("LampLens", (1.0, 0.7, 0.35), 0.5, 0.0, 4.0)
POLE = material("Pole", (0.11, 0.11, 0.12), 0.55, 0.5)
BARK = material("Bark", (0.13, 0.1, 0.08), 0.95)
NEEDLES = material("Needles", (0.12, 0.21, 0.16), 0.9)
HEDGE = material("Hedge", (0.16, 0.24, 0.18), 0.9)
PAINT = material("Paint", (0.35, 0.05, 0.05), 0.35, 0.2)
GLASS = material("CarGlass", (0.03, 0.04, 0.06), 0.12)
TIRE = material("Tire", (0.035, 0.035, 0.04), 0.9)
CARLIGHT = material("CarLight", (0.85, 0.82, 0.7), 0.2)
TAIL = material("TailLight", (0.45, 0.04, 0.03), 0.3)
STONE = material("Stone", (0.38, 0.38, 0.4), 0.95)
GDOOR = material("GarageDoor", (0.66, 0.66, 0.64), 0.6)
DARK = material("DarkGap", (0.06, 0.06, 0.07), 0.9)


class Builder:
    """Accumule sommets et faces (coordonnées Godot), puis crée l'objet Blender."""

    def __init__(self):
        self.verts, self.faces, self.mats, self.materials = [], [], [], []
        self.markers = []          # (nom, position, rotation y, échelle Godot)

    def mat(self, m):
        if m not in self.materials:
            self.materials.append(m)
        return self.materials.index(m)

    def add_rings(self, rings, m, cap_start=True, cap_end=True):
        mi = self.mat(m)
        n = len(rings[0])
        base = len(self.verts)
        for r in rings:
            self.verts.extend(Vector(p) for p in r)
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
            ring = [Vector(p) for p in rings[idx]]
            ctr = sum(ring, Vector()) / n
            ci = len(self.verts)
            self.verts.append(ctr)
            off = base + idx * n
            for i in range(n):
                f = (off + i, off + (i + 1) % n, ci) if idx else (off + (i + 1) % n, off + i, ci)
                self.faces.append(f)
                self.mats.append(mi)

    def fan(self, ring, apex, m, base=True):
        """Cône : un anneau relié à une pointe (fond facultatif : inutile quand il est caché)."""
        mi = self.mat(m)
        base = len(self.verts)
        self.verts.extend(Vector(p) for p in ring)
        ai = len(self.verts)
        self.verts.append(Vector(apex))
        n = len(ring)
        for i in range(n):
            self.faces.append((base + i, base + (i + 1) % n, ai))
            self.mats.append(mi)
        if not base:
            return
        # fond
        ci = len(self.verts)
        self.verts.append(sum((Vector(p) for p in ring), Vector()) / n)
        for i in range(n):
            self.faces.append((base + (i + 1) % n, base + i, ci))
            self.mats.append(mi)

    def tube(self, path, radii, m, ref=Vector((1, 0, 0)), segs=8, caps=True):
        rings = []
        for k, p in enumerate(path):
            if k == 0:
                t = path[1] - path[0]
            elif k == len(path) - 1:
                t = path[-1] - path[-2]
            else:
                t = path[k + 1] - path[k - 1]
            t = t.normalized()
            x = ref - t * ref.dot(t)
            if x.length < 1e-4:
                x = Vector((0, 1, 0)) - t * t.y
            x.normalize()
            y = t.cross(x)
            r = radii[k]
            rings.append([p + x * (math.cos(a) * r) + y * (math.sin(a) * r)
                          for a in (2 * math.pi * i / segs for i in range(segs))])
        self.add_rings(rings, m, caps, caps)

    def loft_z(self, sections, m, segs=12, caps=True):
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

    def prism_x(self, x0, x1, profile, m):
        """Extrusion le long de x d'un polygone convexe (y, z)."""
        self.add_rings([[Vector((x0, y, z)) for (y, z) in profile], [Vector((x1, y, z)) for (y, z) in profile]], m)

    def prism_z(self, z0, z1, profile, m):
        """Extrusion le long de z d'un polygone convexe (x, y)."""
        self.add_rings([[Vector((x, y, z0)) for (x, y) in profile], [Vector((x, y, z1)) for (x, y) in profile]], m)

    def box(self, center, size, m, rot_x=0.0, rot_y=0.0):
        cx, cy, cz = center
        hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
        ca, sa = math.cos(rot_x), math.sin(rot_x)
        cb, sb = math.cos(rot_y), math.sin(rot_y)
        pts = []
        for (x, y, z) in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)):
            px, py, pz = x * hx, y * hy, z * hz
            py, pz = py * ca - pz * sa, py * sa + pz * ca
            px, pz = px * cb + pz * sb, -px * sb + pz * cb
            pts.append(Vector((cx + px, cy + py, cz + pz)))
        base = len(self.verts)
        self.verts.extend(pts)
        mi = self.mat(m)
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (0, 4, 7, 3)):
            self.faces.append(tuple(base + i for i in f))
            self.mats.append(mi)

    def marker(self, name, pos, rot_y=0.0, scale=(1, 1, 1)):
        if FAR:
            return
        self.markers.append((name, Vector(pos), rot_y, scale))

    def transform_since(self, start, fn):
        for i in range(start, len(self.verts)):
            self.verts[i] = fn(self.verts[i])

    def build(self, name, mirror=False, smooth_angle=35):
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
        # couleur de chaque matériau aussi en couleur de sommet : le jeu dessine toutes les petites
        # pièces avec un seul matériau (bien moins d'appels de dessin une fois la ville fusionnée)
        col = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        for poly in me.polygons:
            c = self.materials[poly.material_index].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value
            for li in poly.loop_indices:
                col.data[li].color = (c[0], c[1], c[2], 1.0)
        me.use_auto_smooth = True
        me.auto_smooth_angle = math.radians(smooth_angle)
        me.validate()
        ob = bpy.data.objects.new(name, me)
        scene.collection.objects.link(ob)
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        ob.select_set(False)
        for (mname, pos, rot_y, sc) in self.markers:
            e = bpy.data.objects.new(mname, None)
            e.empty_display_size = 0.3
            scene.collection.objects.link(e)
            e.parent = ob
            x = -pos.x if mirror else pos.x
            e.location = G(x, pos.y, pos.z)
            e.rotation_mode = "XYZ"
            e.rotation_euler = (0, 0, -rot_y if mirror else rot_y)
            e.scale = (sc[0], sc[2], sc[1])
        return ob


# ---------------------------------------------------------------- éléments de façade

WIN_W, WIN_H = 1.1, 1.3
FAR = False          # version lointaine des maisons (LOD) : volumes, toit et neige seulement


def window(b, x, y, z, facing=0.0, shutters=True, scale=1.0):
    """Fenêtre sur un mur : encadrement, appui enneigé, croisillons, volets. facing = rotation y
    (0 : façade +z ; +pi/2 : mur +x ; -pi/2 : mur -x)."""
    if FAR:
        return
    ww, wh = WIN_W * scale, WIN_H * scale
    cb, sb = math.cos(facing), math.sin(facing)

    def P(lx, ly, lz):          # repère local de la fenêtre -> repère maison
        return (x + lx * cb + lz * sb, y + ly, z - lx * sb + lz * cb)

    def bx(lc, size, m):
        b.box(P(*lc), size, m, rot_y=facing)

    fw = 0.09
    bx((0, wh / 2 + fw / 2, 0.04), (ww + 2 * fw + 0.04, fw, 0.1), TRIM)              # linteau
    bx((-(ww + fw) / 2, 0, 0.04), (fw, wh, 0.1), TRIM)
    bx(((ww + fw) / 2, 0, 0.04), (fw, wh, 0.1), TRIM)
    bx((0, -wh / 2 - 0.04, 0.08), (ww + 0.34, 0.08, 0.2), TRIM)                      # appui
    bx((0, -wh / 2 + 0.02, 0.09), (ww + 0.26, 0.05, 0.17), SNOW)                     # neige sur l'appui
    bx((0, 0.0, 0.05), (ww, 0.05, 0.035), TRIM)                                      # croisillons
    bx((0, 0.0, 0.05), (0.05, wh, 0.035), TRIM)
    if shutters:
        sw = 0.42 * scale
        for s in (-1, 1):
            bx((s * (ww / 2 + fw + 0.03 + sw / 2), 0, 0.035), (sw, wh + 0.1, 0.05), SHUTTER)
    b.marker("Win", P(0, 0, 0.03), facing, (scale, scale, 1))


def door(b, x, porch_lamp=True):
    if FAR:
        return
    b.box((x, 1.47, 0.03), (1.0, 2.14, 0.06), DOOR)                       # porte (seuil à 0.4)
    b.box((x, 1.9, 0.07), (0.5, 0.4, 0.03), GLASS)                        # petit vitrage
    b.box((x + 0.36, 1.35, 0.09), (0.06, 0.06, 0.08), METAL)              # poignée
    for s in (-1, 1):
        b.box((x + s * 0.57, 1.52, 0.05), (0.14, 2.3, 0.1), TRIM)
    b.box((x, 2.62, 0.06), (1.42, 0.14, 0.12), TRIM)
    # marches enneigées
    b.box((x, 0.27, 0.45), (1.6, 0.26, 0.9), FOUND)
    b.box((x, 0.12, 0.95), (1.6, 0.24, 0.5), FOUND)
    b.box((x, 0.415, 0.42), (1.5, 0.05, 0.8), SNOW)
    b.box((x, 0.255, 1.0), (1.5, 0.05, 0.36), SNOW)
    b.marker("Door", (x, 0, 0.5))
    if porch_lamp:
        lx = x + 0.95
        b.box((lx, 2.3, 0.06), (0.16, 0.26, 0.1), POLE)
        b.box((lx, 2.25, 0.15), (0.2, 0.3, 0.16), PORCH)
        b.box((lx, 2.43, 0.15), (0.26, 0.06, 0.22), POLE)
        b.marker("Porch", (lx, 2.2, 0.6))


def icicles(b, x0, x1, y, z, count):
    if FAR:
        return
    for _ in range(count):
        x = rnd.uniform(x0, x1)
        ln = rnd.uniform(0.12, 0.55)
        r = rnd.uniform(0.025, 0.05)
        ring = [(x + r * math.cos(a), y, z + r * math.sin(a)) for a in (i * 2 * math.pi / 3 for i in range(3))]
        b.fan(ring, (x, y - ln, z), ICE, base=False)


# ---------------------------------------------------------------- pavillon (toit à deux pans)

def gable_shell(b, L, S, H, rh, ox=0.38, oz=0.42, chimney=None, icicle_count=10):
    """Murs, toit et neige dans un repère où le faîtage suit x (de -L/2 à L/2), la façade à z = 0,
    l'arrière à z = -S. H : haut des murs, rh : hauteur du toit."""
    zr = -S / 2
    a = math.atan2(rh, S / 2)
    ta = math.tan(a)
    # soubassement et murs (pignons compris)
    b.box((0, 0.21, zr), (L + 0.12, 0.42, S + 0.12), FOUND)
    b.prism_x(-L / 2, L / 2, [(0.38, 0), (H, 0), (H + rh, zr), (H, -S), (0.38, -S)], WALL)
    for sx in ((-1, 1) if not FAR else ()):
        for zz in (0.0, -S):
            b.box((sx * (L / 2 - 0.02), (0.4 + H) / 2, zz + (0.02 if zz == 0 else -0.02)), (0.16, H - 0.4, 0.16), TRIM)
    for zz, s in (((0.03, 1), (-S - 0.03, -1)) if not FAR else ()):
        b.box((0, H - 0.12, zz), (L + 0.04, 0.24, 0.06), TRIM)
    # pans du toit (dessous dans le plan des murs), neige par-dessus
    t = 0.14 / math.cos(a)
    sn = 0.22 / math.cos(a)
    xr = L / 2 + ox
    for s in (1, -1):                                   # s = 1 : pan avant
        ze = oz if s == 1 else -S - oz                  # bord d'égout
        ye = H - oz * ta
        def yz(z_from_ridge):                           # dessous du pan
            return H + rh - abs(z_from_ridge) * ta
        b.prism_x(-xr, xr, [(ye, ze), (H + rh, zr), (H + rh + t, zr), (ye + t, ze)], ROOF)
        ze2 = ze - s * 0.04
        ye2 = H + rh - abs(ze2 - zr) * ta + t
        b.prism_x(-xr + 0.04, xr - 0.04, [(ye2 - 0.01, ze2), (H + rh + t - 0.01, zr), (H + rh + t + sn, zr), (ye2 + sn, ze2)], SNOW)
        # bourrelet de neige au bord, gouttière, stalactites
        b.tube([Vector((-xr + 0.06, ye2 + sn * 0.55, ze2)), Vector((xr - 0.06, ye2 + sn * 0.55, ze2))],
               [0.13, 0.13], SNOW, ref=Vector((0, 1, 0)), segs=6)
        if not FAR:
            b.box((0, ye - 0.06, ze + s * 0.05), (2 * xr, 0.12, 0.12), METAL)
        icicles(b, -xr + 0.2, xr - 0.2, ye - 0.1, ze + s * 0.05, icicle_count)
        # planches de rive le long des pignons
        for sx in ((-1, 1) if not FAR else ()):
            xb = sx * (xr + 0.02)
            b.prism_x(xb - 0.04, xb + 0.04, [(ye - 0.16, ze), (H + rh - 0.16, zr), (H + rh + t, zr), (ye + t, ze)], TRIM)
    # faîtage enneigé
    b.tube([Vector((-xr + 0.04, H + rh + t + sn * 0.6, zr)), Vector((xr - 0.04, H + rh + t + sn * 0.6, zr))],
           [0.17, 0.17], SNOW, ref=Vector((0, 1, 0)), segs=6)
    if chimney:
        cx, cz = chimney
        top = H + rh + 0.9
        base_y = H + rh - abs(cz - zr) * ta - 0.2
        b.box((cx, (top + base_y) / 2, cz), (0.7, top - base_y, 0.7), BRICK)
        b.box((cx, top + 0.06, cz), (0.84, 0.12, 0.84), FOUND)
        b.box((cx, top + 0.2, cz), (0.74, 0.16, 0.74), SNOW)
        b.box((cx, top + 0.15, cz), (0.4, 0.1, 0.4), DARK)
    return ta, t, sn


def downspouts(b, L, H):
    if FAR:
        return
    for sx in (-1, 1):
        b.box((sx * (L / 2 + 0.12), (H + 0.1) / 2, 0.22), (0.09, H - 0.1, 0.09), METAL)


def roof_top_y(H, rh, S, z, t, sn):
    """Dessus de la neige du pan avant à la profondeur z (toit dont le faîtage suit x)."""
    return H + rh - abs(z + S / 2) * (rh / (S / 2)) + t + sn


def house_a(name, mirror=False):
    """Plain-pied, toit à deux pans parallèle à la rue, volets."""
    b = Builder()
    L, S, H, rh = 8.8, 7.0, 3.2, 2.4
    gable_shell(b, L, S, H, rh, chimney=(2.4, -4.6))
    downspouts(b, L, H)
    door(b, -0.8)
    window(b, -3.1, 1.9, 0.0)
    for x in (1.35, 2.85):                       # fenêtre double, sans volets
        window(b, x, 1.9, 0.0, shutters=False)
    for sx in (-1, 1):
        window(b, sx * L / 2, 1.9, -S / 2, sx * math.pi / 2, shutters=False)
    b.marker("Col", (0, H / 2, -S / 2), 0, (L, H, S))
    return b.build(name, mirror)


def house_b(name, mirror=False):
    """Deux niveaux, auvent sur poteaux devant la porte, cheminée."""
    b = Builder()
    L, S, H, rh = 8.6, 7.6, 6.0, 2.6
    gable_shell(b, L, S, H, rh, chimney=(-2.6, -5.6), icicle_count=12)
    downspouts(b, L, H)
    door(b, 0.0, porch_lamp=True)
    for x in (-2.6, 2.6):
        window(b, x, 1.9, 0.0)
    for x in (-2.6, 0.0, 2.6):
        window(b, x, 4.7, 0.0, shutters=(x != 0.0))
    for sx in (-1, 1):
        for y in (1.9, 4.7):
            window(b, sx * L / 2, y, -S / 2, sx * math.pi / 2, shutters=False)
    # auvent : petit toit en appentis sur deux poteaux
    pa = math.atan2(0.45, 1.9)
    b.box((0, 3.1, 0.95), (3.0, 0.12, 2.1), ROOF, rot_x=pa)
    b.box((0, 3.25, 0.93), (2.9, 0.16, 2.0), SNOW, rot_x=pa)
    b.tube([Vector((-1.45, 3.0, 2.0)), Vector((1.45, 3.0, 2.0))], [0.1, 0.1], SNOW, ref=Vector((0, 1, 0)), segs=6)
    for sx in (-1, 1):
        b.box((sx * 1.3, 1.55, 1.75), (0.14, 2.5, 0.14), TRIM)     # (même au loin : le toit ne flotte pas)
    icicles(b, -1.4, 1.4, 2.82, 2.02, 6)
    b.marker("Col", (0, H / 2, -S / 2), 0, (L, H, S))
    return b.build(name, mirror)


def house_c(name, mirror=False):
    """Un niveau et demi : toit raide avec deux lucarnes."""
    b = Builder()
    L, S, H, rh = 8.0, 7.4, 3.2, 3.6
    ta, t, sn = gable_shell(b, L, S, H, rh, chimney=(0.0, -3.7), icicle_count=9)
    downspouts(b, L, H)
    door(b, 0.0)
    for x in (-2.5, 2.5):
        window(b, x, 1.9, 0.0)
    for sx in (-1, 1):
        window(b, sx * L / 2, 1.9, -S / 2, sx * math.pi / 2, shutters=False)
        window(b, sx * L / 2, 4.5, -S / 2, sx * math.pi / 2, shutters=False, scale=0.8)
    # lucarnes
    for dx in (-2.0, 2.0):
        zf = -1.0
        yb = roof_top_y(H, rh, S, zf, t, sn) - 0.35
        top = yb + 1.55
        b.prism_z(zf, -2.9, [(dx - 0.8, yb), (dx + 0.8, yb), (dx + 0.8, top), (dx - 0.8, top)], WALL)
        b.prism_z(zf + 0.25, -3.0, [(dx - 1.0, top - 0.12), (dx + 1.0, top - 0.12), (dx + 1.0, top), (dx, top + 0.75), (dx - 1.0, top)], ROOF)
        b.prism_z(zf + 0.2, -3.0, [(dx - 0.94, top + 0.03), (dx + 0.94, top + 0.03), (dx, top + 0.9)], SNOW)
        window(b, dx, yb + 0.72, zf, shutters=False, scale=0.75)
    b.marker("Col", (0, H / 2, -S / 2), 0, (L, H, S))
    return b.build(name, mirror)


def house_d(name, mirror=False):
    """Deux niveaux, pignon sur rue, lucarne de grenier dans le pignon."""
    b = Builder()
    W, D, H, rh = 7.4, 9.0, 6.0, 3.0              # W : largeur sur rue, D : profondeur
    start = len(b.verts)
    gable_shell(b, D, W, H, rh, chimney=None, icicle_count=12)
    # le faîtage suivait x : on le fait suivre z (pignon sur la rue)
    b.transform_since(start, lambda v: Vector((v.z + W / 2, v.y, -v.x - D / 2)))
    b.box((W / 2 - 1.2, (H + rh + 1.0 + 3.0) / 2, -6.5), (0.7, H + rh + 1.0 - 3.0, 0.7), BRICK)
    b.box((W / 2 - 1.2, H + rh + 1.06, -6.5), (0.84, 0.12, 0.84), FOUND)
    b.box((W / 2 - 1.2, H + rh + 1.2, -6.5), (0.74, 0.16, 0.74), SNOW)
    for sx in (-1, 1):
        b.box((sx * (W / 2 + 0.12), (H + 0.1) / 2, 0.22), (0.09, H - 0.1, 0.09), METAL)
    door(b, -1.9)
    window(b, 1.6, 1.9, 0.0)
    for x in (-1.6, 1.6):
        window(b, x, 4.7, 0.0)
    window(b, 0.0, H + 1.0, 0.0, shutters=False, scale=0.7)
    for sx in (-1, 1):
        for z in (-2.4, -6.6):
            for y in (1.9, 4.7):
                window(b, sx * W / 2, y, z, sx * math.pi / 2, shutters=False)
    b.marker("Col", (0, H / 2, -D / 2), 0, (W, H, D))
    return b.build(name, mirror)


def garage(name):
    b = Builder()
    W, D, H = 3.6, 6.0, 2.8
    b.box((0, 0.15, -D / 2), (W + 0.1, 0.3, D + 0.1), FOUND)
    b.box((0, H / 2, -D / 2), (W, H, D), WALL)
    for sx in (-1, 1):
        b.box((sx * (W / 2 - 0.02), H / 2, 0.02), (0.14, H, 0.14), TRIM)
    # toit presque plat, bien chargé de neige
    b.box((0, H + 0.08, -D / 2), (W + 0.4, 0.16, D + 0.5), ROOF, rot_x=0.04)
    b.box((0, H + 0.3, -D / 2), (W + 0.3, 0.32, D + 0.36), SNOW, rot_x=0.04)
    b.tube([Vector((-W / 2 - 0.12, H + 0.28, 0.22)), Vector((W / 2 + 0.12, H + 0.28, 0.22))], [0.15, 0.15], SNOW,
           ref=Vector((0, 1, 0)), segs=6)
    icicles(b, -W / 2, W / 2, H - 0.02, 0.24, 6)
    # porte sectionnelle
    b.box((0, 1.1, 0.03), (2.8, 2.2, 0.06), GDOOR)
    for k in range(1, 4):
        b.box((0, k * 0.55, 0.065), (2.8, 0.035, 0.02), DARK)
    b.box((0, 2.28, 0.06), (3.04, 0.16, 0.12), TRIM)
    for sx in (-1, 1):
        b.box((sx * 1.47, 1.1, 0.06), (0.14, 2.2, 0.12), TRIM)
    b.box((0, 2.55, 0.12), (0.24, 0.16, 0.14), PORCH)
    b.marker("Col", (0, H / 2, -D / 2), 0, (W, H, D))
    return b.build(name)


# ---------------------------------------------------------------- rue

def streetlamp():
    """Lampadaire à crosse : mât au bord du trottoir, tête au-dessus de la chaussée (+z)."""
    b = Builder()
    b.tube([Vector((0, 0, 0)), Vector((0, 0.5, 0))], [0.2, 0.17], POLE, segs=10)
    b.tube([Vector((0, 0.5, 0)), Vector((0, 4.0, 0)), Vector((0, 6.6, 0))], [0.11, 0.09, 0.075], POLE, segs=8)
    arc = []
    for k in range(9):
        u = k / 8
        ang = u * math.pi / 2
        arc.append(Vector((0, 6.6 + math.sin(ang) * 0.75, 0.75 - math.cos(ang) * 0.75)))
    arc.append(Vector((0, 7.35, 2.9)))
    b.tube(arc, [0.075] * 9 + [0.06], POLE, ref=Vector((1, 0, 0)), segs=8)
    # tête « cobra » et vasque
    b.loft_z([(2.65, 0, 7.33, 0.12, 0.08, 3, None), (2.95, 0, 7.32, 0.26, 0.13, 3, None),
              (3.55, 0, 7.3, 0.28, 0.13, 3, None), (3.85, 0, 7.28, 0.18, 0.09, 3, None)], POLE, segs=10)
    b.box((0, 7.19, 3.25), (0.4, 0.04, 0.72), LENS)
    b.loft_z([(2.95, 0, 7.42, 0.22, 0.07, 3, 7.4), (3.55, 0, 7.4, 0.24, 0.08, 3, 7.38), (3.8, 0, 7.36, 0.14, 0.05, 3, 7.34)], SNOW, segs=10)
    b.box((0, 0.62, 0.0), (0.28, 0.12, 0.28), SNOW)
    b.marker("LightPos", (0, 7.12, 3.25))
    b.marker("Col", (0, 3.5, 0), 0, (0.24, 7.0, 0.24))
    return b.build("StreetLamp", smooth_angle=50)


def pine(name, tiers, seed):
    r = random.Random(seed)
    b = Builder()
    h = 5.0
    b.tube([Vector((0, 0, 0)), Vector((0, 1.2, 0))], [0.16, 0.13], BARK, segs=6)
    y0 = 0.7
    for k in range(tiers):
        u = k / tiers
        rad = 1.75 * (1 - u * 0.78)
        th = h * (0.4 - u * 0.12)
        n = 9
        ring = []
        sring = []
        for i in range(n * 2):
            ang = math.pi * i / n + k * 0.4
            rr = rad * (1.0 if i % 2 == 0 else 0.72) * r.uniform(0.9, 1.08)
            droop = -0.22 * th * (1.0 if i % 2 == 0 else 0.3)
            ring.append((rr * math.cos(ang), y0 + droop, rr * math.sin(ang)))
            sr = rr * 0.6
            sring.append((sr * math.cos(ang), y0 + th * 0.4 + droop * 0.5 + 0.06, sr * math.sin(ang)))
        b.fan(ring, (0, y0 + th, 0), NEEDLES)
        b.fan(sring, (0, y0 + th + 0.05, 0), SNOW, base=False)
        y0 += th * 0.62
    b.marker("Col", (0, 1.0, 0), 0, (0.4, 2.0, 0.4))
    return b.build(name, smooth_angle=20)


def dead_tree():
    r = random.Random(3)
    b = Builder()

    def branch(p, d, length, rad, depth):
        q = p + d * length
        mid = p + d * (length * 0.5) + Vector((r.uniform(-0.15, 0.15), 0, r.uniform(-0.15, 0.15)))
        b.tube([p, mid, q], [rad, rad * 0.8, rad * 0.45], BARK, segs=5)
        if depth == 0:
            return
        for _ in range(2 if depth > 1 else 3):
            nd = (d + Vector((r.uniform(-0.9, 0.9), r.uniform(-0.1, 0.5), r.uniform(-0.9, 0.9)))).normalized()
            branch(q, nd, length * 0.62, rad * 0.5, depth - 1)

    branch(Vector((0, 0, 0)), Vector((0.05, 1, 0)), 3.2, 0.2, 3)
    b.marker("Col", (0, 1.5, 0), 0, (0.4, 3.0, 0.4))
    return b.build("DeadTree", smooth_angle=60)


def hedge():
    """Haie de 4 m le long de x (origine au centre, au sol), coiffée de neige ; étirée par le jeu."""
    b = Builder()
    secs = []
    for k in range(5):
        x = -2.0 + k * 1.0
        bump = 0.035 * math.sin(k * 1.3)
        secs.append((x, 0, 0.55 + bump * 0.5, 0.36 + bump, 0.55 + bump, 5, 0.0))
    b.loft_z(secs, HEDGE, segs=8)
    snow = [(s[0], 0, s[2] + s[4] - 0.08, s[3] * 0.85, 0.12, 2.5, s[2] + s[4] - 0.12) for s in secs]
    b.loft_z(snow, SNOW, segs=6)
    start = 0
    b.transform_since(start, lambda v: Vector((v.z, v.y, -v.x)))
    return b.build("Hedge", smooth_angle=60)


def fence():
    """Palissade blanche de 4 m le long de x, neige sur la lisse."""
    b = Builder()
    for k in range(17):
        x = -2.0 + k * 0.25
        b.box((x, 0.5, 0), (0.09, 1.0, 0.04), TRIM)
        b.fan([(x - 0.045, 1.0, -0.02), (x + 0.045, 1.0, -0.02), (x + 0.045, 1.0, 0.02), (x - 0.045, 1.0, 0.02)],
              (x, 1.09, 0), TRIM)
    for y in (0.3, 0.78):
        b.box((0, y, -0.04), (4.0, 0.09, 0.05), TRIM)
        b.box((0, y + 0.07, -0.04), (4.0, 0.05, 0.07), SNOW)
    return b.build("Fence")


def mailbox():
    b = Builder()
    b.box((0, 0.5, 0), (0.09, 1.0, 0.09), POLE)
    b.loft_z([(-0.24, 0, 1.08, 0.13, 0.14, 2.5, 0.98), (0.24, 0, 1.08, 0.13, 0.14, 2.5, 0.98)], PAINT, segs=10)
    b.loft_z([(-0.22, 0, 1.12, 0.11, 0.13, 2.5, 1.18), (0.22, 0, 1.12, 0.11, 0.13, 2.5, 1.18)], SNOW, segs=10)
    b.box((0.15, 1.17, -0.1), (0.02, 0.18, 0.05), TAIL)
    return b.build("Mailbox")


def snowbank():
    """Congère de 6 m le long de x (repoussée par le chasse-neige), étirée par le jeu."""
    b = Builder()
    r = random.Random(11)
    secs = []
    for k in range(7):
        z = -3.0 + k * 1.0
        hgt = 0.38 + r.uniform(-0.1, 0.12)
        end = 1.0 if 0 < k < 6 else 0.4
        secs.append((z, r.uniform(-0.05, 0.05), -0.05, 0.6 * end + 0.05, hgt * end + 0.05, 2.2, 0.0))
    b.loft_z(secs, SNOW, segs=8)
    b.transform_since(0, lambda v: Vector((v.z, v.y, -v.x)))
    return b.build("Snowbank", smooth_angle=70)


def parked_car():
    """Berline garée sous la neige, longueur le long de z."""
    b = Builder()
    body = [(-2.25, 0, 0.66, 0.84, 0.22, 4, None), (-2.1, 0, 0.66, 0.88, 0.3, 4, 0.34), (-1.2, 0, 0.68, 0.9, 0.32, 4, 0.34),
            (1.2, 0, 0.68, 0.9, 0.32, 4, 0.34), (2.1, 0, 0.64, 0.88, 0.3, 4, 0.34), (2.25, 0, 0.62, 0.82, 0.2, 4, None)]
    b.loft_z(body, PAINT, segs=12)
    b.loft_z([(-1.05, 0, 1.05, 0.8, 0.12, 3, 0.96), (-0.55, 0, 1.3, 0.74, 0.32, 3, 0.96), (0.55, 0, 1.3, 0.74, 0.32, 3, 0.96),
              (1.3, 0, 1.05, 0.8, 0.12, 3, 0.96)], GLASS, segs=10)
    b.loft_z([(-0.6, 0, 1.6, 0.66, 0.05, 3, None), (0.6, 0, 1.6, 0.66, 0.05, 3, None)], PAINT, segs=10)
    # neige : toit, capot, coffre
    b.loft_z([(-0.62, 0, 1.68, 0.64, 0.1, 2.5, 1.64), (0.62, 0, 1.7, 0.64, 0.12, 2.5, 1.64)], SNOW, segs=10)
    b.loft_z([(-2.15, 0, 0.98, 0.78, 0.06, 2.5, 0.95), (-1.15, 0, 1.0, 0.82, 0.08, 2.5, 0.96)], SNOW, segs=10)
    b.loft_z([(1.35, 0, 0.98, 0.8, 0.07, 2.5, 0.95), (2.1, 0, 0.94, 0.76, 0.05, 2.5, 0.92)], SNOW, segs=10)
    for sx in (-1, 1):
        for sz in (-1.38, 1.38):
            b.tube([Vector((sx * 0.72, 0.33, sz)), Vector((sx * 0.92, 0.33, sz))], [0.33, 0.33], TIRE, segs=10)
        b.box((sx * 0.6, 0.72, -2.27), (0.34, 0.14, 0.04), CARLIGHT)
        b.box((sx * 0.62, 0.74, 2.24), (0.3, 0.12, 0.04), TAIL)
    b.marker("Col", (0, 0.8, 0), 0, (1.8, 1.2, 4.5))
    return b.build("ParkedCar", smooth_angle=40)


def tombs():
    b = Builder()
    b.loft_z([(-0.1, 0, 0.5, 0.42, 0.62, 2.0, 0.0), (0.1, 0, 0.5, 0.42, 0.62, 2.0, 0.0)], STONE, segs=12)
    b.loft_z([(-0.13, 0, 1.06, 0.2, 0.06, 2.0, 1.04), (0.13, 0, 1.06, 0.2, 0.06, 2.0, 1.04)], SNOW, segs=8)
    b.box((0, 0.08, 0.45), (0.9, 0.16, 1.6), STONE)
    b.box((0, 0.17, 0.45), (0.86, 0.04, 1.56), SNOW)
    b.build("TombA")
    c = Builder()
    c.box((0, 0.25, 0), (0.6, 0.5, 0.3), STONE)
    c.box((0, 1.0, 0), (0.14, 1.2, 0.14), STONE)
    c.box((0, 1.3, 0), (0.62, 0.14, 0.14), STONE)
    c.box((0, 1.39, 0), (0.6, 0.05, 0.16), SNOW)
    c.box((0, 1.62, 0), (0.12, 0.04, 0.16), SNOW)
    c.box((0, 0.52, 0), (0.58, 0.05, 0.32), SNOW)
    c.build("TombB")


objs = [house_a("HouseA"), house_a("HouseA_m", True), house_b("HouseB"), house_b("HouseB_m", True),
        house_c("HouseC"), house_c("HouseC_m", True), house_d("HouseD"), house_d("HouseD_m", True),
        garage("Garage"), streetlamp(), pine("PineA", 4, 1), pine("PineB", 5, 2), dead_tree(), hedge(), fence(),
        mailbox(), snowbank(), parked_car()]
tombs()
FAR = True
objs += [house_a("HouseA_far"), house_a("HouseA_m_far", True), house_b("HouseB_far"), house_b("HouseB_m_far", True),
         house_c("HouseC_far"), house_c("HouseC_m_far", True), house_d("HouseD_far"), house_d("HouseD_m_far", True)]
for o in scene.objects:
    if o.type == "MESH":
        print("TRIS", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons))

for o in scene.objects:
    o.select_set(True)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=False, export_apply=True, export_yup=True)
print("EXPORTED", OUT)

# ---------------------------------------------------------------- aperçus

if PREVIEW_DIR:
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    layout = {"HouseA": (-16, 0), "HouseB": (-5, 0), "HouseC": (5, 0), "HouseD": (15, 0), "Garage": (21.5, -0.5),
              "StreetLamp": (-10, 3.5), "PineA": (-21, -2), "PineB": (9.5, 1.5), "DeadTree": (24, 2),
              "Hedge": (-2, 2.5), "Fence": (3, 2.5), "Mailbox": (0.5, 2.6), "Snowbank": (-12, 6.5), "ParkedCar": (6, 7),
              "TombA": (19, 4), "TombB": (20.5, 4)}
    for o in list(scene.objects):
        if o.parent is None and o.type == "MESH":
            if o.name in layout:
                x, z = layout[o.name]
                o.location = G(x, 0, z)
                if o.name == "ParkedCar":
                    o.rotation_euler = (0, 0, math.pi / 2)
            else:
                o.hide_render = True
    ground = bpy.data.meshes.new("ground")
    ground.from_pydata([G(-60, 0, -40), G(60, 0, -40), G(60, 0, 40), G(-60, 0, 40)], [], [(0, 1, 2, 3)])
    go = bpy.data.objects.new("ground", ground)
    go.data.materials.append(SNOW)
    scene.collection.objects.link(go)
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.35, 0.4, 0.55, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.35
    scene.world = world
    sun = bpy.data.lights.new("S", "SUN")
    sun.energy = 1.2
    so = bpy.data.objects.new("S", sun)
    scene.collection.objects.link(so)
    so.rotation_euler = (math.radians(50), 0, math.radians(-35))
    cam = bpy.data.objects.new("C", bpy.data.cameras.new("C"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = int(os.environ.get("KIT_SAMPLES", "16"))
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 800
    for nm, pos, at, lens in (("ensemble", (2, 9, 34), (2, 2, 0), 28),
                              ("maisons_a_b", (-10, 3.5, 13), (-10, 3, 0), 30),
                              ("maisons_c_d", (10, 3.5, 13), (10, 3, 0), 30),
                              ("rue", (-6, 1.7, 12), (-2, 1.5, 0), 35)):
        cam.data.lens = lens
        cam.location = G(*pos)
        cam.rotation_mode = "QUATERNION"
        cam.rotation_quaternion = (G(*at) - cam.location).to_track_quat("-Z", "Y")
        scene.render.filepath = os.path.join(PREVIEW_DIR, "kit_" + nm + ".png")
        bpy.ops.render.render(write_still=True)
        print("RENDERED", scene.render.filepath)
