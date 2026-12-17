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
# vitraux (le jeu les remplace par des verres colorés éclairés de l'intérieur)
STAINED = [material("StainedR", (0.6, 0.1, 0.08), 0.3, 0.0, 1.5), material("StainedB", (0.1, 0.2, 0.6), 0.3, 0.0, 1.5),
           material("StainedY", (0.85, 0.6, 0.2), 0.3, 0.0, 1.5), material("StainedG", (0.15, 0.45, 0.25), 0.3, 0.0, 1.5)]
WOOD = material("Wood", (0.3, 0.2, 0.13), 0.85)
SIGN = material("SignBoard", (0.08, 0.12, 0.2), 0.6)
LETTER = material("Letters", (0.9, 0.9, 0.86), 0.5)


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


def door(b, x, porch_lamp=True, z0=0.0):
    if FAR:
        return
    start = len(b.verts)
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
    b.marker("Door", (x, 0, z0 + 0.5))
    if porch_lamp:
        lx = x + 0.95
        b.box((lx, 2.3, 0.06), (0.16, 0.26, 0.1), POLE)
        b.box((lx, 2.25, 0.15), (0.2, 0.3, 0.16), PORCH)
        b.box((lx, 2.43, 0.15), (0.26, 0.06, 0.22), POLE)
        b.marker("Porch", (lx, 2.2, z0 + 0.6))
    if z0:
        b.transform_since(start, lambda v: v + Vector((0, 0, z0)))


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

def gable_shell(b, L, S, H, rh, ox=0.38, oz=0.42, chimney=None, icicle_count=10, wall=None):
    """Murs, toit et neige dans un repère où le faîtage suit x (de -L/2 à L/2), la façade à z = 0,
    l'arrière à z = -S. H : haut des murs, rh : hauteur du toit."""
    zr = -S / 2
    a = math.atan2(rh, S / 2)
    ta = math.tan(a)
    # soubassement et murs (pignons compris)
    b.box((0, 0.21, zr), (L + 0.12, 0.42, S + 0.12), FOUND)
    b.prism_x(-L / 2, L / 2, [(0.38, 0), (H, 0), (H + rh, zr), (H, -S), (0.38, -S)], wall or WALL)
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


# ---------------------------------------------------------------- monuments : église, école, gare


def placed(b, start, x, z, facing=0.0):
    """Tourne (autour de y) puis déplace en (x, z) tout ce qui a été construit depuis start."""
    cb, sb = math.cos(facing), math.sin(facing)
    b.transform_since(start, lambda v: Vector((x + v.x * cb + v.z * sb, v.y, z - v.x * sb + v.z * cb)))


def text_mesh(b, s, center, size, m, depth=0.02):
    """Lettres en relief dans le plan (x, y), lisibles depuis +z."""
    if FAR:
        return
    cu = bpy.data.curves.new("T", "FONT")
    cu.body = s
    cu.size = size
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.extrude = depth
    cu.resolution_u = 3              # lettres légères : peu de segments dans les courbes
    ob = bpy.data.objects.new("T", cu)
    scene.collection.objects.link(ob)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    start = len(b.verts)
    mi = b.mat(m)
    cx, cy, cz = center
    for v in me.vertices:
        b.verts.append(Vector((cx + v.co.x, cy + v.co.y, cz + v.co.z)))
    for p in me.polygons:
        b.faces.append(tuple(start + i for i in p.vertices))
        b.mats.append(mi)
    ev.to_mesh_clear()
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)


def disc(b, center, r, z0, z1, m, n=16):
    cx, cy = center
    b.prism_z(z0, z1, [(cx + r * math.cos(2 * math.pi * i / n), cy + r * math.sin(2 * math.pi * i / n)) for i in range(n)], m)


def clock(b, cx, cy, z, r):
    """Horloge : cadran clair, cerclage, aiguilles (minuit moins dix : l'heure des courses de nuit)."""
    if FAR:
        return
    disc(b, (cx, cy), r + 0.1, z, z + 0.06, METAL)
    disc(b, (cx, cy), r, z + 0.06, z + 0.1, TRIM)
    for i in range(12):
        a = 2 * math.pi * i / 12
        b.box((cx + math.cos(a) * r * 0.82, cy + math.sin(a) * r * 0.82, z + 0.11), (0.06, 0.06, 0.02), DARK)
    for ang, ln, w in ((math.radians(90 - 360 * 11.83 / 12), 0.55, 0.07), (math.radians(90 - 300), 0.8, 0.045)):
        dx, dy = math.cos(ang), math.sin(ang)
        px, py = -dy * w / 2, dx * w / 2
        b.prism_z(z + 0.12, z + 0.14, [(cx + px, cy + py), (cx - px, cy - py),
                                        (cx + dx * r * ln - px, cy + dy * r * ln - py),
                                        (cx + dx * r * ln + px, cy + dy * r * ln + py)], DARK)


def lancet(b, x, yb, z, w, h, facing=0.0, glass=None, sill_snow=True):
    """Fenêtre en arc brisé dans un mur de pierre : encadrement, vitrail en losanges de couleur."""
    start = len(b.verts)
    f = 0.16
    ah = w * 0.8                                          # hauteur de l'arc
    glass = glass or STAINED
    for sx in (-1, 1):
        b.box((sx * (w + f) / 2, yb + h / 2, 0.06), (f, h, 0.16), TRIM)
    b.prism_z(-0.02, 0.14, [(-(w / 2 + f), yb + h), (w / 2 + f, yb + h), (0, yb + h + ah + f * 1.3)], TRIM)
    b.box((0, yb - 0.08, 0.1), (w + 0.44, 0.16, 0.26), TRIM)
    if sill_snow:
        b.box((0, yb + 0.02, 0.12), (w + 0.36, 0.06, 0.22), SNOW)
    if not FAR:
        b.box((0, yb + h / 2, 0.02), (w, h, 0.04), DARK)            # plombs (derrière les verres)
        rows = max(2, int(h / 0.42))
        ph = h / rows
        for r in range(rows):
            for c in range(2):
                m = glass[(r + c * 3) % len(glass)]
                b.box(((c - 0.5) * w / 2, yb + (r + 0.5) * ph, 0.05), (w / 2 - 0.05, ph - 0.05, 0.03), m)
    b.prism_z(0.145, 0.17, [(-w / 2 + 0.04, yb + h + 0.03), (w / 2 - 0.04, yb + h + 0.03), (0, yb + h + ah - 0.06)],
              glass[2 % len(glass)])
    placed(b, start, x, z, facing)


def rose(b, cx, cy, z, r):
    """Rosace : huit pétales de verre autour d'un cœur doré, dans un anneau de pierre."""
    disc(b, (cx, cy), r + 0.22, z - 0.02, z + 0.08, TRIM, 20)
    if FAR:
        return
    disc(b, (cx, cy), r * 0.3, z + 0.08, z + 0.12, STAINED[2], 10)
    for i in range(8):
        a0 = 2 * math.pi * (i + 0.06) / 8
        a1 = 2 * math.pi * (i + 0.94) / 8
        pts = [(cx + math.cos(a) * rr, cy + math.sin(a) * rr) for a, rr in
               ((a0, r * 0.36), (a0, r), (a1, r), (a1, r * 0.36))]
        b.prism_z(z + 0.08, z + 0.11, pts, STAINED[(0, 1, 0, 3)[i % 4]])


