## Layouts — escenarios fijos: el patio de entrenamiento y la ciudad hub.
##
## Los pisos de la torre los genera `TowerGenerator`.
class_name Layouts
extends RefCounted

## Edificios con taller (por orden de estacion); el resto de la ciudad es decoracion.
const CITY_BUILDINGS := [
	{"id": "blacksmith", "label": "Herrería"},
	{"id": "alchemist", "label": "Alquimia"},
	{"id": "carpenter", "label": "Carpintería"},
	{"id": "tailor", "label": "Sastrería"},
	{"id": "tavern", "label": "Taberna"},
]


## El patio de entrenamiento: muñecos, los enemigos del tier 1 acampados en las
## esquinas y el jefe, para probar el combate sin avanzar por la torre.
static func training() -> FloorLayout:
	var layout := FloorLayout.new()
	layout.id = "training"
	layout.kind = FloorLayout.KIND_TRAINING
	layout.title = "Patio de entrenamiento"
	layout.theme = FloorLayout.default_theme()
	layout.theme["emblem"] = true
	for point: Vector2 in [Vector2(145, 145), Vector2(815, 145), Vector2(145, 495), Vector2(815, 495), Vector2(185, 320), Vector2(775, 320)]:
		layout.obstacles.append({"position": point, "radius": 21.0})
	layout.dummies = [
		{"position": Vector2(480, 196), "auto_attack": true},
		{"position": Vector2(660, 390), "auto_attack": false},
		{"position": Vector2(300, 410), "auto_attack": false},
	]
	for spawn: Array in [
		[&"slime", Vector2(820, 560)], [&"bat", Vector2(110, 575)], [&"spider", Vector2(840, 80)],
		[&"beetle", Vector2(480, 590)], [&"wisp", Vector2(860, 330)], [&"hornet", Vector2(100, 330)],
		[&"brood_beetle", Vector2(480, 62)],
	]:
		layout.enemies.append({"id": spawn[0], "position": spawn[1], "required": false})
	layout.resources = [
		{"kind": "ore", "position": Vector2(300, 250)},
		{"kind": "herb", "position": Vector2(560, 300)},
		{"kind": "wood", "position": Vector2(380, 470)},
	]
	layout.portals = [{"id": "to_city", "position": Vector2(92, 86), "radius": 34.0, "label": "Volver a la ciudad", "action": "to_city", "requires_complete": false}]
	layout.torches = _torches(layout)
	layout.player_spawn = layout.bounds().get_center()
	return layout


