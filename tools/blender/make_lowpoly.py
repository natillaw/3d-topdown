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

ARGS = sys.argv[sys.argv.index("--") + 1:]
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
WIDTH = [(0.86, 1.04), (0.99, 1.04), (1.10, 0.82), (1.23, 0.80), (1.35, 0.84), (1.49, 0.78), (1.56, 0.86)]
TORSO_BONES = ("pelvis", "spine_01", "spine_02", "spine_03")


def female_fit(co, weights):
    x, y, z = co
    total = sum(weights.values())
    torso = sum(v for b, v in weights.items() if b in TORSO_BONES or b.startswith("thigh")) / total
    if 0.86 <= z <= 1.56 and abs(x) < 0.24 and torso > 0.5 and weights.get("pelvis", 0) + sum(
            weights.get(b, 0) for b in TORSO_BONES[1:]) > 0:
        x *= lerp_table(WIDTH, z)
        y = 0.01 + (y - 0.01) * 0.92
        if y < -0.02:
            y -= 0.042 * math.exp(-((z - 1.345) / 0.055) ** 2)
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
        self.name, self.verts, self.weights, self.faces, self.fmats = name, [], [], [], []

    def loft(self, axis, rings, mat, n=8, turn=0.5, caps=(True, True)):
        """rings: (posición en `axis`, c1, c2, r1, r2, pesos).

        axis "z": c1,r1 = X · c2,r2 = Y.  "x": Y y Z.  "y": X y Z.
        pesos: dict {hueso: peso} o función(x, y, z) -> dict.
        turn=0 pone un vértice justo delante (quilla); 0.5 deja una cara plana.
        """
        loops = []
        for pos, c1, c2, r1, r2, w in rings:
            loop = []
            for i in range(n):
                a = 2 * math.pi * (i + turn) / n - math.pi / 2
                u, v = c1 + r1 * math.cos(a), c2 + r2 * math.sin(a)
                co = {"z": (u, v, pos), "x": (pos, u, v), "y": (u, pos, v)}[axis]
                loop.append(len(self.verts))
                self.verts.append(co)
                self.weights.append(w(*co) if callable(w) else w)
            loops.append(loop)
        for a, b in zip(loops, loops[1:]):
            for i in range(n):
                self._face([a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]], mat)
        if caps[0]:
            self._face(loops[0][::-1], mat)
        if caps[1]:
            self._face(loops[-1], mat)

    def box(self, center, size, w, mat):
        (x, y, z), (sx, sy, sz) = center, (s / 2 for s in size)
        self.loft("z", [(z - sz, x, y, sx * 1.414, sy * 1.414, w), (z + sz, x, y, sx * 1.414, sy * 1.414, w)], mat, n=4)

    def mesh(self, verts, faces, w, mat):
        base = len(self.verts)
        self.verts += verts
        self.weights += [w(*v) if callable(w) else w for v in verts]
        for f in faces:
            self._face([base + i for i in f], mat)

    def shell(self, loops, w, mat, caps=True):
        """Une anillos arbitrarios (listas de puntos 3D con el mismo número de puntos)."""
        n = len(loops[0])
        faces = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j]
                 for i in range(len(loops) - 1) for j in range(n)]
        if caps:
            faces += [list(range(n))[::-1], list(range((len(loops) - 1) * n, len(loops) * n))]
        self.mesh([v for loop in loops for v in loop], faces, w, mat)

    def decal(self, outline, y, depth, w, mat):
        """Prisma fino: contorno (x, z) visto de frente, de `y` hacia atrás `depth`."""
        self.shell([[(x, y, z) for x, z in outline], [(x, y + depth, z) for x, z in outline]], w, mat)

    def _face(self, idx, mat):
        self.faces.append(idx)
        self.fmats.append(mat)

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
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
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


ARM_LIMB = 0.98 if FEMALE else 1.14  # grosor de brazos y piernas
LEG_LIMB = 1.04 if FEMALE else 1.14
SIDES = (("l", 1), ("r", -1))
PARTS = []


def part(name):
    p = Part(name)
    PARTS.append(p)
    return p