def church():
    """Église Sainte-Claire : nef en pierre à toit raide, clocher-porche à flèche, vitraux éclairés."""
    b = Builder()
    W, D, H, rh = 8.0, 13.0, 6.4, 4.8
    start = len(b.verts)
    gable_shell(b, D, W, H, rh, ox=0.5, oz=0.45, icicle_count=16, wall=STONE)
    b.transform_since(start, lambda v: Vector((v.z + W / 2, v.y, -v.x - D / 2)))
    # contreforts et vitraux le long de la nef
    for sx in (-1, 1):
        for z in (-3.0, -6.3, -9.6, -12.6):
            b.box((sx * (W / 2 + 0.3), 2.4, z), (0.6, 4.8, 0.75), STONE)
            b.box((sx * (W / 2 + 0.2), 5.0, z), (0.42, 0.9, 0.75), STONE)
            b.box((sx * (W / 2 + 0.3), 4.86, z), (0.66, 0.12, 0.8), SNOW, rot_x=0.0)
            b.box((sx * (W / 2 + 0.22), 5.5, z), (0.46, 0.1, 0.8), SNOW)
        for z in (-4.65, -7.95, -11.1):
            lancet(b, sx * W / 2, 2.0, z, 1.0, 2.6, sx * math.pi / 2)
    # chevet : un vitrail
    lancet(b, 0.0, 2.2, -D, 1.2, 3.0, math.pi)
    # façade de part et d'autre du clocher
    for sx in (-1, 1):
        lancet(b, sx * 2.95, 2.4, 0.0, 0.62, 2.2, sill_snow=True)
    # clocher-porche
    T, TH, tz = 3.6, 14.0, -0.9
    zf = tz + T / 2                                        # face avant du clocher
    b.box((0, 0.25, tz), (T + 0.3, 0.5, T + 0.3), FOUND)
    b.box((0, TH / 2, tz), (T, TH, T), STONE)
    for y in (6.9, 10.2):                                  # bandeaux
        b.box((0, y, tz), (T + 0.16, 0.22, T + 0.16), TRIM)
        b.box((0, y + 0.14, tz), (T + 0.2, 0.06, T + 0.2), SNOW)
    for sx in (-1, 1):                                     # chaînes d'angle
        for sz in (-1, 1):
            b.box((sx * (T / 2 - 0.05), TH / 2, tz + sz * (T / 2 - 0.05)), (0.2, TH, 0.2), TRIM)
    # porte en arc brisé, marches enneigées
    if not FAR:
        b.box((0, 1.75, zf + 0.03), (1.7, 3.0, 0.06), DOOR)
        b.prism_z(zf + 0.0, zf + 0.06, [(-0.85, 3.25), (0.85, 3.25), (0, 4.35)], DOOR)
        b.box((0, 1.75, zf + 0.07), (0.05, 3.0, 0.03), DARK)
        for sx in (-1, 1):
            b.box((sx * 0.3, 1.6, zf + 0.09), (0.06, 0.06, 0.06), METAL)
            b.box((sx * 1.0, 2.0, zf + 0.08), (0.24, 3.5, 0.16), TRIM)
        b.prism_z(zf - 0.02, zf + 0.12, [(-1.12, 3.6), (1.12, 3.6), (0, 4.95)], TRIM)
        b.prism_z(zf + 0.0, zf + 0.13, [(-0.88, 3.6), (0.88, 3.6), (0, 4.6)], DOOR)
    b.box((0, 0.35, zf + 0.6), (2.6, 0.2, 1.2), FOUND)
    b.box((0, 0.15, zf + 1.4), (2.6, 0.2, 0.6), FOUND)
    b.box((0, 0.47, zf + 0.58), (2.5, 0.05, 1.1), SNOW)
    b.box((0, 0.27, zf + 1.42), (2.5, 0.05, 0.5), SNOW)
    for sx in (-1, 1):                                     # lanternes de part et d'autre de la porte
        b.box((sx * 1.45, 2.6, zf + 0.12), (0.22, 0.36, 0.22), PORCH)
        b.box((sx * 1.45, 2.82, zf + 0.12), (0.32, 0.08, 0.32), POLE)
        b.box((sx * 1.45, 2.32, zf + 0.06), (0.1, 0.2, 0.14), POLE)
        b.marker("Porch", (sx * 1.45, 2.6, zf + 0.6))
    rose(b, 0.0, 5.85, zf, 0.6)
    clock(b, 0.0, 8.55, zf, 0.7)
    # beffroi : deux baies à abat-son sur chaque face
    for k in range(4):
        fa = k * math.pi / 2
        for dx in (-0.6, 0.6):
            start = len(b.verts)
            lancet(b, dx, 10.8, 0.0, 0.5, 1.6, 0.0, glass=[DARK], sill_snow=True)
            if not FAR:
                for j in range(5):
                    b.box((dx, 11.0 + j * 0.3, 0.08), (0.5, 0.05, 0.05), WOOD, rot_x=0.5)
            placed(b, start, 0.0, 0.0, fa)
            # le repère du clocher : centre (0, tz), face à T/2
            cb, sb = math.cos(fa), math.sin(fa)
            b.transform_since(start, lambda v, cb=cb, sb=sb: Vector((v.x + sb * T / 2, v.y, v.z + tz + cb * T / 2)))
    # corniche, pinacles et flèche
    b.box((0, TH + 0.12, tz), (T + 0.4, 0.24, T + 0.4), TRIM)
    b.box((0, TH + 0.28, tz), (T + 0.36, 0.1, T + 0.36), SNOW)
    for sx in (-1, 1):
        for sz in (-1, 1):
            px, pz = sx * (T / 2 - 0.05), tz + sz * (T / 2 - 0.05)
            ring = [(px + 0.26 * math.cos(a), TH + 0.3, pz + 0.26 * math.sin(a)) for a in (i * math.pi / 2 + math.pi / 4 for i in range(4))]
            b.fan(ring, (px, TH + 1.6, pz), STONE)
    n = 8
    ring = [(2.0 * math.cos(2 * math.pi * i / n + math.pi / 8), TH + 0.3, tz + 2.0 * math.sin(2 * math.pi * i / n + math.pi / 8)) for i in range(n)]
    apex_y = TH + 8.5
    b.fan(ring, (0, apex_y, tz), ROOF, base=False)
    # neige accrochée au bas de la flèche
    lo = [(2.06 * math.cos(2 * math.pi * i / n + math.pi / 8), TH + 0.34, tz + 2.06 * math.sin(2 * math.pi * i / n + math.pi / 8)) for i in range(n)]
    hi_k = 0.84
    hi = [(2.06 * hi_k * math.cos(2 * math.pi * i / n + math.pi / 8), TH + 0.34 + 8.2 * (1 - hi_k) + 0.05, tz + 2.06 * hi_k * math.sin(2 * math.pi * i / n + math.pi / 8)) for i in range(n)]
    b.add_rings([lo, hi], SNOW, cap_start=False, cap_end=False)
    # croix
    b.box((0, apex_y + 0.7, tz), (0.1, 1.5, 0.1), METAL)
    b.box((0, apex_y + 1.0, tz), (0.7, 0.1, 0.1), METAL)
    b.marker("Door", (0, 0, zf + 0.6))
    b.marker("Col", (0, H / 2, -D / 2), 0, (W + 1.2, H, D))
    b.marker("Col", (0, TH / 2, tz), 0, (T, TH, T))
    return b.build("Church", smooth_angle=30)


