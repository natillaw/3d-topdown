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
const NpcLife := preload("res://client/npc_life.gd")
## Luz cálida de las escenas: de noche es la que manda.
const WARM := Color(1.0, 0.68, 0.36)
## La gente de cada escena (solo se ve; no se habla con ella): rutina de data/npc_life.json, sitio [x, z] en metros
## desde el centro, hacia dónde mira (grados) y ropa con la paleta de ArtKit.
const FIGURES := {
	"newcomers": [
		["extra_dance_b", -0.45, 0.3, 80, "child", ["roof", "wall", "leather"]],
		["extra_toast_b", 0.45, 0.35, -90, "child", ["water_deep", "dirt", "wood"]],
	],
	"apothecary": [
		["extra_stand", 0.0, -0.55, 0, "male", ["flower_white", "leaves", "wood"]],
	],
	"party": [
		["extra_dance_a", -1.55, 1.7, 90, "female", ["flower_red", "flower_yellow", "leather"]],
		["extra_dance_b", -0.65, 1.7, -90, "male", ["holy_deep", "wall", "wood"]],
		["extra_toast_a", 0.85, 1.25, 80, "male", ["flower_yellow", "roof", "leather"]],
		["extra_toast_b", 1.75, 1.35, -100, "female", ["leaves", "wall", "wood"]],
	],
	"camp": [
		["extra_sit", -0.95, 0.7, 70, "female", ["dirt", "stone", "wood"]],
		["extra_fire", 0.75, 1.05, -110, "male", ["moss", "dirt", "wood"]],
		["extra_stand", -0.2, 1.8, 170, "female", ["stone", "underwear", "wood"]],
		["extra_stand", 0.3, 1.75, -160, "child", ["wall", "moss", "leather"]],
	],
	"sickbed": [
		["extra_tend", -0.95, 1.45, 180, "female", ["flower_white", "water_deep", "leather"]],
		["extra_sit", 1.95, 0.85, -90, "male", ["dirt", "wood", "wood"]],
	],
}
## Luces de cada escena: [x, y, z, alcance].
const LIGHTS := {
	"party": [[-1.6, 2.0, 1.4, 4.5], [1.6, 2.0, 1.0, 4.5]],
	"camp": [[0.0, 0.7, 0.5, 4.0]],
	"sickbed": [[0.4, 1.3, 0.6, 3.5]],
}

## La ciudad dice cómo se viste un personaje y a quién miran.
var dress: Callable
var hero: Node3D
var _people := {}  # clave -> [[LowpolyCharacter, NpcLife]]
var _lights := {}  # clave -> [OmniLight3D]
var _day := 1.0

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
			for pair: Array in _people.get(key, []):
				(pair[0] as Node).queue_free()
			_people.erase(key)
			_lights.erase(key)  # cuelgan de la cosa: se van con ella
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
		_populate(key, prop["kind"], node)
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


func set_day(amount: float) -> void:
	_day = amount
	for key: String in _lights:
		for light: OmniLight3D in _lights[key]:
			light.light_energy = lerpf(2.2, 0.3, _day)


func _populate(key: String, kind: String, node: Node3D) -> void:
	var lights: Array = []
	for spec: Array in LIGHTS.get(kind, []):
		var light := OmniLight3D.new()
		light.position = Vector3(spec[0], spec[1], spec[2])
		light.omni_range = spec[3]
		light.light_color = WARM
		node.add_child(light)
		lights.append(light)
	_lights[key] = lights
	set_day(_day)
	if not dress.is_valid():
		return
	var people: Array = []
	var index := 0
	for spec: Array in FIGURES.get(kind, []):
		index += 1
		var child: bool = spec[4] == "child"
		var colors: Array = spec[5]
		var data := {"id": spec[0], "seed_id": "%s#%d" % [key, index],
				"look": {"body": "male" if child else spec[4], "beard": ""},
				"equipment": {"chest": ["", colors[0]], "legs": ["", colors[1]], "feet": ["", colors[2]]}}
		if child:
			data["scale"] = 0.66
		var character: LowpolyCharacter = dress.call(data)
		for mi in character.meshes:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		character.position = node.position + Vector3(spec[1], 0.0, spec[2])
		var life := NpcLife.new()
		life.setup(character, spec[0], deg_to_rad(float(spec[3])))
		var paint := character.get_node("ArtPaint")
		paint.update()
		paint.set_process(false)
		people.append([character, life])
	_people[key] = people