# ── Cuerpo ────────────────────────────────────────────────────────────────
# Perfil del torso: (z, y del centro, medio ancho, medio fondo, pesos)
TORSO = [
    (0.885, 0.030, 0.140, 0.095, W("pelvis", 1)),
    (1.000, 0.022, 0.150, 0.102, W("pelvis", 1)),
    (1.100, 0.012, 0.128, 0.090, W("spine_01", 1)),
    (1.230, 0.000, 0.152, 0.105, W("spine_02", 1)),
    (1.310, -0.001, 0.175, 0.117, W("spine_02", 0.3, "spine_03", 0.7)),
    (1.380, -0.002, 0.190, 0.125, W("spine_03", 1)),
    (1.485, 0.012, 0.172, 0.098, W("spine_03", 1)),
    (1.535, 0.032, 0.068, 0.060, W("spine_03", 0.5, "neck_01", 0.5)),
]


def torso_band(p, low, high, grow, mat, caps=(True, True)):
    """Tramo del torso entre dos alturas, inflado `grow` (piel, ropa interior o la tela de una armadura)."""
    def at(z):
        for a, b in zip(TORSO, TORSO[1:]):
            if z <= b[0]:
                k = (z - a[0]) / (b[0] - a[0])
                return (z, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k,
                        a[4] if k < 0.5 else b[4])
        return TORSO[-1]
    rows = [at(low)] + [r for r in TORSO if low < r[0] < high] + [at(high)]
    p.loft("z", [(z, 0, c, rx + grow, ry + grow, w) for z, c, rx, ry, w in rows], mat, caps=caps)


torso = part("Body_torso")
torso_band(torso, 0.885, 1.535, 0.0, "piel")
torso.loft("z", [
    (1.520, 0, 0.032, 0.050, 0.050, W("neck_01", 1)),
    (1.615, 0, 0.018, 0.048, 0.048, W("neck_01", 0.5, "Head", 0.5)),
], "piel")
torso_band(torso, 0.885, 1.035, 0.005, "ropa")
if FEMALE:
    torso_band(torso, 1.285, 1.405, 0.006, "ropa")

H = W("Head", 1)

# Perfil de la cabeza por alturas: (z, medio ancho, y del frente, y de la nuca)
BASE_HEAD = [
    (1.600, 0.036, -0.082, 0.030),
    (1.628, 0.068, -0.098, 0.060),
    (1.668, 0.086, -0.101, 0.085),
    (1.714, 0.096, -0.098, 0.108),
    (1.744, 0.101, -0.108, 0.114),
    (1.790, 0.096, -0.096, 0.110),
    (1.828, 0.072, -0.068, 0.085),
    (1.846, 0.034, -0.030, 0.045),
]


def outline(z, w, yf, yb, grow=1.0):
    """12 puntos: frente casi plano (para la cara), sienes y nuca redondeadas."""
    mid = (yf + yb) / 2
    half = [(0.0, yf), (0.55, yf + 0.004), (0.84, yf + 0.026), (1.0, yf + 0.070),
            (0.96, yb - 0.050), (0.62, yb - 0.010), (0.0, yb)]
    pts = [(f * w, y) for f, y in half] + [(-f * w, y) for f, y in half[-2:0:-1]]
    return [(x * grow, mid + (y - mid) * grow, z) for x, y in pts]


def interp(profile, z, column):
    rows = sorted(profile)
    if z <= rows[0][0]:
        return rows[0][column]
    for lo, hi in zip(rows, rows[1:]):
        if z <= hi[0]:
            k = (z - lo[0]) / (hi[0] - lo[0])
            return lo[column] + (hi[column] - lo[column]) * k
    return rows[-1][column]


FACES = {
    # jaw/chin: ancho de mandíbula; eye: alto del ojo; brow: (grosor, caída interior); nose: (largo, ancho)
    "joven": dict(jaw=1.00, chin=1.00, eye=0.0085, brow=(0.008, 0.000), nose=(0.026, 0.016), mouth=0.026),
    "duro": dict(jaw=1.22, chin=1.45, eye=0.0060, brow=(0.012, 0.009), nose=(0.028, 0.022), mouth=0.031, scar=True),
    "veterano": dict(jaw=1.08, chin=1.10, eye=0.0055, brow=(0.010, -0.003), nose=(0.033, 0.018), mouth=0.028, lines=True),
    "fino": dict(jaw=0.86, chin=0.70, eye=0.0105, brow=(0.005, -0.005), nose=(0.020, 0.012), mouth=0.022),
}


