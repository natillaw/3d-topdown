"""Arco recurvo, flecha y carcaj del Arquero.

blender -b --factory-startup --python tools/blender/make_weapon_archer.py -- assets/models/lowpoly

Mismos ejes que sword.glb: el origen es el agarre y la pieza va a lo largo de +Z de Blender (+Y en Godot). La cuerda
queda del lado +Y de Blender (-Z en Godot), o sea hacia el arquero. La cuerda no va en el modelo: la estira
game/actors3d/archer_gear.gd entre las puntas y la mano. Las palas son piezas sueltas con el origen en su raíz para
poder doblarlas.
"""
import math
import os
import sys

import bmesh
import bpy

OUT = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)

# nombre -> color lineal. "verde" no es un rol de ArtKit: conserva este color tal cual.
COLORS = {"cuero": (0.15, 0.07, 0.03), "oro": (0.55, 0.33, 0.05), "verde": (0.035, 0.19, 0.045),
          "acero": (0.36, 0.39, 0.44), "blanco": (0.75, 0.73, 0.68)}
MATS = {}
for name, rgb in COLORS.items():
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.7
    m.diffuse_color = (*rgb, 1.0)
    MATS[name] = m


class Part:
    def __init__(self, name, origin=(0, 0, 0)):
        self.name, self.origin, self.verts, self.faces, self.mats = name, origin, [], [], []

    def face(self, points, mat):
        base = len(self.verts)
        self.verts += [tuple(p[i] - self.origin[i] for i in range(3)) for p in points]
        self.faces.append(list(range(base, base + len(points))))
        self.mats.append(mat)

    def loft(self, rings, mat, caps=(True, True)):
        """rings: listas de puntos de igual largo; mat: nombre o función(tramo, columna)."""
        of = mat if callable(mat) else (lambda i, j: mat)
        n, base = len(rings[0]), len(self.verts)
        for ring in rings:
            self.verts += [tuple(p[i] - self.origin[i] for i in range(3)) for p in ring]
        for i in range(len(rings) - 1):
            for j in range(n):
                self.faces.append([base + i * n + j, base + i * n + (j + 1) % n,
                                   base + (i + 1) * n + (j + 1) % n, base + (i + 1) * n + j])
                self.mats.append(of(i, j))
        if caps[0]:
            self.faces.append([base + j for j in range(n)][::-1])
            self.mats.append(of(0, 0))
        if caps[1]:
            self.faces.append([base + (len(rings) - 1) * n + j for j in range(n)])
            self.mats.append(of(len(rings) - 2, 0))

    def build(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.verts, [], self.faces)
        names = list(dict.fromkeys(self.mats))
        for m in names:
            mesh.materials.append(MATS[m])
        for poly, m in zip(mesh.polygons, self.mats):
            poly.material_index = names.index(m)
            poly.use_smooth = False
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0001)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = self.origin
        bpy.context.scene.collection.objects.link(obj)
        return obj


def ring(z, y, rx, ry, n=6, x=0.0):
    return [(x + rx * math.cos(math.tau * i / n + math.pi / n), y + ry * math.sin(math.tau * i / n + math.pi / n), z)
            for i in range(n)]


def export(name, parts):
    bpy.ops.object.select_all(action="DESELECT")
    total = 0
    objs = [p.build() for p in parts]
    for obj in objs:
        obj.select_set(True)
        obj.data.calc_loop_triangles()
        total += len(obj.data.loop_triangles)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True,
                              export_animations=False, export_yup=True)
    print("TRIS", name, total)
    for obj in objs:
        bpy.data.objects.remove(obj)


# --- Arco recurvo, 1,3 m ---
ROOT = 0.095
# (z, y, medio ancho, medio grueso): sale del mango, se curva hacia la cuerda y la punta vuelve al frente
LIMB = [(ROOT, -0.004, 0.026, 0.021), (0.26, 0.012, 0.031, 0.015), (0.43, 0.062, 0.026, 0.013),
        (0.555, 0.112, 0.018, 0.012), (0.61, 0.112, 0.015, 0.012), (0.668, 0.072, 0.012, 0.010)]
grip = Part("BowGrip")
grip.loft([ring(z, 0.0, rx, ry) for z, rx, ry in ((-0.105, 0.024, 0.027), (-0.07, 0.022, 0.024),
                                                   (0.06, 0.022, 0.024), (0.105, 0.024, 0.027))],
          lambda i, j: "cuero" if i == 1 else "oro")
limbs = [grip]
for sign, name in ((1.0, "BowTop"), (-1.0, "BowBottom")):
    part = Part(name, (0.0, 0.0, sign * ROOT))
    part.loft([ring(sign * z, y, rx, ry, 4) for z, y, rx, ry in LIMB], lambda i, j: "oro" if i >= 4 else "verde")
    limbs.append(part)
export("bow", limbs)

# --- Flecha: la muesca en el origen, la punta en +Z ---
arrow = Part("Arrow")
arrow.loft([ring(z, 0.0, 0.010, 0.010, 3) for z in (0.0, 0.66)], "cuero", caps=(True, False))
base = ring(0.65, 0.0, 0.030, 0.030, 4)
for i in range(4):
    arrow.face([base[i], base[(i + 1) % 4], (0.0, 0.0, 0.75)], "acero")
arrow.face(base[::-1], "acero")
for i in range(3):
    a = math.tau * i / 3 + math.pi / 6
    out = (math.cos(a), math.sin(a))
    arrow.face([(0, 0, 0.03), (out[0] * 0.048, out[1] * 0.048, 0.0), (out[0] * 0.048, out[1] * 0.048, 0.10),
                (0, 0, 0.17)], "verde")
export("arrow", [arrow])

# --- Carcaj con flechas asomando; el origen en su centro ---
quiver = Part("Quiver")
quiver.loft([ring(z, 0.0, r, r * 0.8, 7) for z, r in ((-0.27, 0.052), (-0.21, 0.064), (0.16, 0.074), (0.23, 0.086))],
            lambda i, j: "oro" if i == 2 else "cuero", caps=(True, True))
quiver.loft([ring(z, 0.0, r, r * 0.8, 7) for z, r in ((-0.06, 0.074), (0.0, 0.075))], "verde", caps=(False, False))
for x, y, z in ((-0.038, 0.010, 0.40), (0.006, -0.022, 0.43), (0.028, 0.024, 0.38)):
    quiver.loft([ring(h, y, 0.008, 0.008, 3, x) for h in (0.2, z - 0.09)], "cuero", caps=(False, False))
    for side in (-1, 1):
        quiver.face([(x, y, z - 0.11), (x + side * 0.032, y, z - 0.075), (x + side * 0.032, y, z), (x, y, z - 0.01)],
                    "verde" if x < 0.02 else "blanco")
export("quiver", [quiver])
