extends Node3D
## Geometría de la ciudad a partir del FloorLayout: suelo, calles, agua, edificios, Torre, adornos.
## Las mallas y los materiales se comparten para que Godot pueda agrupar las llamadas de dibujo.

const PX := 1.0 / 40.0
const TILE := 32.0 * PX
const WALL_COLORS := {
	"house": Color(0.72, 0.64, 0.50), "store": Color(0.66, 0.55, 0.38), "blacksmith": Color(0.42, 0.40, 0.40),
	"tailor": Color(0.70, 0.56, 0.62), "library": Color(0.55, 0.50, 0.62), "church": Color(0.80, 0.78, 0.72),
	"carpenter": Color(0.58, 0.42, 0.26), "alchemist": Color(0.45, 0.60, 0.50), "tavern": Color(0.68, 0.48, 0.30),
	"guild": Color(0.50, 0.56, 0.68), "merchant": Color(0.74, 0.60, 0.34), "bakery": Color(0.80, 0.68, 0.46),
	"bank": Color(0.62, 0.62, 0.66), "guard": Color(0.50, 0.50, 0.52), "hall": Color(0.76, 0.70, 0.58),
	"wizard": Color(0.40, 0.36, 0.58),
}
const ROOFS: Array[Color] = [Color(0.55, 0.20, 0.16), Color(0.30, 0.34, 0.46), Color(0.42, 0.28, 0.18), Color(0.24, 0.40, 0.34)]

var _materials := {}
var _meshes := {}
## Edificios que se vuelven translúcidos cuando tapan al héroe: [{box: AABB, parts: [MeshInstance3D], faded: bool}]
var _occluders: Array = []


func build(layout: FloorLayout) -> void:
	_ground(layout)
	for i in layout.buildings.size():
		_building(layout.buildings[i], i)
	for landmark: Dictionary in layout.landmarks:
		_tower(_at(landmark["position"]))
	for prop: Dictionary in layout.props:
		_prop(String(prop["kind"]), _at(prop["position"]), int(prop.get("variant", 0)))
	for item: Dictionary in layout.decor:
		_prop(String(item["kind"]), _at(item["position"]), 0)
	for torch: Vector2 in layout.torches:
		_prop("lamppost", _at(torch), 0)
	# La fuente es el único obstáculo grande sin prop propio.
	for obstacle: Dictionary in layout.obstacles:
		if not bool(obstacle.get("hidden", false)):
			_fountain(_at(obstacle["position"]), float(obstacle["radius"]) * PX)


## Vuelve translúcido lo que quede entre la cámara y el héroe.
func fade_occluders(chest: Vector3, to_camera: Vector3) -> void:
	for entry: Dictionary in _occluders:
		var hit: bool = (entry["box"] as AABB).intersects_ray(chest, to_camera) != null
		if hit == entry["faded"]:
			continue
		entry["faded"] = hit
		for part: MeshInstance3D in entry["parts"]:
			var color: Color = part.get_meta("color")
			part.material_override = _material(Color(color, 0.28) if hit else color)


func _at(point: Vector2) -> Vector3:
	return Vector3(point.x * PX, 0.0, point.y * PX)


func _material(color: Color, glow := false) -> StandardMaterial3D:
	var key := color.to_html() + ("g" if glow else "")
	if not _materials.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.95
		if color.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if glow:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[key] = material
	return _materials[key]


func _add(mesh: Mesh, color: Color, at: Vector3, glow := false) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(color, glow)
	instance.set_meta("color", color)
	instance.position = at
	add_child(instance)
	return instance


func _box(size: Vector3, color: Color, at: Vector3, glow := false) -> MeshInstance3D:
	var key := "b%s" % size
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		_meshes[key] = mesh
	return _add(_meshes[key], color, at, glow)


func _cylinder(bottom: float, top: float, height: float, color: Color, at: Vector3, glow := false) -> MeshInstance3D:
	var key := "c%s:%s:%s" % [bottom, top, height]
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = bottom
		mesh.top_radius = top
		mesh.height = height
		mesh.radial_segments = 8
		mesh.rings = 0
		_meshes[key] = mesh
	return _add(_meshes[key], color, at, glow)