if FEMALE:
    FACES = {
        "joven": dict(jaw=0.86, chin=0.80, eye=0.0105, brow=(0.005, -0.002), nose=(0.018, 0.012), mouth=0.025),
        "duro": dict(jaw=1.00, chin=1.05, eye=0.0085, brow=(0.006, 0.006), nose=(0.022, 0.015), mouth=0.027, scar=True),
        "veterano": dict(jaw=0.92, chin=0.90, eye=0.0080, brow=(0.005, -0.003), nose=(0.026, 0.013), mouth=0.025,
                         lines=True),
        "fino": dict(jaw=0.78, chin=0.62, eye=0.0120, brow=(0.0035, -0.006), nose=(0.015, 0.010), mouth=0.022),
    }
    for spec in FACES.values():
        spec.update(lash=True, lips=1.45)


def face_variant(name, f):
    p = part(f"Face_{name}")
    profile = [(z, w * (f["chin"] if i == 0 else f["jaw"] if i < 3 else 1.0), yf, yb)
               for i, (z, w, yf, yb) in enumerate(BASE_HEAD)]
    p.shell([outline(*row) for row in profile], H, "piel")

    def front(z):
        return interp(profile, z, 2)

    for s in (1, -1):
        x, z, e = s * 0.037, 1.716, f["eye"]
        y = front(z) - 0.001
        p.decal([(x - 0.018, z), (x - 0.008, z + e), (x + 0.008, z + e), (x + 0.018, z),
                 (x + 0.008, z - e * 0.8), (x - 0.008, z - e * 0.8)], y - 0.002, 0.012, H, "blanco")
        r = min(e, 0.0075)
        p.decal([(x - r, z - r * 0.7), (x - r, z + r * 0.8), (x + r, z + r * 0.8), (x + r, z - r * 0.7)],
                y - 0.0035, 0.004, H, "iris")
        p.decal([(x - 0.0030, z - 0.002), (x - 0.0030, z + 0.003), (x + 0.0030, z + 0.003), (x + 0.0030, z - 0.002)],
                y - 0.0045, 0.003, H, "ojo")
        p.decal([(x - 0.020, z + e - 0.001), (x - 0.008, z + e + 0.004), (x + 0.008, z + e + 0.004),
                 (x + 0.020, z + e - 0.001), (x + 0.008, z + e), (x - 0.008, z + e)], y - 0.005, 0.012, H, "sombra")
        if f.get("lash"):
            p.decal([(x - 0.018, z + 0.001), (x - 0.008, z + e + 0.0025), (x + 0.008, z + e + 0.0025),
                     (x + 0.018, z + 0.001), (x + 0.008, z + e - 0.001), (x - 0.008, z + e - 0.001)],
                    y - 0.006, 0.006, H, "ojo")
            p.decal([(x + s * 0.016, z), (x + s * 0.026, z + 0.007), (x + s * 0.014, z + 0.006)],
                    y - 0.005, 0.008, H, "ojo")
        thick, drop = f["brow"]
        bz = 1.741
        inner, outer = s * 0.012, s * 0.064
        p.decal([(inner, bz - drop), (inner, bz - drop + thick), (outer, bz + 0.003 + thick * 0.6), (outer, bz + 0.003)],
                front(1.744) - 0.006, 0.014, H, "pelo")
        # oreja
        w_ear = interp(profile, 1.70, 1)
        p.loft("x", [(s * (w_ear - 0.012), 0.008, 1.705, 0.014, 0.026, H),
                     (s * (w_ear + 0.014), 0.014, 1.710, 0.019, 0.032, H)], "piel", n=6)
        if f.get("lines"):
            p.decal([(s * 0.020, 1.668), (s * 0.024, 1.668), (s * 0.044, 1.640), (s * 0.040, 1.639)],
                    front(1.655) - 0.002, 0.012, H, "sombra")
            p.decal([(s * 0.022, 1.699), (s * 0.052, 1.697), (s * 0.052, 1.700), (s * 0.022, 1.703)],
                    front(1.70) - 0.002, 0.010, H, "sombra")

    long, wide = f["nose"]
    top = (0.0, front(1.728) - 0.004, 1.728)
    tip = (0.0, front(1.682) - long, 1.680)
    left = (wide, front(1.674) + 0.002, 1.672)
    right = (-wide, front(1.674) + 0.002, 1.672)
    under = (0.0, front(1.668) + 0.002, 1.664)
    p.mesh([top, tip, left, right, under], [[0, 1, 2], [0, 3, 1], [1, 4, 2], [1, 3, 4], [0, 2, 4, 3]], H, "piel")

    m, mz = f["mouth"], 1.643
    k = f.get("lips", 1.0)
    y = front(mz) - 0.003
    p.decal([(-m, mz), (-m * 0.4, mz + 0.006 * k), (0, mz + 0.003 * k), (m * 0.4, mz + 0.006 * k), (m, mz), (0, mz - 0.001)],
            y - 0.001, 0.014, H, "labio")
    p.decal([(-m * 0.75, mz - 0.003), (0, mz - 0.003), (m * 0.75, mz - 0.003), (m * 0.4, mz - 0.010 * k),
             (-m * 0.4, mz - 0.010 * k)], y + 0.001, 0.012, H, "labio" if FEMALE else "sombra")
    if f.get("scar"):
        p.decal([(0.048, 1.777), (0.0505, 1.777), (0.0455, 1.756), (0.043, 1.757)], front(1.766) - 0.001, 0.010, H, "labio")
        p.decal([(0.040, 1.703), (0.043, 1.704), (0.035, 1.678), (0.0325, 1.679)], front(1.69) + 0.001, 0.010, H, "labio")


