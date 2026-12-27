"""Maniquí low poly + set de caballero sobre el esqueleto UE de Quaternius (65 huesos).

blender -b --factory-startup --python make_lowpoly.py -- <base_masculina.gltf> <salida.glb> [<base_femenina.gltf>]

Con el tercer argumento genera la versión femenina: todo se modela en coordenadas masculinas
y `female_fit` lo lleva al esqueleto femenino, así cada pieza encaja en los dos.

Del cuerpo base solo se usa el esqueleto. Cada parte es un "loft" de anillos, así que una
armadura es la misma forma con los radios algo mayores y encaja por construcción.
Blender: X = izquierda del personaje, -Y = frente, Z = arriba. Metros.
"""
import math
import os
import sys

import bmesh
import bpy
import mathutils
from mathutils.bvhtree import BVHTree

ARGS = sys.argv[sys.argv.index("--") + 1:]
LONGSWORD = "--longsword" in ARGS  # solo genera longsword.glb; no reexporta nada más
if LONGSWORD:
    ARGS.remove("--longsword")
BASE, OUT = ARGS[:2]
FEMALE = len(ARGS) > 2

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=BASE)
ARM = next(o for o in bpy.data.objects if o.type == "ARMATURE")


def heads(armature):
    return {b.name: armature.matrix_world @ b.head_local for b in armature.data.bones}


MALE_HEADS = heads(ARM)
if FEMALE:
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    bpy.ops.import_scene.gltf(filepath=ARGS[2])
    ARM = next(o for o in bpy.data.objects if o.type == "ARMATURE")
FEMALE_HEADS = heads(ARM)
for o in [o for o in bpy.data.objects if o.type == "MESH"]:
    bpy.data.objects.remove(o)

CHILD = {"pelvis": "spine_01", "spine_01": "spine_02", "spine_02": "spine_03", "spine_03": "neck_01",
         "neck_01": "Head"}
for s in "lr":
    CHILD.update({f"clavicle_{s}": f"upperarm_{s}", f"upperarm_{s}": f"lowerarm_{s}", f"lowerarm_{s}": f"hand_{s}",
                  f"hand_{s}": f"middle_01_{s}", f"middle_01_{s}": f"middle_02_{s}", f"thumb_01_{s}": f"thumb_02_{s}",
                  f"thigh_{s}": f"calf_{s}", f"calf_{s}": f"foot_{s}", f"foot_{s}": f"ball_{s}"})


def lerp_table(table, z):
    if z <= table[0][0]:
        return table[0][1]
    for (z0, a), (z1, b) in zip(table, table[1:]):
        if z <= z1:
            return a + (b - a) * (z - z0) / (z1 - z0)
    return table[-1][1]


# ancho del torso femenino respecto al masculino según la altura: cadera, cintura, pecho, hombros
WIDTH = [(0.86, 1.04), (0.95, 1.05), (1.10, 0.80), (1.23, 0.82), (1.35, 0.85), (1.49, 0.80), (1.56, 0.86)]
TORSO_BONES = ("pelvis", "spine_01", "spine_02", "spine_03")


def female_fit(co, weights):
    x, y, z = co
    total = sum(weights.values())
    torso = sum(v for b, v in weights.items() if b in TORSO_BONES or b.startswith(("thigh", "clavicle"))) / total
    if 0.86 <= z <= 1.56 and abs(x) < 0.24 and torso > 0.5 and weights.get("pelvis", 0) + sum(
            weights.get(b, 0) for b in TORSO_BONES[1:]) > 0 and not any(b.startswith("upperarm") for b in weights):
        x *= lerp_table(WIDTH, z)
        y = 0.01 + (y - 0.01) * 0.92
        if y < -0.02:
            y -= 0.017 * math.exp(-((z - 1.350) / 0.050) ** 2) * min(1.0, abs(x) / 0.035 + 0.55)
    head_w = weights.get("Head", 0) / total
    if head_w:
        k = 1.0 - 0.045 * head_w
        x, y, z = x * k, y * k, 1.60 + (z - 1.60) * k
    if weights.get("neck_01", 0) / total >= 0.5:
        x *= 0.88
    out = mathutils.Vector((x, y, z))
    offset = mathutils.Vector((0, 0, 0))
    for bone, value in weights.items():
        start = MALE_HEADS[bone]
        move = FEMALE_HEADS[bone] - start
        child = CHILD.get(bone)
        if child:
            axis = MALE_HEADS[child] - start
            along = max(0.0, min(1.0, (mathutils.Vector(co) - start).dot(axis) / axis.length_squared))
            move = move.lerp(FEMALE_HEADS[child] - MALE_HEADS[child], along)
        offset += move * (value / total)
    return tuple(out + offset)

COLORS = {
    "piel": (0.62, 0.36, 0.22), "tela": (0.09, 0.11, 0.16), "cuero": (0.15, 0.07, 0.03),
    "pelo": (0.07, 0.035, 0.015), "ojo": (0.01, 0.01, 0.012), "acero": (0.36, 0.39, 0.44),
    "acero_osc": (0.12, 0.13, 0.16), "rojo": (0.33, 0.025, 0.02), "oro": (0.55, 0.33, 0.05),
    "blanco": (0.75, 0.73, 0.68), "iris": (0.05, 0.11, 0.17), "labio": (0.36, 0.13, 0.10),
    "sombra": (0.42, 0.21, 0.13), "ropa": (0.20, 0.16, 0.11),
}
MATS = {}
for name, rgb in COLORS.items():
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.55 if name.startswith(("acero", "oro")) else 0.9
    bsdf.inputs["Metallic"].default_value = 0.25 if name.startswith(("acero", "oro")) else 0.0
    m.diffuse_color = (*rgb, 1.0)
    MATS[name] = m


class Part:
    """Una malla con skin: acumula anillos lofteados y los pesos de cada vértice."""

    def __init__(self, name):
        self.name, self.verts, self.weights, self.faces, self.fmats, self.solid = name, [], [], [], [], []

    def loft(self, axis, rings, mat, n=8, turn=0.5, caps=(True, True)):
        """Anillos elípticos para piezas sencillas: (posición en `axis`, c1, c2, r1, r2, pesos).

        axis "z": c1,r1 = X · c2,r2 = Y.  "x": Y y Z.  "y": X y Z.
        """
        loops, weights = [], []
        for pos, c1, c2, r1, r2, w in rings:
            loop = []
            for i in range(n):
                a = 2 * math.pi * (i + turn) / n - math.pi / 2
                u, v = c1 + r1 * math.cos(a), c2 + r2 * math.sin(a)
                loop.append({"z": (u, v, pos), "x": (pos, u, v), "y": (u, pos, v)}[axis])
            loops.append(loop)
            weights.append(w)
        self.shell(loops, weights, mat, caps)

    def shell(self, loops, w, mat, caps=(True, True)):
        """Une anillos con el mismo número de puntos.

        `w`: pesos (dict o función(x, y, z)) para todo, o una lista con uno por anillo.
        `mat`: material, o función(tramo, columna) -> material.
        """
        n, base = len(loops[0]), len(self.verts)
        of = mat if callable(mat) else (lambda i, j: mat)
        for i, loop in enumerate(loops):
            wi = w[i] if isinstance(w, list) else w
            for v in loop:
                self.verts.append(tuple(v))
                self.weights.append(wi(*v) if callable(wi) else wi)
        for i in range(len(loops) - 1):
            for j in range(n):
                self._face([base + i * n + j, base + i * n + (j + 1) % n,
                            base + (i + 1) * n + (j + 1) % n, base + (i + 1) * n + j], of(i, j))
        if caps[0]:
            self._face([base + j for j in range(n)][::-1], of(0, 0))
        if caps[1]:
            self._face([base + (len(loops) - 1) * n + j for j in range(n)], of(len(loops) - 2, 0))

    def mesh(self, verts, faces, w, mat, solid=True):
        base = len(self.verts)
        self.verts += [tuple(v) for v in verts]
        self.weights += [w(*v) if callable(w) else w for v in verts]
        for f in faces:
            self._face([base + i for i in f], mat, solid)

    def box(self, center, size, w, mat):
        (x, y, z), (sx, sy, sz) = center, (s / 2 for s in size)
        self.loft("z", [(z - sz, x, y, sx * 1.414, sy * 1.414, w), (z + sz, x, y, sx * 1.414, sy * 1.414, w)], mat, n=4)

    def _face(self, idx, mat, solid=True):
        self.faces.append(idx)
        self.fmats.append(mat)
        self.solid.append(solid)

    def build(self):
        mesh = bpy.data.meshes.new(self.name)
        verts = self.verts
        if FEMALE and self.name != "Sword":
            verts = [female_fit(v, w) for v, w in zip(verts, self.weights)]
        mesh.from_pydata(verts, [], self.faces)
        names = list(dict.fromkeys(self.fmats))
        for m in names:
            mesh.materials.append(MATS[m])
        for poly, m in zip(mesh.polygons, self.fmats):
            poly.material_index = names.index(m)
            poly.use_smooth = False
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bm.faces.ensure_lookup_table()
        # las calcomanías (abiertas) ya vienen orientadas; solo se recalculan los volúmenes
        bmesh.ops.recalc_face_normals(bm, faces=[f for f, solid in zip(bm.faces, self.solid) if solid])
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        for vi, w in enumerate(self.weights):
            total = sum(w.values())
            for bone, value in w.items():
                assert bone in ARM.data.bones, bone
                group = obj.vertex_groups.get(bone) or obj.vertex_groups.new(name=bone)
                group.add([vi], value / total, "REPLACE")
        obj.parent = ARM
        obj.modifiers.new("arm", "ARMATURE").object = ARM
        return obj


