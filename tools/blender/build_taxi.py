# Snow Taxi : modèle 3D du taxi (berline des années 80), construit par script dans Blender.
#
#   blender -b -P tools/blender/build_taxi.py -- models/taxi.glb [dossier_apercus]
#
# Cotes dans le repère de la voiture du jeu (Godot) : x à droite (conducteur à gauche),
# y en haut, avant = -Z, sol à y = 0.15. G() convertit vers Blender (Z en haut, avant = +Y).
# Méthode : caisse « loftée » (sections successives) puis lissée par subdivision, pavillon
# en coque avec ouvertures de vitres arrondies, roues tournées (lathe), pare-chocs balayés.
# Le pare-brise et la vitre de la portière conducteur restent ceux du jeu (neige, buée).
# Nœuds utilisés par le jeu : Body, DriverDoor (origine = charnière), Wheel_FL/FR/RL/RR.

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = ARGS[0] if ARGS else "taxi.glb"
PREVIEW_DIR = ARGS[1] if len(ARGS) > 1 else ""

RIDE = 0.07                 # caisse surélevée : les roues descendent de 7 cm sous les passages de roue
GROUND = 0.15 - RIDE        # le sol, sous les pneus (le jeu remonte la voiture d'autant, voir car.gd)
WHEEL_R = 0.315
WHEEL_Y = GROUND + WHEEL_R
# passages de roue : sommet à 0,76 m, sous l'arrondi de l'aile (0,84 m auparavant : la découpe
# perçait le dessus de l'aile et le capot, et le pneu se voyait à travers)
ARCH_Y = 0.425
WHEEL_Z = 1.4
TRACK_X = 0.775
ARCH_R = 0.335              # 2 cm autour du pneu à hauteur d'essieu, 5 cm au-dessus
SILL = 0.33
BELT = 0.95
ROOF = 1.575
# portières : (nom du nœud, côté, avant, arrière) ; charnière sur le bord avant
DOORS = [("DriverDoor", -1, -0.5, 0.42), ("DoorFR", 1, -0.5, 0.42),
         ("DoorRL", -1, 0.42, 1.25), ("DoorRR", 1, 0.42, 1.25)]
WS_BASE = (-0.8, 0.82)      # bas du pare-brise du jeu (z, y), incliné à 60° sur l'horizontale
WS_TOP = (-0.4, 1.516)
RW_TOP = (1.30, 1.506)      # lunette arrière du jeu
RW_BASE = (1.60, 0.854)


def G(x, y, z):
    return Vector((x, -z, y))


# ---------------------------------------------------------------- scène, matériaux

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def material(name, color, metallic=0.0, rough=0.5, emission=None, strength=0.0, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    if emission:
        b.inputs["Emission Color"].default_value = (*emission, 1.0)
        b.inputs["Emission Strength"].default_value = strength
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
        m.blend_method = "BLEND"
    return m


MAT = {
    "Paint": material("Paint", (0.95, 0.68, 0.08), 0.1, 0.35),
    "Chrome": material("Chrome", (0.8, 0.8, 0.82), 0.7, 0.2),
    "Trim": material("Trim", (0.025, 0.025, 0.03), 0.3, 0.4),
    "Rubber": material("Rubber", (0.022, 0.022, 0.022), 0.0, 0.85),
    "Grille": material("Grille", (0.012, 0.012, 0.014), 0.4, 0.45),
    "Headlamp": material("Headlamp", (1.0, 0.97, 0.88), 0.0, 0.05, (1.0, 0.95, 0.8), 4.0),
    "Taillamp": material("Taillamp", (0.55, 0.02, 0.02), 0.0, 0.15, (0.9, 0.04, 0.03), 2.0),
    "Amber": material("Amber", (0.95, 0.45, 0.05), 0.0, 0.15, (1.0, 0.45, 0.05), 0.5),
    "Reverse": material("Reverse", (0.9, 0.9, 0.9), 0.0, 0.1),
    "Plate": material("Plate", (0.9, 0.9, 0.85), 0.0, 0.5),
    "Ink": material("Ink", (0.02, 0.02, 0.03), 0.0, 0.6),
    "TaxiSign": material("TaxiSign", (1.0, 0.86, 0.45), 0.0, 0.3, (1.0, 0.82, 0.35), 3.0),
    "Checker": material("Checker", (0.015, 0.015, 0.015), 0.3, 0.3),
    "Hubcap": material("Hubcap", (0.7, 0.71, 0.73), 0.5, 0.3),
    "Well": material("Well", (0.015, 0.015, 0.015), 0.0, 0.95),
    "Interior": material("Interior", (0.07, 0.065, 0.06), 0.0, 0.8),
    "Headliner": material("Headliner", (0.16, 0.15, 0.14), 0.0, 0.9),
    "Glass": material("Glass", (0.05, 0.07, 0.09), 0.0, 0.05, alpha=0.35),
}

ROOT = bpy.data.objects.new("Taxi", None)
scene.collection.objects.link(ROOT)


def link(name, me, mat=None, parent=ROOT):
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    if mat:
        ob.data.materials.append(MAT[mat])
    ob.parent = parent
    return ob


def offset_of(parent):
    if parent is None:
        return Vector()
    bpy.context.view_layer.update()
    return parent.matrix_world.translation.copy()


def apply_all(ob):
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        target = m.object.name if getattr(m, "object", None) else ""
        bpy.ops.object.modifier_apply(modifier=m.name)
        if os.environ.get("TAXI_DEBUG"):
            print("APPLY", ob.name, m.type, target, len(ob.data.polygons))
    ob.data.validate()                # faces dégénérées laissées par les booléens : l'export glTF les refuse


def smooth(ob, angle=32):
    for p in ob.data.polygons:
        p.use_smooth = True
    ob.data.use_auto_smooth = True
    ob.data.auto_smooth_angle = math.radians(angle)


def bevel(ob, width, segments=3, angle=40):
    m = ob.modifiers.new("Bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    return m


def subsurf(ob, levels=2):
    m = ob.modifiers.new("Subsurf", "SUBSURF")
    m.levels = levels
    m.render_levels = levels
    return m


def boolean(ob, cutter_ob, op="DIFFERENCE", robust=False):
    m = ob.modifiers.new("B", "BOOLEAN")
    m.operation = op
    m.object = cutter_ob
    m.solver = "EXACT"
    m.material_mode = "TRANSFER"      # les tranches découpées prennent le matériau du découpeur
    if robust:                        # la coque du pavillon se recoupe un peu à l'avant
        m.use_self = True
        m.use_hole_tolerant = True
    return m


CUTTERS = []


def cutter(ob, mat="Trim"):
    if not ob.data.materials:
        ob.data.materials.append(MAT[mat])
    ob.hide_render = True
    ob.display_type = "WIRE"
    CUTTERS.append(ob)
    return ob


# ---------------------------------------------------------------- générateurs de formes

def box(name, center, size, mat, parent=ROOT, bev=0.0, segs=2, rot=(0, 0, 0)):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], -v.co.z * size[2], v.co.y * size[1]))
    bm.to_mesh(me)
    bm.free()
    ob = link(name, me, mat, parent)
    ob.rotation_euler = (math.radians(rot[0]), -math.radians(rot[2]), math.radians(rot[1]))
    ob.location = G(*center) - offset_of(parent)
    if bev:
        bevel(ob, bev, segs, 50)
    return ob


