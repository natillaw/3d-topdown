extends Node3D
## Lo que los encargos y sucesos dejan a la vista en la plaza, y el signo sobre el suceso sin resolver.

const Kit := preload("res://client/world/world_kit.gd")
const PX := 1.0 / 40.0
const CELL := 32.0 * PX
const WOOD := Color("7a4a28")
const PALE := Color("c89a62")
const CLOTH := Color("d9cfb8")
const RED := Color("b23a34")
const BLUE := Color("3f6fa8")
const GREEN := Color("4f8a3c")
const STONE := Color("8f8d96")
const FLAME := Color("ffc85e")
const DARK := Color("2c2a33")

var _built := {}  # "cosa@x,y" -> nodo
var _mark: Label3D


func apply(town: Dictionary) -> void:
	var wanted := {}
	for prop: Dictionary in town.get("props", []):
		wanted["%s@%d,%d" % [prop["kind"], int(prop["at"][0]), int(prop["at"][1])]] = prop
	for key: String in _built.keys():
		if not wanted.has(key):
			(_built[key] as Node).queue_free()
			_built.erase(key)
	for key: String in wanted:
		if _built.has(key):
			continue
		var prop: Dictionary = wanted[key]
		var kit := Kit.new()
		kit.rng.seed = key.hash()
		_shape(kit, prop["kind"])
		var node := MeshInstance3D.new()
		node.mesh = kit.commit()
		node.material_override = ArtKit.scenery_material()
		node.position = _world(prop["at"])
		add_child(node)
		_built[key] = node
	if _mark == null:
		_mark = Label3D.new()
		_mark.text = "!"
		_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_mark.no_depth_test = true
		_mark.font_size = 90
		_mark.outline_size = 16
		_mark.pixel_size = 0.004
		_mark.modulate = Color(1.0, 0.82, 0.25)
		add_child(_mark)
	var spot: Dictionary = town.get("spot", {})
	_mark.visible = not spot.is_empty()
	if _mark.visible:
		_mark.position = _world(spot["at"]) + Vector3(0, 1.7, 0)


static func _world(cell: Array) -> Vector3:
	return Vector3((float(cell[0]) + 0.5) * CELL, 0.0, (float(cell[1]) + 0.5) * CELL)