## Una arena del Coliseo (data/arenas.json). Todo sale de assets del juego: el suelo y la pared de roca los dibuja
## `TerrainRenderer` con el bioma de la arena (mapa de casillas con un anillo de muro), las columnas son atalayas del
## campamento, los muros son empalizadas y el publico son personajes LPC de pie en lo alto de la roca. La colision de
## columnas y muros son circulos ocultos (cortan el paso y los proyectiles). Tres puertas: volver a la ciudad, cambiar
## de rival y cambiar de arena. Sin enemigos: el rival lo pone `ArenaMatch`.
static func coliseum(arena_id: String = "") -> FloorLayout:
	var spec := ArenaCatalog.arena(arena_id if arena_id != "" else ArenaCatalog.default_id())
	if spec.is_empty():
		spec = ArenaCatalog.arena(ArenaCatalog.default_id())
	var layout := FloorLayout.new()
	layout.id = "coliseum_" + String(spec["id"])
	layout.kind = FloorLayout.KIND_ARENA
	layout.title = "Coliseo: %s" % String(spec["name"])
	layout.biome = String(spec.get("biome", "desert"))
	layout.seed_value = abs(hash(String(spec["id"]))) % 100000
	layout.theme = FloorLayout.make_theme(spec["theme"])
	var cols := int(ceil(float(spec["size"][0]) / 32.0))
	var rows := int(ceil(float(spec["size"][1]) / 32.0))
	var border := maxi(int(ceil(float(spec["wall"]) / 32.0)), 2)
	var grid := TileGrid.new(cols, rows, TileGrid.WALL)
	for r: int in range(border, rows - border):
		for c: int in range(border, cols - border):
			grid.set_cell(c, r, TileGrid.FLOOR)
	# Galeria del publico: un pasillo de suelo entre la roca exterior y la barrera de roca que da a la arena (nadie llega a el).
	for r: int in range(1, rows - 1):
		for c: int in range(1, cols - 1):
			var ring_index := mini(mini(c, cols - 1 - c), mini(r, rows - 1 - r))
			if ring_index >= 1 and ring_index < border - 1:
				grid.set_cell(c, r, TileGrid.FLOOR)
	layout.grid = grid
	layout.size = grid.pixel_size()
	layout.wall = 0.0
	var ring := float(border) * 32.0
	layout.play_area = Rect2(ring, ring, layout.size.x - ring * 2.0, layout.size.y - ring * 2.0)
	for pillar: Array in spec.get("pillars", []):
		var at := Vector2(float(pillar[0]), float(pillar[1]))
		layout.obstacles.append({"position": at, "radius": ArenaCatalog.PILLAR_RADIUS, "hidden": true})
		layout.props.append({"kind": "camp_watchtower", "position": at + Vector2(0.0, 12.0)})
	for wall: Array in spec.get("walls", []):
		var from := Vector2(float(wall[0]), float(wall[1]))
		var to := Vector2(float(wall[2]), float(wall[3]))
		layout.walls.append({"from": from, "to": to})
		for point: Vector2 in ArenaCatalog.wall_points(wall):
			layout.obstacles.append({"position": point, "radius": ArenaCatalog.WALL_RADIUS, "hidden": true})
		# Una estaca de empalizada cada pocos px (mas juntas en los muros verticales, que se solapan en Y).
		var spacing := 30.0 if is_equal_approx(from.y, to.y) else 16.0
		var stakes := maxi(int(round(from.distance_to(to) / spacing)), 1)
		for i: int in range(stakes + 1):
			layout.props.append({"kind": "camp_palisade", "position": from.lerp(to, float(i) / float(stakes)) + Vector2(0.0, 12.0)})
	for spawn: Array in spec["spawns"]:
		layout.arena_spawns.append(Vector2(float(spawn[0]), float(spawn[1])))
	layout.player_spawn = layout.arena_spawns[0]
	var area := layout.play_area
	layout.portals = [
		{"id": "to_city", "position": area.position + Vector2(44.0, 44.0), "radius": 34.0, "label": "Volver a la ciudad", "action": "to_city", "requires_complete": false},
		{"id": "arena_rival", "position": Vector2(area.position.x + 44.0, area.end.y - 44.0), "radius": 34.0, "label": "Cambiar de rival", "action": "arena_rival", "requires_complete": false},
		{"id": "arena_next", "position": area.end - Vector2(44.0, 44.0), "radius": 34.0, "label": "Cambiar de arena", "action": "arena_next", "requires_complete": false},
	]
	# Estandartes del campamento a los lados de las dos salidas.
	for spawn: Vector2 in layout.arena_spawns:
		var outward := -1.0 if spawn.x < layout.size.x * 0.5 else 1.0
		for side: float in [-1.0, 1.0]:
			layout.props.append({"kind": "camp_banner", "position": Vector2(clampf(spawn.x + outward * 70.0, area.position.x + 14.0, area.end.x - 14.0), spawn.y + side * 54.0)})
	layout.torches = [
		Vector2(area.position.x + 8.0, area.position.y + area.size.y * 0.3), Vector2(area.position.x + 8.0, area.position.y + area.size.y * 0.7),
		Vector2(area.end.x - 8.0, area.position.y + area.size.y * 0.3), Vector2(area.end.x - 8.0, area.position.y + area.size.y * 0.7),
		Vector2(area.position.x + area.size.x * 0.33, area.position.y + 6.0), Vector2(area.position.x + area.size.x * 0.67, area.position.y + 6.0),
	]
	_crowd(layout, area)
	return layout