func _process(delta: float) -> void:
	for key: String in _people:
		for pair: Array in _people[key]:
			var character: LowpolyCharacter = pair[0]
			var shown := hero != null and character.position.distance_to(hero.position) < 24.0
			character.visible = shown
			character.player.active = shown
			(pair[1] as NpcLife).active = shown
			if shown:
				(pair[1] as NpcLife).update(delta, [], false, hero.position)


static func _world(cell: Array) -> Vector3:
	return Vector3((float(cell[0]) + 0.5) * CELL, 0.0, (float(cell[1]) + 0.5) * CELL)


func _shape(kit: Kit, kind: String) -> void:
	match kind:
		"party":
			_party(kit)
		"goods":  # el género de Orla, recién bajado de la barcaza
			for spot: Vector3 in [Vector3(-0.3, 0.2, 0), Vector3(0.2, 0.2, 0.15), Vector3(-0.05, 0.56, 0.05)]:
				kit.box(spot, Vector3(0.4, 0.4, 0.4), PALE)
				kit.box(spot, Vector3(0.43, 0.07, 0.43), WOOD)
			_barrel(kit, Vector3(0.7, 0, -0.1))
			for i in 3:
				kit.cyl(Vector3(-0.7, 0.05 + i * 0.13, 0.2 - i * 0.05), 0.07, 0.07, 0.6, [RED, BLUE, GREEN][i], 8, 0, Basis(Vector3.BACK, PI / 2))
		"honey":  # mesa con tarros de miel y una colmena de paja
			_table(kit, Vector3.ZERO, 1.0)
			for i in 6:
				kit.cyl(Vector3(-0.38 + i * 0.13, 0.5, 0.1 - (i % 2) * 0.16), 0.055, 0.055, 0.15, Color("e8a52c"), 8, Kit.Kind.GLOW if i == 2 else 0)
				kit.cyl(Vector3(-0.38 + i * 0.13, 0.65, 0.1 - (i % 2) * 0.16), 0.06, 0.06, 0.04, CLOTH, 8)
			for i in 4:
				kit.ball(Vector3(0.8, 0.12 + i * 0.14, 0), Vector3(0.26 - i * 0.045, 0.1, 0.26 - i * 0.045), Color("d9a84a"), 0.05, 1)
		"burnt_hive":  # lo que queda: una colmena tiznada sobre un tocón y ceniza
			kit.cyl(Vector3.ZERO, 0.3, 0.26, 0.35, DARK, 9)
			for i in 4:
				kit.ball(Vector3(0, 0.45 + i * 0.13, 0), Vector3(0.24 - i * 0.04, 0.09, 0.24 - i * 0.04), Color("3a2c22"), 0.2, 1)
			for i in 9:
				kit.ball(Vector3(kit.rng.randf_range(-0.6, 0.6), 0.03, kit.rng.randf_range(-0.4, 0.6)), Vector3(0.11, 0.04, 0.1), DARK, 0.3, 0)
		"trophy":  # el estandarte del Cuervo, clavado boca abajo
			kit.cyl(Vector3(0, 0, 0), 0.05, 0.05, 1.5, WOOD, 6, 0, Basis(Vector3.BACK, 0.18))
			kit.box(Vector3(-0.05, 0.85, 0.04), Vector3(0.6, 0.8, 0.03), Color("7d1f2a"), Basis(Vector3.BACK, 0.18))
			kit.ball(Vector3(-0.04, 0.82, 0.07), Vector3(0.13, 0.09, 0.02), DARK, 0.2, 0)
			for x: float in [-0.35, 0.25]:
				_sack(kit, Vector3(x, 0, 0.15))
		"newcomers":  # la peonza y la manta de los críos nuevos
			kit.box(Vector3(0, 0.015, 0.35), Vector3(1.3, 0.02, 0.9), BLUE)
			kit.ball(Vector3(0.0, 0.1, 0.4), Vector3(0.09, 0.09, 0.09), RED, 0.0, 1)
			for i in 3:
				kit.box(Vector3(-0.35 + i * 0.13, 0.07, 0.6), Vector3(0.1, 0.1, 0.1), [FLAME, GREEN, RED][i])
		"apothecary":  # puesto de Aurel: mostrador, frascos y hierbas colgadas
			_table(kit, Vector3.ZERO, 1.1)
			for i in 6:
				kit.cyl(Vector3(-0.42 + i * 0.17, 0.5, 0.05), 0.045, 0.045, 0.12 + (i % 3) * 0.04, [GREEN, BLUE, RED][i % 3], 7)
			for x: float in [-0.6, 0.6]:
				kit.cyl(Vector3(x, 0, -0.2), 0.035, 0.035, 1.5, WOOD, 6)
			kit.box(Vector3(0, 1.5, -0.2), Vector3(1.25, 0.04, 0.04), WOOD)
			for i in 5:
				kit.ball(Vector3(-0.45 + i * 0.22, 1.34, -0.2), Vector3(0.06, 0.15, 0.06), GREEN, 0.25, 0)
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
		"camp":
			_camp(kit)
		"tent":
			_tent(kit, Vector3.ZERO, CLOTH)
			_fire(kit, Vector3(0.95, 0, 0.3))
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
			_sickroom(kit)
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
		"empty_bowls":  # cuencos vacíos y trapos usados a la puerta de Mira
			_table(kit, Vector3.ZERO, 1.0)
			for i in 4:
				var x := -0.36 + i * 0.24
				if i == 2:  # uno boca abajo
					kit.cyl(Vector3(x, 0.5, 0.05), 0.12, 0.06, 0.12, Color("f4f1e6"), 9)
				else:
					kit.cyl(Vector3(x, 0.5, 0), 0.06, 0.13, 0.11, Color("f4f1e6"), 9)
					kit.cyl(Vector3(x, 0.6, 0), 0.105, 0.105, 0.015, WOOD, 9)
			for x: float in [-0.35, 0.2]:  # trapos colgando del borde
				kit.box(Vector3(x, 0.34, 0.3), Vector3(0.24, 0.34, 0.03), Color("a9dcff"), Basis(Vector3.BACK, x * 0.4))
			for i in 5:
				kit.ball(Vector3(-0.55 + i * 0.27, 0.05, 0.5 + (i % 2) * 0.15), Vector3(0.17, 0.07, 0.13), Color("f4f1e6") if i % 2 else CLOTH, 0.35, 1)
		"remedy_shelf":  # estante de frascos lleno
			for x: float in [-0.48, 0.48]:
				kit.box(Vector3(x, 0.6, 0), Vector3(0.07, 1.2, 0.3), WOOD)
			for shelf in 3:
				var y := 0.22 + shelf * 0.4
				kit.box(Vector3(0, y, 0), Vector3(1.0, 0.05, 0.3), PALE)
				for i in 6:
					var at := Vector3(-0.35 + i * 0.14, y + 0.025, 0.03)
					var color: Color = [GREEN, BLUE, RED, FLAME][(i + shelf) % 4]
					kit.cyl(at, 0.055, 0.055, 0.17, color, 8)
					kit.cyl(at + Vector3(0, 0.17, 0), 0.025, 0.025, 0.06, CLOTH, 6)
		"white_rag":  # trapo blanco atado a un palo junto a la puerta sur
			kit.cyl(Vector3.ZERO, 0.05, 0.05, 1.5, WOOD, 6)
			kit.box(Vector3(0, 1.4, 0), Vector3(0.13, 0.12, 0.13), Color("f4f1e6"))
			for i in 4:
				kit.box(Vector3(0.14 + i * 0.16, 1.35 - i * 0.07, 0), Vector3(0.18, 0.32 - i * 0.05, 0.03), Color("f4f1e6"), Basis(Vector3.BACK, -0.35))
		"bounty_paid":  # cartel del gremio: el retrato del capitán tachado y la bolsa de la recompensa
			for x: float in [-0.4, 0.4]:
				kit.box(Vector3(x, 0.55, 0), Vector3(0.08, 1.1, 0.08), WOOD)
			kit.box(Vector3(0, 0.95, 0), Vector3(0.95, 0.75, 0.06), PALE)
			kit.box(Vector3(0, 0.98, 0.04), Vector3(0.62, 0.55, 0.01), Color("f4f1e6"))
			kit.ball(Vector3(0, 1.03, 0.05), Vector3(0.12, 0.15, 0.02), DARK, 0.1, 1)
			for i in 2:
				kit.box(Vector3(0, 0.98, 0.075), Vector3(0.7, 0.07, 0.01), RED, Basis(Vector3.BACK, 0.65 if i == 0 else -0.65))
			_sack(kit, Vector3(0.6, 0, 0.15))
			for i in 5:
				kit.cyl(Vector3(0.28 + i * 0.09, 0.01, 0.35 + (i % 2) * 0.1), 0.055, 0.055, 0.025, FLAME, 8, Kit.Kind.METAL)
		"tool_cart":  # el carro de herramientas recuperado
			kit.box(Vector3(0, 0.4, 0), Vector3(1.2, 0.1, 0.65), WOOD)
			for z: float in [-0.34, 0.34]:
				kit.box(Vector3(0, 0.55, z), Vector3(1.2, 0.2, 0.05), PALE)
				kit.cyl(Vector3(-0.25, 0.28, z * 1.15), 0.28, 0.28, 0.07, DARK, 10, 0, Basis(Vector3.RIGHT, PI / 2))
			kit.box(Vector3(0.88, 0.42, 0), Vector3(0.6, 0.06, 0.06), WOOD)
			kit.box(Vector3(-0.32, 0.6, 0), Vector3(0.32, 0.18, 0.22), DARK, Basis.IDENTITY, Kit.Kind.METAL)  # yunque
			kit.box(Vector3(-0.32, 0.73, 0), Vector3(0.48, 0.09, 0.2), STONE, Basis.IDENTITY, Kit.Kind.METAL)
			for i in 3:
				var lean := Basis(Vector3.BACK, -0.35 + i * 0.3)
				var at := Vector3(0.08 + i * 0.19, 0.75, -0.05 + i * 0.07)
				kit.box(at, Vector3(0.06, 0.65, 0.06), PALE, lean)
				kit.box(at + lean * Vector3(0, 0.34, 0), Vector3(0.22, 0.12, 0.1), STONE, lean, Kit.Kind.METAL)
		"bare_bench":  # banco de taller vacío: solo virutas y los ganchos sin nada
			_table(kit, Vector3.ZERO, 1.2)
			for x: float in [-0.55, 0.55]:
				kit.box(Vector3(x, 0.8, -0.28), Vector3(0.07, 0.7, 0.07), WOOD)
			kit.box(Vector3(0, 1.12, -0.28), Vector3(1.15, 0.08, 0.06), WOOD)
			for i in 5:
				kit.box(Vector3(-0.38 + i * 0.19, 1.02, -0.25), Vector3(0.035, 0.12, 0.035), DARK)
			for i in 10:
				kit.ball(Vector3(kit.rng.randf_range(-0.6, 0.6), 0.025, kit.rng.randf_range(0.3, 0.6)), Vector3(0.07, 0.025, 0.05), PALE, 0.4, 0)
		"well":  # pozo de brocal redondo con tejadillo
			for i in 10:
				var turn := Basis(Vector3.UP, -TAU * i / 10.0)
				kit.box(turn * Vector3(0.42, 0.26, 0), Vector3(0.18, 0.52, 0.3), STONE, turn)
			kit.cyl(Vector3(0, 0.34, 0), 0.34, 0.34, 0.04, Color("10709e"), 10)
			for x: float in [-0.46, 0.46]:
				kit.box(Vector3(x, 0.85, 0), Vector3(0.09, 1.25, 0.09), WOOD)
			for side: float in [-1.0, 1.0]:
				kit.box(Vector3(0, 1.55, side * 0.22), Vector3(1.2, 0.07, 0.55), Color("b4462b"), Basis(Vector3.RIGHT, side * 0.5))
			kit.box(Vector3(0, 1.2, 0), Vector3(0.9, 0.06, 0.06), WOOD)
			kit.box(Vector3(0.1, 0.95, 0), Vector3(0.02, 0.5, 0.02), DARK)
			kit.cyl(Vector3(0.1, 0.62, 0), 0.08, 0.1, 0.14, PALE, 8)
		"crow_cape":  # una capa del Cuervo colgada junto a la muralla
			for x: float in [-0.38, 0.38]:
				kit.box(Vector3(x, 0.8, 0), Vector3(0.08, 1.6, 0.08), WOOD)
			kit.box(Vector3(0, 1.55, 0), Vector3(0.9, 0.08, 0.08), WOOD)
			for i in 3:
				var x := -0.2 + i * 0.2
				kit.box(Vector3(x, 1.0 - (i % 2) * 0.07, 0.05), Vector3(0.22, 1.05 + (i % 2) * 0.14, 0.05), DARK)
			kit.ball(Vector3(0, 1.55, 0.08), Vector3(0.2, 0.17, 0.12), DARK, 0.1, 1)
			kit.box(Vector3(0, 1.28, 0.1), Vector3(0.62, 0.09, 0.02), Color("7d1f2a"))
		"samples":  # el puesto de muestras de Orla
			_table(kit, Vector3.ZERO, 0.9)
			kit.box(Vector3(0, 0.51, 0), Vector3(0.84, 0.02, 0.5), RED)
			for i in 8:
				var at := Vector3(-0.3 + (i % 4) * 0.2, 0.52, -0.1 + int(i / 4.0) * 0.22)
				kit.cyl(at, 0.08, 0.06, 0.08, PALE, 8)
				kit.ball(at + Vector3(0, 0.09, 0), Vector3(0.065, 0.045, 0.065), [FLAME, RED, GREEN, WOOD, Color("c08a3e")][i % 5], 0.2, 1)
			_sack(kit, Vector3(0.65, 0, 0.1))
		"grave_flowers":  # flores por Beno en la taberna: un jarro sobre un tonel y sus riendas
			_barrel(kit, Vector3.ZERO)
			kit.cyl(Vector3(0, 0.6, 0), 0.09, 0.12, 0.22, Color("c4995b"), 8)
			for i in 9:
				var at := Vector3(cos(i * 2.4) * 0.17, 1.0 + (i % 3) * 0.07, sin(i * 2.4) * 0.17)
				kit.box((at + Vector3(0, 0.75, 0)) * 0.5, Vector3(0.02, at.y - 0.75, 0.02), GREEN)
				kit.ball(at, Vector3.ONE * 0.07, [Color("f4f1e6"), FLAME, Color("f4f1e6")][i % 3], 0.1, 0)
			for i in 10:
				var a := TAU * i / 10.0
				kit.box(Vector3(cos(a) * 0.2, 0.42 + sin(a) * 0.17, 0.32), Vector3(0.14, 0.04, 0.03), DARK, Basis(Vector3.BACK, a + PI / 2))
		"roe":  # un corzo manso, quieto en la hierba
			var coat := Color("b0703a")
			kit.ball(Vector3(0, 0.62, 0), Vector3(0.42, 0.22, 0.2), coat, 0.04, 2)
			for x: float in [-0.26, 0.26]:
				for z: float in [-0.1, 0.1]:
					kit.cyl(Vector3(x, 0, z), 0.03, 0.05, 0.52, coat, 6)
					kit.cyl(Vector3(x, 0, z), 0.04, 0.035, 0.08, DARK, 6)
			kit.cyl(Vector3(0.3, 0.66, 0), 0.11, 0.07, 0.42, coat, 7, 0, Basis(Vector3.BACK, -0.55))
			kit.ball(Vector3(0.58, 1.05, 0), Vector3(0.17, 0.12, 0.11), coat, 0.04, 2)
			kit.ball(Vector3(0.74, 1.02, 0), Vector3(0.06, 0.06, 0.06), DARK, 0.0, 1)
			for z: float in [-0.08, 0.08]:
				kit.ball(Vector3(0.5, 1.2, z * 1.4), Vector3(0.04, 0.11, 0.05), coat, 0.0, 1)
				kit.box(Vector3(0.58, 1.24, z * 0.6), Vector3(0.03, 0.22, 0.03), WOOD, Basis(Vector3.BACK, 0.2))
			kit.ball(Vector3(-0.43, 0.68, 0), Vector3(0.08, 0.1, 0.09), Color("f4f1e6"), 0.1, 1)
		"chimes":  # campanillas de viento junto al sitio de Perrin
			kit.box(Vector3(0, 0.9, 0), Vector3(0.09, 1.8, 0.09), WOOD)
			kit.box(Vector3(0.3, 1.76, 0), Vector3(0.75, 0.07, 0.07), WOOD)
			kit.cyl(Vector3(0.45, 1.6, 0), 0.2, 0.2, 0.05, PALE, 10)
			kit.box(Vector3(0.45, 1.7, 0), Vector3(0.02, 0.12, 0.02), DARK)
			for i in 6:
				var at := Vector3(0.45 + cos(i * 1.05) * 0.15, 0, sin(i * 1.05) * 0.15)
				var length := 0.28 + (i % 3) * 0.1
				kit.cyl(at + Vector3(0, 1.48 - length, 0), 0.05, 0.05, length, FLAME if i % 2 else Color("a9dcff"), 6, Kit.Kind.METAL)
				kit.box(at + Vector3(0, 1.54, 0), Vector3(0.012, 0.12, 0.012), DARK)
		_:
			push_warning("Cosa del pueblo desconocida: " + kind)


