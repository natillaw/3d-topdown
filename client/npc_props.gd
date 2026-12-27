extends RefCounted
## Trastos de mano de los habitantes (martillo, jarra, escoba...). Pocas caras, una malla compartida por
## trasto y materiales con los nombres de Blender, para que ArtKit los pinte y les ponga contorno como a un arma.

const MeshBake := preload("res://client/art/mesh_bake.gd")
const NAMES := ["hammer", "mug", "broom", "basket", "lute", "spear", "staff", "shield", "crate", "map"]

static var _meshes := {}


static func mesh(prop: String) -> ArrayMesh:
	if not _meshes.has(prop):
		_meshes[prop] = _build(prop)
	return _meshes[prop]


## [material, malla primitiva, posición, giro en radianes]
static func _parts(prop: String) -> Array:
	match prop:
		"hammer":  # mango a lo largo de +Y desde el puño
			return [["cuero", _cyl(0.024, 0.024, 0.34), Vector3(0, 0.11, 0)],
				["acero_osc", _box(0.075, 0.085, 0.17), Vector3(0, 0.28, 0)]]
		"mug":
			return [["cuero", _cyl(0.058, 0.066, 0.14), Vector3(0, 0.03, 0)],
				["oro", _cyl(0.069, 0.069, 0.022), Vector3(0, 0.0, 0)],
				["acero", _cyl(0.055, 0.055, 0.02), Vector3(0, 0.11, 0)],
				["oro", _box(0.022, 0.09, 0.05), Vector3(0, 0.035, -0.085)]]
		"broom":  # de la paja (origen) a la punta del palo
			return [["oro", _cyl(0.05, 0.14, 0.24), Vector3(0, 0.12, 0)],
				["rojo", _cyl(0.058, 0.064, 0.04), Vector3(0, 0.23, 0)],
				["cuero", _cyl(0.022, 0.022, 1.12), Vector3(0, 0.8, 0)]]
		"basket":  # cuelga del puño
			return [["cuero", _box(0.3, 0.035, 0.035), Vector3(0, 0.0, 0)],
				["cuero", _box(0.035, 0.16, 0.035), Vector3(-0.14, -0.07, 0)],
				["cuero", _box(0.035, 0.16, 0.035), Vector3(0.14, -0.07, 0)],
				["oro", _cyl(0.18, 0.13, 0.15), Vector3(0, -0.21, 0)],
				["rojo", _ball(0.065), Vector3(-0.07, -0.13, 0.02)],
				["rojo", _ball(0.065), Vector3(0.07, -0.12, -0.03)],
				["tela", _ball(0.06), Vector3(0.0, -0.11, 0.06)]]
		"lute":  # caja en el origen, mástil hacia +X
			return [["cuero", _ball(0.15), Vector3(-0.04, 0, 0), Vector3.ZERO, Vector3(1.15, 1.0, 0.55)],
				["oro", _cyl(0.048, 0.048, 0.02), Vector3(-0.02, 0, 0.084), Vector3(PI / 2, 0, 0)],
				["oro", _box(0.36, 0.06, 0.04), Vector3(0.3, 0, 0.03)],
				["acero_osc", _box(0.11, 0.1, 0.05), Vector3(0.52, 0.015, 0.03), Vector3(0, 0, 0.35)]]
		"spear":
			return [["cuero", _cyl(0.026, 0.026, 1.9), Vector3(0, 0.95, 0)],
				["rojo", _cyl(0.045, 0.045, 0.07), Vector3(0, 1.84, 0)],
				["acero", _cyl(0.0, 0.065, 0.26), Vector3(0, 2.01, 0)]]
		"staff":
			return [["cuero", _cyl(0.028, 0.034, 1.55), Vector3(0, 0.775, 0)],
				["oro", _cyl(0.07, 0.04, 0.09), Vector3(0, 1.56, 0)],
				["tela", _ball(0.085), Vector3(0, 1.68, 0)]]
		"shield":
			return [["acero_osc", _cyl(0.27, 0.27, 0.04), Vector3.ZERO, Vector3(PI / 2, 0, 0)],
				["rojo", _cyl(0.22, 0.22, 0.04), Vector3(0, 0, 0.012), Vector3(PI / 2, 0, 0)],
				["oro", _ball(0.075), Vector3(0, 0, 0.04), Vector3.ZERO, Vector3(1, 1, 0.6)]]
		"crate":
			return [["cuero", _box(0.34, 0.26, 0.28), Vector3.ZERO],
				["oro", _box(0.36, 0.035, 0.3), Vector3(0, 0.07, 0)],
				["oro", _box(0.36, 0.035, 0.3), Vector3(0, -0.07, 0)]]
		"map":
			return [["oro", _box(0.4, 0.27, 0.012), Vector3.ZERO],
				["cuero", _cyl(0.028, 0.028, 0.3), Vector3(-0.21, 0, 0)],
				["cuero", _cyl(0.028, 0.028, 0.3), Vector3(0.21, 0, 0)],
				["rojo", _box(0.07, 0.07, 0.014), Vector3(0.07, 0.04, 0.0)]]
	return []


static func _build(prop: String) -> ArrayMesh:
	var tools := {}
	for part: Array in _parts(prop):
		var key: String = part[0]
		if not tools.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = st
		var turn: Vector3 = part[3] if part.size() > 3 else Vector3.ZERO
		var basis := Basis.from_euler(turn)
		if part.size() > 4:
			basis = basis * Basis.from_scale(part[4])
		(tools[key] as SurfaceTool).append_from(part[1], 0, Transform3D(basis, part[2]))
	var out := ArrayMesh.new()
	for key: String in tools:
		(tools[key] as SurfaceTool).commit(out)
		var material := StandardMaterial3D.new()
		material.resource_name = key
		material.albedo_color = ArtKit.PALETTE[ArtKit.ROLES[key]]
		out.surface_set_material(out.get_surface_count() - 1, material)
	# Lo mismo que hace ArtKit con un arma, pero aquí al cargar: son diez mallas diminutas y no se hornean.
	var shaped := MeshBake.treat(out, MeshBake.SMOOTH_CREASE, false)
	shaped.set_meta("art", true)
	for s in out.get_surface_count():
		shaped.surface_set_material(s, out.surface_get_material(s))
	return shaped


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


static func _cyl(top: float, bottom: float, height: float) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = 8
	m.rings = 0
	return m


static func _ball(radius: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 8
	m.rings = 4
	return m