def W(*pairs):
    return {pairs[i]: pairs[i + 1] for i in range(0, len(pairs), 2)}


SIDES = (("l", 1), ("r", -1))
PARTS = []


def part(name):
    p = Part(name)
    PARTS.append(p)
    return p


def longsword():
    """Espada larga a dos manos. Origen en la mano derecha y hoja hacia +Z, como sword.glb."""
    p, none = Part("Longsword"), {}

    def ring(z, r, n=6):
        return [(r * math.cos(math.tau * i / n), r * math.sin(math.tau * i / n), z) for i in range(n)]

    # pomo pesado y facetado
    p.shell([ring(z, r) for z, r in ((-0.320, 0.013), (-0.306, 0.034), (-0.284, 0.036), (-0.265, 0.019))], none, "oro")
    # empuñadura de cuero para dos manos, con anillo de metal entre ambas
    grip = ((-0.265, 0.0185), (-0.116, 0.0170), (-0.104, 0.0230), (-0.082, 0.0230), (-0.070, 0.0175), (0.074, 0.0185))
    p.shell([ring(z, r) for z, r in grip], none, lambda i, j: "acero" if 1 <= i <= 3 else "cuero", caps=(False, False))
    # cruz ancha, con los brazos cayendo hacia la hoja
    p.shell([[(-t, y, z - h), (t, y, z - h), (t, y, z + h), (-t, y, z + h)] for y, z, t, h in (
        (-0.165, 0.128, 0.010, 0.010), (-0.095, 0.094, 0.013, 0.013), (0.0, 0.092, 0.027, 0.022),
        (0.095, 0.094, 0.013, 0.013), (0.165, 0.128, 0.010, 0.010))], none, "oro")
    # hoja: filos, vaceo central hundido y arista que reaparece hacia la punta
    rows = ((0.104, 0.0425, 0.0130, 0.10), (0.170, 0.0400, 0.0125, 0.05), (0.600, 0.0355, 0.0110, 0.05),
            (0.800, 0.0305, 0.0095, 0.40), (0.930, 0.0200, 0.0070, 1.00))
    blade = [[(0, -w, z), (t, -w * 0.34, z), (t * core, 0, z), (t, w * 0.34, z),
              (0, w, z), (-t, w * 0.34, z), (-t * core, 0, z), (-t, -w * 0.34, z)] for z, w, t, core in rows]
    base = len(p.verts)
    p.shell(blade, none, "acero", caps=(False, False))
    tip, last = len(p.verts), base + 8 * (len(rows) - 1)
    p.verts.append((0.0, 0.0, 1.020))
    p.weights.append(none)
    for j in range(8):
        p._face([last + j, last + (j + 1) % 8, tip], "acero")
    obj = p.build()
    obj.parent = None
    obj.modifiers.clear()
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT.replace("lowpoly_male", "longsword"), export_format="GLB",
                              use_selection=True, export_animations=False, export_yup=True)
    obj.data.calc_loop_triangles()
    print("TRIS Longsword", len(obj.data.loop_triangles))


if LONGSWORD:
    longsword()
    print("OK", OUT.replace("lowpoly_male", "longsword"))
    sys.exit(0)


def mix(table, z):
    """Interpola pesos de hueso por altura: [(z, {hueso: peso}), ...]."""
    if z <= table[0][0]:
        return dict(table[0][1])
    for (z0, a), (z1, b) in zip(table, table[1:]):
        if z <= z1:
            k = (z - z0) / (z1 - z0)
            out = {bone: v * (1 - k) for bone, v in a.items()}
            for bone, v in b.items():
                out[bone] = out.get(bone, 0.0) + v * k
            return {bone: v for bone, v in out.items() if v > 0.001}
    return dict(table[-1][1])


def clamp01(x):
    return max(0.0, min(1.0, x))


# ── Torso ─────────────────────────────────────────────────────────────────
# (z, medio ancho, y de: esternón, pectoral, costado delantero, costado, costado trasero, dorsal, columna)
TORSO = [
    (0.870, 0.108, -0.052, -0.060, -0.042, 0.030, 0.098, 0.112, 0.108),
    (0.935, 0.168, -0.076, -0.082, -0.058, 0.030, 0.112, 0.146, 0.124),
    (1.000, 0.155, -0.080, -0.082, -0.056, 0.024, 0.095, 0.116, 0.100),
    (1.038, 0.143, -0.080, -0.082, -0.054, 0.018, 0.084, 0.101, 0.087),
    (1.095, 0.128, -0.080, -0.083, -0.052, 0.012, 0.070, 0.086, 0.072),
    (1.190, 0.142, -0.094, -0.097, -0.062, 0.004, 0.072, 0.093, 0.076),
    (1.285, 0.172, -0.102, -0.108, -0.074, 0.004, 0.086, 0.112, 0.088),
    (1.322, 0.184, -0.112, -0.138, -0.090, 0.004, 0.090, 0.119, 0.092),
    (1.395, 0.204, -0.112, -0.136, -0.096, 0.006, 0.094, 0.124, 0.096),
    (1.455, 0.202, -0.090, -0.108, -0.080, 0.012, 0.092, 0.118, 0.094),
    (1.502, 0.172, -0.060, -0.068, -0.046, 0.028, 0.092, 0.106, 0.096),
    (1.548, 0.080, -0.032, -0.032, -0.012, 0.034, 0.072, 0.084, 0.080),
]
if FEMALE:  # sin placas de pectoral: el volumen lo pone female_fit; cadera y glúteo más llenos
    TORSO = [(z, w, fc, (fc + p) / 2 if 1.3 < z < 1.47 else p, fs, c,
              bs * (1.05 if z < 1.0 else 1), b - (0.010 if 1.25 < z < 1.47 else -0.006 if z < 1.0 else 0), bc)
             for z, w, fc, p, fs, c, bs, b, bc in TORSO]

SPINE = [(0.950, {"pelvis": 1}), (1.095, {"spine_01": 1}), (1.190, {"spine_01": 0.35, "spine_02": 0.65}),
         (1.285, {"spine_02": 0.6, "spine_03": 0.4}), (1.350, {"spine_03": 1}), (1.500, {"spine_03": 1}),
         (1.545, {"spine_03": 0.6, "neck_01": 0.4})]


def torso_w(x, y, z):
    """La columna por altura; arriba los lados siguen a la clavícula y abajo al muslo de su lado."""
    w = mix(SPINE, z)
    side = "l" if x >= 0 else "r"
    cl = clamp01((abs(x) - 0.085) / 0.11) * clamp01((z - 1.36) / 0.09) * 0.6
    th = clamp01(abs(x) / 0.13) * clamp01((0.985 - z) / 0.10) * 0.55
    for bone, share in ((f"clavicle_{side}", cl), (f"thigh_{side}", th)):
        if share > 0.001:
            w = {b: v * (1 - share) for b, v in w.items()}
            w[bone] = share
    return w


def torso_row(z):
    for a, b in zip(TORSO, TORSO[1:]):
        if z <= b[0]:
            k = clamp01((z - a[0]) / (b[0] - a[0]))
            return tuple(a[i] + (b[i] - a[i]) * k for i in range(9))
    return TORSO[-1]


def torso_ring(row, grow=0.0, keel=0.0):
    """12 puntos del torso, separados `grow` del cuerpo; `keel` saca la arista central (petos)."""
    z, w, fc, p, fs, c, bs, b, bc = row
    half = [(0.0, fc - grow - keel), (0.46, p - grow), (0.84, fs - grow * 0.8), (1.0, c),
            (0.85, bs + grow * 0.8), (0.45, b + grow), (0.0, bc + grow)]
    pts = [(f * (w + grow), y, z) for f, y in half]
    return pts + [(-x, y, z) for x, y, z in pts[-2:0:-1]]


def torso_shell(p, heights, grow, mat, keel=0.0, caps=(True, True), w=torso_w):
    grows = grow if isinstance(grow, list) else [grow] * len(heights)
    p.shell([torso_ring(torso_row(z), g, keel) for z, g in zip(heights, grows)], w, mat, caps)


def body_cloth(i, j):
    """Ropa interior y piel: son zonas de color de la misma malla, sin cáscaras encima."""
    z = (BODY_HEIGHTS[i] + BODY_HEIGHTS[min(i + 1, len(BODY_HEIGHTS) - 1)]) / 2
    if z < 1.038:
        return "tela" if z > 1.0 else "ropa"
    if FEMALE and 1.285 < z < 1.455:
        return "tela" if z < 1.322 else "ropa"
    if FEMALE and 1.455 < z < 1.51:
        return "ropa"  # cuello alto: borde superior recto y cobertura completa
    return "piel"


# relieve: altura -> (dy de la línea media, del pectoral, del dorsal y de la columna). +y va hacia la espalda.
RELIEF = {
    1.095: (0.006, 0.000, 0.000, 0.012),
    1.145: (0.002, -0.008, 0.001, 0.014),
    1.190: (0.014, 0.001, 0.002, 0.017),
    1.238: (0.002, -0.009, 0.002, 0.017),
    1.285: (0.016, 0.014, 0.003, 0.019),
    1.322: (0.012, -0.010, 0.005, 0.019),
    1.395: (0.016, -0.004, 0.014, 0.021),
    1.455: (0.006, 0.000, 0.013, 0.018),
    1.482: (-0.004, -0.013, 0.006, 0.008),
    1.502: (0.002, 0.008, 0.000, 0.000),
}
BODY_HEIGHTS = sorted([r[0] for r in TORSO] + [1.145, 1.238, 1.482])