## Fiesta: guirnaldas entre las cuatro farolas de la calle, mesa puesta, tonel y farolillos en el suelo.
func _party(kit: Kit) -> void:
	var posts := [Vector3(-2.8, 2.25, -0.4), Vector3(2.8, 2.25, -0.4), Vector3(2.8, 2.25, 3.6), Vector3(-2.8, 2.25, 3.6)]
	for i in 4:
		_festoon(kit, posts[i], posts[(i + 1) % 4])
	_festoon(kit, posts[0], posts[2])
	_table(kit, Vector3(0, 0, -0.05), 2.0)
	kit.box(Vector3(0, 0.51, -0.05), Vector3(1.9, 0.02, 0.45), RED)
	for x: float in [-0.75, -0.3, 0.25, 0.7]:
		kit.cyl(Vector3(x, 0.52, 0.08), 0.06, 0.065, 0.15, PALE, 8)
	for x: float in [-0.52, 0.5]:
		kit.ball(Vector3(x, 0.57, -0.1), Vector3(0.17, 0.08, 0.11), Color("d69a46"), 0.15, 1)
	kit.ball(Vector3(0.0, 0.6, -0.08), Vector3(0.22, 0.12, 0.15), Color("8a4526"), 0.1, 1)
	for i in 5:
		kit.ball(Vector3(-0.15 + i * 0.07, 0.56, 0.14), Vector3.ONE * 0.045, RED if i % 2 else GREEN, 0.0, 0)
	_barrel(kit, Vector3(1.75, 0, -0.35))
	for spot: Vector3 in [Vector3(-2.35, 0, 0.5), Vector3(2.35, 0, 2.7)]:
		_lantern(kit, spot)