def school():
    """École Jules-Ferry : brique et pierre, avant-corps à fronton et horloge, clocheton, préau vitré."""
    b = Builder()
    L, S, H, rh = 11.6, 8.0, 7.0, 2.6
    gable_shell(b, L, S, H, rh, ox=0.45, oz=0.5, chimney=(-3.8, -5.6), icicle_count=18, wall=BRICK)
    # bandeau entre les étages, soubassement de pierre
    b.box((0, 3.55, 0.03), (L + 0.06, 0.22, 0.12), TRIM)
    b.box((0, 0.21, -S / 2), (L + 0.2, 0.42, S + 0.2), STONE)
    for sx in (-1, 1):
        b.box((sx * (L / 2 + 0.12), (H + 0.1) / 2, 0.22), (0.09, H - 0.1, 0.09), METAL)
        for x in (sx * 3.0, sx * 4.7):                            # fenêtres hautes, sans volets
            for y in (1.95, 5.15):
                window(b, x, y, 0.0, shutters=False, scale=1.15)
        for z in (-2.2, -5.8):
            for y in (1.95, 5.15):
                window(b, sx * L / 2, y, z, sx * math.pi / 2, shutters=False, scale=1.15)
    # avant-corps central en saillie, chaînes de pierre, fronton
    zf = 0.5
    b.box((0, H / 2, zf / 2 - 0.02), (4.0, H, zf + 0.04), BRICK)
    for sx in (-1, 1):
        b.box((sx * 2.02, H / 2, zf / 2), (0.24, H, zf + 0.1), TRIM)
    b.box((0, 3.55, zf + 0.03), (4.1, 0.22, 0.12), TRIM)
    b.box((0, H + 0.05, zf / 2), (4.5, 0.2, zf + 0.5), TRIM)
    b.prism_z(-1.2, zf + 0.04, [(-2.25, H + 0.15), (2.25, H + 0.15), (0, H + 1.75)], STONE)
    pa = math.atan2(1.6, 2.25)
    for sx in (-1, 1):
        cx, cy = sx * 1.12, H + 0.95
        b.box((cx, cy + 0.1, zf / 2 - 0.3), (2.85, 0.16, zf + 1.4), TRIM, rot_x=0.0)
        b.transform_since(len(b.verts) - 8, lambda v, sx=sx, cx=cx, cy=cy: Vector(
            (cx + (v.x - cx) * math.cos(-sx * pa) - (v.y - cy) * math.sin(-sx * pa),
             cy + (v.x - cx) * math.sin(-sx * pa) + (v.y - cy) * math.cos(-sx * pa), v.z)))
        b.box((cx, cy + 0.28, zf / 2 - 0.3), (2.8, 0.18, zf + 1.3), SNOW)
        b.transform_since(len(b.verts) - 8, lambda v, sx=sx, cx=cx, cy=cy: Vector(
            (cx + (v.x - cx) * math.cos(-sx * pa) - (v.y - cy) * math.sin(-sx * pa),
             cy + (v.x - cx) * math.sin(-sx * pa) + (v.y - cy) * math.cos(-sx * pa), v.z)))
    clock(b, 0.0, H + 0.72, zf + 0.04, 0.42)
    window(b, 0.0, 5.15, zf, shutters=False, scale=1.15)
    # porte à deux battants sous une marquise
    door(b, 0.0, porch_lamp=False, z0=zf)
    b.box((0, 2.75, zf + 0.06), (2.4, 0.35, 0.1), SIGN)
    text_mesh(b, "ÉCOLE", (0, 2.75, zf + 0.11), 0.3, LETTER)
    text_mesh(b, "ÉCOLE PUBLIQUE  JULES-FERRY", (0, 3.92, zf + 0.06), 0.24, TRIM, depth=0.015)
    b.box((0, 3.3, zf + 0.9), (3.0, 0.1, 1.8), METAL, rot_x=-0.12)
    b.box((0, 3.42, zf + 0.9), (2.9, 0.14, 1.7), SNOW, rot_x=-0.12)
    icicles(b, -1.4, 1.4, 3.1, zf + 1.75, 7)
    for sx in (-1, 1):
        b.tube([Vector((sx * 1.35, 3.3, zf + 0.05)), Vector((sx * 1.35, 2.7, zf + 0.05)), Vector((sx * 1.35, 3.25, zf + 1.6))],
               [0.03, 0.03, 0.03], METAL, segs=5)
        b.box((sx * 1.2, 2.6, zf + 0.15), (0.2, 0.3, 0.16), PORCH)
        b.marker("Porch", (sx * 1.2, 2.6, zf + 0.6))
    # clocheton sur le faîtage
    ry = H + rh + 0.1
    cz = -S / 2
    for sx in (-1, 1):
        for sz in (-1, 1):
            b.box((sx * 0.42, ry + 0.6, cz + sz * 0.42), (0.1, 1.2, 0.1), TRIM)
    b.box((0, ry + 0.1, cz), (1.1, 0.2, 1.1), TRIM)
    b.loft_z([(cz - 0.15, 0, ry + 0.75, 0.22, 0.25, 2.2, None), (cz + 0.15, 0, ry + 0.75, 0.22, 0.25, 2.2, None)], METAL, segs=8)
    ring = [(0.75 * math.cos(a), ry + 1.25, cz + 0.75 * math.sin(a)) for a in (i * math.pi / 2 + math.pi / 4 for i in range(4))]
    b.fan(ring, (0, ry + 2.3, cz), ROOF)
    ring = [(0.6 * math.cos(a), ry + 1.45, cz + 0.6 * math.sin(a)) for a in (i * math.pi / 2 + math.pi / 4 for i in range(4))]
    b.fan(ring, (0, ry + 2.15, cz), SNOW)
    b.box((0, ry + 2.6, cz), (0.05, 0.7, 0.05), METAL)
    # mât de drapeau (sans drapeau la nuit)
    b.tube([Vector((4.9, 0.0, 2.6)), Vector((4.9, 7.5, 2.6))], [0.06, 0.04], METAL, segs=6)
    b.box((4.9, 0.15, 2.6), (0.5, 0.3, 0.5), STONE)
    b.box((4.9, 0.33, 2.6), (0.46, 0.06, 0.46), SNOW)
    b.marker("Col", (0, H / 2, -S / 2), 0, (L, H, S))
    return b.build("School", smooth_angle=30)