func _ball(radius: float, color: Color, at: Vector3, glow := false) -> MeshInstance3D:
	var key := "s%s" % radius
	if not _meshes.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = radius * 2.0
		mesh.radial_segments = 8
		mesh.rings = 4
		_meshes[key] = mesh
	return _add(_meshes[key], color, at, glow)


func _prism(size: Vector3, color: Color, at: Vector3) -> MeshInstance3D:
	var mesh := PrismMesh.new()
	mesh.size = size
	return _add(mesh, color, at)


## Muchas casillas iguales en una sola llamada de dibujo.
func _tiles(cells: Array[Vector3], size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = cells.size()
	for i in cells.size():
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, cells[i]))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _ground(layout: FloorLayout) -> void:
	var size := layout.size * PX
	_box(Vector3(size.x, 0.4, size.y), Color(0.27, 0.36, 0.20), Vector3(size.x / 2, -0.2, size.y / 2))
	var road: Array[Vector3] = []
	var road_dark: Array[Vector3] = []
	var water: Array[Vector3] = []
	var grass: Array[Vector3] = []
	var wall: Array[Vector3] = []
	for r in layout.grid.rows:
		for c in layout.grid.cols:
			var at := Vector3((c + 0.5) * TILE, 0.0, (r + 0.5) * TILE)
			match layout.grid.get_cell(c, r):
				TileGrid.ROAD:
					(road if (c * 7 + r * 13) % 5 != 0 else road_dark).append(at + Vector3(0, 0.005, 0))
				TileGrid.WATER:
					water.append(at + Vector3(0, 0.01, 0))
				TileGrid.WALL:
					wall.append(at + Vector3(0, 0.5, 0))
				TileGrid.FLOOR:
					if (c * 31 + r * 17) % 11 == 0:
						grass.append(at + Vector3(0, 0.002, 0))
	_tiles(road, Vector3(TILE - 0.02, 0.02, TILE - 0.02), Color(0.52, 0.49, 0.43))
	_tiles(road_dark, Vector3(TILE - 0.02, 0.02, TILE - 0.02), Color(0.45, 0.43, 0.39))
	_tiles(water, Vector3(TILE, 0.02, TILE), Color(0.20, 0.42, 0.58))
	_tiles(grass, Vector3(TILE, 0.01, TILE), Color(0.31, 0.41, 0.22))
	_tiles(wall, Vector3(TILE, 1.0, TILE), Color(0.36, 0.34, 0.31))


func _building(spec: Dictionary, index: int) -> void:
	var id: String = spec["id"]
	var foot := _at(spec["foot"])
	var wide := 3.0 * TILE
	var deep := 3.0 * TILE - 0.1
	var height := 2.6 if id in ["church", "hall", "guild", "library", "wizard"] else 2.1
	var center := Vector3(foot.x, 0.0, foot.z - deep / 2)
	var color: Color = WALL_COLORS.get(id, Color(0.70, 0.62, 0.48))
	var roof: Color = ROOFS[index % ROOFS.size()]
	var parts: Array = [
		_box(Vector3(wide, height, deep), color, center + Vector3(0, height / 2, 0)),
		_prism(Vector3(wide + 0.3, 1.1, deep + 0.3), roof, center + Vector3(0, height + 0.55, 0)),
		_box(Vector3(0.6, 1.2, 0.08), Color(0.24, 0.15, 0.09), Vector3(foot.x, 0.6, foot.z + 0.02)),
		_box(Vector3(0.42, 0.45, 0.08), Color(0.95, 0.80, 0.45), Vector3(foot.x - 0.75, 1.2, foot.z + 0.02)),
		_box(Vector3(0.42, 0.45, 0.08), Color(0.95, 0.80, 0.45), Vector3(foot.x + 0.75, 1.2, foot.z + 0.02)),
		_box(Vector3(0.08, 0.45, 0.42), Color(0.95, 0.80, 0.45), center + Vector3(wide / 2, 1.2, 0)),
	]
	match id:
		"church":
			parts.append(_box(Vector3(0.12, 0.7, 0.12), Color(0.85, 0.75, 0.35), center + Vector3(0, height + 1.4, deep / 2)))
			parts.append(_box(Vector3(0.45, 0.12, 0.12), Color(0.85, 0.75, 0.35), center + Vector3(0, height + 1.5, deep / 2)))
		"blacksmith", "bakery", "tavern":
			parts.append(_box(Vector3(0.4, 1.0, 0.4), Color(0.30, 0.27, 0.26), center + Vector3(0.7, height + 0.7, -0.4)))
		"wizard":
			parts.append(_ball(0.22, Color(0.55, 0.75, 1.0), center + Vector3(0, height + 1.35, deep / 2), true))
	var label := Label3D.new()
	label.text = String(spec["label"])
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 48
	label.outline_size = 14
	label.pixel_size = 0.004
	label.position = Vector3(foot.x, height + 0.25, foot.z + 0.2)
	add_child(label)
	_occluders.append({"box": AABB(center - Vector3(wide / 2, 0, deep / 2), Vector3(wide, height + 1.1, deep)),
		"parts": parts, "faded": false})