## Cuerda con banderines y bombillas cálidas, combada entre dos puntos.
func _festoon(kit: Kit, from: Vector3, to: Vector3) -> void:
	var count := int(from.distance_to(to) / 0.3)
	var colors := [RED, FLAME, BLUE, GREEN]
	var turn := Basis(Vector3.UP, atan2(-(to.z - from.z), to.x - from.x))
	var last := from
	for i in range(1, count + 1):
		var t := float(i) / count
		var at := from.lerp(to, t) + Vector3.DOWN * 0.4 * sin(PI * t)
		var mid := (last + at) * 0.5
		var along := at - last
		var tilt := Basis(Vector3.UP, atan2(-along.z, along.x)) * Basis(Vector3.BACK, atan2(along.y, Vector2(along.x, along.z).length()))
		kit.box(mid, Vector3(along.length(), 0.025, 0.025), DARK, tilt)
		if i % 2:
			kit.box(at + Vector3(0, -0.11, 0), Vector3(0.15, 0.2, 0.02), colors[(i / 2) % 4], turn)
		elif i < count:
			kit.ball(at + Vector3(0, -0.06, 0), Vector3.ONE * 0.06, FLAME, 0.0, 1, Kit.Kind.GLOW)
		last = at


## Refugiados: dos tiendas remendadas, carro con fardos, hoguera con olla y ropa tendida.
func _camp(kit: Kit) -> void:
	_tent(kit, Vector3(1.45, 0, -0.35), CLOTH)
	_tent(kit, Vector3(-1.5, 0, -0.55), Color("9c8a6a"))
	_fire(kit, Vector3(0.0, 0, 0.75))
	kit.ball(Vector3(0.0, 0.34, 0.75), Vector3(0.15, 0.12, 0.15), DARK, 0.0, 1, Kit.Kind.METAL)
	for x: float in [-0.25, 0.25]:
		kit.box(Vector3(x, 0.28, 0.75), Vector3(0.03, 0.56, 0.03), DARK, Basis(Vector3.BACK, x * 1.2))
	kit.box(Vector3(-0.95, 0.15, 0.7), Vector3(0.34, 0.3, 0.34), PALE)  # donde se sienta
	kit.box(Vector3(0.1, 0.45, -1.15), Vector3(1.25, 0.16, 0.7), WOOD)
	for x: float in [-0.4, 0.6]:
		for z: float in [-1.52, -0.78]:
			kit.cyl(Vector3(x, 0.27, z), 0.27, 0.27, 0.08, DARK, 10, 0, Basis(Vector3.RIGHT, PI / 2))
	for i in 4:
		kit.ball(Vector3(-0.3 + i * 0.27, 0.68 + (i % 2) * 0.08, -1.15), Vector3(0.2, 0.17, 0.22), [PALE, RED, BLUE, CLOTH][i], 0.15, 1)
	_sack(kit, Vector3(1.0, 0, 1.3))
	_sack(kit, Vector3(-1.6, 0, 0.75))
	for x: float in [1.35, 2.55]:
		kit.cyl(Vector3(x, 0, 0.75), 0.035, 0.035, 1.15, WOOD, 6)
	kit.box(Vector3(1.95, 1.12, 0.75), Vector3(1.2, 0.02, 0.02), DARK)
	for i in 3:
		kit.box(Vector3(1.6 + i * 0.35, 0.92, 0.75), Vector3(0.25, 0.38, 0.02), [BLUE, CLOTH, RED][i])