func _shape(kit: Kit, kind: String) -> void:
	match kind:
		"party":  # mesa larga con jarras y dos faroles en palos
			_table(kit, Vector3.ZERO, 1.5)
			for x: float in [-0.5, -0.15, 0.2, 0.55]:
				kit.cyl(Vector3(x, 0.56, 0.0), 0.06, 0.06, 0.14, FLAME, 8)
			for x: float in [-1.05, 1.05]:
				_lantern(kit, Vector3(x, 0, 0))
		"candles":
			for i in 9:
				var at := Vector3(cos(i * 0.7) * 0.45, 0, sin(i * 0.7) * 0.45)
				kit.cyl(at, 0.04, 0.04, 0.16 + (i % 3) * 0.05, CLOTH, 6)
				kit.ball(at + Vector3(0, 0.23 + (i % 3) * 0.05, 0), Vector3(0.035, 0.06, 0.035), FLAME, 0.0, 1, Kit.Kind.GLOW)
		"garland":
			for x: float in [-1.2, 1.2]:
				kit.cyl(Vector3(x, 0, 0), 0.05, 0.05, 1.7, WOOD, 6)
			for i in 11:
				var x := -1.15 + i * 0.23
				var y := 1.65 - 0.25 * (1.0 - pow(x / 1.15, 2.0))
				kit.box(Vector3(x, y, 0), Vector3(0.14, 0.18, 0.03), [RED, FLAME, BLUE, GREEN][i % 4])
		"camp", "tent":
			for side: float in [1.0, -1.0]:
				kit.box(Vector3(side * 0.3, 0.42, 0), Vector3(0.06, 0.95, 1.0), CLOTH if kind == "tent" else PALE, Basis(Vector3.BACK, side * 0.6))
			_fire(kit, Vector3(0.95, 0, 0.3))
			if kind == "camp":
				_sack(kit, Vector3(-0.8, 0, 0.35))
				_sack(kit, Vector3(-0.65, 0, -0.3))
		"campfire":
			_fire(kit, Vector3.ZERO)
			for x: float in [-0.6, 0.6]:
				_sack(kit, Vector3(x, 0, 0.1))
		"crates":
			for i in 4:
				var turn := Basis(Vector3.UP, i * 1.1) * Basis(Vector3.BACK, 0.5 if i == 3 else 0.0)
				var at := Vector3([-0.4, 0.1, 0.5, -0.05][i], 0.17 if i < 3 else 0.45, [0.1, -0.3, 0.2, 0.05][i])
				kit.box(at, Vector3(0.34, 0.34, 0.34), PALE, turn)
				kit.box(at, Vector3(0.37, 0.07, 0.37), WOOD, turn)
			for i in 6:
				kit.ball(Vector3(kit.rng.randf_range(-0.6, 0.6), 0.06, kit.rng.randf_range(0.2, 0.7)), Vector3.ONE * 0.07, RED, 0.2, 0)
		"sickbed":
			for x: float in [-0.45, 0.45]:
				kit.box(Vector3(x, 0.16, 0), Vector3(0.55, 0.2, 1.0), WOOD)
				kit.box(Vector3(x, 0.31, 0.08), Vector3(0.5, 0.12, 0.8), CLOTH if x < 0 else BLUE)
				kit.ball(Vector3(x, 0.37, -0.36), Vector3(0.15, 0.13, 0.14), Color("d6a27c"))
			kit.cyl(Vector3(0, 0, 0.6), 0.14, 0.17, 0.22, DARK, 9)
		"lid":  # la fuente tapada
			for i in 6:
				kit.box(Vector3(-0.75 + i * 0.3, 0.78, 0), Vector3(0.27, 0.07, 1.6 - absf(i - 2.5) * 0.25), PALE if i % 2 else WOOD)
		"chalk":
			for i in 2:
				kit.box(Vector3(0, 0.02, 0), Vector3(0.9, 0.012, 0.12), Color("f4f1e6"), Basis(Vector3.UP, PI / 4 + i * PI / 2))
			for i in 6:
				kit.box(Vector3(-1.3 + i * 0.18, 0.02, 0.45 - i * 0.04), Vector3(0.09, 0.012, 0.07), Color("f4f1e6"))
		"totem":
			kit.cyl(Vector3.ZERO, 0.04, 0.04, 1.2, WOOD, 6)
			kit.box(Vector3(0.2, 1.15, 0), Vector3(0.45, 0.04, 0.04), WOOD)
			kit.ball(Vector3(0.36, 0.95, 0), Vector3(0.11, 0.11, 0.06), BLUE, 0.1, 1, Kit.Kind.GLOW)
		"bench":
			kit.box(Vector3(0, 0.3, 0), Vector3(1.0, 0.09, 0.34), PALE)
			kit.box(Vector3(0, 0.55, -0.17), Vector3(1.0, 0.26, 0.06), PALE)
			for x: float in [-0.4, 0.4]:
				kit.box(Vector3(x, 0.14, 0), Vector3(0.09, 0.28, 0.3), WOOD)
		"chair":
			kit.box(Vector3(0, 0.3, 0), Vector3(0.42, 0.08, 0.4), PALE)
			kit.box(Vector3(0, 0.62, -0.18), Vector3(0.42, 0.6, 0.06), WOOD)
			for x: float in [-0.17, 0.17]:
				kit.box(Vector3(x, 0.14, 0), Vector3(0.07, 0.28, 0.34), WOOD)
		"lantern":
			_lantern(kit, Vector3.ZERO)
		"basket":
			kit.cyl(Vector3.ZERO, 0.24, 0.32, 0.26, PALE, 10)
			for i in 6:
				kit.ball(Vector3(cos(i) * 0.14, 0.3 + (i % 2) * 0.07, sin(i) * 0.14), Vector3(0.14, 0.09, 0.1), Color("d69a46"), 0.15, 1)
		"crutch":
			kit.box(Vector3(0, 0.55, 0), Vector3(0.07, 1.1, 0.07), PALE, Basis(Vector3.BACK, 0.25))
			kit.box(Vector3(-0.14, 1.08, 0), Vector3(0.3, 0.09, 0.09), WOOD, Basis(Vector3.BACK, 0.25))
		"stall":
			_table(kit, Vector3.ZERO, 0.9)
			for x: float in [-0.45, 0.45]:
				kit.cyl(Vector3(x, 0, -0.25), 0.035, 0.035, 1.35, WOOD, 6)
			for i in 5:
				kit.box(Vector3(-0.4 + i * 0.2, 1.36, 0.02), Vector3(0.2, 0.05, 0.65), GREEN if i % 2 else CLOTH, Basis(Vector3.RIGHT, 0.25))
			for x: float in [-0.22, 0.05, 0.28]:
				kit.cyl(Vector3(x, 0.55, 0), 0.07, 0.07, 0.12, CLOTH, 8)
		"notice":
			for x: float in [-0.28, 0.28]:
				kit.box(Vector3(x, 0.45, 0), Vector3(0.07, 0.9, 0.07), WOOD)
			kit.box(Vector3(0, 0.82, 0), Vector3(0.72, 0.5, 0.06), PALE)
			for i in 3:
				kit.box(Vector3(-0.2 + i * 0.2, 0.84 + (i % 2) * 0.06, 0.04), Vector3(0.15, 0.2, 0.01), Color("f4f1e6"))
		"plaque":
			kit.box(Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.16), STONE)
			kit.box(Vector3(0, 0.36, 0.09), Vector3(0.42, 0.24, 0.02), Color("c08a3e"), Basis.IDENTITY, Kit.Kind.METAL)
		"barrel":
			kit.cyl(Vector3.ZERO, 0.24, 0.3, 0.3, PALE, 10)
			kit.cyl(Vector3(0, 0.3, 0), 0.3, 0.24, 0.3, PALE, 10)
			for i in 9:
				kit.box(Vector3(cos(i * 2.1) * 0.13, 0.66 + (i % 3) * 0.04, sin(i * 2.1) * 0.13), Vector3(0.05, 0.22, 0.05), Color("c08a3e"),
						Basis(Vector3.BACK, cos(i) * 0.7), Kit.Kind.METAL)
		"banner":
			kit.cyl(Vector3.ZERO, 0.045, 0.045, 1.9, WOOD, 6)
			kit.box(Vector3(0.27, 1.5, 0), Vector3(0.5, 0.65, 0.03), BLUE)
			kit.ball(Vector3(0.27, 1.55, 0.03), Vector3(0.1, 0.1, 0.02), FLAME, 0.0, 1, Kit.Kind.METAL)
		"flowers":
			for i in 14:
				var at := Vector3(kit.rng.randf_range(-0.5, 0.5), 0, kit.rng.randf_range(-0.35, 0.35))
				kit.cyl(at, 0.012, 0.012, 0.22, GREEN, 5)
				kit.ball(at + Vector3(0, 0.25, 0), Vector3.ONE * 0.06, [RED, FLAME, CLOTH, BLUE][i % 4], 0.1, 0)
		_:
			push_warning("Cosa del pueblo desconocida: " + kind)