for name, spec in FACES.items():
    face_variant(name, spec)

# ── Pelo ──
CENTER_Y = 0.008


def head_ring(z, grow):
    return outline(z, interp(BASE_HEAD, z, 1), interp(BASE_HEAD, z, 2), interp(BASE_HEAD, z, 3), grow)


def cap(p, front_z, side_z, back_z, grow=1.07, lift=0.016):
    """Casquete de pelo: el borde inferior sube en la frente y baja hacia la nuca."""
    edge = [front_z, front_z, front_z - 0.012, side_z, side_z - 0.02, back_z, back_z]
    edge += edge[-2:0:-1]
    low = [head_ring(z, grow)[i] for i, z in enumerate(edge)]
    mid = [head_ring(max(z + 0.02, 1.795), grow + 0.02)[i] for i, z in enumerate(edge)]
    top = [(x, y, 1.840 + lift) for x, y, _ in head_ring(1.828, 0.90)]
    crown = [(x, y, 1.856 + lift) for x, y, _ in head_ring(1.828, 0.48)]
    p.shell([low, mid, top, crown], H, "pelo")


p = part("Hair_corto")
cap(p, 1.785, 1.735, 1.668, grow=1.05, lift=0.008)

p = part("Hair_peinado")
cap(p, 1.776, 1.715, 1.650)
p.shell([
    [(-0.085, -0.108, 1.782), (0.060, -0.118, 1.786), (0.090, -0.085, 1.790), (-0.090, -0.080, 1.788)],
    [(-0.095, -0.100, 1.838), (0.040, -0.128, 1.866), (0.080, -0.060, 1.850), (-0.085, -0.050, 1.846)],
    [(-0.060, -0.040, 1.866), (0.030, -0.060, 1.884), (0.050, 0.020, 1.872), (-0.050, 0.020, 1.866)],
], H, "pelo")


def curtain(p, rows, w_of):
    """Melena: banda en C por detrás y los lados de la cabeza."""
    loops = []
    for z, width, front, back in rows:
        outer = [(width, front), (width * 1.06, 0.040), (width * 0.75, back - 0.010), (0.0, back),
                 (-width * 0.75, back - 0.010), (-width * 1.06, 0.040), (-width, front)]
        inner = [(x * 0.80, y - 0.022 if y > front else y + 0.006) for x, y in outer[::-1]]
        loops.append([(x, y, z) for x, y in outer + inner])
    p.shell(loops, w_of, "pelo")