def body_ring(z):
    ring = torso_ring(torso_row(z))
    front, pec, back, spine = (v * (0.4 if FEMALE else 1.0) for v in RELIEF.get(z, (0, 0, 0, 0)))
    for i, dy in ((0, front), (1, pec), (11, pec), (5, back), (7, back), (6, -spine)):
        x, y, h = ring[i]
        ring[i] = (x, y + dy, h)
    return ring


torso = part("Body_torso")
torso.shell([body_ring(z) for z in BODY_HEIGHTS], torso_w, body_cloth)
neck_r = 0.051 if FEMALE else 0.068
torso.loft("z", [
    (1.515, 0, 0.026, neck_r * 1.10, neck_r, W("spine_03", 0.3, "neck_01", 0.7)),
    (1.570, 0, 0.014, neck_r * 0.94, neck_r * 0.94, W("neck_01", 1)),
    (1.645, 0, 0.012, neck_r * 0.92, neck_r * 0.94, W("neck_01", 0.35, "Head", 0.65)),
], "piel", n=10, caps=(False, False))

# ── Cabeza ────────────────────────────────────────────────────────────────
H = W("Head", 1)
CENTER_Y = 0.008
# (z, medio ancho, y de: línea media, junto a la nariz, fin del ojo, pómulo, lateral, nuca)
HEAD = [
    (1.598, 0.040, -0.090, -0.086, -0.070, -0.048, -0.012, 0.030),
    (1.620, 0.068, -0.108, -0.102, -0.082, -0.053, -0.006, 0.056),
    (1.645, 0.083, -0.101, -0.099, -0.083, -0.054, -0.002, 0.078),
    (1.668, 0.089, -0.102, -0.097, -0.083, -0.056, 0.000, 0.094),
    (1.696, 0.098, -0.101, -0.095, -0.093, -0.068, 0.000, 0.106),
    (1.718, 0.096, -0.098, -0.088, -0.085, -0.066, 0.000, 0.112),
    (1.744, 0.099, -0.113, -0.111, -0.103, -0.076, 0.000, 0.116),
    (1.780, 0.101, -0.107, -0.103, -0.090, -0.062, 0.004, 0.116),
    (1.818, 0.089, -0.085, -0.081, -0.068, -0.043, 0.008, 0.100),
    (1.844, 0.058, -0.048, -0.045, -0.034, -0.016, 0.012, 0.068),
]

# jaw/chin: ancho; cheek: pómulo; hollow: mejilla hundida; eye: (medio ancho, alto); brow: (grosor, ceño, arco)
FACES = {
    "joven": dict(jaw=1.02, chin=1.05, cheek=1.00, hollow=0.000, eye=(0.0200, 0.0150), brow=(0.0100, 0.003, 0.004),
                  nose=(0.024, 0.016), mouth=0.027, lip=1.0),
    "duro": dict(jaw=1.17, chin=1.55, cheek=1.03, hollow=0.000, eye=(0.0190, 0.0118), brow=(0.0145, 0.010, 0.001),
                 nose=(0.027, 0.022), mouth=0.032, lip=0.8, scar=True),
    "veterano": dict(jaw=1.06, chin=1.15, cheek=1.07, hollow=0.016, eye=(0.0185, 0.0108), brow=(0.0120, 0.002, -0.001),
                     nose=(0.034, 0.017), mouth=0.029, lip=0.75, lines=True),
    "fino": dict(jaw=0.83, chin=0.55, cheek=1.01, hollow=0.003, eye=(0.0215, 0.0172), brow=(0.0068, -0.002, 0.008),
                 nose=(0.020, 0.012), mouth=0.023, lip=1.1),
}
if FEMALE:
    FACES = {
        "joven": dict(jaw=0.87, chin=0.80, cheek=1.00, hollow=0.002, eye=(0.0215, 0.0175), brow=(0.0062, 0.001, 0.006),
                      nose=(0.018, 0.012), mouth=0.026, lip=1.4),
        "duro": dict(jaw=1.00, chin=1.10, cheek=1.03, hollow=0.004, eye=(0.0205, 0.0138), brow=(0.0085, 0.008, 0.003),
                     nose=(0.022, 0.015), mouth=0.028, lip=1.15, scar=True),
        "veterano": dict(jaw=0.93, chin=0.95, cheek=1.07, hollow=0.012, eye=(0.0195, 0.0132),
                         brow=(0.0070, 0.000, 0.003), nose=(0.026, 0.013), mouth=0.027, lip=1.05, lines=True),
        "fino": dict(jaw=0.79, chin=0.60, cheek=0.98, hollow=0.002, eye=(0.0220, 0.0195), brow=(0.0048, -0.003, 0.009),
                     nose=(0.015, 0.010), mouth=0.023, lip=1.65),
    }


def head_rows(f):
    rows = []
    for i, (z, w, y0, y1, y2, y3, y4, yb) in enumerate(HEAD):
        w *= {0: f["chin"], 1: (f["chin"] + f["jaw"]) / 2, 2: f["jaw"], 3: (1 + f["jaw"]) / 2}.get(i, 1.0)
        if i == 4:
            w *= f["cheek"]
        if i in (2, 3):
            y2 += f["hollow"]
            y3 += f["hollow"]
        rows.append((z, w, y0, y1, y2, y3, y4, yb))
    return rows


def head_ring(row, grow=1.0):
    """16 puntos de la cabeza, escalados `grow` desde su eje."""
    z, w, y0, y1, y2, y3, y4, yb = row
    half = [(0.0, y0), (0.36, y1), (0.70, y2), (0.91, y3), (1.0, y4),
            (0.95, yb - 0.064), (0.74, yb - 0.026), (0.40, yb - 0.005), (0.0, yb)]
    pts = [(f * w, y) for f, y in half] + [(-f * w, y) for f, y in half[-2:0:-1]]
    return [(x * grow, CENTER_Y + (y - CENTER_Y) * grow, z) for x, y in pts]


def surface_of(rows):
    """Devuelve función(x, z) -> y de la cara, para pegar los rasgos a la piel."""
    loops = [head_ring(r) for r in rows]
    n = len(loops[0])
    verts = [v for loop in loops for v in loop]
    faces = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j]
             for i in range(len(loops) - 1) for j in range(n)]
    tree = BVHTree.FromPolygons(verts, faces)

    def front(x, z):
        hit = tree.ray_cast(mathutils.Vector((x, -1.0, z)), mathutils.Vector((0, 1, 0)))[0]
        return hit.y if hit else -0.09

    return front


def decal(p, front, pts, lift, mat):
    """Polígono pegado a la cara: `pts` (x, z) en sentido antihorario visto de frente."""
    verts = [(x, front(x, z) - lift, z) for x, z in pts]
    p.mesh(verts, [list(range(len(verts)))], H, mat, solid=False)


def ribbon(p, front, top, bottom, lift, mat):
    """Tira pegada a la cara entre dos polilíneas (x, z) con los mismos puntos, de izquierda a derecha."""
    n = len(top)
    verts = [(x, front(x, z) - lift, z) for x, z in bottom] + [(x, front(x, z) - lift, z) for x, z in top]
    p.mesh(verts, [[i, i + 1, n + i + 1, n + i] for i in range(n - 1)], H, mat, solid=False)