func _tower(foot: Vector3) -> void:
	var stone := Color(0.46, 0.45, 0.52)
	var dark := Color(0.34, 0.33, 0.40)
	var center := foot + Vector3(0, 0, -4.8)
	var parts: Array = [
		_box(Vector3(12.0, 3.2, 9.4), stone, center + Vector3(0, 1.6, 0)),
		_box(Vector3(12.4, 0.35, 9.8), dark, center + Vector3(0, 3.35, 0)),
		_cylinder(4.2, 3.6, 8.0, stone, center + Vector3(0, 7.5, 0)),
		_cylinder(4.0, 4.0, 0.4, dark, center + Vector3(0, 11.6, 0)),
		_cylinder(3.2, 2.4, 10.0, stone, center + Vector3(0, 16.8, 0)),
		_box(Vector3(2.8, 2.7, 0.2), Color(0.10, 0.07, 0.12), foot + Vector3(0, 1.35, -0.02)),
		_box(Vector3(3.4, 0.35, 0.3), Color(0.80, 0.65, 0.28), foot + Vector3(0, 2.9, 0)),
	]
	for x: float in [-4.5, -2.6, 2.6, 4.5]:
		parts.append(_box(Vector3(0.45, 1.0, 0.1), Color(0.55, 0.75, 1.0), foot + Vector3(x, 1.8, -0.06), true))
	_occluders.append({"box": AABB(center - Vector3(6.0, 0, 4.7), Vector3(12.0, 12.0, 9.4)), "parts": parts, "faded": false})


func _fountain(at: Vector3, radius: float) -> void:
	_cylinder(radius + 0.25, radius + 0.2, 0.45, Color(0.62, 0.60, 0.56), at + Vector3(0, 0.22, 0))
	_cylinder(radius, radius, 0.06, Color(0.25, 0.55, 0.75), at + Vector3(0, 0.46, 0))
	_cylinder(0.2, 0.14, 1.2, Color(0.62, 0.60, 0.56), at + Vector3(0, 0.9, 0))
	_ball(0.22, Color(0.55, 0.80, 0.95), at + Vector3(0, 1.6, 0))