def long_weights(x, y, z):
    k = max(0.0, min(1.0, (1.66 - z) / 0.16))
    return {"Head": 1.0 - 0.8 * k, "spine_03": 0.8 * k + 1e-4}


p = part("Hair_largo")
cap(p, 1.780, 1.735, 1.700, grow=1.08)
curtain(p, [(1.815, 0.092, -0.040, 0.112), (1.760, 0.111, -0.045, 0.130), (1.680, 0.122, -0.030, 0.140),
            (1.580, 0.130, -0.010, 0.142), (1.500, 0.105, 0.015, 0.146)], long_weights)

p = part("Hair_media")
cap(p, 1.782, 1.740, 1.700, grow=1.08)
curtain(p, [(1.818, 0.092, -0.055, 0.112), (1.766, 0.112, -0.062, 0.132), (1.690, 0.124, -0.062, 0.142), (1.632, 0.112, -0.050, 0.128)], H)

p = part("Hair_coleta")
cap(p, 1.782, 1.725, 1.665)
p.loft("z", [(1.530, 0.0, 0.158, 0.012, 0.012, W("Head", 0.3, "spine_03", 0.7)),
             (1.640, 0.0, 0.168, 0.040, 0.034, W("Head", 0.7, "neck_01", 0.3)),
             (1.740, 0.0, 0.152, 0.038, 0.034, H),
             (1.775, 0.0, 0.112, 0.022, 0.022, H)], "pelo", n=6)
p.loft("y", [(0.108, 0.0, 1.773, 0.030, 0.030, H), (0.132, 0.0, 1.766, 0.030, 0.030, H)], "cuero", n=6)

p = part("Hair_mono")
cap(p, 1.782, 1.725, 1.665)
p.loft("z", [(1.838, 0.0, 0.060, 0.030, 0.030, H), (1.866, 0.0, 0.070, 0.056, 0.056, H),
             (1.910, 0.0, 0.074, 0.048, 0.048, H), (1.932, 0.0, 0.074, 0.018, 0.018, H)], "pelo", n=8)

p = part("Hair_cresta")
crest = [(-0.100, 1.775, 1.800), (-0.072, 1.800, 1.880), (-0.010, 1.825, 1.915),
         (0.060, 1.810, 1.900), (0.108, 1.750, 1.842), (0.120, 1.690, 1.735)]
p.shell([[(-0.034, y, lo), (0.034, y, lo), (0.011, y * 1.12, hi), (-0.011, y * 1.12, hi)]
         for y, lo, hi in crest], H, "pelo")

# ── Barbas ──


def jaw_band(p, rows, grow):
    """Banda que abraza la mandíbula por delante. rows: (z de arriba, z de abajo, ancho, y del frente)."""
    xs = [-1.0, -0.82, -0.45, 0.0, 0.45, 0.82, 1.0]
    loops = []
    for i, x in enumerate(xs):
        top, low, width, yf = rows[abs(i - 3)]
        y = yf + 0.072 * abs(x) ** 3
        loops.append([(x * width, y - grow, top), (x * width, y - grow, low),
                      (x * width * 0.9, y + 0.022, low), (x * width * 0.9, y + 0.022, top)])
    p.shell(loops, H, "pelo")


def moustache(p):
    for s in (1, -1):
        p.decal([(0.0, 1.664), (s * 0.026, 1.660), (s * 0.046, 1.636), (s * 0.022, 1.648), (0.0, 1.650)],
                -0.114, 0.018, H, "pelo")


if not FEMALE:
    p = part("Beard_bigote")
    moustache(p)

    p = part("Beard_corta")
    jaw_band(p, [(1.630, 1.592, 0.092, -0.102), (1.630, 1.596, 0.092, -0.102),
                 (1.646, 1.608, 0.092, -0.102), (1.690, 1.625, 0.096, -0.100)], 0.008)
    moustache(p)

    p = part("Beard_larga")
    jaw_band(p, [(1.630, 1.500, 0.096, -0.106), (1.630, 1.525, 0.096, -0.106),
                 (1.646, 1.570, 0.096, -0.104), (1.695, 1.620, 0.098, -0.100)], 0.012)
    moustache(p)