def loft(name, rings, mat, cap=True, parent=ROOT, closed=True):
    """rings : liste de sections, chacune liste de points du jeu (même nombre de points)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    vs = [[bm.verts.new(G(*p)) for p in ring] for ring in rings]
    n = len(rings[0])
    for i in range(len(rings) - 1):
        for j in range(n if closed else n - 1):
            k = (j + 1) % n
            bm.faces.new((vs[i][j], vs[i][k], vs[i + 1][k], vs[i + 1][j]))
    if cap:
        bm.faces.new(vs[0])
        bm.faces.new(list(reversed(vs[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return link(name, me, mat, parent)


def lathe(name, profile, center, axis_sign, mat, steps=28, parent=ROOT, arc=None):
    """Révolution autour de l'axe x du jeu. profile : (rayon, décalage axial vers l'extérieur)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    rings = []
    count = steps if arc is None else steps + 1
    for i in range(count):
        a = 2 * math.pi * i / steps if arc is None else arc[0] + (arc[1] - arc[0]) * i / steps
        rings.append([bm.verts.new(Vector((axis_sign * off, math.cos(a) * r, math.sin(a) * r)))
                      for r, off in profile])
    n = len(profile)
    for i in range(steps):
        j = (i + 1) % count
        for k in range(n - 1):
            bm.faces.new((rings[i][k], rings[j][k], rings[j][k + 1], rings[i][k + 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = link(name, me, mat, parent)
    ob.location = G(*center) - offset_of(parent)
    return ob


def sweep(name, path, section, mat):
    """Balaye une section (u = vers l'extérieur horizontal, v = haut) le long d'un chemin (points du jeu)."""
    rings = []
    for i, p in enumerate(path):
        a = Vector(path[max(i - 1, 0)])
        b = Vector(path[min(i + 1, len(path) - 1)])
        t = (b - a).normalized()
        side = Vector((-t.z, 0.0, t.x))
        rings.append([tuple(Vector(p) + side * u + Vector((0, v, 0))) for u, v in section])
    return loft(name, rings, mat, True)


def rounded_rect(w, h, r, steps=4):
    pts = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90),
                       (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for i in range(steps + 1):
            a = math.radians(a0 + 90 * i / steps)
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def prism(name, pts_uv, origin, u_axis, v_axis, depth):
    """Prisme découpeur : polygone (u, v) dans un plan, extrudé de ±depth selon la normale."""
    o, U, V = Vector(origin), Vector(u_axis), Vector(v_axis)
    N = U.cross(V).normalized()
    rings = [[tuple(o + U * u + V * v + N * d) for u, v in pts_uv] for d in (-depth, depth)]
    return cutter(loft(name, rings, None), "Trim")


def cylinder_cut(name, center, radius, length):
    return cutter(lathe(name, [(0.0001, -length / 2), (radius, -length / 2), (radius, length / 2), (0.0001, length / 2)],
                        center, 1, None, 32), "Well")


def text(name, s, center, size, facing, mat, parent=ROOT, depth=0.004):
    cu = bpy.data.curves.new(name, "FONT")
    cu.body = s
    cu.size = size
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    cu.extrude = depth
    ob = bpy.data.objects.new(name, cu)
    scene.collection.objects.link(ob)
    rots = {"front": (math.radians(90), 0, math.radians(180)), "back": (math.radians(90), 0, 0)}
    ob.rotation_euler = rots[facing]
    ob.location = G(*center)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    me.transform(ob.matrix_world)
    bpy.data.objects.remove(ob, do_unlink=True)
    res = link(name, me, mat, parent)
    res.location = -offset_of(parent)
    return res


def facing_front(ob):
    """Objet tourné (lathe) dont l'axe doit pointer vers l'avant du jeu (-Z jeu = +Y Blender)."""
    ob.rotation_euler = (0, 0, math.radians(90))
    return ob


# ---------------------------------------------------------------- caisse basse (loft + subdivision)

def lower_ring(w, h, b):
    half = [(0, b), (0.72 * w, b), (w - 0.025, b + 0.035), (w, 0.5), (w + 0.004, 0.66),
            (w - 0.006, h - 0.1), (w - 0.035, h - 0.012), (0.62 * w, h + 0.01), (0, h + 0.014)]
    return half + [(-x, y) for x, y in reversed(half[1:-1])]


# (z, demi-largeur, hauteur du dessus, bas de caisse)
STATIONS = [
    (-2.31, 0.74, 0.66, 0.46), (-2.28, 0.84, 0.74, 0.41), (-2.2, 0.885, 0.785, 0.37),
    (-1.95, 0.9, 0.81, 0.345), (-1.5, 0.905, 0.83, SILL), (-1.0, 0.905, 0.855, SILL),
    (-0.78, 0.905, 0.9, SILL), (-0.55, 0.905, BELT, SILL), (0.4, 0.905, BELT, SILL),
    (1.5, 0.905, BELT, SILL), (1.72, 0.905, 0.925, SILL), (2.05, 0.9, 0.92, 0.345),
    (2.2, 0.885, 0.895, 0.37), (2.28, 0.84, 0.83, 0.41), (2.31, 0.74, 0.74, 0.46),
]
body = loft("Body", [[(x, y, z) for x, y in lower_ring(w, h, b)] for z, w, h, b in STATIONS], "Paint")
subsurf(body, 2)
apply_all(body)

ARCHES = []
cabin_cut = cutter(box("CutCabin", (0, 1.2, 0.4), (1.71, 1.6, 2.4), None), "Interior")       # habitacle creux
boolean(body, cabin_cut)
for zc in (-WHEEL_Z, WHEEL_Z):                                                     # passages de roue
    for sx in (-1, 1):
        arch = cylinder_cut("CutArch", (sx * 0.8, ARCH_Y, zc), ARCH_R, 0.5)
        ARCHES.append(arch)
        boolean(body, arch)
SEAM = 0.006
seams = [((0, 0.9, -0.86), (1.9, 0.12, SEAM)), ((0, 0.93, 1.7), (1.9, 0.12, SEAM))]   # capot, malle
for sx in (-1, 1):
    seams.append(((sx * 0.8, 0.85, -1.55), (SEAM, 0.12, 1.45)))
    seams.append(((sx * 0.8, 0.92, 1.98), (SEAM, 0.12, 0.56)))
    for z in ((0.42, 1.25) if sx < 0 else (-0.5, 0.42, 1.25)):
        seams.append(((sx * 0.92, (SILL + BELT) / 2, z), (0.06, BELT - SILL + 0.05, SEAM)))
seams.append(((0, 0.63, -2.31), (1.64, 0.17, 0.1)))   # logement calandre + phares
for c, s in seams:
    boolean(body, cutter(box("CutSeam", c, s, None), "Grille"))

# portières : une copie de la caisse, gardée seulement dans la boîte de chaque portière
DOOR_OBJ = {}
DOOR_SPEC = {}
for name, sx, z0, z1 in DOORS:
    d = body.copy()
    d.data = body.data.copy()
    d.name = name
    scene.collection.objects.link(d)
    d.modifiers.clear()
    c = (sx * 0.9, (SILL - 0.05 + BELT + 0.02) / 2, (z0 + z1) / 2)
    sz = (0.14, BELT + 0.07 - SILL, z1 - z0)
    boolean(d, cutter(box("CutDoorIn", c, sz, None)), "INTERSECT")
    boolean(d, cabin_cut)
    for arch in ARCHES:                       # les portières arrière épousent le passage de roue
        boolean(d, arch)
    boolean(body, cutter(box("CutDoorGap", c, (sz[0], sz[1] + 0.002, sz[2] + SEAM * 2), None)))
    DOOR_OBJ[name] = d
    DOOR_SPEC[name] = (sx, z0, z1)
apply_all(body)
for name, d in DOOR_OBJ.items():
    sx, z0, z1 = DOOR_SPEC[name]
    apply_all(d)
    hinge = G(sx * 0.89, 0.0, z0)
    d.data.transform(Matrix.Translation(-hinge))
    d.location = hinge
    smooth(d)
bpy.context.view_layer.update()
smooth(body)
door = DOOR_OBJ["DriverDoor"]

# ---------------------------------------------------------------- capot et coffre : une peau de tôle qui pivote
# Le capot pivote sur son bord arrière (devant le pare-brise), le coffre sur son bord avant (sous la lunette).
LIDS = {
    #          boîte de la peau (centre, taille)                          charnière          creux dessous (centre, taille)
    "Hood": (((0, 0.86, -1.6555), (1.594, 0.28, 1.589)), (0, 0.88, -0.87), ((0, 0.62, -1.52), (1.5, 0.3, 1.24))),
    "Trunk": (((0, 0.925, 2.0765), (1.594, 0.25, 0.747)), (0, 0.9, 1.71), ((0, 0.66, 1.99), (1.5, 0.34, 0.5))),
}
LID_OBJ = {}
for name, ((bc, bs), hinge_pt, (cc, cs)) in LIDS.items():
    # la tôle : une grille posée sur la caisse (lancer de rayons vertical), bords nets, puis épaissie
    bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    nx, nz = 18, 22
    x0, x1 = bc[0] - bs[0] / 2 + 0.006, bc[0] + bs[0] / 2 - 0.006
    z0, z1 = bc[2] - bs[2] / 2 + 0.006, bc[2] + bs[2] / 2 - 0.006
    ylo, yhi = bc[1] - bs[1] / 2, bc[1] + bs[1] / 2
    verts, mats, last = [], [], bc[1]
    for j in range(nz + 1):
        for i in range(nx + 1):
            x = x0 + (x1 - x0) * i / nx
            z = z0 + (z1 - z0) * j / nz
            hit, _n, face, _d = bvh.ray_cast(G(x, yhi + 0.5, z), Vector((0, 0, -1)))
            y = hit.z if hit is not None and ylo - 0.05 < hit.z < yhi + 0.05 else last
            last = y
            verts.append(G(x, y, z))
            mats.append(body.data.polygons[face].material_index if hit is not None and face is not None else 0)
    faces = [(j * (nx + 1) + i, j * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i + 1, (j + 1) * (nx + 1) + i)
             for j in range(nz) for i in range(nx)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    for f in me.polygons:                      # dessus vers le haut
        if f.normal.z < 0:
            f.flip()
    me.update()
    for m in body.data.materials:
        me.materials.append(m)
    paint = [i for i, m in enumerate(body.data.materials) if m and m.name.startswith("Paint")]
    for f in me.polygons:                      # toute la tôle est peinte (les rayons du bout touchent la calandre)
        f.material_index = paint[0] if paint else mats[f.vertices[0]]
    lid = bpy.data.objects.new(name, me)
    scene.collection.objects.link(lid)
    sol = lid.modifiers.new("Peau", "SOLIDIFY")
    sol.thickness = 0.03
    sol.offset = -1.0
    sol.use_even_offset = True
    gap = (bs[0], bs[1] + 0.012, bs[2])
    boolean(body, cutter(box("Gap" + name, (bc[0], bc[1] - 0.006, bc[2]), gap, None)))
    boolean(body, cutter(box("Bay" + name, cc, cs, None), "Well"))       # compartiment moteur / malle
    apply_all(lid)
    apply_all(body)
    h = G(*hinge_pt)
    lid.data.transform(Matrix.Translation(-h))
    lid.location = h
    smooth(lid)
    LID_OBJ[name] = lid
bpy.context.view_layer.update()
smooth(body)


def door_at(sx, z):
    """Portière (objet) qui porte ce point du flanc, sinon la caisse."""
    for name, (dsx, z0, z1) in DOOR_SPEC.items():
        if dsx == sx and z0 < z < z1:
            return DOOR_OBJ[name]
    return ROOT


def attach(ob, parent):
    ob.parent = parent
    ob.matrix_parent_inverse = parent.matrix_world.inverted()
    return ob


def spans_between(sx, z0, z1, gap=0.005):
    """Découpe [z0, z1] aux bords des portières de ce côté : [(début, fin, parent), ...]."""
    cuts = sorted({e for dsx, a, b in DOOR_SPEC.values() if dsx == sx for e in (a, b) if z0 < e < z1})
    pts = [z0] + cuts + [z1]
    out = []
    for a, b in zip(pts, pts[1:]):
        a2 = a + (gap if a in cuts else 0)
        b2 = b - (gap if b in cuts else 0)
        out.append((a2, b2, door_at(sx, (a2 + b2) / 2)))
    return out


# ---------------------------------------------------------------- pavillon : coque avec ouvertures de vitres

def ws_y(z):
    return WS_BASE[1] + (z - WS_BASE[0]) * (WS_TOP[1] - WS_BASE[1]) / (WS_TOP[0] - WS_BASE[0])


def rw_y(z):
    return RW_BASE[1] + (z - RW_BASE[0]) * (RW_TOP[1] - RW_BASE[1]) / (RW_TOP[0] - RW_BASE[0])


def gh_ring(top):
    s = (top - BELT) / (ROOF - BELT)

    def Y(y):
        return BELT + (y - BELT) * s
    half = [(0, BELT - 0.03), (0.86, BELT - 0.03), (0.885, Y(BELT)), (0.875, Y(1.38)), (0.855, Y(1.49)),
            (0.8, Y(1.545)), (0.6, Y(1.568)), (0, Y(ROOF))]
    return half + [(-x, y) for x, y in reversed(half[1:-1])]


gh_z = [-0.735, -0.68, -0.6, -0.52, -0.44, -0.4, 0.4, 1.27, 1.33, 1.4, 1.47, 1.52]
gh_rings = []
for z in gh_z:
    if z < -0.4:
        top = max(ws_y(z - 0.02), BELT + 0.02)       # le sommet suit la ligne du pare-brise
    elif z > 1.3:
        top = max(rw_y(z + 0.02), BELT + 0.02)       # ... et celle de la lunette
    else:
        top = ROOF
    gh_rings.append([(x, y, z) for x, y in gh_ring(top)])
gh = loft("Greenhouse", gh_rings, "Paint")
bevel(gh, 0.03, 3, 25)
sol = gh.modifiers.new("Shell", "SOLIDIFY")
sol.thickness = 0.03
sol.offset = -1.0
gh.data.materials.append(MAT["Headliner"])   # face intérieure du pavillon : garnissage
sol.material_offset = 1
sol.material_offset_rim = 1
apply_all(gh)
ws_c = ((WS_BASE[0] + WS_TOP[0]) / 2, (WS_BASE[1] + WS_TOP[1]) / 2)
ws_up = Vector((0, WS_TOP[1] - WS_BASE[1], WS_TOP[0] - WS_BASE[0])).normalized()
boolean(gh, prism("CutWS", rounded_rect(1.58, 0.66, 0.07), (0, ws_c[1] + 0.02, ws_c[0] + 0.01),
                  (1, 0, 0), tuple(ws_up), 0.25), robust=True)
rw_c = ((RW_BASE[0] + RW_TOP[0]) / 2, (RW_BASE[1] + RW_TOP[1]) / 2)
rw_up = Vector((0, RW_TOP[1] - RW_BASE[1], RW_TOP[0] - RW_BASE[0])).normalized()
boolean(gh, prism("CutRW", rounded_rect(1.46, 0.56, 0.08), (0, rw_c[1] + 0.03, rw_c[0] - 0.01),
                  (1, 0, 0), tuple(rw_up), 0.25), robust=True)
# ouvertures des vitres latérales (z, y) : cadres larges autour (montants, haut de portière)
front_win = [(-0.45, BELT + 0.02), (0.39, BELT + 0.02), (0.39, 1.43), (-0.3, 1.43), (-0.36, 1.39), (-0.45, 1.2)]
rear_win = [(0.51, BELT + 0.02), (1.19, BELT + 0.02), (1.19, 1.43), (0.51, 1.43)]                  # portière arrière
quarter_win = [(1.3, BELT + 0.02), (1.4, BELT + 0.02), (1.4, 1.04), (1.3, 1.27)]                     # custode (fixe)
for nm, poly in (("CutFW", front_win), ("CutRWin", rear_win), ("CutQWin", quarter_win)):
    boolean(gh, prism(nm, poly, (0, 0, 0), (0, 0, 1), (0, 1, 0), 1.2), robust=True)
apply_all(gh)

# cadres des vitres : la partie du pavillon au-dessus de chaque portière part avec elle.
# Coupes planes (bisect) plutôt que booléens : légères et sûres sur cette coque.
FRAME_X = 0.78          # au-delà (en |x|), c'est le flanc du pavillon
FRAME_TOP = 1.505       # sous la gouttière
EDGES = sorted({e for _, a, b in DOOR_SPEC.values() for e in (a, b)})


def frame_owner(c):
    """c : centre d'une face (Blender). Nom de la portière, "gap" (fente entre deux) ou None."""
    x, z, y = c.x, -c.y, c.z
    if abs(x) < FRAME_X or y > FRAME_TOP:
        return None
    sx = -1 if x < 0 else 1
    if any(abs(z - e) < SEAM / 2 for e in EDGES):
        return "gap"
    for name, (dsx, z0, z1) in DOOR_SPEC.items():
        if dsx == sx and z0 < z < z1:
            return name
    return None


apply_all(gh)
bm = bmesh.new()
bm.from_mesh(gh.data)
for e in EDGES:
    for zz in (e - SEAM / 2, e + SEAM / 2):
        g = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=g, plane_co=G(0, 0, zz), plane_no=(0, 1, 0))
for xx in (-FRAME_X, FRAME_X):
    g = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=g, plane_co=(xx, 0, 0), plane_no=(1, 0, 0))
g = bm.verts[:] + bm.edges[:] + bm.faces[:]
bmesh.ops.bisect_plane(bm, geom=g, plane_co=(0, 0, FRAME_TOP), plane_no=(0, 0, 1))
bm.to_mesh(gh.data)
bm.free()

FRAMES = {}
for name in DOOR_SPEC:
    fr = gh.copy()
    fr.data = gh.data.copy()
    fr.name = name + "Frame"
    scene.collection.objects.link(fr)
    bm = bmesh.new()
    bm.from_mesh(fr.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if frame_owner(f.calc_center_median()) != name], context="FACES")
    bm.to_mesh(fr.data)
    bm.free()
    FRAMES[name] = fr
bm = bmesh.new()
bm.from_mesh(gh.data)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if frame_owner(f.calc_center_median()) is not None], context="FACES")
bm.to_mesh(gh.data)
bm.free()