func _table(kit: Kit, at: Vector3, width: float) -> void:
	kit.box(at + Vector3(0, 0.46, 0), Vector3(width, 0.08, 0.55), PALE)
	for x: float in [-0.42, 0.42]:
		kit.box(at + Vector3(x * width, 0.22, 0), Vector3(0.09, 0.44, 0.42), WOOD)


func _lantern(kit: Kit, at: Vector3) -> void:
	kit.cyl(at, 0.04, 0.04, 1.0, DARK, 6)
	kit.box(at + Vector3(0, 1.12, 0), Vector3(0.2, 0.24, 0.2), FLAME, Basis.IDENTITY, Kit.Kind.GLOW)
	kit.cyl(at + Vector3(0, 1.24, 0), 0.19, 0.02, 0.12, DARK, 6)


func _fire(kit: Kit, at: Vector3) -> void:
	for i in 6:
		kit.ball(at + Vector3(cos(i * 1.05) * 0.2, 0.05, sin(i * 1.05) * 0.2), Vector3.ONE * 0.08, STONE, 0.2, 0)
	for i in 4:
		kit.ball(at + Vector3((i - 1.5) * 0.05, 0.12 + (i % 2) * 0.08, 0), Vector3(0.09, 0.17, 0.09), FLAME if i % 2 else RED, 0.3, 0, Kit.Kind.GLOW)


func _sack(kit: Kit, at: Vector3) -> void:
	kit.ball(at + Vector3(0, 0.16, 0), Vector3(0.19, 0.2, 0.17), PALE, 0.15, 1)
	kit.ball(at + Vector3(0, 0.37, 0), Vector3(0.07, 0.07, 0.07), WOOD, 0.1, 0)