arms, hands, legs, feet = part("Body_arms"), part("Body_hands"), part("Body_legs"), part("Body_feet")


def arm_rings(s, o, side, start=0):
    """Anillos del brazo (hombro -> muñeca) con los radios aumentados en `o`."""
    u, l = f"upperarm_{side}", f"lowerarm_{side}"
    rows = [
        (0.150, 0.034, 1.432, 0.056, W(f"clavicle_{side}", 0.6, u, 0.4)),
        (0.228, 0.062, 1.454, 0.063, W(u, 1)),
        (0.340, 0.068, 1.456, 0.055, W(u, 1)),
        (0.430, 0.072, 1.456, 0.045, W(u, 1)),
        (0.463, 0.073, 1.456, 0.045, W(u, 0.5, l, 0.5)),
        (0.505, 0.072, 1.456, 0.052, W(l, 1)),
        (0.600, 0.069, 1.456, 0.043, W(l, 1)),
        (0.700, 0.065, 1.456, 0.031, W(l, 0.6, f"hand_{side}", 0.4)),
    ]
    return [(s * x, y, z, r * ARM_LIMB + o, r * ARM_LIMB + o, w) for x, y, z, r, w in rows[start:]]


def hand_shape(p, s, side, o, mat):
    """Manopla: la punta sigue a los dedos del corazón para poder cerrar el puño."""
    h, m1, m2 = f"hand_{side}", f"middle_01_{side}", f"middle_02_{side}"
    p.loft("x", [(s * x, y, 1.456, a + o, b + o, w) for x, y, a, b, w in [
        (0.695, 0.064, 0.034, 0.030, W(h, 1)),
        (0.745, 0.064, 0.052, 0.034, W(h, 1)),
        (0.797, 0.064, 0.052, 0.031, W(h, 0.5, m1, 0.5)),
        (0.838, 0.064, 0.046, 0.026, W(m1, 0.8, m2, 0.2)),
        (0.862, 0.064, 0.032, 0.018, W(m1, 0.5, m2, 0.5)),
    ]], mat)
    t1 = f"thumb_01_{side}"
    p.loft("x", [
        (s * 0.712, 0.040, 1.446, 0.022 + o, 0.022 + o, W(h, 1)),
        (s * 0.755, 0.022, 1.432, 0.022 + o, 0.022 + o, W(h, 0.4, t1, 0.6)),
        (s * 0.792, 0.022, 1.420, 0.014 + o, 0.014 + o, W(t1, 1)),
    ], mat, n=6)


def leg_rows(side):
    t, c, f = f"thigh_{side}", f"calf_{side}", f"foot_{side}"
    return [(z, y, r * LEG_LIMB, w) for z, y, r, w in [  # z, y, radio, pesos (de arriba abajo)
        (0.975, 0.032, 0.062, W("pelvis", 0.6, t, 0.4)),
        (0.890, 0.036, 0.092, W(t, 1)),
        (0.720, 0.036, 0.074, W(t, 1)),
        (0.575, 0.036, 0.058, W(t, 1)),
        (0.542, 0.034, 0.057, W(t, 0.5, c, 0.5)),
        (0.500, 0.038, 0.062, W(c, 1)),
        (0.390, 0.050, 0.064, W(c, 1)),
        (0.170, 0.078, 0.043, W(c, 1)),
        (0.085, 0.088, 0.042, W(c, 0.4, f, 0.6)),
    ]]


def foot_shape(p, s, side, o, mat):
    f, b = f"foot_{side}", f"ball_{side}"
    p.loft("y", [(y, s * 0.114, h / 2, a + o, h / 2 * 1.3 + o, w) for y, a, h, w in [
        (0.140, 0.044, 0.095, W(f, 1)),
        (0.080, 0.056, 0.135, W(f, 1)),
        (0.000, 0.060, 0.095, W(f, 1)),
        (-0.060, 0.062, 0.072, W(f, 0.3, b, 0.7)),
        (-0.150, 0.046, 0.048, W(b, 1)),
    ]], mat)