def station():
    """Halte du Nord : petit bâtiment de bois, quai enneigé sous une marquise, voie ferrée derrière."""
    b = Builder()
    L, S, H, rh = 7.4, 5.0, 3.5, 2.3
    gable_shell(b, L, S, H, rh, ox=0.5, oz=0.5, chimney=(2.0, -3.4), icicle_count=10)
    downspouts(b, L, H)
    door(b, -1.4, porch_lamp=True)
    window(b, 1.5, 1.9, 0.0)
    window(b, -3.0, 1.9, 0.0, shutters=False)
    for sx in (-1, 1):
        window(b, sx * L / 2, 1.9, -S / 2, sx * math.pi / 2, shutters=False)
    window(b, -1.6, 1.9, -S, math.pi, shutters=False)
    window(b, 1.6, 1.9, -S, math.pi, shutters=False)
    # panneau du nom sur deux poteaux, devant (l'avant-toit cacherait une enseigne sur la façade)
    for sx in (-1, 1):
        b.box((2.6 + sx * 1.25, 1.1, 2.4), (0.1, 2.2, 0.1), POLE)
    b.box((2.6, 2.0, 2.4), (2.9, 0.5, 0.08), SIGN)
    text_mesh(b, "HALTE DU NORD", (2.6, 2.0, 2.45), 0.3, LETTER)
    b.box((2.6, 2.29, 2.4), (2.9, 0.08, 0.14), SNOW)
    # horloge sur le pignon
    start = len(b.verts)
    clock(b, 0.0, 4.25, 0.0, 0.45)
    placed(b, start, L / 2, -S / 2, math.pi / 2)
    # quai de pierre, recouvert de neige, bord peint
    pz0, pz1 = -S, -S - 4.2
    b.box((0, 0.42, (pz0 + pz1) / 2), (12.0, 0.84, pz0 - pz1), STONE)
    b.box((0, 0.88, (pz0 + pz1) / 2 + 0.15), (11.9, 0.08, pz0 - pz1 - 0.3), SNOW)
    b.box((0, 0.85, pz1 + 0.08), (12.0, 0.04, 0.16), TRIM)
    # marquise sur poteaux de fonte, lambrequin en dents de scie
    mz0, mz1, my = -S + 0.1, -S - 3.1, 3.2
    for x in (-4.2, 0.0, 4.2):
        b.tube([Vector((x, 0.88, mz1 + 0.35)), Vector((x, my, mz1 + 0.35))], [0.08, 0.07], POLE, segs=8)
        b.tube([Vector((x, my - 0.6, mz1 + 0.35)), Vector((x, my - 0.05, mz1 + 1.0))], [0.04, 0.04], POLE, segs=5)
    pa = math.atan2(0.35, mz0 - mz1)
    b.box((0, my + 0.15, (mz0 + mz1) / 2), (11.0, 0.1, mz0 - mz1 + 0.3), METAL, rot_x=-pa)
    b.box((0, my + 0.36, (mz0 + mz1) / 2), (10.9, 0.3, mz0 - mz1 + 0.2), SNOW, rot_x=-pa)
    if not FAR:
        nteeth = 22
        for i in range(nteeth):
            x0 = -5.5 + 11.0 * i / nteeth
            x1 = -5.5 + 11.0 * (i + 1) / nteeth
            b.prism_z(mz1 - 0.16, mz1 - 0.12, [(x0, my + 0.05), (x1, my + 0.05), ((x0 + x1) / 2, my - 0.3)], TRIM)
        icicles(b, -5.3, 5.3, my - 0.1, mz1 - 0.14, 14)
    # banc et lampadaires du quai
    b.box((-2.2, 1.35, pz0 - 0.8), (1.8, 0.08, 0.45), WOOD)
    b.box((-2.2, 1.75, pz0 - 0.6), (1.8, 0.4, 0.06), WOOD)
    b.box((-2.2, 1.42, pz0 - 0.8), (1.7, 0.06, 0.4), SNOW)
    for sx in (-1, 1):
        b.box((-2.2 + sx * 0.75, 1.1, pz0 - 0.8), (0.08, 0.45, 0.4), POLE)
        px = sx * 5.4
        b.tube([Vector((px, 0.88, pz1 + 0.6)), Vector((px, 3.6, pz1 + 0.6))], [0.07, 0.05], POLE, segs=6)
        b.box((px, 3.7, pz1 + 0.6), (0.3, 0.4, 0.3), PORCH)
        b.box((px, 3.95, pz1 + 0.6), (0.42, 0.1, 0.42), POLE)
        b.box((px, 4.03, pz1 + 0.6), (0.38, 0.08, 0.38), SNOW)
        b.marker("Porch", (px, 3.5, pz1 + 0.6))
    # panneau de quai
    for sx in (-1, 1):
        b.box((sx * 1.3, 1.9, pz1 + 0.5), (0.08, 2.1, 0.08), POLE)
    b.box((0, 2.75, pz1 + 0.5), (2.9, 0.42, 0.06), SIGN)
    text_mesh(b, "HALTE DU NORD", (0, 2.75, pz1 + 0.54), 0.24, LETTER)
    b.box((0, 3.0, pz1 + 0.5), (2.9, 0.06, 0.1), SNOW)
    # voie : traverses sous la neige, rails qui affleurent
    rz = (pz1 - 1.6, pz1 - 1.6 - 1.435)
    b.box((0, 0.08, (rz[0] + rz[1]) / 2), (12.4, 0.16, 3.2), SNOW)
    if not FAR:
        for i in range(21):
            b.box((-6.0 + i * 0.6, 0.15, (rz[0] + rz[1]) / 2), (0.24, 0.06, 2.4), WOOD)
    for z in rz:
        b.box((0, 0.22, z), (12.4, 0.13, 0.08), METAL)
    b.marker("Col", (0, H / 2, -S / 2), 0, (L, H, S))
    b.marker("Col", (0, 0.42, (pz0 + pz1) / 2), 0, (12.0, 0.84, pz0 - pz1))
    return b.build("Station", smooth_angle=30)


def stone_wall():
    """Muret de pierre chapeauté de neige (4 m le long de x), pour l'église et l'école."""
    b = Builder()
    b.box((0, 0.42, 0), (4.0, 0.84, 0.45), STONE)
    b.box((0, 0.9, 0), (4.0, 0.12, 0.55), TRIM)
    b.box((0, 1.0, 0), (4.0, 0.1, 0.5), SNOW)
    b.tube([Vector((-2.0, 1.02, 0)), Vector((2.0, 1.02, 0))], [0.18, 0.18], SNOW, ref=Vector((0, 1, 0)), segs=6)
    return b.build("StoneWall")