def finish_shell(ob):
    """Retire le plancher de la coque (il masquerait le tableau de bord vu de l'intérieur)
    et passe le rebord du bas (au ras de la ceinture) en garniture sombre."""
    if "Trim" not in [m.name for m in ob.data.materials]:
        ob.data.materials.append(MAT["Trim"])
    trim = [m.name for m in ob.data.materials].index("Trim")
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    floor = [f for f in bm.faces if abs(f.normal.z) > 0.9 and f.calc_center_median().z < BELT + 0.06
             and abs(f.calc_center_median().x) < 0.84 and -1.45 < f.calc_center_median().y < 0.5]
    bmesh.ops.delete(bm, geom=floor, context="FACES")
    for f in bm.faces:
        c = f.calc_center_median()
        if c.z < BELT + 0.025 and -c.y > -0.52:      # flancs seulement : la baie du pare-brise reste peinte
            f.material_index = trim
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.validate()
    smooth(ob, 35)


finish_shell(gh)
for name, fr in FRAMES.items():
    finish_shell(fr)
    attach(fr, DOOR_OBJ[name])

# ---------------------------------------------------------------- vitres du modèle (le jeu garde pare-brise + portière)

def glass_quad(name, center, u, v, w, h):
    c, U, V = Vector(center), Vector(u), Vector(v)
    pts = [c + U * (w / 2) * a + V * (h / 2) * b for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    n = U.cross(V).normalized() * 0.004
    return loft(name, [[tuple(p) for p in pts], [tuple(p + n) for p in pts]], "Glass")


glass_quad("GlassRear", (0, rw_c[1], rw_c[0]), (1, 0, 0), tuple(rw_up), 1.5, 0.62)


def glass_side(name, poly, x):
    """Vitre latérale qui épouse l'ouverture (polygone (z, y)), un peu plus grande qu'elle."""
    cz = sum(p[0] for p in poly) / len(poly)
    cy = sum(p[1] for p in poly) / len(poly)
    pts = [(cz + (z - cz) * 1.03, cy + (y - cy) * 1.06) for z, y in poly]
    return loft(name, [[(x, y, z) for z, y in pts], [(x + 0.004, y, z) for z, y in pts]], "Glass")


# vitres dans l'épaisseur de la coque (x = ±0,852) : leurs bords restent cachés par le cadre
for name, (sx, z0, z1) in DOOR_SPEC.items():
    attach(glass_side("Glass" + name, front_win if z0 < 0 else rear_win, -0.856 if sx < 0 else 0.852), DOOR_OBJ[name])
glass_side("GlassQL", quarter_win, -0.856)
glass_side("GlassQR", quarter_win, 0.852)

# ---------------------------------------------------------------- joncs, montants, gouttières

for sx in (-1, 1):
    for z0, z1, par in spans_between(sx, -0.75, 1.55):
        box("BeltChrome", (sx * 0.893, BELT + 0.004, (z0 + z1) / 2), (0.014, 0.012, z1 - z0), "Chrome", par, bev=0.004)
    box("DripRail", (sx * 0.86, 1.515, 0.44), (0.016, 0.016, 1.62), "Chrome", bev=0.005)
    box("B_Pillar", (sx * 0.875, 1.19, 0.465), (0.012, 0.46, 0.075), "Trim", door_at(sx, 0.465), bev=0.004)
    for z0, z1, par in spans_between(sx, -0.98, 0.98):
        box("RubStrip", (sx * 0.912, 0.56, (z0 + z1) / 2), (0.016, 0.04, z1 - z0), "Rubber", par, bev=0.006)
    box("Rocker", (sx * 0.895, SILL + 0.03, 0.0), (0.03, 0.06, 1.95), "Trim", bev=0.01)

# ---------------------------------------------------------------- avant : calandre, phares, pare-chocs

box("GrilleBack", (0, 0.63, -2.27), (0.82, 0.15, 0.05), "Grille")
for y in (0.555, 0.705):
    box("GrilleChrome", (0, y, -2.29), (0.86, 0.018, 0.02), "Chrome", bev=0.006)
for x in (-0.43, 0.43):
    box("GrilleChromeV", (x, 0.63, -2.29), (0.018, 0.168, 0.02), "Chrome", bev=0.006)
for i in range(11):
    box("GrilleBar", (-0.36 + i * 0.072, 0.63, -2.302), (0.008, 0.13, 0.012), "Chrome")
box("Badge", (0, 0.66, -2.3), (0.07, 0.035, 0.01), "Chrome", bev=0.004)
for sx in (-1, 1):
    box("LampHousing", (sx * 0.635, 0.63, -2.28), (0.34, 0.17, 0.03), "Chrome", bev=0.012, segs=3)
    box("LampHousingIn", (sx * 0.635, 0.63, -2.29), (0.32, 0.15, 0.012), "Grille")
    for x in (0.545, 0.72):
        facing_front(lathe("HeadlampLens", [(0.0001, 0.022), (0.05, 0.018), (0.064, 0.01), (0.064, 0.0)],
                           (sx * x, 0.63, -2.29), 1, "Headlamp", 24))
        facing_front(lathe("HeadlampRing", [(0.064, 0.016), (0.075, 0.016), (0.075, 0.0)],
                           (sx * x, 0.63, -2.29), 1, "Chrome", 24))
    box("Indicator", (sx * 0.9, 0.6, -1.95), (0.02, 0.04, 0.1), "Amber", bev=0.008)
    box("MirrorFoot", (sx * 0.9, 0.985, -0.5), (0.05, 0.04, 0.09), "Trim", bev=0.01)
    box("MirrorArm", (sx * 0.96, 1.0, -0.51), (0.11, 0.025, 0.03), "Trim", bev=0.008)
    box("Mirror", (sx * 1.04, 1.01, -0.52), (0.15, 0.1, 0.085), "Paint", bev=0.03, segs=4)
    box("MirrorGlass", (sx * 1.04, 1.01, -0.475), (0.12, 0.075, 0.006), "Chrome")

BUMPER_SEC = [(0.0, -0.06), (0.035, -0.055), (0.05, 0.0), (0.04, 0.055), (0.0, 0.065), (-0.03, 0.0)]
STRIP_SEC = [(0.045, -0.018), (0.058, -0.012), (0.058, 0.012), (0.045, 0.018)]


def bumper(name, zsign):
    path = [(-0.92, 0.45, zsign * 2.05), (-0.91, 0.45, zsign * 2.2), (-0.86, 0.45, zsign * 2.3)]
    path += [(x, 0.45, zsign * 2.33) for x in (-0.7, -0.35, 0.0, 0.35, 0.7)]
    path += [(0.86, 0.45, zsign * 2.3), (0.91, 0.45, zsign * 2.2), (0.92, 0.45, zsign * 2.05)]
    if zsign < 0:
        path = list(reversed(path))
    ob = sweep(name, path, BUMPER_SEC, "Chrome")
    subsurf(ob, 1)
    smooth(ob, 60)
    sweep(name + "Strip", [(p[0], p[1] + 0.005, p[2]) for p in path], STRIP_SEC, "Rubber")
    return ob


bumper("FrontBumper", -1)
bumper("RearBumper", 1)
for sx in (-1, 1):
    box("BumperGuard", (sx * 0.32, 0.46, -2.39), (0.055, 0.17, 0.05), "Rubber", bev=0.015, segs=3)
box("FrontPlate", (0, 0.36, -2.36), (0.42, 0.105, 0.012), "Plate", bev=0.004)
text("PlateTextF", "TX 042", (0, 0.36, -2.367), 0.068, "front", "Ink")
ant = lathe("Antenna", [(0.0001, 0.6), (0.003, 0.6), (0.004, 0.0), (0.012, -0.01), (0.012, -0.02)],
            (0.82, 0.9, -1.05), 1, "Chrome", 8)
ant.rotation_euler = (0, math.radians(-90), 0)

# ---------------------------------------------------------------- arrière

for sx in (-1, 1):
    box("TailFrame", (sx * 0.6, 0.7, 2.29), (0.42, 0.17, 0.03), "Chrome", bev=0.01, segs=3)
    box("Taillamp", (sx * 0.62, 0.72, 2.302), (0.34, 0.09, 0.012), "Taillamp", bev=0.004)
    box("TailAmber", (sx * 0.62, 0.655, 2.302), (0.34, 0.04, 0.012), "Amber", bev=0.004)
    box("ReverseLamp", (sx * 0.43, 0.69, 2.303), (0.05, 0.13, 0.012), "Reverse", bev=0.004)
box("RearPlateRecess", (0, 0.6, 2.29), (0.46, 0.13, 0.02), "Trim", bev=0.006)
box("RearPlate", (0, 0.6, 2.3), (0.42, 0.105, 0.012), "Plate", bev=0.004)
text("PlateTextR", "TX 042", (0, 0.6, 2.308), 0.068, "back", "Ink")
box("TrunkLock", (0, 0.86, 2.285), (0.07, 0.03, 0.012), "Chrome", LID_OBJ["Trunk"], bev=0.005)

# ---------------------------------------------------------------- sous le capot, dans le coffre
box("EngineBlock", (0, 0.62, -1.45), (0.5, 0.24, 0.6), "Grille", bev=0.02)
box("ValveCover", (0, 0.755, -1.45), (0.36, 0.04, 0.5), "Chrome", bev=0.01)
for i in range(4):
    lathe("Plug", [(0.0001, 0.0), (0.012, 0.0), (0.012, 0.04), (0.0001, 0.05)], (0.22, 0.72, -1.65 + i * 0.13), 1, "Rubber", 8)
box("Radiator", (0, 0.62, -2.12), (1.2, 0.22, 0.05), "Grille")
box("Battery", (0.52, 0.6, -1.95), (0.24, 0.17, 0.16), "Trim", bev=0.01)
box("BatteryTerm", (0.52, 0.695, -1.95), (0.18, 0.02, 0.04), "Chrome")
box("WasherTank", (-0.55, 0.62, -1.9), (0.16, 0.2, 0.2), "Glass", bev=0.02)
box("TrunkMat", (0, 0.5, 1.99), (1.46, 0.02, 0.48), "Rubber")
spare = lathe("SpareTire", [(0.12, -0.08), (0.18, -0.08), (0.21, -0.05), (0.21, 0.05), (0.18, 0.08), (0.12, 0.08)],
              (-0.45, 0.59, 2.0), 1, "Rubber", 24)
spare.rotation_euler = (0, math.radians(90), 0)         # couchée à plat au fond de la malle
exh = lathe("Exhaust", [(0.0001, 0.0), (0.025, 0.0), (0.03, 0.01), (0.03, 0.2)], (0.5, 0.3, 2.15), 1, "Chrome", 12)
exh.rotation_euler = (0, 0, math.radians(-90))
box("FuelCap", (0.908, 0.78, 1.8), (0.008, 0.08, 0.1), "Chrome", bev=0.004)

# ---------------------------------------------------------------- lanterne TAXI

box("SignFeet", (0, ROOF + 0.02, 0.35), (0.46, 0.03, 0.12), "Trim", bev=0.008)
box("TaxiSign", (0, ROOF + 0.11, 0.35), (0.6, 0.14, 0.18), "TaxiSign", bev=0.035, segs=4)
text("SignTextF", "TAXI", (0, ROOF + 0.11, 0.258), 0.09, "front", "Ink")
text("SignTextR", "TAXI", (0, ROOF + 0.11, 0.442), 0.09, "back", "Ink")

# ---------------------------------------------------------------- damier, poignées, portière conducteur

CHECK = 0.065
for sx in (-1, 1):
    z = -0.47
    col = 0
    while z + CHECK <= 1.4:
        for row in range(2):
            cz = z + CHECK / 2
            if (col + row) % 2 or any(abs(cz - s) < CHECK / 2 + 0.005 for s in (-0.5, 0.42, 1.25)):
                continue
            box("Check", (sx * 0.91, 0.72 + row * CHECK, cz), (0.004, CHECK, CHECK), "Checker",
                parent=door_at(sx, cz))
        z += CHECK
        col += 1
    for z in (0.3, 1.12):
        box("Handle", (sx * 0.915, 0.88, z), (0.02, 0.03, 0.13), "Chrome", door_at(sx, z), bev=0.009, segs=3)

# ---------------------------------------------------------------- roues


def wheel(name, x, z):
    side = 1 if x > 0 else -1
    root = bpy.data.objects.new(name, None)
    scene.collection.objects.link(root)
    root.parent = ROOT
    root.location = G(x, WHEEL_Y, z)
    bpy.context.view_layer.update()
    c = (x, WHEEL_Y, z)
    W = 0.105
    tire = [(0.2, -W), (0.255, -W - 0.004), (0.295, -W + 0.01), (WHEEL_R, -W + 0.04), (WHEEL_R + 0.002, 0.0),
            (WHEEL_R, W - 0.04), (0.295, W - 0.01), (0.255, W + 0.004), (0.2, W)]
    smooth(lathe(name + "_Tire", tire, c, side, "Rubber", 32, root), 50)
    hub = [(0.2, W - 0.005), (0.19, W + 0.004), (0.17, W + 0.012), (0.13, W + 0.022), (0.09, W + 0.02),
           (0.06, W + 0.03), (0.035, W + 0.04), (0.0001, W + 0.042)]
    smooth(lathe(name + "_Hubcap", hub, c, side, "Hubcap", 32, root), 40)
    lathe(name + "_Center", [(0.036, W + 0.041), (0.03, W + 0.046), (0.0001, W + 0.047)], c, side, "Trim", 16, root)
    for i in range(10):                     # ailettes de l'enjoliveur (on les voit tourner)
        a = 2 * math.pi * i / 10
        box(name + "_Fin", (x + side * (W + 0.02), WHEEL_Y + math.sin(a) * 0.15, z + math.cos(a) * 0.15),
            (0.01, 0.012, 0.05), "Trim", parent=root, rot=(math.degrees(-a), 0, 0))
    lathe(name + "_Inner", [(0.0001, -W), (0.2, -W)], c, side, "Well", 16, root)
    return root


for nm, x, z in (("Wheel_FL", -TRACK_X, -WHEEL_Z), ("Wheel_FR", TRACK_X, -WHEEL_Z),
                 ("Wheel_RL", -TRACK_X, WHEEL_Z), ("Wheel_RR", TRACK_X, WHEEL_Z)):
    wheel(nm, x, z)

for zc in (-WHEEL_Z, WHEEL_Z):              # intérieur des passages de roue
    for sx in (-1, 1):
        lathe("Liner", [(ARCH_R - 0.012, 0.0), (ARCH_R - 0.012, 0.2)], (sx * 0.83, ARCH_Y, zc), -sx, "Well", 16,
              arc=(math.radians(-15), math.radians(195)))
box("Underbody", (0, SILL + 0.01, 0), (1.5, 0.02, 3.6), "Well")

# ---------------------------------------------------------------- nettoyage, export

for ob in CUTTERS:
    bpy.data.objects.remove(ob, do_unlink=True)
bpy.context.view_layer.update()
tris = 0
deps = bpy.context.evaluated_depsgraph_get()
for ob in scene.objects:
    if ob.type == "MESH":
        me = ob.evaluated_get(deps).to_mesh()
        me.calc_loop_triangles()
        tris += len(me.loop_triangles)
        ob.evaluated_get(deps).to_mesh_clear()
print("TRIANGLES", tris)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_apply=True, export_yup=True)
print("EXPORTED", OUT)