def face_variant(name, f):
    p = part(f"Face_{name}")
    rows = head_rows(f)
    p.shell([head_ring(r) for r in rows], H, "piel")
    front = surface_of(rows)
    (ew, eh), ez = f["eye"], 1.717
    for s in (1, -1):
        ex = s * 0.040

        def at(u, v):  # u hacia fuera, v hacia arriba
            return (ex + s * u, ez + v)

        # el ojo vive en un plano inclinado por delante de la cuenca: así las capas no se cruzan
        y_in, y_out = front(*at(-ew, 0)), front(*at(ew, 0))

        def flat(u):
            return y_in + (y_out - y_in) * (u + ew) / (2 * ew)

        bulge = max(flat(u) - front(*at(u, v)) for u in (-ew, -ew / 2, 0, ew / 2, ew) for v in (-eh / 2, 0, eh / 2))

        def poly(pts, lift, mat):
            verts = [(at(u, v)[0], flat(u) - bulge - lift + 0.0022, at(u, v)[1]) for u, v in pts]
            p.mesh(verts if s > 0 else verts[::-1], [list(range(len(verts)))], H, mat, solid=False)

        def band(top, bottom, lift, mat):
            top, bottom = [at(*q) for q in top], [at(*q) for q in bottom]
            if s < 0:
                top, bottom = top[::-1], bottom[::-1]
            ribbon(p, front, top, bottom, lift, mat)

        poly([(-ew, -eh * 0.05), (-ew * 0.45, -eh * 0.50), (ew * 0.50, -eh * 0.45), (ew, eh * 0.10),
              (ew * 0.45, eh * 0.55), (-ew * 0.40, eh * 0.52)], 0.0030, "blanco")
        r = min(eh * 0.55, 0.0100)
        poly([(-r, -r * 0.35), (-r * 0.5, -r * 0.90), (r * 0.5, -r * 0.90), (r, -r * 0.35), (r, r * 0.55),
              (r * 0.5, r), (-r * 0.5, r), (-r, r * 0.55)], 0.0042, "iris")
        poly([(-r * 0.45, -r * 0.45), (r * 0.45, -r * 0.45), (r * 0.45, r * 0.55), (-r * 0.45, r * 0.55)], 0.0050, "ojo")
        poly([(-r * 0.65, r * 0.25), (-r * 0.15, r * 0.25), (-r * 0.15, r * 0.75), (-r * 0.65, r * 0.75)], 0.0058, "blanco")
        lid = eh * 0.55
        flick = 0.005 if FEMALE else 0.001
        band([(-ew * 1.05, 0.002), (-ew * 0.40, lid + 0.0040), (ew * 0.45, lid + 0.0045), (ew + flick, eh * 0.10 + 0.006)],
             [(-ew, -0.001), (-ew * 0.40, lid - 0.0010), (ew * 0.45, lid - 0.0005), (ew, eh * 0.10 - 0.001)],
             0.0062 if FEMALE else 0.0055, "ojo" if FEMALE else "sombra")
        thick, frown, arch = f["brow"]
        bz = 0.021 + eh * 0.30
        xs = [-0.028, -0.008, 0.012, 0.028]
        zs = [bz - frown, bz - frown * 0.25 + arch * 0.6, bz + arch, bz + arch * 0.2]
        band([(x, z + thick * k) for x, z, k in zip(xs, zs, (0.85, 1.0, 0.85, 0.35))],
             [(x, z) for x, z in zip(xs, zs)], 0.0075, "pelo")
        # oreja
        w_ear = rows[4][1]
        p.loft("x", [(s * (w_ear - 0.012), 0.012, 1.708, 0.016, 0.028, H),
                     (s * (w_ear + 0.006), 0.020, 1.712, 0.023, 0.036, H),
                     (s * (w_ear + 0.014), 0.022, 1.714, 0.012, 0.022, H)], "piel", n=6, caps=(False, True))
        if f.get("lines"):
            # surcos de la nariz a la boca, ojeras y arrugas de la frente
            for pts in ([(0.045, 1.634), (0.050, 1.636), (0.029, 1.669), (0.021, 1.668)],
                        [(0.028, 1.698), (0.052, 1.696), (0.051, 1.699), (0.029, 1.701)],
                        [(0.006, 1.776), (0.058, 1.772), (0.058, 1.776), (0.006, 1.780)]):
                pts = [(s * x, z) for x, z in pts]
                decal(p, front, pts if s > 0 else pts[::-1], 0.005, "sombra")

    long, wide = f["nose"]
    bridge = [(0.0045, front(0, 1.732) - 0.005, 1.732), (-0.0045, front(0, 1.732) - 0.005, 1.732)]
    tip = [(wide * 0.38, front(0, 1.682) - long, 1.682), (-wide * 0.38, front(0, 1.682) - long, 1.682)]
    wing = [(wide, front(wide, 1.672) - long * 0.28, 1.672), (-wide, front(wide, 1.672) - long * 0.28, 1.672)]
    base = [(wide * 0.8, front(wide, 1.668) + 0.006, 1.667), (-wide * 0.8, front(wide, 1.668) + 0.006, 1.667)]
    root = [(0.012, front(0.012, 1.728) + 0.004, 1.728), (-0.012, front(0.012, 1.728) + 0.004, 1.728)]
    under = (0.0, front(0, 1.668) - long * 0.4, 1.667)
    p.mesh(bridge + tip + wing + base + root + [under],
           [[1, 0, 2, 3], [0, 8, 4, 2], [9, 1, 3, 5], [8, 6, 4], [9, 5, 7], [2, 4, 10], [3, 2, 10], [5, 3, 10],
            [4, 6, 10], [7, 5, 10]], H, "piel")

    m, k = f["mouth"], f["lip"]
    mz = 1.646
    # labio superior en arco, línea de la boca y labio inferior
    ribbon(p, front, [(-m, mz), (-m * 0.4, mz + 0.006 * k), (0, mz + 0.0035 * k), (m * 0.4, mz + 0.006 * k), (m, mz)],
           [(-m, mz - 0.001), (-m * 0.4, mz - 0.0015), (0, mz - 0.001), (m * 0.4, mz - 0.0015), (m, mz - 0.001)],
           0.0040, "labio")
    ribbon(p, front, [(-m * 1.05, mz), (-m * 0.4, mz - 0.0012), (m * 0.4, mz - 0.0012), (m * 1.05, mz)],
           [(-m, mz - 0.0015), (-m * 0.4, mz - 0.0042), (m * 0.4, mz - 0.0042), (m, mz - 0.0015)], 0.0048, "sombra")
    ribbon(p, front, [(-m * 0.72, mz - 0.0038), (0, mz - 0.0038), (m * 0.72, mz - 0.0038)],
           [(-m * 0.42, mz - 0.004 - 0.0065 * k), (0, mz - 0.004 - 0.0075 * k), (m * 0.42, mz - 0.004 - 0.0065 * k)],
           0.0038, "labio" if FEMALE else "sombra")
    if f.get("scar"):
        decal(p, front, [(0.050, 1.780), (0.054, 1.779), (0.047, 1.754), (0.044, 1.755)][::-1], 0.009, "labio")
        decal(p, front, [(0.043, 1.702), (0.047, 1.702), (0.036, 1.674), (0.033, 1.675)][::-1], 0.004, "labio")


for name, spec in FACES.items():
    face_variant(name, spec)

# ── Pelo ──
SCALP = head_rows(dict(jaw=1.0, chin=1.0, cheek=1.0, hollow=0.0))
SKULL = mathutils.Vector((0.0, CENTER_Y, 1.730))


def scalp_row(z):
    z = max(SCALP[0][0], min(SCALP[-1][0], z))
    for a, b in zip(SCALP, SCALP[1:]):
        if z <= b[0]:
            k = (z - a[0]) / (b[0] - a[0])
            return tuple(a[i] + (b[i] - a[i]) * k for i in range(8))
    return SCALP[-1]


def cap(p, hairline, grow=1.08, lift=0.016, w=H):
    """Casquete: `hairline` = altura del borde en las columnas 0 (frente) a 8 (nuca)."""
    edge = hairline + hairline[-2:0:-1]
    low = [head_ring(scalp_row(z), grow)[j] for j, z in enumerate(edge)]
    nape = [head_ring(scalp_row(max(z + 0.030, 1.744)), grow + 0.025)[j] for j, z in enumerate(edge)]
    mid = [head_ring(scalp_row(max(z + 0.040, 1.794)), grow + 0.025)[j] for j, z in enumerate(edge)]
    top = [(x, y, z + lift * 0.7) for x, y, z in head_ring(scalp_row(1.826), grow + 0.01)]
    crown = [(x, y, 1.850 + lift) for x, y, _ in head_ring(scalp_row(1.840), 0.62)]
    p.shell([low, nape, mid, top, crown], w, "pelo", caps=(False, True))


def lock(p, path, width, thick=None, w=H, mat="pelo", under=0.5):
    """Mechón: sección en rombo que se afina hasta la punta. `path` son puntos; `width` uno por punto menos la punta."""
    pts = [mathutils.Vector(q) for q in path]
    thick = thick or [v * 0.6 for v in width]
    loops = []
    for i, (wid, th) in enumerate(zip(width, thick)):
        tangent = (pts[i + 1] - pts[max(i - 1, 0)]).normalized()
        out = pts[i] - SKULL
        out = (out - tangent * out.dot(tangent)).normalized()
        side = tangent.cross(out).normalized()
        loops.append([pts[i] + side * wid, pts[i] + out * th, pts[i] - side * wid, pts[i] - out * th * under])
    base = len(p.verts)
    p.shell(loops, w, mat, caps=(True, False))
    last = base + (len(loops) - 1) * 4
    tip = len(p.verts)
    p.verts.append(tuple(pts[-1]))
    p.weights.append(w(*pts[-1]) if callable(w) else w)
    for j in range(4):
        p._face([last + j, last + (j + 1) % 4, tip], mat)


def mirrored(p, path, width, **kw):
    lock(p, path, width, **kw)
    lock(p, [(-x, y, z) for x, y, z in path], width, **kw)


def long_weights(x, y, z):
    k = max(0.0, min(1.0, (1.66 - z) / 0.16))
    return {"Head": 1.0 - 0.8 * k, "spine_03": 0.8 * k + 1e-4}


# corto: corte de guerrero, flequillo desordenado hacia un lado
p = part("Hair_corto")
cap(p, [1.788, 1.790, 1.783, 1.772, 1.738, 1.722, 1.690, 1.668, 1.664], grow=1.06, lift=0.010)
for x, dx, z, size in [(-0.064, 0.012, 1.806, 0.024), (-0.030, 0.024, 1.820, 0.030), (0.008, 0.030, 1.824, 0.032),
                       (0.046, 0.024, 1.812, 0.028)]:
    lock(p, [(x - dx * 0.4, -0.084, z + 0.022), (x + dx * 0.3, -0.116, z + 0.006), (x + dx, -0.113, z - 0.028)],
         [size, size * 0.8], under=1.3)
for path, width in [([(-0.035, 0.030, 1.854), (-0.012, -0.040, 1.862), (0.030, -0.100, 1.836)], [0.038, 0.030]),
                    ([(0.022, 0.056, 1.850), (0.046, 0.000, 1.858), (0.076, -0.060, 1.832)], [0.036, 0.026]),
                    ([(-0.028, 0.092, 1.830), (-0.062, 0.036, 1.850), (-0.090, -0.026, 1.822)], [0.036, 0.026])]:
    lock(p, path, width, thick=[0.016, 0.014], under=1.3)