def railing():
    """Grille de fer sur muret (4 m le long de x), pour l'école."""
    b = Builder()
    b.box((0, 0.3, 0), (4.0, 0.6, 0.4), STONE)
    b.box((0, 0.64, 0), (4.0, 0.08, 0.44), SNOW)
    b.box((0, 1.6, 0), (4.0, 0.05, 0.05), METAL)
    b.box((0, 0.75, 0), (4.0, 0.05, 0.05), METAL)
    for i in range(20):
        x = -1.9 + i * 0.2
        b.box((x, 1.2, 0), (0.03, 1.1, 0.03), METAL)
        b.fan([(x - 0.04, 1.75, -0.04), (x + 0.04, 1.75, -0.04), (x + 0.04, 1.75, 0.04), (x - 0.04, 1.75, 0.04)], (x, 1.88, 0), METAL)
    return b.build("Railing")


# ---------------------------------------------------------------- dépôt, clinique, commerces

SHOPLIT = material("ShopLit", (1.0, 0.78, 0.45), 0.3, 0.0, 2.0)          # vitrine éclairée
NEON = {k: material("Neon" + k, c, 0.3, 0.0, 4.0) for k, c in
        (("P", (1.0, 0.25, 0.6)), ("C", (0.3, 0.9, 1.0)), ("R", (1.0, 0.15, 0.1)), ("G", (0.2, 1.0, 0.4)),
         ("Y", (1.0, 0.8, 0.3)))}
RENDER = material("Render", (0.78, 0.78, 0.74), 0.9)                       # crépi clair
CLAD = material("Cladding", (0.3, 0.34, 0.4), 0.6, 0.3)                    # bardage métallique
TAXI = material("TaxiYellow", (0.85, 0.65, 0.1), 0.5)
AWNING = material("Awning", (0.5, 0.08, 0.08), 0.8)


def flat_roof(b, W, D, H, parapet=0.6, front_icicles=10, wall=None):
    """Toit-terrasse : acrotère, couche de neige, couvertines enneigées, stalactites en façade."""
    wall = wall or TRIM
    t = 0.25
    for (cx, cz, sx, sz) in ((0, -t / 2, W, t), (0, -D + t / 2, W, t), (-W / 2 + t / 2, -D / 2, t, D), (W / 2 - t / 2, -D / 2, t, D)):
        b.box((cx, H + parapet / 2, cz), (sx, parapet, sz), wall)
        b.box((cx, H + parapet + 0.04, cz), (sx + 0.08, 0.08, sz + 0.08), METAL)
        b.box((cx, H + parapet + 0.13, cz), (sx + 0.02, 0.1, sz + 0.02), SNOW)
    b.box((0, H + 0.25, -D / 2), (W - 0.5, 0.5, D - 0.5), SNOW)
    icicles(b, -W / 2 + 0.2, W / 2 - 0.2, H + parapet - 0.02, 0.06, front_icicles)


def sign(b, text, center, w, h, letter_size, board=SIGN, letters=LETTER, snow=True):
    cx, cy, cz = center
    b.box((cx, cy, cz), (w, h, 0.08), board)
    text_mesh(b, text, (cx, cy, cz + 0.04), letter_size, letters)
    if snow:
        b.box((cx, cy + h / 2 + 0.04, cz), (w, 0.08, 0.14), SNOW)


def shop_window(b, x, yb, w, h, z=0.0, glass=None, mullions=2):
    """Vitrine : cadre, verre éclairé, petits bois, allège et appui enneigé."""
    glass = glass or SHOPLIT
    b.box((x, yb + h / 2, z + 0.02), (w, h, 0.04), glass)
    for sx in (-1, 1):
        b.box((x + sx * (w / 2 + 0.05), yb + h / 2, z + 0.05), (0.1, h + 0.1, 0.1), TRIM)
    b.box((x, yb + h + 0.05, z + 0.05), (w + 0.2, 0.1, 0.1), TRIM)
    if not FAR:
        for i in range(1, mullions):
            b.box((x - w / 2 + w * i / mullions, yb + h / 2, z + 0.05), (0.06, h, 0.05), TRIM)
    b.box((x, yb - 0.05, z + 0.1), (w + 0.3, 0.1, 0.22), TRIM)
    b.box((x, yb + 0.03, z + 0.12), (w + 0.25, 0.06, 0.2), SNOW)


def depot():
    """Dépôt Central : hangar des taxis, deux grandes portes, enseigne jaune, pompe à essence."""
    b = Builder()
    W, D, H = 11.6, 12.0, 5.4
    b.box((0, 0.6, -D / 2), (W, 1.2, D), BRICK)
    b.box((0, (H + 1.2) / 2, -D / 2), (W - 0.04, H - 1.2, D - 0.04), CLAD)
    if not FAR:
        for i in range(24):                               # nervures du bardage
            x = -W / 2 + 0.25 + i * (W - 0.5) / 23
            if abs(abs(x) - 2.8) < 2.2:
                continue
            b.box((x, (H + 1.2) / 2, 0.02), (0.06, H - 1.2, 0.05), CLAD)
    flat_roof(b, W, D, H, 0.5, 14, wall=CLAD)
    for sx in (-1, 1):
        x = sx * 2.8
        b.box((x, 1.85, 0.03), (4.2, 3.7, 0.06), GDOOR)
        if not FAR:
            for k in range(1, 6):
                b.box((x, k * 0.62, 0.065), (4.2, 0.035, 0.02), DARK)
            b.box((x, 2.3, 0.07), (3.4, 0.35, 0.02), GLASS)
        b.box((x, 3.8, 0.08), (4.5, 0.2, 0.16), TRIM)
        for ex in (-1, 1):
            b.box((x + ex * 2.2, 1.9, 0.08), (0.2, 3.8, 0.16), TRIM)
        b.box((x, 4.1, 0.25), (0.4, 0.2, 0.3), POLE)              # lampe au-dessus de la porte
        b.box((x, 3.98, 0.3), (0.32, 0.08, 0.24), PORCH)
        b.marker("Porch", (x, 3.8, 0.8))
        # chasse-roues jaunes
        b.tube([Vector((x + sx * 2.45, 0, 0.5)), Vector((x + sx * 2.45, 0.9, 0.5))], [0.1, 0.1], TAXI, segs=8)
        b.box((x + sx * 2.45, 0.95, 0.5), (0.2, 0.06, 0.2), SNOW)
    sign(b, "DÉPÔT CENTRAL  ·  TAXIS", (0, 4.75, 0.12), 9.0, 0.75, 0.42, letters=NEON["Y"])
    # bureau du chef de dépôt sur le côté, fenêtre éclairée
    for sx in (-1, 1):
        window(b, sx * W / 2, 2.2, -3.0, sx * math.pi / 2, shutters=False)
        window(b, sx * W / 2, 2.2, -8.5, sx * math.pi / 2, shutters=False)
    # pompe à essence d'époque sur un îlot
    px, pz = -4.9, 2.4
    b.box((px, 0.1, pz), (1.2, 0.2, 0.9), FOUND)
    b.box((px, 0.23, pz), (1.15, 0.06, 0.85), SNOW)
    b.box((px, 1.0, pz), (0.55, 1.5, 0.4), TAXI)
    b.box((px, 1.35, pz + 0.21), (0.4, 0.3, 0.02), SHOPLIT)
    b.loft_z([(pz - 0.15, px, 1.95, 0.3, 0.3, 2.0, None), (pz + 0.15, px, 1.95, 0.3, 0.3, 2.0, None)], TRIM, segs=12)
    b.box((px, 2.3, pz), (0.5, 0.1, 0.3), SNOW)
    b.tube([Vector((px + 0.28, 1.2, pz)), Vector((px + 0.45, 0.8, pz + 0.1)), Vector((px + 0.3, 0.5, pz + 0.25))],
           [0.03, 0.03, 0.03], TIRE, segs=5, caps=True)
    b.marker("Door", (0, 0, 0.5))
    b.marker("Col", (0, H / 2, -D / 2), 0, (W, H, D))
    b.marker("Col", (px, 1.0, pz), 0, (1.2, 2.0, 0.9))
    return b.build("Depot", smooth_angle=30)