for side, s in SIDES:
    arms.loft("x", arm_rings(s, 0.0, side), "piel")
    hand_shape(hands, s, side, 0.0, "piel")
    legs.loft("z", [(z, s * 0.114, y, r, r, w) for z, y, r, w in leg_rows(side)], "piel")
    upper = leg_rows(side)[:3]  # calzón: cadera y arranque del muslo, siempre por fuera de la piel
    cuff = (0.835, 0.036, upper[1][2] + (upper[2][2] - upper[1][2]) * 0.32, upper[1][3])
    legs.loft("z", [(z, s * 0.114, y, r + 0.006, r + 0.006, w) for z, y, r, w in upper[:2] + [cuff]], "ropa",
              caps=(False, False))
    foot_shape(feet, s, side, -0.003, "piel")

# ── Set de caballero ──────────────────────────────────────────────────────
helm = part("Armor_head")
helm.loft("z", [
    (1.590, 0, 0.000, 0.112, 0.122, H),
    (1.660, 0, 0.002, 0.116, 0.128, H),
    (1.780, 0, 0.008, 0.118, 0.126, H),
    (1.850, 0, 0.010, 0.085, 0.092, H),
    (1.895, 0, 0.012, 0.012, 0.014, H),
], "acero", turn=0, caps=(False, True))
helm.loft("z", [(1.758, 0, 0.007, 0.123, 0.132, H), (1.786, 0, 0.008, 0.123, 0.132, H)], "oro", turn=0, caps=(False, False))
helm.loft("z", [(1.708, 0, 0.004, 0.122, 0.133, H), (1.736, 0, 0.004, 0.122, 0.134, H)], "ojo", turn=0, caps=(False, False))
helm.box((0, -0.128, 1.665), (0.018, 0.016, 0.150), H, "acero_osc")
helm.loft("y", [
    (-0.060, 0, 1.875, 0.013, 0.025, H),
    (0.030, 0, 1.935, 0.020, 0.062, H),
    (0.170, 0, 1.860, 0.012, 0.035, H),
], "rojo", n=6)

chest = part("Armor_chest")
torso_band(chest, 1.030, 1.535, 0.009, "tela")
for side, s in SIDES:
    chest.loft("x", arm_rings(s, 0.007, side)[:6], "tela")
chest.loft("z", [
    (1.075, 0, 0.012, 0.147, 0.112, W("spine_01", 1)),
    (1.230, 0, -0.004, 0.176, 0.132, W("spine_02", 1)),
    (1.380, 0, -0.008, 0.214, 0.155, W("spine_03", 1)),
    (1.490, 0, 0.012, 0.192, 0.122, W("spine_03", 1)),
    (1.545, 0, 0.030, 0.088, 0.080, W("spine_03", 0.7, "neck_01", 0.3)),
], "acero", turn=0)
chest.loft("z", [(1.530, 0, 0.030, 0.094, 0.086, W("spine_03", 0.6, "neck_01", 0.4)),
                 (1.575, 0, 0.030, 0.072, 0.070, W("neck_01", 1))], "acero_osc")
chest.loft("z", [(1.065, 0, 0.012, 0.158, 0.124, W("spine_01", 1)),
                 (1.115, 0, 0.010, 0.155, 0.122, W("spine_01", 1))], "cuero", turn=0)
chest.box((0, -0.118, 1.090), (0.055, 0.022, 0.045), W("spine_01", 1), "oro")
chest.box((0, -0.168, 1.355), (0.062, 0.018, 0.062), W("spine_03", 1), "oro")
shoulders = part("Armor_shoulders")
for side, s in SIDES:
    u, cl = f"upperarm_{side}", f"clavicle_{side}"
    shoulders.loft("x", [
        (s * 0.135, 0.040, 1.500, 0.070, 0.052, W(cl, 1)),
        (s * 0.215, 0.064, 1.492, 0.118, 0.102, W(cl, 0.35, u, 0.65)),
        (s * 0.305, 0.066, 1.474, 0.096, 0.090, W(u, 1)),
    ], "acero")
    shoulders.loft("x", [(s * 0.296, 0.066, 1.472, 0.104, 0.097, W(u, 1)),
                         (s * 0.318, 0.066, 1.470, 0.101, 0.095, W(u, 1))], "oro")
    shoulders.loft("x", [(s * 0.300, 0.067, 1.462, 0.084, 0.080, W(u, 1)),
                         (s * 0.362, 0.068, 1.456, 0.074, 0.072, W(u, 1))], "acero_osc")