mirrored(p, [(0.094, -0.040, 1.790), (0.106, -0.022, 1.750), (0.097, -0.040, 1.708)], [0.022, 0.014], under=1.2)

# peinado: tupé alto echado hacia atrás y lados rapados
p = part("Hair_peinado")
cap(p, [1.792, 1.792, 1.786, 1.768, 1.730, 1.715, 1.690, 1.665, 1.660], grow=1.045, lift=0.004)
for x, height, size in [(-0.052, 0.020, 0.028), (-0.012, 0.044, 0.034), (0.030, 0.038, 0.032), (0.064, 0.014, 0.024)]:
    lock(p, [(x * 0.8, -0.092, 1.806), (x * 0.9 + 0.008, -0.118, 1.850 + height * 0.7),
             (x + 0.014, -0.040, 1.872 + height), (x + 0.008, 0.055, 1.866 + height * 0.3),
             (x * 0.8, 0.112, 1.816)], [size, size * 1.15, size * 1.15, size * 0.8], thick=[0.018, 0.024, 0.024, 0.018], under=1.6)
mirrored(p, [(0.076, -0.072, 1.816), (0.092, -0.010, 1.822), (0.086, 0.070, 1.800), (0.040, 0.128, 1.730)],
         [0.026, 0.030, 0.026], under=1.3)

# media: melena en capas hasta la mandíbula
p = part("Hair_media")
cap(p, [1.790, 1.786, 1.772, 1.745, 1.700, 1.670, 1.660, 1.655, 1.650], grow=1.085)
mirrored(p, [(0.050, -0.098, 1.846), (0.098, -0.096, 1.780), (0.114, -0.070, 1.700), (0.088, -0.078, 1.626)],
         [0.026, 0.034, 0.024])
mirrored(p, [(0.084, -0.030, 1.846), (0.124, -0.012, 1.760), (0.130, 0.004, 1.680), (0.112, -0.020, 1.600)],
         [0.032, 0.040, 0.030])
mirrored(p, [(0.074, 0.050, 1.846), (0.114, 0.074, 1.750), (0.120, 0.078, 1.670), (0.128, 0.050, 1.596)],
         [0.038, 0.046, 0.034])
mirrored(p, [(0.030, 0.092, 1.840), (0.050, 0.138, 1.750), (0.056, 0.138, 1.665), (0.070, 0.112, 1.590)],
         [0.042, 0.050, 0.036])
lock(p, [(0.0, 0.110, 1.800), (0.0, 0.146, 1.700), (0.0, 0.110, 1.588)], [0.048, 0.042])
lock(p, [(0.030, -0.060, 1.872), (-0.020, -0.122, 1.836), (-0.066, -0.118, 1.772)], [0.038, 0.030])

# largo: cascada hasta media espalda
p = part("Hair_largo")
cap(p, [1.792, 1.786, 1.772, 1.745, 1.705, 1.680, 1.665, 1.660, 1.655], grow=1.085)
mirrored(p, [(0.046, -0.100, 1.848), (0.100, -0.092, 1.776), (0.112, -0.064, 1.680), (0.118, -0.062, 1.570),
             (0.086, -0.096, 1.470)], [0.026, 0.032, 0.030, 0.022], w=long_weights)
mirrored(p, [(0.080, -0.020, 1.848), (0.124, 0.006, 1.750), (0.132, 0.030, 1.640), (0.140, 0.040, 1.540),
             (0.128, 0.034, 1.456)], [0.034, 0.042, 0.044, 0.032], w=long_weights)
mirrored(p, [(0.052, 0.074, 1.846), (0.084, 0.126, 1.740), (0.086, 0.140, 1.620), (0.092, 0.150, 1.500),
             (0.072, 0.158, 1.408)], [0.040, 0.052, 0.056, 0.040], thick=[0.018, 0.024, 0.022, 0.018], w=long_weights)
lock(p, [(0.0, 0.092, 1.842), (0.0, 0.152, 1.690), (0.0, 0.166, 1.500), (0.0, 0.158, 1.375)],
     [0.044, 0.064, 0.048], thick=[0.016, 0.020, 0.014], w=long_weights)

# coleta: tirante, con cola alta y abundante
p = part("Hair_coleta")
cap(p, [1.794, 1.792, 1.786, 1.766, 1.722, 1.712, 1.690, 1.668, 1.662], grow=1.055, lift=0.008)
p.loft("y", [(0.092, 0.0, 1.822, 0.040, 0.040, H), (0.130, 0.0, 1.826, 0.036, 0.036, H)], "cuero", n=8,
       caps=(False, False))
lock(p, [(0.0, 0.112, 1.824), (0.0, 0.196, 1.836), (0.0, 0.238, 1.760), (0.006, 0.224, 1.650), (0.020, 0.186, 1.540)],
     [0.032, 0.062, 0.062, 0.040], thick=[0.030, 0.046, 0.044, 0.028])
mirrored(p, [(0.010, 0.118, 1.816), (0.050, 0.180, 1.792), (0.064, 0.196, 1.708), (0.050, 0.176, 1.612)],
         [0.024, 0.036, 0.028])
mirrored(p, [(0.078, -0.078, 1.824), (0.108, -0.072, 1.756), (0.092, -0.096, 1.686)], [0.018, 0.012])
lock(p, [(0.020, -0.084, 1.852), (-0.040, -0.122, 1.824), (-0.084, -0.104, 1.770)], [0.030, 0.022])

# moño: recogido alto con dos mechones sueltos
p = part("Hair_mono")
cap(p, [1.794, 1.792, 1.786, 1.766, 1.722, 1.710, 1.690, 1.668, 1.662], grow=1.06, lift=0.010)
p.loft("z", [(1.850, 0, 0.050, 0.038, 0.038, H), (1.880, 0, 0.060, 0.070, 0.068, H),
             (1.925, 0, 0.066, 0.062, 0.060, H), (1.950, 0, 0.068, 0.026, 0.026, H)], "pelo", n=10)
p.loft("z", [(1.856, 0, 0.052, 0.050, 0.050, H), (1.872, 0, 0.056, 0.062, 0.062, H)], "cuero", n=10,
       caps=(False, False))
mirrored(p, [(0.070, -0.092, 1.820), (0.104, -0.092, 1.750), (0.100, -0.092, 1.690), (0.086, -0.094, 1.636)],
         [0.016, 0.016, 0.010])
lock(p, [(-0.030, -0.070, 1.856), (0.030, -0.120, 1.830), (0.082, -0.106, 1.776)], [0.034, 0.024])

# cresta: lados rapados al ras y púas grandes
p = part("Hair_cresta")
cap(p, [1.796, 1.796, 1.790, 1.768, 1.728, 1.718, 1.698, 1.678, 1.672], grow=1.035, lift=0.006)
for base, mid, tip, size in [
        ((-0.094, 1.812), (-0.128, 1.880), (-0.118, 1.930), 0.026), ((-0.058, 1.838), (-0.082, 1.930), (-0.050, 1.985), 0.036),
        ((-0.008, 1.846), (-0.012, 1.945), (0.040, 1.996), 0.040), ((0.045, 1.840), (0.065, 1.925), (0.126, 1.950), 0.038),
        ((0.086, 1.806), (0.126, 1.860), (0.172, 1.856), 0.034), ((0.104, 1.750), (0.142, 1.766), (0.168, 1.726), 0.026)]:
    lock(p, [(0.0, base[0], base[1] - 0.016), (0.0, mid[0], mid[1]), (0.0, tip[0], tip[1])],
         [size, size * 0.75], thick=[0.040, 0.026])

# ── Barbas ──


def jaw_band(p, top, bottom, forward):
    """Barba que abraza la mandíbula. Columnas 0..4 desde el mentón: altura de arriba, de abajo y salida."""
    loops = []
    for c in range(-4, 5):
        k = abs(c)
        outer = head_ring(scalp_row(top[k]), 1.05)[c % 16]
        low = head_ring(scalp_row(max(bottom[k], 1.606)), 1.0)[c % 16]
        inner_top = head_ring(scalp_row(top[k]), 0.97)[c % 16]
        lx, ly = low[0] * 1.10, CENTER_Y + (low[1] - CENTER_Y) * 1.08 - forward[k]
        mz = (top[k] + bottom[k]) / 2
        mid = head_ring(scalp_row(max(mz, 1.612)), 1.12)[c % 16]
        loops.append([outer, (mid[0], mid[1] - forward[k] * 0.7, mz), (lx, ly, bottom[k]),
                      (lx * 0.75, ly + 0.040, bottom[k] + 0.016), inner_top])
    p.shell(loops, H, "pelo")


def moustache(p):
    mirrored(p, [(0.004, -0.116, 1.664), (0.034, -0.112, 1.652), (0.052, -0.090, 1.628)], [0.0085, 0.0075],
             thick=[0.008, 0.007])


if not FEMALE:
    p = part("Beard_bigote")
    mirrored(p, [(0.004, -0.116, 1.665), (0.030, -0.116, 1.656), (0.054, -0.096, 1.646), (0.066, -0.080, 1.662)],
             [0.010, 0.009, 0.006], thick=[0.010, 0.009, 0.006])

    p = part("Beard_corta")
    jaw_band(p, [1.630, 1.634, 1.652, 1.672, 1.712], [1.578, 1.584, 1.596, 1.612, 1.660],
             [0.006, 0.004, 0.002, 0.0, 0.0])
    moustache(p)

    p = part("Beard_larga")
    jaw_band(p, [1.630, 1.634, 1.652, 1.674, 1.714], [1.496, 1.505, 1.545, 1.605, 1.660],
             [0.026, 0.020, 0.008, 0.0, 0.0])
    moustache(p)