def clinic():
    """Clinique Saint-Gall : deux niveaux en crépi blanc, auvent des urgences, croix rouge lumineuse."""
    b = Builder()
    W, D, H = 11.2, 9.0, 6.8
    b.box((0, 0.25, -D / 2), (W + 0.1, 0.5, D + 0.1), FOUND)
    b.box((0, H / 2, -D / 2), (W, H, D), RENDER)
    b.box((0, 3.45, 0.03), (W + 0.04, 0.25, 0.1), TRIM)
    flat_roof(b, W, D, H, 0.7, 14, wall=RENDER)
    for x in (-4.4, -3.0, 3.0, 4.4):
        window(b, x, 1.9, 0.0, shutters=False)
    for x in (-4.4, -3.0, -1.6, 0.0, 1.6, 3.0, 4.4):
        window(b, x, 5.0, 0.0, shutters=False)
    for sx in (-1, 1):
        for z in (-2.5, -6.5):
            for y in (1.9, 5.0):
                window(b, sx * W / 2, y, z, sx * math.pi / 2, shutters=False)
    # entrée vitrée éclairée, auvent sur deux poteaux, rampe
    shop_window(b, 0.0, 0.5, 2.6, 2.4, 0.0, mullions=2)
    b.box((0, 1.7, 0.08), (0.06, 2.4, 0.04), METAL)
    b.box((0, 3.1, 1.6), (4.2, 0.25, 3.2), RENDER)
    b.box((0, 3.3, 1.6), (4.1, 0.16, 3.1), SNOW)
    b.tube([Vector((-2.0, 3.35, 3.2)), Vector((2.0, 3.35, 3.2))], [0.12, 0.12], SNOW, ref=Vector((0, 1, 0)), segs=6)
    icicles(b, -1.9, 1.9, 2.95, 3.2, 8)
    for sx in (-1, 1):
        b.tube([Vector((sx * 1.85, 0.0, 3.0)), Vector((sx * 1.85, 3.0, 3.0))], [0.1, 0.1], TRIM, segs=8)
        b.box((sx * 0.9, 2.95, 2.6), (0.5, 0.06, 0.3), SHOPLIT)
        b.marker("Porch", (sx * 0.9, 2.7, 2.6))
    b.box((0, 0.25, 1.2), (3.6, 0.5, 2.4), FOUND)
    b.box((0, 0.51, 1.2), (3.5, 0.04, 2.3), SNOW)
    sign(b, "URGENCES", (0, 3.55, 3.2), 3.0, 0.4, 0.3, board=RENDER, letters=NEON["R"], snow=False)
    # croix rouge en drapeau sur la façade
    cx, cy = 4.6, 5.6
    b.box((cx, cy, 0.4), (0.1, 0.1, 0.8), METAL)
    for (sx, sy) in ((1.0, 0.32), (0.32, 1.0)):
        b.box((cx, cy, 0.85), (0.08 + 0.0, sy, sx), NEON["R"])
    b.box((cx, cy + 0.52, 0.85), (0.1, 0.06, 0.34), SNOW)
    text_mesh(b, "CLINIQUE SAINT-GALL", (-1.2, H + 0.35, 0.03), 0.42, DARK)
    b.marker("GlowR", (cx, cy, 1.5))
    b.marker("Door", (0, 0, 0.5))
    b.marker("Col", (0, H / 2, -D / 2), 0, (W, H, D))
    return b.build("Clinic", smooth_angle=30)


def pharmacy():
    """Pharmacie de garde : boutique au rez-de-chaussée, logement à l'étage, croix verte en drapeau."""
    b = Builder()
    L, S, H, rh = 8.6, 8.0, 6.0, 2.4
    gable_shell(b, L, S, H, rh, chimney=(2.6, -5.0), icicle_count=12, wall=RENDER)
    downspouts(b, L, H)
    # devanture
    b.box((0, 1.65, 0.06), (L + 0.04, 3.3, 0.12), DARK)
    for x in (-2.4, 2.4):
        shop_window(b, x, 0.6, 2.8, 2.0, 0.12, mullions=1)
    b.box((0, 1.45, 0.12), (1.1, 2.3, 0.06), SHOPLIT)
    b.box((0, 1.45, 0.16), (0.04, 2.3, 0.04), METAL)
    b.box((0, 0.2, 0.6), (1.6, 0.4, 0.9), FOUND)
    b.box((0, 0.42, 0.58), (1.5, 0.04, 0.8), SNOW)
    sign(b, "PHARMACIE", (0, 3.0, 0.17), 5.6, 0.5, 0.36, board=material("PharmaGreen", (0.05, 0.3, 0.15), 0.6), letters=LETTER)
    for x in (-2.4, 2.4):
        window(b, x, 4.6, 0.0)
    for sx in (-1, 1):
        window(b, sx * L / 2, 4.6, -S / 2, sx * math.pi / 2, shutters=False)
    # croix verte en drapeau, sur potence
    cx, cy = -L / 2 + 0.6, 4.2
    b.box((cx, cy, 0.5), (0.08, 0.08, 1.0), METAL)
    for (sz, sy) in ((0.9, 0.3), (0.3, 0.9)):
        b.box((cx, cy, 1.1), (0.12, sy, sz), NEON["G"])
    b.box((cx, cy + 0.48, 1.1), (0.14, 0.06, 0.32), SNOW)
    b.box((1.6, 1.2, 0.2), (0.5, 0.25, 0.05), NEON["G"])           # « de garde »
    b.marker("Porch", (0, 2.6, 0.9))
    b.marker("GlowG", (cx, cy, 1.6))
    b.marker("Door", (0, 0, 0.5))
    b.marker("Col", (0, H / 2, -S / 2), 0, (L, H, S))
    return b.build("Pharmacy", smooth_angle=30)