## Publico del Coliseo: personajes LPC de pie en lo alto de la roca que rodea la arena, mirando hacia dentro.
static func _crowd(layout: FloorLayout, area: Rect2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741 + layout.seed_value
	var outfits := [
		{"chest": ["shirt_longsleeve", "tan"], "legs": ["pants", "brown"], "feet": ["shoes_basic", "leather"]},
		{"chest": ["shirt_sleeveless", "charcoal"], "legs": ["pants", "charcoal"], "feet": ["boots_basic", "black"]},
		{"chest": ["shirt_longsleeve", "navy"], "legs": ["pants_dyed", "navy"], "feet": ["shoes_basic", "leather"]},
		{"chest": ["shirt_longsleeve", "tan"], "legs": ["pants_dyed", "walnut"], "feet": ["boots_basic", "leather"]},
	]
	var spots: Array = []
	var gallery := 48.0                               # centro del pasillo de la galeria, desde el borde del mapa
	var x := area.position.x + 30.0
	while x < area.end.x - 20.0:
		spots.append([Vector2(x + rng.randf_range(-10.0, 10.0), gallery + 12.0), "down"])
		spots.append([Vector2(x + rng.randf_range(-10.0, 10.0), layout.size.y - gallery + 14.0), "up"])
		x += 92.0
	var y := area.position.y + 50.0
	while y < area.end.y - 20.0:
		spots.append([Vector2(gallery, y + rng.randf_range(-8.0, 8.0)), "right"])
		spots.append([Vector2(layout.size.x - gallery, y + rng.randf_range(-8.0, 8.0)), "left"])
		y += 96.0
	for i: int in range(spots.size()):
		layout.npcs.append({"id": "crowd_%d" % i, "name": "", "position": spots[i][0], "look": LpcWardrobe.random_look(rng), "equipment": outfits[rng.randi() % outfits.size()], "face": String(spots[i][1])})


## La ciudad al pie de la torre: un mapa de casillas grande (84 x 64) con una avenida
## que sube de la puerta sur a la torre, dos calles transversales, una plaza con fuente y
## tres filas de edificios a cada lado. Los edificios de oficio abren su taller; el resto
## son decoracion (por ahora). La torre cierra el norte.
static func city() -> FloorLayout:
	var layout := FloorLayout.new()
	layout.id = "city"
	layout.kind = FloorLayout.KIND_CITY
	layout.title = "Ciudad"
	layout.biome = "town"
	var cols := 84
	var rows := 64
	var grid := TileGrid.new(cols, rows, TileGrid.WALL)
	for r: int in range(3, rows - 3):
		for c: int in range(3, cols - 3):
			grid.set_cell(c, r, TileGrid.FLOOR)
	_road(grid, 40, 16, 5, 45)
	_road(grid, 6, 30, 73, 4)
	_road(grid, 6, 46, 73, 4)
	for r: int in range(-7, 8):
		for c: int in range(-7, 8):
			if c * c + r * r <= 49:
				grid.set_cell(42 + c, 31 + r, TileGrid.ROAD)
	layout.grid = grid
	layout.size = grid.pixel_size()
	layout.wall = 0.0
	layout.play_area = Rect2(Vector2.ZERO, layout.size)
	layout.theme = FloorLayout.make_theme({
		"name": "Ciudad", "background": [0.05, 0.05, 0.05],
		"floor": [0.20, 0.30, 0.16], "floor_dark": [0.16, 0.26, 0.13], "floor_light": [0.24, 0.34, 0.2],
		"wall": [0.24, 0.21, 0.17], "wall_dark": [0.14, 0.12, 0.10], "wall_light": [0.34, 0.30, 0.24],
		"accent": [0.90, 0.72, 0.35],
	})
	layout.player_spawn = Vector2(42.5 * 32.0, 58.0 * 32.0)
	# La fuente de la plaza (circulo de colision).
	layout.obstacles = [{"position": Vector2(42.5 * 32.0, 31.5 * 32.0), "radius": 34.0}]

	# Torre: cierra el norte de la avenida.
	_giant_tower(layout, grid)
	var slots := [
		# Fila norte (puertas hacia la calle de la plaza).
		[8, 27, "house", "stone_house", "Casa"], [15, 27, "store", "general_store", "Tienda"], [22, 27, "blacksmith", "blacksmith", "Herrería"],
		[62, 27, "tailor", "tailor", "Sastrería"], [69, 27, "library", "library", "Biblioteca"], [76, 27, "church", "church", "Iglesia"],
		# Fila central.
		[8, 43, "cottage_a", "cottage", "Casa"], [15, 43, "carpenter", "carpenter", "Carpintería"], [22, 43, "alchemist", "herbalist", "Alquimia"],
		[62, 43, "tavern", "tavern", "Taberna"], [69, 43, "guild", "guild", "Gremio de aventureros"], [76, 43, "merchant", "merchant_house", "Mercader"],
		# Fila sur.
		[8, 58, "town_house", "town_house", "Casa"], [15, 58, "bakery", "bakery", "Panadería"], [22, 58, "bank", "noble_house", "Banco"],
		[62, 58, "guard", "guard_house", "Guardia"], [69, 58, "hall", "town_hall", "Ayuntamiento"], [76, 58, "wizard", "wizard_hut", "Mago"],
	]
	var functional := ["store", "blacksmith", "tailor", "carpenter", "alchemist", "tavern", "guild", "merchant", "bank"]
	for slot: Array in slots:
		var id := String(slot[2])
		var has_door := functional.has(id)
		_building(layout, grid, {"id": id, "sprite": String(slot[3]), "label": String(slot[4]), "scale": 1.0, "cx": int(slot[0]), "base": int(slot[1]), "half": 1, "door": has_door, "action": "building:" + id})
	layout.portals.append({"id": "to_training", "position": Vector2(77.0 * 32.0, 31.5 * 32.0), "radius": 38.0, "label": "Patio de entrenamiento", "action": "to_training", "requires_complete": false})
	layout.portals.append({"id": "to_arena", "position": Vector2(7.5 * 32.0, 31.5 * 32.0), "radius": 38.0, "label": "Coliseo (duelos PvP)", "action": "to_arena", "requires_complete": false})
	_decorate_city(layout, grid)
	_dress_city(layout)
	_residents(layout)
	_townsfolk(layout)
	layout.torches = []
	for y: int in [20, 25, 36, 41, 52, 57]:
		layout.torches.append(Vector2(39.0 * 32.0, float(y) * 32.0))
		layout.torches.append(Vector2(46.0 * 32.0, float(y) * 32.0))
	return layout


static func _road(grid: TileGrid, x: int, y: int, width: int, height: int) -> void:
	for r: int in range(y, y + height):
		for c: int in range(x, x + width):
			if grid.get_cell(c, r) == TileGrid.FLOOR:
				grid.set_cell(c, r, TileGrid.ROAD)


## PNJ de los talleres: aspecto LPC (cuerpo, piel, pelo...) y la ropa que llevan.
const NPCS := {
	"blacksmith": {"name": "Brann, el herrero", "look": {"body": "male", "skin": "amber", "eyes": "brown", "head": "head_human_male", "hair": "hair_buzzcut", "hair_color": "black", "beard": "beard_trimmed"},
		"equipment": {"chest": ["shirt_sleeveless", "charcoal"], "legs": ["pants", "charcoal"], "feet": ["boots_basic", "black"], "main_hand": ["weapon_mace", "default"]}},
	"alchemist": {"name": "Mira, la alquimista", "look": {"body": "female", "skin": "light", "eyes": "green", "head": "head_human_female", "hair": "hair_bob", "hair_color": "ginger", "beard": ""},
		"equipment": {"chest": ["shirt_longsleeve", "navy"], "legs": ["pants_dyed", "navy"], "feet": ["shoes_basic", "leather"], "main_hand": ["weapon_wand", "default"]}},
	"carpenter": {"name": "Tomas, el carpintero", "look": {"body": "male", "skin": "olive", "eyes": "brown", "head": "head_human_male", "hair": "hair_plain", "hair_color": "dark_brown", "beard": ""},
		"equipment": {"chest": ["shirt_longsleeve", "tan"], "legs": ["pants", "brown"], "feet": ["shoes_basic", "leather"]}},
	"tailor": {"name": "Lena, la sastre", "look": {"body": "female", "skin": "taupe", "eyes": "blue", "head": "head_human_female", "hair": "hair_plain", "hair_color": "blonde", "beard": ""},
		"equipment": {"chest": ["shirt_longsleeve", "tan"], "legs": ["pants_dyed", "walnut"], "feet": ["boots_basic", "leather"]}},
	"guild": {"name": "Dara, capitana del gremio", "look": {"body": "female", "skin": "olive", "eyes": "brown", "head": "head_human_female", "hair": "hair_plain", "hair_color": "black", "beard": ""},
		"equipment": {"chest": ["shirt_sleeveless", "charcoal"], "legs": ["pants", "charcoal"], "feet": ["boots_basic", "black"], "head": ["bandana", "maroon"], "main_hand": ["weapon_arming", "default"]}},
	"merchant": {"name": "Orla, la mercader", "look": {"body": "female", "skin": "amber", "eyes": "green", "head": "head_human_female", "hair": "hair_bob", "hair_color": "chestnut", "beard": ""},
		"equipment": {"chest": ["shirt_longsleeve", "tan"], "legs": ["pants_dyed", "walnut"], "feet": ["shoes_basic", "leather"], "bag": ["cape", "maroon"]}},
	"bank": {"name": "Tessin, el banquero", "look": {"body": "male", "skin": "light", "eyes": "gray", "head": "head_human_male", "hair": "hair_plain", "hair_color": "white", "beard": "beard_trimmed"},
		"equipment": {"chest": ["shirt_longsleeve", "navy"], "legs": ["pants", "charcoal"], "feet": ["shoes_basic", "leather"]}},
	"tavern": {"name": "Ottis, el tabernero", "look": {"body": "male", "skin": "bronze", "eyes": "gray", "head": "head_human_male", "hair": "hair_buzzcut", "hair_color": "gray", "beard": "beard_trimmed"},
		"equipment": {"chest": ["shirt_longsleeve", "tan"], "legs": ["pants", "brown"], "feet": ["shoes_basic", "leather"]}},
}


## Gente que pasea por la avenida (solo ambiente: van y vienen entre dos puntos, sin colision ni dialogo).
const TOWNSFOLK := [
	["Aldeano", Vector2(40.5, 21.0), Vector2(45.0, 21.0)], ["Viajera", Vector2(41.0, 37.0), Vector2(41.0, 47.0)],
	["Aldeano", Vector2(44.5, 38.0), Vector2(44.5, 55.0)], ["Peregrina", Vector2(40.5, 56.0), Vector2(45.5, 50.0)],
	["Aldeano", Vector2(43.0, 24.0), Vector2(43.0, 27.5)], ["Viajero", Vector2(45.5, 44.0), Vector2(40.5, 44.0)],
	["Mercader", Vector2(20.0, 31.5), Vector2(34.0, 31.5)], ["Aldeana", Vector2(51.0, 47.5), Vector2(72.0, 47.5)],
	["Aventurero", Vector2(12.0, 47.0), Vector2(30.0, 47.0)], ["Aldeana", Vector2(52.0, 31.0), Vector2(66.0, 31.0)],
]


static func _townsfolk(layout: FloorLayout) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31337
	var outfits := [
		{"chest": ["shirt_longsleeve", "tan"], "legs": ["pants", "brown"], "feet": ["shoes_basic", "leather"]},
		{"chest": ["shirt_sleeveless", "charcoal"], "legs": ["pants", "charcoal"], "feet": ["boots_basic", "black"]},
		{"chest": ["shirt_longsleeve", "navy"], "legs": ["pants_dyed", "navy"], "feet": ["shoes_basic", "leather"]},
	]
	for i: int in range(TOWNSFOLK.size()):
		var entry: Array = TOWNSFOLK[i]
		var from: Vector2 = (entry[1] as Vector2) * 32.0
		var to: Vector2 = (entry[2] as Vector2) * 32.0
		layout.npcs.append({"id": "folk_%d" % i, "name": String(entry[0]), "position": from, "look": LpcWardrobe.random_look(rng), "equipment": outfits[i % outfits.size()],
			"wander": {"from": from, "to": to, "speed": rng.randf_range(46.0, 58.0)}})


## Residentes (data/residents.json): un PNJ en su casilla, su colision y un portal "talk:<id>" para hablar con el.
static func _residents(layout: FloorLayout) -> void:
	for entry_value: Variant in Residents.all():
		var entry: Dictionary = entry_value
		var cell: Array = entry["cell"]
		var spot := Vector2((float(cell[0]) + 0.5) * 32.0, (float(cell[1]) + 0.5) * 32.0)
		var id := String(entry["id"])
		layout.npcs.append({"id": "res_" + id, "name": String(entry["name"]), "position": spot, "look": Residents.look_of(entry), "equipment": Residents.OUTFITS[String(entry["outfit"])],
			"face": String(entry.get("face", "down")), "bubble": bool(entry.get("bubble", false)), "hours": Residents.hours(entry)})
		layout.obstacles.append({"position": spot, "radius": 13.0, "hidden": true})
		layout.portals.append({"id": "talk_" + id, "position": spot, "radius": 46.0, "label": "Hablar con " + String(entry["name"]), "action": "talk:" + id, "requires_complete": false})
	_greeter(layout)


## Quien recibe a la gente nueva, a dos pasos de donde se aparece y camino de la Torre (data/welcome.json).
static func _greeter(layout: FloorLayout) -> void:
	var spot := layout.player_spawn + Vector2(48.0, -48.0)
	var title := String((JSON.parse_string(FileAccess.get_file_as_string("res://data/welcome.json")) as Dictionary)["name"])
	layout.npcs.append({"id": "npc_greeter", "name": title, "position": spot,
		"look": {"body": "male", "hair_color": "gray", "beard": "beard_trimmed"}, "face": "down",
		"equipment": {"chest": ["shirt_longsleeve", "maroon"], "legs": ["pants", "charcoal"], "feet": ["boots_basic", "black"]}})
	layout.obstacles.append({"position": spot, "radius": 13.0, "hidden": true})
	layout.portals.append({"id": "greeter", "position": spot, "radius": 46.0, "label": "Hablar con " + title, "action": "greet", "requires_complete": false})


## Viste la ciudad con props (estandartes, braseros, puestos, bancos, maceteros, farolas, parterres y el
## anillo de la plaza). La colision de cada uno es un circulo oculto, asi no cambia el mapa de casillas.
static func _dress_city(layout: FloorLayout) -> void:
	var solid := func(cell: Vector2, radius: float) -> void:
		layout.obstacles.append({"position": cell * 32.0, "radius": radius, "hidden": true})
	var add := func(kind: String, cell: Vector2, radius: float, variant: int = 0) -> void:
		layout.props.append({"kind": kind, "position": cell * 32.0, "variant": variant})
		if radius > 0.0:
			layout.obstacles.append({"position": cell * 32.0 + Vector2(0.0, -6.0), "radius": radius, "hidden": true})
	layout.props.append({"kind": "plaza_ring", "position": Vector2(42.5, 31.5) * 32.0, "variant": 0})
	# Puerta de la Torre: braseros, estandartes y los guardias (residentes) a los lados.
	add.call("brazier", Vector2(38.0, 15.9), 12.0)
	add.call("brazier", Vector2(47.0, 15.9), 12.0)
	add.call("banner", Vector2(36.0, 16.4), 8.0)
	add.call("banner", Vector2(49.0, 16.4), 8.0)
	# Avenida norte: estandartes a ambos lados y farolas.
	for row: float in [20.5, 26.0]:
		add.call("banner", Vector2(37.5, row), 8.0)
		add.call("banner", Vector2(48.0, row), 8.0)
	# Plaza: bancos, maceteros en anillo y parterres de flores alrededor.
	for bench: Vector2 in [Vector2(36.6, 27.8), Vector2(48.4, 27.8), Vector2(36.6, 35.8), Vector2(48.4, 35.8)]:
		add.call("bench", bench, 0.0)
		solid.call(bench + Vector2(-0.55, -0.2), 13.0)
		solid.call(bench + Vector2(0.55, -0.2), 13.0)
	for i: int in range(10):
		var angle := TAU * (float(i) + 0.5) / 10.0
		var spot := Vector2(42.5, 31.5) + Vector2(cos(angle) * 5.6, sin(angle) * 5.0)
		if absf(spot.x - 42.5) < 3.4 and absf(spot.y - 31.5) > 4.0:
			continue
		add.call("planter", spot, 15.0, i)
	for bed: Vector2 in [Vector2(30.0, 25.5), Vector2(55.0, 25.5), Vector2(26.0, 36.0), Vector2(59.0, 36.0), Vector2(27.0, 52.0), Vector2(58.0, 52.0), Vector2(33.5, 23.0), Vector2(51.5, 23.0)]:
		add.call("flowerbed", bed, 0.0, int(bed.x * 13.0 + bed.y))
	# Mercado: dos puestos junto a la calle de la plaza (los vendedores son residentes).
	add.call("stall", Vector2(33.5, 29.0), 0.0, 0)
	solid.call(Vector2(32.4, 28.7), 18.0)
	solid.call(Vector2(34.6, 28.7), 18.0)
	add.call("stall", Vector2(52.5, 29.0), 0.0, 1)
	solid.call(Vector2(51.4, 28.7), 18.0)
	solid.call(Vector2(53.6, 28.7), 18.0)
	# Carreta de mercader junto al puesto del este.
	add.call("wagon", Vector2(57.5, 29.4), 0.0)
	solid.call(Vector2(56.9, 29.0), 17.0)
	solid.call(Vector2(58.1, 29.0), 17.0)
	# Farolas a lo largo de las calles transversales.
	for lamp: Vector2 in [Vector2(12.0, 29.6), Vector2(26.0, 29.6), Vector2(58.0, 29.6), Vector2(72.0, 29.6), Vector2(12.0, 45.6), Vector2(26.0, 45.6), Vector2(58.0, 45.6), Vector2(72.0, 45.6)]:
		add.call("lamppost", lamp, 7.0)
	# Estatuas de guardianes a la entrada sur de la plaza.
	add.call("statue", Vector2(38.5, 40.5), 12.0)
	add.call("statue", Vector2(46.5, 40.5), 12.0)


## La Torre de las Cien Puertas: una aguja gigantesca que domina el norte de la ciudad y se
## pierde entre las nubes (no se ve su cima). Ocupa un bloque solido de 23 x 12 casillas; su
## puerta, al pie, es el portal de entrada a la torre.
static func _giant_tower(layout: FloorLayout, grid: TileGrid) -> void:
	for r: int in range(3, 15):
		for c: int in range(35, 51):
			grid.set_cell(c, r, TileGrid.SOLID)
			layout.footprints.append(Vector2i(c, r))
	var foot := Vector2(42.5 * 32.0, 15.0 * 32.0)
	layout.landmarks.append({"kind": "giant_tower", "position": foot, "width": 15.0 * 32.0})
	layout.portals.append({"id": "door_tower", "position": foot + Vector2(0.0, 22.0), "radius": 64.0, "label": "Torre de las Cien Puertas", "action": "tower", "requires_complete": false})


## Coloca un edificio: bloquea sus 4 filas inferiores (y las marca como cimientos) y, si
## tiene puerta, crea el portal justo debajo del centro. Los edificios con taller llevan
## a su PNJ delante de la puerta: hablar con el abre el taller. `cx`/`base` son la casilla
## del centro y la fila de la base.
static func _building(layout: FloorLayout, grid: TileGrid, spec: Dictionary) -> void:
	var cx: int = spec["cx"]
	var base: int = spec["base"]
	var half: int = spec["half"]
	for r: int in range(base - 2, base + 1):          # los edificios se dibujan a escala 1 (80 px de ancho): 3 casillas de ancho y 3 de alto
		for c: int in range(cx - half, cx + half + 1):
			grid.set_cell(c, r, TileGrid.SOLID)
			layout.footprints.append(Vector2i(c, r))
	var foot := Vector2((float(cx) + 0.5) * 32.0, float(base + 1) * 32.0 - 2.0)
	var scale: float = spec["scale"]
	layout.buildings.append({
		"id": String(spec["id"]), "sprite": "res://assets/pixel/village/%s.png" % String(spec["sprite"]),
		"foot": foot, "scale": scale, "label": String(spec["label"]),
		"rect": Rect2(foot.x - 40.0 * scale, foot.y - 73.0 * scale, 80.0 * scale, 73.0 * scale), "color": Color(0.5, 0.35, 0.25),
	})
	var id := String(spec["id"])
	if NPCS.has(id):
		var npc: Dictionary = NPCS[id]
		# El herrero trabaja en su yunque (a un lado de la puerta); los demás esperan delante del taller.
		var spot := foot + (Vector2(19.0, -9.0) if id == "blacksmith" else Vector2(-34.0, 40.0))
		layout.npcs.append({"id": "npc_" + id, "name": String(npc["name"]), "station": id, "position": spot, "look": npc["look"], "equipment": npc["equipment"]})
		layout.obstacles.append({"position": spot, "radius": 13.0, "hidden": true})
		layout.portals.append({"id": "door_" + id, "position": spot, "radius": 46.0, "label": "Hablar con " + String(npc["name"]), "action": String(spec["action"]), "requires_complete": false})
	elif bool(spec["door"]):
		layout.portals.append({"id": "door_" + id, "position": foot + Vector2(0.0, 26.0), "radius": 40.0 if id != "tower" else 60.0, "label": String(spec["label"]), "action": String(spec["action"]), "requires_complete": false})


## Adorna la ciudad: dos estanques, barriles y cajas junto a los talleres, arboles sueltos
## por las zonas verdes (con colision) y arbustos (solo decoracion). Todo es determinista.
static func _decorate_city(layout: FloorLayout, grid: TileGrid) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	for pond: Vector2i in [Vector2i(30, 37), Vector2i(54, 37), Vector2i(30, 52), Vector2i(54, 52)]:
		for dy: int in range(-3, 4):
			for dx: int in range(-3, 4):
				if dx * dx + dy * dy <= 8:
					grid.set_cell(pond.x + dx, pond.y + dy, TileGrid.WATER)
	for building: Dictionary in layout.buildings:
		if not NPCS.has(String(building["id"])):
			continue
		var foot: Vector2 = building["foot"]
		for entry: Array in [[Vector2(78.0, 22.0), "barrel"], [Vector2(104.0, 20.0), "crate"], [Vector2(-96.0, 22.0), "barrel"]]:
			var spot := foot + (entry[0] as Vector2)
			var cell := grid.world_to_cell(spot)
			# Solo en un hueco amplio (5 x 5 libres): antes un barril podia cerrar un callejon de dos casillas y dejar la puerta del banco inalcanzable.
			if grid.get_cell(cell.x, cell.y) == TileGrid.FLOOR and _open_around(grid, cell, 2):
				grid.set_cell(cell.x, cell.y, TileGrid.SOLID)
				layout.decor.append({"kind": String(entry[1]), "position": grid.cell_center(cell.x, cell.y) + Vector2(0.0, 12.0)})
	var trees: Array[Vector2i] = []
	for attempt: int in range(900):
		var cell := Vector2i(rng.randi_range(5, grid.cols - 6), rng.randi_range(5, grid.rows - 6))
		if grid.get_cell(cell.x, cell.y) != TileGrid.FLOOR or not _clear_of_paths(grid, cell, 3):
			continue
		var spaced := true
		for other: Vector2i in trees:
			if absi(other.x - cell.x) < 5 and absi(other.y - cell.y) < 5:
				spaced = false
		var near_portal := false
		for portal: Dictionary in layout.portals:
			if (portal["position"] as Vector2).distance_to(grid.cell_center(cell.x, cell.y)) < 120.0:
				near_portal = true
		if spaced and not near_portal and grid.cell_center(cell.x, cell.y).distance_to(layout.player_spawn) > 160.0:
			trees.append(cell)
			layout.obstacles.append({"position": grid.cell_center(cell.x, cell.y) + Vector2(0.0, 6.0), "radius": 24.0, "hidden": true})
			layout.decor.append({"kind": "tree", "position": grid.cell_center(cell.x, cell.y) + Vector2(0.0, 12.0)})
	for attempt: int in range(500):
		var cell := Vector2i(rng.randi_range(5, grid.cols - 6), rng.randi_range(5, grid.rows - 6))
		if grid.get_cell(cell.x, cell.y) == TileGrid.FLOOR and _clear_of_paths(grid, cell, 1):
			var spot := grid.cell_center(cell.x, cell.y) + Vector2(rng.randf_range(-8.0, 8.0), 12.0)
			var in_the_way := spot.distance_to(layout.player_spawn) < 100.0
			for portal: Dictionary in layout.portals:
				in_the_way = in_the_way or (portal["position"] as Vector2).distance_to(spot) < 70.0
			if in_the_way:
				continue
			layout.decor.append({"kind": "bush", "position": spot})
			layout.obstacles.append({"position": spot + Vector2(0.0, -6.0), "radius": 14.0, "hidden": true})


## Si las casillas vecinas en cruz (hasta `distance`) y la propia diagonal inmediata son transitables: un pasillo de 1-2 casillas no cuenta como hueco.
static func _open_around(grid: TileGrid, cell: Vector2i, distance: int) -> bool:
	for step: int in range(1, distance + 1):
		for dir: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if grid.blocks_move(cell.x + dir.x * step, cell.y + dir.y * step):
				return false
	for dir: Vector2i in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		if grid.blocks_move(cell.x + dir.x, cell.y + dir.y):
			return false
	return true


## Si no hay calle, edificio ni agua a `distance` casillas de `cell`.
static func _clear_of_paths(grid: TileGrid, cell: Vector2i, distance: int) -> bool:
	for dy: int in range(-distance, distance + 1):
		for dx: int in range(-distance, distance + 1):
			var kind := grid.get_cell(cell.x + dx, cell.y + dy)
			if kind == TileGrid.ROAD or kind == TileGrid.SOLID or kind == TileGrid.WATER:
				return false
	return true


static func _torches(layout: FloorLayout) -> Array:
	var bounds := layout.bounds()
	return [
		Vector2(bounds.position.x + 8.0, 172.0), Vector2(bounds.position.x + 8.0, 468.0),
		Vector2(bounds.end.x - 8.0, 172.0), Vector2(bounds.end.x - 8.0, 468.0),
	]