# ── Brazos, manos, piernas y pies ──
arms, hands, legs, feet = part("Body_arms"), part("Body_hands"), part("Body_legs"), part("Body_feet")


def oval(c1, c2, a, b, c, d, n=8, turn=0.5, tilt=0.0):
    """Sección con radios distintos: a/b hacia +/- del primer eje, c/d hacia +/- del segundo; `tilt` la gira."""
    pts = []
    ct, st = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))
    for i in range(n):
        t = 2 * math.pi * (i + turn) / n
        cs, sn = math.cos(t), math.sin(t)
        u, v = cs * (a if cs > 0 else b), sn * (c if sn > 0 else d)
        pts.append((c1 + u * ct - v * st, c2 + u * st + v * ct))
    return pts


ARM_SIZE = 0.80 if FEMALE else 1.0
LEG_SIZE = 0.96 if FEMALE else 1.06


def arm_rows(side):
    """(x, y, z, delante, detrás, arriba, abajo, giro, pesos) del hombro a la muñeca.

    Con el brazo caído, "arriba" es la cara de fuera.
    """
    cl, u, l, h = f"clavicle_{side}", f"upperarm_{side}", f"lowerarm_{side}", f"hand_{side}"
    rows = [
        (0.140, 0.046, 1.430, 0.052, 0.052, 0.050, 0.056, 0, W(cl, 0.7, u, 0.3)),
        (0.198, 0.060, 1.462, 0.071, 0.069, 0.055, 0.064, 0, W(cl, 0.3, u, 0.7)),
        (0.262, 0.064, 1.463, 0.071, 0.070, 0.069, 0.057, 0, W(u, 1)),
        (0.314, 0.066, 1.462, 0.058, 0.059, 0.059, 0.048, 0, W(u, 1)),      # borde del deltoides
        (0.340, 0.066, 1.455, 0.051, 0.052, 0.048, 0.048, 10, W(u, 1)),     # muesca
        (0.388, 0.061, 1.455, 0.064, 0.050, 0.048, 0.055, 20, W(u, 1)),     # bíceps
        (0.438, 0.073, 1.456, 0.040, 0.054, 0.040, 0.043, 15, W(u, 0.75, l, 0.25)),  # tríceps
        (0.466, 0.069, 1.456, 0.039, 0.045, 0.038, 0.040, 0, W(u, 0.35, l, 0.65)),   # codo
        (0.508, 0.065, 1.459, 0.057, 0.051, 0.060, 0.045, -18, W(l, 1)),    # antebrazo, lo más ancho
        (0.576, 0.067, 1.459, 0.049, 0.044, 0.049, 0.039, -15, W(l, 1)),
        (0.650, 0.066, 1.456, 0.035, 0.033, 0.028, 0.028, -5, W(l, 1)),
        (0.700, 0.065, 1.456, 0.037, 0.037, 0.021, 0.021, 0, W(l, 0.5, h, 0.5)),  # muñeca plana
    ]
    if FEMALE:  # misma anatomía, con los relieves suavizados
        rows = [r if i < 2 or i > 9 else
                r[:3] + tuple(0.5 * r[k] + 0.25 * (rows[i - 1][k] + rows[i + 1][k]) for k in range(3, 7)) + r[7:]
                for i, r in enumerate(rows)]
    return rows


def arm_at(rows, x):
    """Anillo interpolado a la altura `x` del brazo, para que las armaduras sigan la piel."""
    for a, b in zip(rows, rows[1:]):
        if x <= b[0]:
            k = clamp01((x - a[0]) / (b[0] - a[0]))
            return tuple(a[i] + (b[i] - a[i]) * k for i in range(8)) + (a[8] if k < 0.5 else b[8],)
    return rows[-1]


def arm_ring(row, s, grow=0.0):
    x, y, z, f, b, u, d, tilt, _ = row
    k = ARM_SIZE
    # primer eje = Y (+ es la espalda), segundo = Z
    return [(s * x, py, pz)
            for py, pz in oval(y, z, b * k + grow, f * k + grow, u * k + grow, d * k + grow, tilt=tilt)]


def arm_shell(p, side, s, rows, grow, mat, caps=(True, True)):
    grows = grow if isinstance(grow, list) else [grow] * len(rows)
    p.shell([arm_ring(r, s, g) for r, g in zip(rows, grows)], [r[8] for r in rows], mat, caps)


def leg_rows(side):
    """(z, x, y, fuera, dentro, delante, detrás, pesos) de la cadera al tobillo."""
    t, c, f = f"thigh_{side}", f"calf_{side}", f"foot_{side}"
    return [
        (0.985, 0.086, 0.030, 0.076, 0.076, 0.076, 0.090, W("pelvis", 0.65, t, 0.35)),
        (0.890, 0.102, 0.034, 0.084, 0.096, 0.094, 0.104, W("pelvis", 0.18, t, 0.82)),
        (0.775, 0.110, 0.030, 0.084, 0.082, 0.098, 0.090, W(t, 1)),
        (0.680, 0.114, 0.032, 0.072, 0.064, 0.090, 0.070, W(t, 1)),
        (0.592, 0.114, 0.034, 0.055, 0.058, 0.062, 0.050, W(t, 0.85, c, 0.15)),
        (0.542, 0.114, 0.030, 0.055, 0.052, 0.070, 0.048, W(t, 0.5, c, 0.5)),
        (0.494, 0.114, 0.038, 0.054, 0.052, 0.056, 0.058, W(t, 0.15, c, 0.85)),
        (0.408, 0.117, 0.048, 0.068, 0.064, 0.050, 0.086, W(c, 1)),
        (0.300, 0.115, 0.062, 0.052, 0.050, 0.042, 0.064, W(c, 1)),
        (0.165, 0.114, 0.078, 0.036, 0.036, 0.036, 0.040, W(c, 1)),
        (0.085, 0.114, 0.086, 0.042, 0.040, 0.046, 0.046, W(c, 0.4, f, 0.6)),
    ]


def leg_ring(row, s, grow=0.0):
    z, x, y, o, i, f, b, _ = row
    k = LEG_SIZE
    # primer eje = X hacia fuera, segundo = Y (+ es la espalda)
    return [(s * px, py, z) for px, py in oval(x, y, o * k + grow, i * k + grow, b * k + grow, f * k + grow)]


def leg_shell(p, side, s, rows, grow, mat, caps=(True, True)):
    grows = grow if isinstance(grow, list) else [grow] * len(rows)
    p.shell([leg_ring(r, s, g) for r, g in zip(rows, grows)], [r[7] for r in rows], mat, caps)


def hand_shell(p, s, side, grow, mat):
    """Mano: dorso plano; los dedos son un solo bloque con surcos y cada cresta sigue a su dedo."""
    h = f"hand_{side}"
    k = 0.82 if FEMALE else 0.95

    def wide(y):
        return 0.062 + (y - 0.062) * k + (grow if y > 0.062 else -grow if y < 0.062 else 0.0)

    # palma: x, centro y, z, medio ancho, grosor del dorso, grosor de la palma (llena el hueco del puño)
    palm = [(0.688, 0.065, 1.456, 0.029, 0.020, 0.022), (0.734, 0.061, 1.455, 0.050, 0.027, 0.032),
            (0.784, 0.062, 1.456, 0.055, 0.026, 0.040), (0.814, 0.062, 1.455, 0.052, 0.020, 0.038)]
    loops = []
    for x, y, z, a, up, down in palm:
        a, up, down = a * k + grow, up * k + grow, down * k + grow
        pts = [(y + a, z + up * 0.4), (y + a * 0.62, z + up), (y - a * 0.62, z + up), (y - a, z + up * 0.4),
               (y - a, z - down * 0.5), (y - a * 0.55, z - down), (y + a * 0.55, z - down), (y + a, z - down * 0.5)]
        loops.append([(s * x, py, pz) for py, pz in pts])
    p.shell(loops, W(h, 1), mat)

    names = ("index", "middle", "ring", "pinky")
    joints = {n: [MALE_HEADS[f"{n}_0{i}_{side}"].x * s for i in (1, 2, 3)] + [MALE_HEADS[f"{n}_04_leaf_{side}"].x * s]
              for n in names}

    def bones(name, step):
        b1, b2, b3 = (f"{name}_0{i}_{side}" for i in (1, 2, 3))
        return [W(h, 0.45, b1, 0.55), W(b1, 0.5, b2, 0.5), W(b2, 0.5, b3, 0.5), W(b3, 1)][step]

    # contorno de la sección: (y, altura relativa, dedos que la mueven). 1 = cresta, 0.4 = surco, < 0 = yema
    section = [(0.012, 0.15, "index"), (0.026, 1.0, "index"), (0.038, 0.40, "index middle"), (0.051, 1.0, "middle"),
               (0.064, 0.40, "middle ring"), (0.076, 1.0, "ring"), (0.088, 0.40, "ring pinky"), (0.100, 1.0, "pinky"),
               (0.111, 0.15, "pinky"), (0.096, -1.0, "pinky"), (0.062, -1.0, "middle ring"), (0.028, -1.0, "index")]
    top, bottom, height = [0.023, 0.020, 0.017, 0.011], [0.032, 0.024, 0.019, 0.012], [1.455, 1.451, 1.449, 1.448]
    n, base = len(section), len(p.verts)
    for step in range(4):
        for y, rise, owners in section:
            owners = owners.split()
            xs = [joints[o][step] if step < 3 else joints[o][2] + (joints[o][3] - joints[o][2]) * 0.75 for o in owners]
            x = sum(xs) / len(xs) - (0.004 if step == 0 else 0.0)
            if step == 3 and len(owners) == 2 and rise > 0:
                x -= 0.013  # muesca entre yemas
            z = height[step] + rise * ((top if rise > 0 else bottom)[step] * k + grow)
            p.verts.append((s * x, wide(y), z))
            weights = {}
            for o in owners:
                for bone, value in bones(o, step).items():
                    weights[bone] = weights.get(bone, 0.0) + value / len(owners)
            p.weights.append(weights)
    for step in range(3):
        for j in range(n):
            p._face([base + step * n + j, base + step * n + (j + 1) % n,
                     base + (step + 1) * n + (j + 1) % n, base + (step + 1) * n + j], mat)
    p._face([base + j for j in range(n)][::-1], mat)
    p._face([base + 3 * n + j for j in range(n)], mat)

    # pulgar en cuña que cruza por delante de la empuñadura
    thumb = [((0.718, 0.040, 1.446), 0.031, W(h, 1)), ((0.772, 0.010, 1.418), 0.023, W(f"thumb_02_{side}", 1)),
             ((0.810, -0.004, 1.392), 0.012, W(f"thumb_03_{side}", 1))]
    loops = []
    for (x, y, z), r, _ in thumb:
        r = r * k + grow
        loops.append([(s * (x + r * 0.7 * math.cos(a)), y + r * 0.7 * math.cos(a), z + r * math.sin(a) * 0.85)
                      for a in (math.tau * i / 4 for i in range(4))])
    p.shell(loops, [w for _, _, w in thumb], mat)