def cafe():
    """Café Lumen : brique, grandes vitrines chaudes, store rayé chargé de neige, terrasse abandonnée."""
    b = Builder()
    W, D, H = 9.6, 8.0, 4.6
    b.box((0, H / 2, -D / 2), (W, H, D), BRICK)
    b.box((0, 0.2, -D / 2), (W + 0.1, 0.4, D + 0.1), FOUND)
    flat_roof(b, W, D, H, 1.0, 12, wall=BRICK)
    b.box((0, H + 1.05, 0.04), (W + 0.1, 0.12, 0.14), TRIM)
    for x in (-3.1, 3.1):
        shop_window(b, x, 0.7, 2.8, 2.0, 0.0, mullions=3)
    b.box((0, 1.4, 0.03), (1.1, 2.2, 0.06), DOOR)
    b.box((0, 1.75, 0.07), (0.7, 1.0, 0.03), SHOPLIT)
    for sx in (-1, 1):
        b.box((sx * 0.62, 1.5, 0.06), (0.14, 2.4, 0.1), TRIM)
    # store rayé incliné, neige dessus
    pa = 0.38
    if not FAR:
        n = 16
        for i in range(n):
            x = -W / 2 + 0.3 + (W - 0.6) * (i + 0.5) / n
            b.box((x, 3.2, 0.75), ((W - 0.6) / n, 0.05, 1.6), AWNING if i % 2 == 0 else TRIM, rot_x=pa)
            b.prism_z(1.5, 1.56, [(x - (W - 0.6) / n / 2, 2.92), (x + (W - 0.6) / n / 2, 2.92), (x, 2.7)],
                      AWNING if i % 2 == 0 else TRIM)
    b.box((0, 3.33, 0.73), (W - 0.6, 0.18, 1.55), SNOW, rot_x=pa)
    sign(b, "CAFÉ LUMEN", (0, 4.05, 0.08), 5.0, 0.6, 0.45, letters=NEON["Y"], snow=False)
    for sx in (-1, 1):
        b.box((sx * 2.9, 4.05, 0.2), (0.2, 0.12, 0.3), POLE)
        b.marker("Porch", (sx * 2.0, 3.6, 1.0))
    # terrasse oubliée : tables et chaises sous la neige
    if not FAR:
        for tx in (-3.0, 3.0):
            b.tube([Vector((tx, 0, 2.6)), Vector((tx, 0.72, 2.6))], [0.04, 0.04], METAL, segs=6)
            b.loft_z([(2.25, tx, 0.74, 0.36, 0.03, 2, None), (2.95, tx, 0.74, 0.36, 0.03, 2, None)], METAL, segs=10)
            b.loft_z([(2.3, tx, 0.82, 0.33, 0.07, 2, 0.77), (2.9, tx, 0.82, 0.33, 0.07, 2, 0.77)], SNOW, segs=10)
            for cx in (tx - 0.7, tx + 0.7):
                b.box((cx, 0.45, 2.6), (0.42, 0.05, 0.42), METAL)
                b.box((cx + (0.2 if cx > tx else -0.2), 0.75, 2.6), (0.04, 0.6, 0.42), METAL)
                b.box((cx, 0.5, 2.6), (0.4, 0.06, 0.4), SNOW)
                for (lx, lz) in ((-0.18, -0.18), (0.18, -0.18), (-0.18, 0.18), (0.18, 0.18)):
                    b.box((cx + lx, 0.22, 2.6 + lz), (0.03, 0.44, 0.03), METAL)
    for sx in (-1, 1):
        window(b, sx * W / 2, 2.0, -4.0, sx * math.pi / 2, shutters=False)
    b.marker("GlowY", (0, 2.0, 1.2))
    b.marker("Door", (0, 0, 0.5))
    b.marker("Col", (0, H / 2, -D / 2), 0, (W, H, D))
    return b.build("Cafe", smooth_angle=30)


def motel():
    """Motel Borealis : rangée de chambres sous une coursive, réception éclairée, enseigne au néon."""
    b = Builder()
    W, D, H = 11.4, 7.0, 3.3
    b.box((0, H / 2, -D / 2), (W, H, D), RENDER)
    b.box((0, 0.15, -D / 2 + 0.75), (W + 0.1, 0.3, D + 1.6), FOUND)
    b.box((0, 0.31, 0.75), (W, 0.03, 1.5), SNOW)
    # toit débordant sur poteaux (coursive)
    b.box((0, H + 0.1, -D / 2 + 0.8), (W + 0.4, 0.2, D + 1.8), ROOF)
    b.box((0, H + 0.35, -D / 2 + 0.8), (W + 0.3, 0.3, D + 1.7), SNOW)
    b.tube([Vector((-W / 2 - 0.15, H + 0.3, 1.7)), Vector((W / 2 + 0.15, H + 0.3, 1.7))], [0.15, 0.15], SNOW,
           ref=Vector((0, 1, 0)), segs=6)
    icicles(b, -W / 2, W / 2, H - 0.02, 1.75, 16)
    for x in (-5.6, -1.9, 1.44, 5.6):
        b.box((x, H / 2, 1.5), (0.14, H, 0.14), TRIM)
    # quatre chambres : porte numérotée, fenêtre, lampe
    for i, x in enumerate((-4.6, -2.4, -0.2, 2.0)):
        b.box((x, 1.3, 0.03), (0.9, 2.1, 0.06), DOOR)
        text_mesh(b, str(i + 1), (x, 1.85, 0.07), 0.22, TRIM, depth=0.01)
        window(b, x + 1.05, 1.6, 0.0, shutters=False, scale=0.75)
        b.box((x - 0.65, 2.2, 0.1), (0.16, 0.22, 0.12), PORCH)
    for i, x in enumerate((-4.6, -2.4, -0.2, 2.0)):
        if i in (1, 3):
            b.marker("Porch", (x - 0.65, 2.1, 0.7))
    # réception
    shop_window(b, 4.5, 0.8, 1.6, 1.5, 0.0, mullions=2)
    b.box((3.4, 1.3, 0.03), (0.9, 2.1, 0.06), GLASS)
    sign(b, "RÉCEPTION", (4.0, 2.75, 0.08), 2.4, 0.35, 0.22, letters=NEON["C"], snow=False)
    b.box((5.25, 0.6, 0.6), (0.7, 1.2, 0.6), TRIM)                     # machine à glaçons
    text_mesh(b, "ICE", (5.25, 0.85, 0.91), 0.16, NEON["C"], depth=0.01)
    b.box((5.25, 1.25, 0.6), (0.72, 0.1, 0.62), SNOW)
    # grande enseigne sur mât, au bord du trottoir
    mx, mz = -4.3, 4.6
    b.tube([Vector((mx, 0, mz)), Vector((mx, 4.2, mz))], [0.12, 0.1], POLE, segs=8)
    b.box((mx, 5.0, mz), (3.4, 1.5, 0.3), SIGN)
    text_mesh(b, "MOTEL", (mx, 5.3, mz + 0.16), 0.55, NEON["P"], depth=0.03)
    text_mesh(b, "BOREALIS", (mx, 4.65, mz + 0.16), 0.34, NEON["C"], depth=0.03)
    b.box((mx, 5.8, mz), (3.5, 0.12, 0.4), SNOW)
    b.box((mx, 3.85, mz), (2.4, 0.4, 0.14), SIGN)
    text_mesh(b, "CHAMBRES LIBRES", (mx, 3.85, mz + 0.08), 0.2, NEON["R"], depth=0.015)
    b.marker("GlowP", (mx, 5.0, mz + 1.0))
    b.marker("Door", (3.4, 0, 0.5))
    b.marker("Col", (0, H / 2, -D / 2), 0, (W, H, D))
    b.marker("Col", (mx, 2.0, mz), 0, (0.3, 4.0, 0.3))
    return b.build("Motel", smooth_angle=30)