# ---------------------------------------------------------------- aperçus (Cycles)

if PREVIEW_DIR:
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    glass_quad("PrevWS", (0, ws_c[1], ws_c[0]), (1, 0, 0), tuple(ws_up), 1.6, 0.8)
    box("PrevCabin", (0, 0.8, 0.45), (1.6, 0.5, 1.8), None).data.materials.append(material("Dark", (0.03, 0.03, 0.03), 0, 0.9))
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.04, 0.05, 0.08, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.5
    scene.world = world
    floor = box("Floor", (0, GROUND - 0.01, 0), (40, 0.02, 40), None)
    floor.data.materials.append(material("Snow", (0.72, 0.74, 0.8), 0.0, 0.85))
    for loc, energy, size in (((-5, 5, 4), 900, 4), ((5, 3.5, -3), 500, 4), ((0, 7, 0), 300, 6), ((2, 1.5, 6), 300, 3)):
        ld = bpy.data.lights.new("L", "AREA")
        ld.energy = energy
        ld.size = size
        lo = bpy.data.objects.new("L", ld)
        scene.collection.objects.link(lo)
        lo.location = G(*loc)
        lo.rotation_mode = "QUATERNION"
        lo.rotation_quaternion = (G(0, 0.8, 0) - lo.location).to_track_quat("-Z", "Y")
    cam = bpy.data.objects.new("C", bpy.data.cameras.new("C"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = int(os.environ.get("TAXI_SAMPLES", "48"))
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    views = [("avant_3q", (-4.4, 1.7, -4.8), (0, 0.75, -0.2), 38),
             ("arriere_3q", (4.2, 1.9, 4.8), (0, 0.75, 0.2), 38),
             ("profil", (-7.5, 0.95, 0.0), (0, 0.8, 0.0), 45),
             ("roue_et_calandre", (-2.2, 0.75, -3.6), (-0.5, 0.55, -1.8), 45)]
    only = os.environ.get("TAXI_VIEWS", "")
    for nm, pos, at, lens in views:
        if only and nm not in only.split(","):
            continue
        cam.data.lens = lens
        cam.location = G(*pos)
        cam.rotation_mode = "QUATERNION"
        cam.rotation_quaternion = (G(*at) - cam.location).to_track_quat("-Z", "Y")
        scene.render.filepath = os.path.join(PREVIEW_DIR, "taxi_" + nm + ".png")
        bpy.ops.render.render(write_still=True)
        print("RENDERED", scene.render.filepath)
    if not only or "portieres" in only.split(","):
        for name, (sx, z0, z1) in DOOR_SPEC.items():          # aperçu : les quatre portières ouvertes
            DOOR_OBJ[name].rotation_euler = (0, 0, math.radians(-62 if sx < 0 else 62))
        LID_OBJ["Hood"].rotation_euler = (math.radians(55), 0, 0)      # capot levé, coffre ouvert
        LID_OBJ["Trunk"].rotation_euler = (math.radians(-65), 0, 0)
        for nm, pos, at in (("capot_ouvert", (-2.6, 2.4, -4.2), (0, 0.7, -1.5)),
                            ("coffre_ouvert", (1.8, 2.5, 4.4), (0, 0.6, 1.9)),
                            ("portieres_gauche", (-4.6, 2.0, -2.6), (0, 0.8, 0.3)),
                            ("portieres_droite", (4.4, 2.2, 3.4), (0, 0.8, 0.2))):
            cam.data.lens = 35
            cam.location = G(*pos)
            cam.rotation_mode = "QUATERNION"
            cam.rotation_quaternion = (G(*at) - cam.location).to_track_quat("-Z", "Y")
            scene.render.filepath = os.path.join(PREVIEW_DIR, "taxi_" + nm + ".png")
            bpy.ops.render.render(write_still=True)
            print("RENDERED", scene.render.filepath)