def foot_shell(p, s, side, grow, mat):
    f, b = f"foot_{side}", f"ball_{side}"
    rows = [  # y, medio ancho, alto, arco (lo que sube la planta por dentro), pesos
        (0.142, 0.036, 0.074, 0.000, W(f, 1)),
        (0.096, 0.052, 0.122, 0.002, W(f, 1)),
        (0.030, 0.050, 0.106, 0.016, W(f, 1)),
        (-0.045, 0.062, 0.072, 0.010, W(f, 0.5, b, 0.5)),
        (-0.105, 0.067, 0.048, 0.000, W(b, 1)),
        (-0.135, 0.063, 0.046, 0.000, W(b, 1)),  # aquí nacen los dedos
        (-0.166, 0.050, 0.030, 0.000, W(b, 1)),
    ]
    k = 0.90 if FEMALE else 1.0
    loops = []
    for y, a, h, arch, _ in rows:
        a, top, low = a * k + grow, h + grow, 0.001 - grow * 0.1
        # x negativo = lado interior (dedo gordo, arco)
        pts = [(a * 0.75, low), (a, low + top * 0.30), (a * 0.70, top * 0.74), (a * 0.28, top * 0.92),
               (-a * 0.35, top), (-a * 0.75, top * 0.82), (-a, low + top * 0.30 + arch), (-a * 0.72, low + arch)]
        yy = y + (grow if y > 0.1 else -grow if y < -0.15 else 0)
        # la punta es oblicua: el dedo gordo llega más lejos que el meñique
        loops.append([(s * (0.114 + x), yy + (x / a * 0.016 if y < -0.11 else 0.0), z) for x, z in pts])
    p.shell(loops, [r[4] for r in rows], mat)
    if mat == "piel":  # el dedo gordo asoma aparte: marca la línea de los dedos
        loops = []
        for y, x, a, h in ((-0.100, -0.030, 0.026, 0.050), (-0.150, -0.036, 0.024, 0.040), (-0.174, -0.036, 0.015, 0.026)):
            loops.append([(s * (0.114 + (x + dx * a) * k), y, 0.001 + dz * h)
                          for dx, dz in ((1, 0.25), (0.6, 0.9), (-0.6, 0.9), (-1, 0.25), (-0.6, 0.0), (0.6, 0.0))])
        p.shell(loops, W(b, 1), mat)


def leg_cloth(i, j):
    return "ropa" if i < 2 else "piel"


for side, s in SIDES:
    arm_shell(arms, side, s, arm_rows(side), 0.0, "piel")
    hand_shell(hands, s, side, 0.0, "piel")
    leg_shell(legs, side, s, leg_rows(side), [0.004, 0.005, 0.005] + [0.0] * 8, leg_cloth)
    foot_shell(feet, s, side, 0.0, "piel")

# ── Set de caballero ──────────────────────────────────────────────────────
# Cada placa usa los mismos anillos que el cuerpo, separados de la piel: nada se atraviesa al doblarse.

# Casco: celada con visera, cresta y ranura de los ojos
helm = part("Armor_head")


def helm_ring(z, rx, yf, yb, point):
    half = [(0.0, yf - point), (0.42, yf - point * 0.4), (0.80, yf + 0.030), (1.0, yf + 0.092),
            (1.0, yb - 0.075), (0.70, yb - 0.018), (0.0, yb)]
    pts = [(f * rx, y, z) for f, y in half]
    return pts + [(-x, y, z) for x, y, z in pts[-2:0:-1]]


HELM = [(1.585, 0.106, -0.112, 0.130, 0.006), (1.650, 0.110, -0.122, 0.126, 0.018), (1.703, 0.116, -0.128, 0.132, 0.022),
        (1.732, 0.117, -0.130, 0.134, 0.022), (1.756, 0.124, -0.138, 0.140, 0.018), (1.784, 0.121, -0.134, 0.137, 0.014),
        (1.840, 0.098, -0.104, 0.118, 0.008), (1.884, 0.046, -0.048, 0.068, 0.0)]
helm.shell([helm_ring(*r) for r in HELM], H,
           lambda i, j: "ojo" if i == 2 and j in (0, 1, 2, 9, 10, 11) else "oro" if i == 4 else
           "acero_osc" if i == 0 else "acero", caps=(False, True))
helm.box((0, -0.150, 1.690), (0.018, 0.018, 0.140), H, "acero_osc")
helm.shell([[(-t, y, lo), (t, y, lo), (t * 0.5, y + lean, hi), (-t * 0.5, y + lean, hi)] for y, lo, hi, t, lean in [
    (-0.100, 1.835, 1.862, 0.010, -0.005), (-0.040, 1.868, 1.952, 0.020, 0.000), (0.055, 1.866, 1.972, 0.022, 0.020),
    (0.140, 1.820, 1.905, 0.018, 0.045), (0.176, 1.745, 1.800, 0.008, 0.030)]], H, "rojo")

# Peto: coraza con arista, cuello, faja y mangas de tela
chest = part("Armor_chest")
HEIGHTS = [1.040, 1.095, 1.190, 1.285, 1.322, 1.395, 1.455, 1.502, 1.534, 1.548]
GROW = [0.026, 0.016, 0.017, 0.017, 0.019, 0.022, 0.022, 0.019, 0.016, 0.014]
torso_shell(chest, HEIGHTS, GROW, lambda i, j: "cuero" if i == 0 else "oro" if i == 8 else "acero",
            keel=0.014, caps=(False, False))
chest.loft("z", [(1.535, 0, 0.026, 0.092, 0.090, W("spine_03", 0.7, "neck_01", 0.3)),
                 (1.592, 0, 0.018, 0.074, 0.074, W("neck_01", 1))], "acero_osc", n=10, caps=(False, False))
chest.loft("z", [(1.584, 0, 0.018, 0.078, 0.079, W("neck_01", 1)),
                 (1.600, 0, 0.017, 0.074, 0.076, W("neck_01", 1))], "oro", n=10, caps=(False, False))
chest.mesh([(0, -0.174, 1.428), (0.030, -0.168, 1.390), (0, -0.172, 1.338), (-0.030, -0.168, 1.390),
            (0, -0.186, 1.388)], [[0, 4, 1], [1, 4, 2], [2, 4, 3], [3, 4, 0]], W("spine_03", 1), "oro", solid=False)
for side, s in SIDES:
    sleeve = arm_rows(side)[:9] + [arm_at(arm_rows(side), 0.548)]
    arm_shell(chest, side, s, sleeve, [0.016, 0.014, 0.011] + [0.008] * 7,
              lambda i, j: "acero" if i < 2 else "tela", caps=(False, True))

# Hombreras: dos láminas abombadas con ribete
shoulders = part("Armor_shoulders")


def pauldron(p, s, rows, mat):
    """Cáscara sobre el deltoides: rows (x, cy, cz, radio y, radio z, ángulo que baja, pesos)."""
    loops, weights = [], []
    for x, cy, cz, ry, rz, drop, w in rows:
        angles = [math.radians(-drop + (180 + 2 * drop) * i / 6) for i in range(7)]
        outer = [(s * x, cy + math.cos(a) * ry, cz + math.sin(a) * rz) for a in angles]
        inner = [(s * x, cy + math.cos(a) * (ry - 0.014), cz + math.sin(a) * (rz - 0.014))
                 for a in (angles[6], angles[3], angles[0])]
        loops.append(outer + inner)
        weights.append(w)
    p.shell(loops, weights, mat)