def skirt_weights(x, y, z):
    """El faldón cuelga de la pelvis y sigue en parte al muslo de su lado."""
    follow = max(0.0, min(1.0, (1.02 - z) / 0.22)) * 0.75
    side = min(1.0, abs(x) / 0.09)
    return {"pelvis": 1.0 - follow * side, "thigh_l" if x >= 0 else "thigh_r": follow * side + 1e-4}


legs_a = part("Armor_legs")
torso_band(legs_a, 0.885, 1.060, 0.011, "tela")
for side, s in SIDES:
    legs_a.loft("z", [(z, s * 0.114, y, r + 0.008, r + 0.008, w) for z, y, r, w in leg_rows(side)], "tela")
legs_a.loft("z", [
    (1.070, 0, 0.012, 0.150, 0.114, skirt_weights),
    (0.980, 0, 0.022, 0.186, 0.136, skirt_weights),
    (0.850, 0, 0.026, 0.218, 0.146, skirt_weights),
], "acero_osc", n=10, turn=0, caps=(False, False))
legs_a.loft("z", [
    (1.060, 0, -0.112, 0.070, 0.012, skirt_weights),
    (0.850, 0, -0.140, 0.082, 0.012, skirt_weights),
    (0.700, 0, -0.128, 0.064, 0.010, skirt_weights),
], "rojo", n=4)

gloves, boots = part("Armor_hands"), part("Armor_boots")
for side, s in SIDES:
    rows = leg_rows(side)
    legs_a.loft("z", [(z, s * 0.114, y, r + 0.016, r + 0.016, w) for z, y, r, w in rows[1:4]], "acero", turn=0)
    legs_a.loft("z", [(z, s * 0.114, y - 0.006, r, r, w) for z, y, r, w in [
        (0.600, 0.036, 0.070, W(f"thigh_{side}", 1)),
        (0.542, 0.030, 0.092, W(f"thigh_{side}", 0.5, f"calf_{side}", 0.5)),
        (0.480, 0.038, 0.072, W(f"calf_{side}", 1)),
    ]], "acero_osc", turn=0)
    boots.loft("z", [(z, s * 0.114, y, r + 0.015, r + 0.015, w) for z, y, r, w in rows[5:]], "acero", turn=0)
    foot_shape(boots, s, side, 0.012, "acero_osc")
    gloves.loft("x", arm_rings(s, 0.014, side, 5), "acero", turn=0)
    gloves.loft("x", [(s * 0.625, 0.068, 1.456, 0.058, 0.058, W(f"lowerarm_{side}", 1)),
                      (s * 0.668, 0.067, 1.456, 0.064, 0.064, W(f"lowerarm_{side}", 1))], "cuero")
    hand_shape(gloves, s, side, 0.007, "acero_osc")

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
    sword.loft("z", [(-0.125, 0, 0, 0.026, 0.026, none), (-0.085, 0, 0, 0.026, 0.026, none)], "oro", n=6)
    sword.loft("z", [(-0.085, 0, 0, 0.017, 0.017, none), (0.075, 0, 0, 0.017, 0.017, none)], "cuero", n=6)
    sword.box((0, 0, 0.092), (0.040, 0.230, 0.034), none, "oro")
    sword.loft("z", [(0.105, 0, 0, 0.012, 0.042, none), (0.700, 0, 0, 0.010, 0.033, none),
                     (0.820, 0, 0, 0.002, 0.002, none)], "acero", n=4, turn=0)
    blade = sword.build()
    blade.parent = None
    blade.modifiers.clear()
    bpy.ops.object.select_all(action="DESELECT")
    blade.select_set(True)
    bpy.ops.export_scene.gltf(filepath=OUT.replace("lowpoly_male", "sword"), export_format="GLB",
                              use_selection=True, export_animations=False, export_yup=True)
print("OK", OUT)