## Fiebre: tres camastros con quien delira dentro, biombo de sábanas, palangana, frascos y un farol.
func _sickroom(kit: Kit) -> void:
	for i in 3:
		var x: float = [-1.5, -0.45, 0.85][i]
		kit.box(Vector3(x, 0.17, 0.55), Vector3(0.62, 0.2, 1.25), WOOD)
		kit.box(Vector3(x, 0.31, 0.55), Vector3(0.56, 0.1, 1.18), CLOTH)
		kit.ball(Vector3(x, 0.4, 0.68), Vector3(0.24, 0.13, 0.46), [BLUE, GREEN, RED][i], 0.05, 1)
		kit.box(Vector3(x, 0.39, 0.05), Vector3(0.34, 0.09, 0.24), Color("f4f1e6"))
		kit.ball(Vector3(x, 0.49, 0.08), Vector3(0.13, 0.12, 0.13), Color("d6a27c"))
		kit.box(Vector3(x, 0.59, 0.1), Vector3(0.2, 0.05, 0.11), Color("a9dcff"))  # paño en la frente
	for x: float in [-2.05, -0.95, 0.15, 1.45]:
		kit.cyl(Vector3(x, 0, -0.35), 0.03, 0.03, 1.35, WOOD, 6)
	for i in 3:
		kit.box(Vector3([-1.5, -0.4, 0.8][i], 0.9, -0.35), Vector3([1.0, 1.0, 1.2][i], 0.85, 0.03), CLOTH if i != 1 else Color("f4f1e6"))
	kit.box(Vector3(1.5, 0.2, 0.2), Vector3(0.4, 0.4, 0.4), PALE)  # mesita
	kit.cyl(Vector3(1.5, 0.4, 0.2), 0.11, 0.16, 0.1, STONE, 9)
	for i in 3:
		kit.cyl(Vector3(1.37 + i * 0.12, 0.4, 0.05), 0.035, 0.035, 0.13 + i * 0.03, [GREEN, BLUE, RED][i], 7)
	kit.box(Vector3(1.95, 0.14, 0.85), Vector3(0.3, 0.28, 0.3), WOOD)  # taburete
	_lantern(kit, Vector3(0.2, 0, 1.3))


func _tent(kit: Kit, at: Vector3, cloth: Color) -> void:
	for side: float in [1.0, -1.0]:
		kit.box(at + Vector3(side * 0.3, 0.42, 0), Vector3(0.06, 0.95, 1.0), cloth, Basis(Vector3.BACK, side * 0.6))
	kit.box(at + Vector3(0.36, 0.45, 0.52), Vector3(0.02, 0.22, 0.2), PALE if cloth == CLOTH else RED, Basis(Vector3.BACK, 0.6))  # remiendo


func _barrel(kit: Kit, at: Vector3) -> void:
	kit.cyl(at, 0.24, 0.3, 0.3, PALE, 10)
	kit.cyl(at + Vector3(0, 0.3, 0), 0.3, 0.24, 0.3, PALE, 10)
	for y: float in [0.1, 0.48]:
		kit.cyl(at + Vector3(0, y, 0), 0.29, 0.29, 0.05, DARK, 10)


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