func _prop(kind: String, at: Vector3, variant: int) -> void:
	var wood := Color(0.42, 0.28, 0.16)
	var iron := Color(0.20, 0.20, 0.23)
	var stone := Color(0.60, 0.58, 0.54)
	var leaf := Color(0.18, 0.34, 0.16)
	var petals: Color = [Color(0.85, 0.30, 0.30), Color(0.90, 0.80, 0.30), Color(0.70, 0.45, 0.85)][absi(variant) % 3]
	match kind:
		"tree":
			_cylinder(0.16, 0.12, 1.0, wood, at + Vector3(0, 0.5, 0))
			_cylinder(0.9, 0.35, 1.1, leaf, at + Vector3(0, 1.45, 0))
			_cylinder(0.65, 0.0, 1.0, leaf.lightened(0.08), at + Vector3(0, 2.35, 0))
		"bush":
			_ball(0.34, leaf.lightened(0.05), at + Vector3(0, 0.22, 0))
		"barrel":
			_cylinder(0.26, 0.26, 0.65, wood, at + Vector3(0, 0.33, 0))
		"crate":
			_box(Vector3(0.55, 0.55, 0.55), wood.lightened(0.15), at + Vector3(0, 0.28, 0))
		"brazier":
			_cylinder(0.12, 0.28, 0.8, iron, at + Vector3(0, 0.4, 0))
			_ball(0.22, Color(1.0, 0.55, 0.12), at + Vector3(0, 0.95, 0), true)
		"banner":
			_cylinder(0.05, 0.05, 2.4, wood, at + Vector3(0, 1.2, 0))
			_box(Vector3(0.6, 1.1, 0.05), Color(0.60, 0.14, 0.14), at + Vector3(0.33, 1.75, 0))
		"planter":
			_box(Vector3(0.6, 0.35, 0.6), stone, at + Vector3(0, 0.18, 0))
			_ball(0.26, leaf, at + Vector3(0, 0.45, 0))
			_ball(0.1, petals, at + Vector3(0.1, 0.68, 0.1))
		"flowerbed":
			_box(Vector3(1.4, 0.08, 0.9), Color(0.30, 0.22, 0.14), at + Vector3(0, 0.04, 0))
			for i in 6:
				_ball(0.09, petals, at + Vector3(-0.5 + (i % 3) * 0.5, 0.16, -0.2 + (i / 3) * 0.4))
		"bench":
			_box(Vector3(1.6, 0.1, 0.45), wood, at + Vector3(0, 0.42, 0))
			_box(Vector3(1.6, 0.4, 0.08), wood, at + Vector3(0, 0.75, -0.2))
			for x: float in [-0.65, 0.65]:
				_box(Vector3(0.1, 0.42, 0.4), iron, at + Vector3(x, 0.21, 0))
		"lamppost":
			_cylinder(0.07, 0.05, 2.2, iron, at + Vector3(0, 1.1, 0))
			_ball(0.14, Color(1.0, 0.85, 0.50), at + Vector3(0, 2.3, 0), true)
		"statue":
			_box(Vector3(0.7, 0.6, 0.7), stone.darkened(0.2), at + Vector3(0, 0.3, 0))
			_cylinder(0.3, 0.18, 1.1, stone, at + Vector3(0, 1.15, 0))
			_ball(0.2, stone, at + Vector3(0, 1.9, 0))
			_box(Vector3(0.08, 1.3, 0.08), stone, at + Vector3(0.38, 1.25, 0))
		"stall":
			var cloth: Color = [Color(0.70, 0.22, 0.18), Color(0.20, 0.38, 0.62)][absi(variant) % 2]
			_box(Vector3(1.9, 0.8, 0.8), wood, at + Vector3(0, 0.4, 0))
			for x: float in [-0.9, 0.9]:
				_cylinder(0.05, 0.05, 2.0, wood, at + Vector3(x, 1.0, -0.3))
			_box(Vector3(2.2, 0.08, 1.2), cloth, at + Vector3(0, 2.05, -0.1)).rotation.x = 0.18
			for i in 4:
				_ball(0.13, petals, at + Vector3(-0.6 + i * 0.4, 0.92, 0))
		"wagon":
			_box(Vector3(1.8, 0.5, 1.0), wood, at + Vector3(0, 0.65, 0))
			_box(Vector3(1.4, 0.5, 0.8), Color(0.80, 0.74, 0.60), at + Vector3(-0.1, 1.1, 0))
			for x: float in [-0.6, 0.6]:
				for z: float in [-0.55, 0.55]:
					_cylinder(0.34, 0.34, 0.1, iron, at + Vector3(x, 0.34, z)).rotation.x = PI / 2
		"plaza_ring":
			var torus := TorusMesh.new()
			torus.inner_radius = 4.0
			torus.outer_radius = 4.35
			torus.rings = 48
			torus.ring_segments = 6
			var ring := _add(torus, Color(0.66, 0.58, 0.40), at)
			ring.scale.y = 0.08
