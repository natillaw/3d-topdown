"""Bastón del mago (staff.glb). Mismos ejes y agarre que sword.glb: origen en la mano, el bastón hacia +Z.

Uso:  blender -b --factory-startup --python tools/blender/make_weapon_mage.py -- assets/models/lowpoly/staff.glb
"""
import math
import sys

import bmesh
import bpy

OUT = sys.argv[sys.argv.index("--") + 1]
BOTTOM, TOP = -0.80, 0.80  # contera y punta del cristal

bpy.ops.wm.read_factory_settings(use_empty=True)

# Nombres de los materiales del juego (ArtKit.ROLES); "iris" es el azul del cristal.
COLORS = {"cuero": (0.15, 0.07, 0.03), "oro": (0.55, 0.33, 0.05), "iris": (0.05, 0.22, 0.45)}
verts, faces, mats = [], [], []


def shell(loops, mat, caps=(True, True)):
    """Une anillos con el mismo número de puntos."""
    n, base = len(loops[0]), len(verts)
    for loop in loops:
        verts.extend(loop)
    for i in range(len(loops) - 1):
        for j in range(n):
            faces.append([base + i * n + j, base + i * n + (j + 1) % n, base + (i + 1) * n + (j + 1) % n,
                          base + (i + 1) * n + j])
            mats.append(mat)
    if caps[0]:
        faces.append([base + j for j in range(n)][::-1])
        mats.append(mat)
    if caps[1]:
        faces.append([base + (len(loops) - 1) * n + j for j in range(n)])
        mats.append(mat)


def ring(z, r, n=6, x=0.0, y=0.0, turn=0.0):
    return [(x + r * math.cos(math.tau * (i + turn) / n), y + r * math.sin(math.tau * (i + turn) / n), z) for i in range(n)]


def point(loop, apex, mat):
    base = len(verts)
    verts.extend(loop)
    verts.append(apex)
    for j in range(len(loop)):
        faces.append([base + j, base + (j + 1) % len(loop), base + len(loop)])
        mats.append(mat)


# contera de metal y asta de madera, algo más gruesa arriba
shell([ring(BOTTOM, 0.014), ring(BOTTOM + 0.09, 0.024)], "oro", (True, False))
shell([ring(z, r) for z, r in ((BOTTOM + 0.09, 0.019), (-0.10, 0.021), (0.12, 0.021), (0.46, 0.026))], "cuero",
      (False, False))
# virola bajo la cabeza y anillo del agarre
shell([ring(0.455, 0.030), ring(0.50, 0.046), ring(0.535, 0.028)], "oro")
shell([ring(0.085, 0.029), ring(0.115, 0.029)], "oro")
# tres garras que abrazan el cristal
for k in range(3):
    a = math.tau * k / 3 + math.pi / 6
    path = ((0.52, 0.022, 0.020), (0.60, 0.105, 0.019), (0.70, 0.112, 0.015), (0.775, 0.062, 0.006))
    shell([ring(z, t, 4, r * math.cos(a), r * math.sin(a)) for z, r, t in path], "oro", (False, True))
# cristal: grande y alargado, es lo que se lee a tamaño de juego
middle = ring(0.665, 0.078)
point(middle, (0.0, 0.0, TOP + 0.04), "iris")
point(middle[::-1], (0.0, 0.0, 0.54), "iris")

mesh = bpy.data.meshes.new("Staff")
mesh.from_pydata(verts, [], faces)
names = list(dict.fromkeys(mats))
for name in names:
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*COLORS[name], 1.0)
    bsdf.inputs["Roughness"].default_value = 0.55
    bsdf.inputs["Metallic"].default_value = 0.25 if name == "oro" else 0.0
    mesh.materials.append(m)
for poly, name in zip(mesh.polygons, mats):
    poly.material_index = names.index(name)
    poly.use_smooth = False
bm = bmesh.new()
bm.from_mesh(mesh)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(mesh)
bm.free()
obj = bpy.data.objects.new("Staff", mesh)
bpy.context.scene.collection.objects.link(obj)
obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=False,
                          export_yup=True)
mesh.calc_loop_triangles()
print("TRIS Staff", len(mesh.loop_triangles))
assert len(mesh.loop_triangles) <= 200
