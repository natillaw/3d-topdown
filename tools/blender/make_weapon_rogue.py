"""Daga del pícaro (se usa una en cada mano; la izquierda se coge al revés en el juego).

blender -b --factory-startup --python tools/blender/make_weapon_rogue.py -- assets/models/lowpoly/dagger.glb

Mismos ejes y origen que sword.glb: el origen es el centro del puño y la hoja va hacia +Z. Máximo 120 triángulos.
Hoja ancha y curvada hacia un filo, para que se lea a tamaño de juego (unos 40 px de daga).
"""
import math
import sys

import bmesh
import bpy

OUT = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
COLORS = {"cuero": (0.15, 0.07, 0.03), "acero": (0.36, 0.39, 0.44), "oro": (0.55, 0.33, 0.05)}
NAMES = list(COLORS)
verts, faces, mats = [], [], []


def face(indices, mat):
    faces.append(indices)
    mats.append(NAMES.index(mat))


def shell(rings, mat, caps=(True, True)):
    n, base = len(rings[0]), len(verts)
    for ring in rings:
        verts.extend(ring)
    for i in range(len(rings) - 1):
        for j in range(n):
            a, b = base + i * n + j, base + i * n + (j + 1) % n
            face([a, b, b + n, a + n], mat)
    if caps[0]:
        face([base + j for j in range(n)][::-1], mat)
    if caps[1]:
        face([base + (len(rings) - 1) * n + j for j in range(n)], mat)


def circle(z, r, n=6):
    return [(r * math.cos(math.tau * i / n), r * math.sin(math.tau * i / n), z) for i in range(n)]


shell([circle(z, r) for z, r in ((-0.098, 0.012), (-0.078, 0.028), (-0.060, 0.016))], "oro", caps=(True, False))
shell([circle(z, r) for z, r in ((-0.060, 0.016), (0.052, 0.018))], "cuero", caps=(False, False))
# guarda corta, curvada hacia la hoja
shell([[(-t, y, z - h), (t, y, z - h), (t, y, z + h), (-t, y, z + h)] for y, z, t, h in (
    (-0.075, 0.085, 0.009, 0.008), (0.0, 0.060, 0.022, 0.016), (0.062, 0.074, 0.009, 0.008))], "oro")
# hoja: un filo recto y el otro panzudo; la punta se va hacia el recto. (z, y filo, y panza, grosor)
rows = ((0.072, -0.028, 0.030, 0.010), (0.160, -0.026, 0.044, 0.010), (0.270, -0.030, 0.042, 0.009),
        (0.360, -0.033, 0.018, 0.006))
base = len(verts)
shell([[(0, lo, z), (t, (lo + hi) / 2, z), (0, hi, z), (-t, (lo + hi) / 2, z)] for z, lo, hi, t in rows],
      "acero", caps=(False, False))
tip, last = len(verts), base + 4 * (len(rows) - 1)
verts.append((0.0, -0.034, 0.440))
for j in range(4):
    face([last + j, last + (j + 1) % 4, tip], "acero")

mesh = bpy.data.meshes.new("Dagger")
mesh.from_pydata(verts, [], faces)
for name in NAMES:
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*COLORS[name], 1.0)
    bsdf.inputs["Roughness"].default_value = 0.55 if name != "cuero" else 0.9
    bsdf.inputs["Metallic"].default_value = 0.25 if name != "cuero" else 0.0
    mesh.materials.append(m)
for poly, index in zip(mesh.polygons, mats):
    poly.material_index = index
    poly.use_smooth = False
bm = bmesh.new()
bm.from_mesh(mesh)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(mesh)
bm.free()
obj = bpy.data.objects.new("Dagger", mesh)
bpy.context.scene.collection.objects.link(obj)
obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=False, export_yup=True)
obj.data.calc_loop_triangles()
print("TRIS Dagger", len(obj.data.loop_triangles))