def bar():
    """Bar L'Ours Blanc : maison de bois sombre, petits carreaux ambrés, enseigne pendue, néon « BAR »."""
    b = Builder()
    L, S, H, rh = 8.8, 8.4, 5.8, 2.6
    gable_shell(b, L, S, H, rh, chimney=(-2.8, -5.6), icicle_count=12, wall=WOOD)
    downspouts(b, L, H)
    if not FAR:
        for k in range(1, 14):                                  # planches verticales
            x = -L / 2 + k * L / 14
            b.box((x, H / 2 + 0.2, 0.02), (0.05, H - 0.4, 0.04), DARK)
    door(b, 0.0, porch_lamp=False)
    for x in (-2.7, 2.7):
        shop_window(b, x, 0.9, 2.0, 1.5, 0.0, mullions=4)
        b.box((x, 1.65, 0.05), (2.0, 0.05, 0.04), TRIM)
    for x in (-2.4, 2.4):
        window(b, x, 4.4, 0.0, shutters=True)
    sign(b, "BAR", (0, 3.25, 0.1), 1.4, 0.5, 0.4, letters=NEON["R"], snow=False)
    # enseigne pendue à une potence : l'ours blanc
    cx = 3.9
    b.box((cx, 3.4, 0.45), (0.06, 0.06, 0.9), POLE)
    for dz in (0.2, 0.8):
        b.box((cx, 3.2, dz), (0.02, 0.4, 0.02), POLE)
    b.box((cx, 2.6, 0.5), (0.06, 0.8, 0.9), WOOD)
    b.box((cx, 3.03, 0.5), (0.1, 0.06, 0.92), SNOW)
    for s in (-1, 1):                                          # ours stylisé des deux côtés
        b.loft_z([(0.25, cx + s * 0.04, 2.55, 0.01, 0.16, 2.2, None), (0.7, cx + s * 0.04, 2.6, 0.01, 0.2, 2.2, None)], LETTER, segs=8)
    for x in (-1.0, 1.0):
        b.box((x, 2.75, 0.15), (0.18, 0.26, 0.16), PORCH)
    b.marker("Porch", (0, 2.6, 0.9))
    # caisses de bière sous la neige
    if not FAR:
        for i, (x, y) in enumerate(((-4.0, 0.2), (-3.6, 0.2), (-3.8, 0.6))):
            b.box((x, y, 0.6), (0.4, 0.4, 0.3), material("Crate", (0.15, 0.25, 0.12), 0.8))
        b.box((-3.8, 0.84, 0.6), (0.44, 0.08, 0.34), SNOW)
    b.marker("GlowR", (0, 3.25, 1.0))
    b.marker("Door", (0, 0, 0.5))
    b.marker("Col", (0, H / 2, -S / 2), 0, (L, H, S))
    return b.build("Bar", smooth_angle=30)


objs = [house_a("HouseA"), house_a("HouseA_m", True), house_b("HouseB"), house_b("HouseB_m", True),
        house_c("HouseC"), house_c("HouseC_m", True), house_d("HouseD"), house_d("HouseD_m", True),
        garage("Garage"), streetlamp(), pine("PineA", 4, 1), pine("PineB", 5, 2), dead_tree(), hedge(), fence(),
        mailbox(), snowbank(), parked_car(), church(), school(), station(), stone_wall(), railing(),
        depot(), clinic(), pharmacy(), cafe(), motel(), bar()]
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
    # monuments
    mon = {"Church": (-15, 0), "School": (0, 0), "Station": (15, 0), "StoneWall": (-15, 5.5), "Railing": (0, 6.5)}
    for o in list(scene.objects):
        if o.parent is None and o.type == "MESH" and o.name != "ground":
            o.hide_render = o.name not in mon
            if o.name in mon:
                x, z = mon[o.name]
                o.location = G(x, 0, z)
                o.rotation_euler = (0, 0, 0)
    for nm, pos, at, lens in (("monuments", (0, 12, 40), (0, 5, 0), 26),
                              ("eglise", (-6, 5, 16), (-15, 6, -4), 28),
                              ("ecole", (4, 3, 15), (0, 4, 0), 30),
                              ("gare", (22, 6, 9), (15, 1.5, -5), 28),
                              ("eglise_cote", (-26, 4, -3), (-15, 3, -7), 30)):
        cam.data.lens = lens
        cam.location = G(*pos)
        cam.rotation_mode = "QUATERNION"
        cam.rotation_quaternion = (G(*at) - cam.location).to_track_quat("-Z", "Y")
        scene.render.filepath = os.path.join(PREVIEW_DIR, "kit_" + nm + ".png")
        bpy.ops.render.render(write_still=True)
        print("RENDERED", scene.render.filepath)
    # commerces
    shops = {"Depot": (-26, 0), "Clinic": (-13, 0), "Pharmacy": (-1.5, 0), "Cafe": (9.5, 0), "Motel": (21.5, 0), "Bar": (33, 0)}
    for o in list(scene.objects):
        if o.parent is None and o.type == "MESH" and o.name != "ground":
            o.hide_render = o.name not in shops
            if o.name in shops:
                x, z = shops[o.name]
                o.location = G(x, 0, z)
    for nm, pos, at, lens in (("commerces", (3.5, 9, 46), (3.5, 3, 0), 22),
                              ("depot_clinique", (-19.5, 3, 17), (-19.5, 3, 0), 26),
                              ("pharmacie_cafe", (4, 2.5, 15), (4, 2.5, 0), 26),
                              ("motel_bar", (27, 3, 17), (27, 2.8, 0), 26)):
        cam.data.lens = lens
        cam.location = G(*pos)
        cam.rotation_mode = "QUATERNION"
        cam.rotation_quaternion = (G(*at) - cam.location).to_track_quat("-Z", "Y")
        scene.render.filepath = os.path.join(PREVIEW_DIR, "kit_" + nm + ".png")
        bpy.ops.render.render(write_still=True)
        print("RENDERED", scene.render.filepath)