for side, s in SIDES:
    cl, u = f"clavicle_{side}", f"upperarm_{side}"
    k = 0.92 if FEMALE else 1.10
    pauldron(shoulders, s, [(x, y, z, a * k, b * k, d, w) for x, y, z, a, b, d, w in [
        (0.142, 0.050, 1.478, 0.072, 0.072, -6, W(cl, 1)),
        (0.205, 0.060, 1.482, 0.112, 0.104, 8, W(cl, 0.35, u, 0.65)),
        (0.285, 0.064, 1.474, 0.112, 0.100, 16, W(u, 1)),
        (0.308, 0.064, 1.471, 0.106, 0.096, 18, W(u, 1)),
    ]], lambda i, j: "oro" if i == 2 else "acero")
    pauldron(shoulders, s, [(x, y, z, a * k, b * k, d, W(u, 1)) for x, y, z, a, b, d in [
        (0.262, 0.064, 1.464, 0.094, 0.090, 12), (0.352, 0.065, 1.460, 0.084, 0.080, 22),
        (0.372, 0.065, 1.459, 0.082, 0.078, 24),
    ]], lambda i, j: "oro" if i == 1 else "acero_osc")

# Piernas: calzas de tela con quijotes y rodilleras, escarcelas y tabardo
legs_a = part("Armor_legs")
torso_shell(legs_a, [0.872, 0.935, 1.000, 1.038, 1.072], [0.010, 0.011, 0.013, 0.022, 0.018],
            lambda i, j: "cuero" if i == 3 else "acero_osc" if j in (3, 4, 7, 8) else "tela", caps=(True, False))


def skirt_weights(x, y, z):
    """El tabardo y las escarcelas cuelgan de la pelvis y siguen en parte al muslo de su lado."""
    follow = clamp01((1.02 - z) / 0.22) * 0.8
    side = clamp01(abs(x) / 0.07)
    return {"pelvis": 1.0 - follow * side, "thigh_l" if x >= 0 else "thigh_r": follow * side + 1e-4}


def cloth_panel(p, rows, mat):
    """Paño colgante: rows (z, x centro, y, medio ancho)."""
    loops = []
    for z, x, y, w in rows:
        out = math.copysign(0.012, y)
        # el punto central por dentro evita que la cara trasera cruce la delantera al abrir las piernas
        loops.append([(x - w, y, z), (x, y + out, z), (x + w, y, z), (x + w, y - out, z), (x, y, z), (x - w, y - out, z)])
    p.shell(loops, skirt_weights, mat)


cloth_panel(legs_a, [(1.045, 0, -0.122, 0.052), (0.900, 0, -0.154, 0.062), (0.735, 0, -0.164, 0.056),
                     (0.690, 0, -0.164, 0.012)], "rojo")
cloth_panel(legs_a, [(1.045, 0, 0.130, 0.040), (0.900, 0, 0.180, 0.046), (0.770, 0, 0.170, 0.036)], "rojo")
legs_a.box((0, -0.140, 1.055), (0.052, 0.016, 0.040), W("pelvis", 1), "oro")
for side, s in SIDES:
    for x0, x1, z0, z1, mat in ((0.172, 0.192, 1.040, 0.915, "acero"), (0.188, 0.206, 0.935, 0.815, "acero_osc")):
        legs_a.shell([[(s * x, -0.062, z), (s * (x + 0.012), 0.020, z - 0.012), (s * x, 0.098, z),
                       (s * (x - 0.016), 0.098, z), (s * (x - 0.012), 0.020, z), (s * (x - 0.016), -0.062, z)]
                      for x, z in ((x0, z0), (x1, z1))], skirt_weights, mat)
    leg_shell(legs_a, side, s, leg_rows(side)[:10],
              [0.008, 0.010, 0.012, 0.012, 0.009, 0.010, 0.009, 0.008, 0.008, 0.008],
              lambda i, j: "acero" if i in (1, 2, 3) and j in (4, 5, 6, 7) else
              "acero_osc" if i in (1, 2, 3) and j in (0, 1, 7) else "tela", caps=(False, True))
    # rodillera: escudo abombado por delante
    t, c = f"thigh_{side}", f"calf_{side}"
    k = LEG_SIZE
    knee = [(0.612, 0.026, -0.052, W(t, 0.8, c, 0.2)), (0.545, 0.062, -0.080, W(t, 0.5, c, 0.5)),
            (0.480, 0.030, -0.052, W(t, 0.2, c, 0.8))]
    legs_a.shell([[(s * (0.114 - w), y * k + 0.028, z), (s * (0.114 - w * 0.55), y * k, z),
                   (s * 0.114, y * k - 0.014, z), (s * (0.114 + w * 0.55), y * k, z), (s * (0.114 + w), y * k + 0.028, z),
                   (s * 0.114, 0.010, z)] for z, w, y, _ in knee], [r[3] for r in knee], "acero")

for side, s in SIDES:
    for rows, mat in (([(1.046, 0.098, 0.128, 0.050), (0.928, 0.108, 0.168, 0.058)], "acero"),
                      ([(0.945, 0.106, 0.158, 0.054), (0.842, 0.116, 0.174, 0.058), (0.816, 0.116, 0.174, 0.050)],
                       "acero_osc")):
        legs_a.shell([[(s * (x - w), y - 0.006, z), (s * x, y + 0.010, z), (s * (x + w), y - 0.026, z),
                       (s * (x + w), y - 0.040, z), (s * x, y - 0.006, z), (s * (x - w), y - 0.020, z)]
                      for z, x, y, w in rows], skirt_weights,
                     lambda i, j, m=mat: "oro" if i == 1 and j < 3 else m)

gloves, boots = part("Armor_hands"), part("Armor_boots")
for side, s in SIDES:
    rows = arm_rows(side)
    arm_shell(gloves, side, s, [arm_at(rows, 0.505)] + rows[9:], [0.022, 0.016, 0.015, 0.012], "acero",
              caps=(True, False))
    arm_shell(gloves, side, s, [arm_at(rows, 0.496), arm_at(rows, 0.530)], [0.028, 0.027], "oro", caps=(False, False))
    hand_shell(gloves, s, side, 0.006, "acero_osc")

    rows = leg_rows(side)
    top = (0.470, 0.115, 0.040, 0.060, 0.058, 0.056, 0.068, W(f"calf_{side}", 1))
    leg_shell(boots, side, s, [top, rows[7], rows[8], rows[9], rows[10]], [0.024, 0.018, 0.018, 0.017, 0.016],
              "acero", caps=(False, False))
    leg_shell(boots, side, s, [(0.485,) + top[1:], (0.455,) + top[1:]], [0.029, 0.029], "oro", caps=(False, False))
    foot_shell(boots, s, side, 0.012, "acero_osc")

objs = [p.build() for p in PARTS]


def tris(o):
    o.data.calc_loop_triangles()
    return len(o.data.loop_triangles)


def export(path, chosen):
    bpy.ops.object.select_all(action="DESELECT")
    ARM.select_set(True)
    for o in chosen:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_animations=False, export_skins=True, export_yup=True)


folder = os.path.dirname(OUT)
SEX = "female" if FEMALE else "male"
os.makedirs(os.path.join(folder, "armor", SEX), exist_ok=True)
export(OUT, [o for o in objs if not o.name.startswith("Armor_")])
for o in objs:
    print("TRIS", o.name, tris(o))
    if o.name.startswith("Armor_"):
        export(os.path.join(folder, "armor", SEX, "knight_%s.glb" % o.name.removeprefix("Armor_")), [o])

if not FEMALE:  # la espada es la misma para los dos
    sword = Part("Sword")
    none = {}
    # pomo facetado, empuñadura, cruz curvada y hoja ancha con vaceo; el agarre no se mueve
    sword.loft("z", [(-0.138, 0, 0, 0.012, 0.012, none), (-0.112, 0, 0, 0.033, 0.033, none),
                     (-0.086, 0, 0, 0.019, 0.019, none)], "oro", n=6)
    sword.loft("z", [(-0.086, 0, 0, 0.018, 0.018, none), (0.076, 0, 0, 0.017, 0.017, none)], "cuero", n=6,
               caps=(False, False))
    sword.shell([[(-t, y, z - h), (t, y, z - h), (t, y, z + h), (-t, y, z + h)] for y, z, t, h in [
        (-0.135, 0.128, 0.011, 0.009), (-0.075, 0.094, 0.016, 0.015), (0.0, 0.092, 0.024, 0.022),
        (0.075, 0.094, 0.016, 0.015), (0.135, 0.128, 0.011, 0.009)]], none, "oro")
    blade = [[(0, -w, z), (t, -w * 0.32, z), (t * 0.55, 0, z), (t, w * 0.32, z), (0, w, z), (-t, w * 0.32, z),
              (-t * 0.55, 0, z), (-t, -w * 0.32, z)] for z, w, t in
             [(0.108, 0.040, 0.013), (0.200, 0.046, 0.012), (0.660, 0.040, 0.010), (0.755, 0.031, 0.008),
              (0.835, 0.002, 0.001)]]
    sword.shell(blade, none, "acero", caps=(False, False))
    blade = sword.build()
    blade.parent = None
    blade.modifiers.clear()
    bpy.ops.object.select_all(action="DESELECT")
    blade.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT.replace("lowpoly_male", "sword"), export_format="GLB",
                              use_selection=True, export_animations=False, export_yup=True)
    print("TRIS Sword", tris(blade))
print("OK", OUT)
