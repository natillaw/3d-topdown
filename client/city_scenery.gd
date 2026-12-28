extends Node3D
## Escenografía de la ciudad en el estilo "pintado a mano", a partir del FloorLayout.
## Solo dibuja: colisiones, puertas, portales y habitantes son del servidor.
## Para no disparar las llamadas de dibujo, lo fijo se funde por bloques (una malla por bloque),
## lo repetido (árboles, matas, arbustos) va en MultiMesh y cada edificio es una sola malla.

const Kit := preload("res://client/world/world_kit.gd")
const PX := 1.0 / 40.0
const TILE := 32.0 * PX
const CHUNK := 16.0
const REPEAT_CHUNK := 11.0  # más pequeño: se descarta más de lo que no se ve
const MARGIN := 12.0  # suelo y bosque que se ven más allá del mapa
const POND_RADIUS := 2.2
## Estanque del rincón de muestra (casilla): árbol rojo en su islote, hojas que caen y luciérnagas.
const SHOWCASE_POND := Vector2(30.0, 37.0)

const STONE := Color("8a919c")
const STONE_LIGHT := Color("b9b4a8")
const STONE_DARK := Color("62636f")
const WOOD := Color("6f4227")
const WOOD_LIGHT := Color("9c6a3c")
const IRON := Color("3b3d48")
const GOLD := Color("e8b136")
const GLASS := Color("ffc65b")
const FLAME := Color("ff9a2b")
const LEAF := Color("3c8a37")
const LEAF_LIGHT := Color("5bae39")
const PETALS: Array[Color] = [Color("e83f3a"), Color("f7c429"), Color("f4f1e6"), Color("b06ad6")]

## [muros, tejado, alto, tipo de tejado: "frente" (hastial a la vista) o "lado" (faldón a la vista)]
const STYLES := {
	"house": [Color("e6d2a6"), Color("b4462b"), 1.7, "frente"],
	"store": [Color("e3bf7d"), Color("2f8a82"), 1.8, "lado"],
	"blacksmith": [Color("8b8588"), Color("4a4e63"), 1.7, "lado"],
	"tailor": [Color("f0d3d0"), Color("8a4a9e"), 1.9, "frente"],
	"library": [Color("c9c0dc"), Color("47508f"), 2.3, "frente"],
	"church": [Color("ece7da"), Color("5a6a92"), 2.3, "frente"],
	"cottage_a": [Color("d9c493"), Color("8a6a34"), 1.6, "lado"],
	"carpenter": [Color("b9834a"), Color("6e4a2c"), 1.6, "lado"],
	"alchemist": [Color("9fc3a0"), Color("2f6b57"), 2.0, "torre"],
	"tavern": [Color("edd3a0"), Color("a8382a"), 2.35, "frente"],
	"guild": [Color("a9b3c6"), Color("2e4f93"), 2.4, "lado"],
	"merchant": [Color("f2cf6a"), Color("c0532c"), 1.9, "frente"],
	"town_house": [Color("d8cbb4"), Color("9a4a3a"), 2.0, "lado"],
	"bakery": [Color("f4dfae"), Color("c46a2a"), 1.7, "frente"],
	"bank": [Color("e4e2dc"), Color("2f6b4a"), 2.2, "frente"],
	"guard": [Color("9a9aa2"), Color("8c2f2b"), 2.0, "lado"],
	"hall": [Color("efe0bd"), Color("3f5f8a"), 2.4, "frente"],
	"wizard": [Color("8a7cc0"), Color("3a2f6e"), 2.2, "torre"],
}
## Copas de un árbol: [x, y, z, radio].
const CLUMPS := [[0.0, 2.85, 0.0, 0.95], [-0.8, 2.5, 0.2, 0.68], [0.82, 2.46, -0.15, 0.66], [0.12, 2.4, 0.74, 0.62],
		[-0.18, 2.55, -0.74, 0.6], [0.28, 3.4, 0.12, 0.55], [-0.5, 3.1, 0.3, 0.52]]
const DARK_GLASS := Color("15141d")
const WORKSHOPS := ["blacksmith", "tailor", "carpenter", "alchemist", "tavern", "guild", "merchant", "bank"]

var _chunks := {}     # Vector2i -> Kit: todo lo fijo y macizo
var _protos := {}     # nombre -> ArrayMesh repetible
var _places := {}     # [nombre, Vector2i] -> [Transform3D]
var _lamps: Array[OmniLight3D] = []
var _fireflies: MultiMeshInstance3D
var _rng := RandomNumberGenerator.new()
var _layout: FloorLayout
var _ponds: Array[Vector2] = []
var _day := -1.0
## Lo que solo se ve con un taller abierto (cristales, humo, brasas) y lo que lo sustituye cerrado (cristales a oscuras).
var _live := {}  # id de taller -> [Node3D abierto, Node3D cerrado, [sus faroles]]
var _glass: Kit = null  # mientras se levanta un taller, a dónde van sus luces
var _dark: Kit = null
var _off := {}  # farol -> true si su taller está cerrado


func build(layout: FloorLayout) -> void:
	_layout = layout
	_rng.seed = 20260
	ArtKit.set_dapple(0.55)
	_find_ponds()
	_make_protos()
	_ground()
	_water()
	for spec: Dictionary in layout.buildings:
		_building(spec)
	for landmark: Dictionary in layout.landmarks:
		_tower(_at(landmark["position"]))
	for prop: Dictionary in layout.props:
		_prop(String(prop["kind"]), _at(prop["position"]), int(prop.get("variant", 0)))
	for item: Dictionary in layout.decor:
		_prop(String(item["kind"]), _at(item["position"]), 0)
	for torch: Vector2 in layout.torches:
		_prop("lamppost", _at(torch), 0)
	for obstacle: Dictionary in layout.obstacles:  # la fuente: el único obstáculo grande sin prop
		if not bool(obstacle.get("hidden", false)):
			_fountain(_at(obstacle["position"]))
	for portal: Dictionary in layout.portals:
		if String(portal["id"]) in ["to_arena", "to_training"]:
			_portal(_at(portal["position"]), String(portal["id"]) == "to_arena")
	_scatter()
	_edges()
	_showcase()
	_commit()


## Telón del creador de personaje: tarima de piedra, jardín y bosque detrás (la cámara mira a -Z).
func backdrop() -> void:
	_rng.seed = 4
	ArtKit.set_dapple(0.35)
	var material := ArtKit.scenery_material()
	material.set_shader_parameter("night", 0.0)
	material.set_shader_parameter("reveal", Vector4.ZERO)
	_make_protos()
	var ground := PlaneMesh.new()
	ground.size = Vector2(90, 90)
	_instance(ground, false, ArtKit.material("grass_flat")).position.y = -0.12
	var kit := _fixed(Vector3.ZERO)
	kit.cyl(Vector3(0, -0.12, 0), 1.02, 0.98, 0.08, STONE, 28)
	kit.cyl(Vector3(0, -0.05, 0), 0.82, 0.82, 0.05, STONE_LIGHT, 28)
	for i in 20:
		var a := TAU * i / 20.0
		kit.box(Vector3(cos(a) * 0.92, -0.02, sin(a) * 0.92), Vector3(0.2, 0.05, 0.1), GOLD if i % 5 == 0 else Color("d9c9a0"), Basis(Vector3.UP, -a - PI / 2))
	for i in 26:  # murete curvo
		var a := PI * (1.12 + 0.76 * i / 25.0)
		var at := Vector3(cos(a) * 4.6, -0.12, sin(a) * 3.6)
		kit.box(at + Vector3(0, 0.2, 0), Vector3(0.52, 0.4, 0.3), STONE.lerp(STONE_LIGHT, _rng.randf()), Basis(Vector3.UP, -a - PI / 2))
		if i % 4 == 0:
			kit.box(at + Vector3(0, 0.48, 0), Vector3(0.34, 0.18, 0.36), STONE_LIGHT, Basis(Vector3.UP, -a - PI / 2))
	for side: float in [-1.0, 1.0]:
		_prop("banner", Vector3(side * 2.15 - 0.3, -0.12, -2.4), 0)
		_prop("planter", Vector3(side * 1.5, -0.12, -1.3), 1 if side > 0.0 else 2)
		_prop("lamppost", Vector3(side * 3.0, -0.12, -2.0), 0)
		for i in 7:
			var at := Vector3(side * _rng.randf_range(1.25, 3.4), -0.12, _rng.randf_range(-2.6, 0.9))
			_place("patch%d" % (i % 4), at, _rng.randf() * TAU, _rng.randf_range(0.7, 1.0))
		_rock(_fixed(Vector3(side * 1.9, -0.12, 0.1)), Vector3.ZERO, 0.24)
	for i in 30:
		_place("shrub%d" % (i % 2), Vector3(-8.0 + i * 0.55, -0.12, -4.4 - _rng.randf() * 0.8), _rng.randf() * TAU, _rng.randf_range(0.9, 1.4))
	for row in 3:
		for i in 11:
			var at := Vector3(-13.0 + i * 2.6 + row * 1.1 + _rng.randf_range(-0.5, 0.5), -0.12, -7.0 - row * 3.6 - _rng.randf())
			if row == 0 and absf(at.x) < 2.2:
				continue  # claro detrás de la cabeza
			_place("tree2" if _rng.randf() < 0.12 else "tree%d" % (_rng.randi() % 2), at, _rng.randf() * TAU, _rng.randf_range(0.85, 1.2))
	_commit()
	for lamp in _lamps:
		lamp.visible = false


## 1 = día, 0 = noche: enciende ventanas, faroles y luciérnagas.
func set_day(amount: float) -> void:
	if absf(amount - _day) < 0.004:
		return
	_day = amount
	var night := 1.0 - amount
	ArtKit.scenery_material().set_shader_parameter("night", night)
	for lamp in _lamps:
		lamp.visible = night > 0.05 and not _off.has(lamp)
		lamp.light_energy = night * 1.5
	_fireflies.visible = night > 0.4


## Apaga los talleres cerrados: ventanas a oscuras, sin humo ni fuego.
func set_closed(closed: Array) -> void:
	_off.clear()
	for id: String in _live:
		var shut: bool = id in closed
		(_live[id][0] as Node3D).visible = not shut
		(_live[id][1] as Node3D).visible = shut
		for lamp: OmniLight3D in _live[id][2]:
			if shut:
				_off[lamp] = true
			lamp.visible = not shut and 1.0 - _day > 0.05


## Abre la ventana punteada en lo que quede entre la cámara y el héroe. Va en el material único
## (sin variantes transparentes: compilar otra a mitad de partida congelaba el juego).
func fade_occluders(chest: Vector3, to_camera: Vector3) -> void:
	var material := ArtKit.scenery_material()
	material.set_shader_parameter("reveal", Vector4(chest.x, chest.y, chest.z, 1.1))
	material.set_shader_parameter("reveal_dir", to_camera)


# ── Utilidades ───────────────────────────────────────────────────────────

func _at(point: Vector2) -> Vector3:
	return Vector3(point.x * PX, 0.0, point.y * PX)


func _cell(c: float, r: float) -> Vector3:
	return Vector3(c * TILE, 0.0, r * TILE)


func _tile_at(p: Vector2) -> int:
	var c := int(floorf(p.x / TILE))
	var r := int(floorf(p.y / TILE))
	if c < 0 or r < 0 or c >= _layout.grid.cols or r >= _layout.grid.rows:
		return TileGrid.WALL
	return _layout.grid.get_cell(c, r)


## Bloque fijo al que pertenece `at`, listo para añadir piezas con origen en `at`.
func _fixed(at: Vector3, turn := 0.0, size := 1.0) -> Kit:
	var key := Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))
	if not _chunks.has(key):
		var kit := Kit.new()
		kit.rng.seed = key.x * 977 + key.y * 131 + 5
		_chunks[key] = kit
	var out: Kit = _chunks[key]
	out.xf = Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), at)
	return out


func _place(proto: String, at: Vector3, turn: float, size := 1.0) -> void:
	var key := [proto, Vector2i(floori(at.x / REPEAT_CHUNK), floori(at.z / REPEAT_CHUNK))]
	if not _places.has(key):
		_places[key] = []
	_places[key].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), at))


func _instance(mesh: Mesh, shadows := true, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material if material else ArtKit.scenery_material()
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _commit() -> void:
	for key: Vector2i in _chunks:
		var kit: Kit = _chunks[key]
		if not kit.is_empty():
			_instance(kit.commit())
	for key: Array in _places:
		var list: Array = _places[key]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = _protos[key[0]]
		multi.instance_count = list.size()
		for i in list.size():
			multi.set_instance_transform(i, list[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		instance.material_override = ArtKit.scenery_material()
		var name: String = key[0]
		if name.begins_with("patch") or name.begins_with("tree") or name.begins_with("forest"):
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		if name.begins_with("tree") or name.begins_with("forest"):
			# La sombra la da una copa sin hojas: mucho más barata y casi igual.
			var proxy := MultiMesh.new()
			proxy.transform_format = MultiMesh.TRANSFORM_3D
			proxy.mesh = _protos["shade"]
			proxy.instance_count = list.size()
			for i in list.size():
				proxy.set_instance_transform(i, list[i])
			var caster := MultiMeshInstance3D.new()
			caster.multimesh = proxy
			caster.material_override = ArtKit.scenery_material()
			caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			add_child(caster)
	_chunks.clear()


func _lamp(at: Vector3, radius := 4.5) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.omni_range = radius
	light.light_color = Color(1.0, 0.66, 0.32)
	light.visible = false
	add_child(light)
	_lamps.append(light)


# ── Suelo y agua ─────────────────────────────────────────────────────────

func _find_ponds() -> void:
	var seen := {}
	var grid := _layout.grid
	for r in grid.rows:
		for c in grid.cols:
			if grid.get_cell(c, r) != TileGrid.WATER or seen.has(Vector2i(c, r)):
				continue
			var open: Array[Vector2i] = [Vector2i(c, r)]
			var sum := Vector2.ZERO
			var count := 0
			seen[Vector2i(c, r)] = true
			while not open.is_empty():
				var cell: Vector2i = open.pop_back()
				sum += Vector2(cell) + Vector2(0.5, 0.5)
				count += 1
				for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var next := cell + d
					if not seen.has(next) and grid.get_cell(next.x, next.y) == TileGrid.WATER:
						seen[next] = true
						open.append(next)
			_ponds.append(sum / count * TILE)


## COLOR del suelo en un punto: r = camino de tierra, g = orilla, b = empedrado.
func _ground_color(p: Vector2) -> Color:
	var dirt := 0.0
	var paved := 0.0
	var size := _layout.size * PX
	if p.x < 0.0 or p.y < 0.0 or p.x > size.x or p.y > size.y:
		return Color(0, 0, 0)  # fuera del mapa solo hay hierba
	var u := p.x / TILE - 0.5
	var v := p.y / TILE - 0.5
	for dy in 2:
		for dx in 2:
			var c := floori(u) + dx
			var r := floori(v) + dy
			var weight := (1.0 - absf(u - c)) * (1.0 - absf(v - r))
			if _tile_at(Vector2(c + 0.5, r + 0.5) * TILE) != TileGrid.ROAD:
				continue
			var square := (c - 42) * (c - 42) + (r - 31) * (r - 31) <= 52 or (c >= 40 and c <= 44)
			if square:
				paved += weight
			else:
				dirt += weight
	for spec: Dictionary in _layout.buildings:  # tierra pisada delante de cada puerta
		var foot: Vector2 = spec["foot"] * PX
		if absf(p.x - foot.x) > 2.6 or p.y < foot.y - 1.6 or p.y > foot.y + 3.0:
			continue
		var reach := 1.7 if String(spec["id"]) in WORKSHOPS else 1.0
		var front := p - foot - Vector2(-0.2, 0.3)
		dirt = maxf(dirt, 1.0 - smoothstep(reach * 0.6, reach * 1.2, Vector2(front.x, front.y * 1.6).length()))
		if foot.y < 30.0 or (foot.y > 33.0 and foot.y < 36.0):  # sendero hasta la calle
			var end := Vector2(foot.x, foot.y + 1.8)
			var near := Geometry2D.get_closest_point_to_segment(p, foot, end)
			dirt = maxf(dirt, 1.0 - smoothstep(0.25, 0.75, p.distance_to(near)))
	var bank := 0.0
	for pond in _ponds:
		bank = maxf(bank, 1.0 - smoothstep(POND_RADIUS - 0.1, POND_RADIUS + 0.55, p.distance_to(pond)))
	return Color(dirt * (1.0 - bank), bank, paved)


func _ground() -> void:
	const STEP := 0.5
	var cells := int(CHUNK / STEP)
	var size := _layout.size * PX
	var colors := {}
	var material := ArtKit.material("grass")
	for cz in range(floori(-MARGIN / CHUNK), ceili((size.y + MARGIN) / CHUNK)):
		for cx in range(floori(-MARGIN / CHUNK), ceili((size.x + MARGIN) / CHUNK)):
			var v := PackedVector3Array()
			var n := PackedVector3Array()
			var c := PackedColorArray()
			var index := PackedInt32Array()
			for j in cells + 1:
				for i in cells + 1:
					var key := Vector2i(cx * cells + i, cz * cells + j)
					var p := Vector2(key) * STEP
					if not colors.has(key):
						colors[key] = _ground_color(p)
					v.append(Vector3(p.x, 0.0, p.y))
					n.append(Vector3.UP)
					c.append(colors[key])
			for j in cells:
				for i in cells:
					var a := j * (cells + 1) + i
					var d := a + cells + 1
					index.append_array([a, a + 1, d + 1, a, d + 1, d])
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = v
			arrays[Mesh.ARRAY_NORMAL] = n
			arrays[Mesh.ARRAY_COLOR] = c
			arrays[Mesh.ARRAY_INDEX] = index
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			_instance(mesh, false, material)


func _water() -> void:
	for pond in _ponds:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		const SIDES := 36
		const RINGS := 4
		for ring in RINGS:
			for i in SIDES:
				var quad: Array = []
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var t := float(ring + corner.x) / RINGS
					var a := TAU * (i + corner.y) / SIDES
					var radius := POND_RADIUS * t * (1.0 + 0.05 * sin(a * 3.0 + pond.x) + 0.04 * sin(a * 7.0))
					quad.append([Vector3(pond.x + cos(a) * radius, 0.02, pond.y + sin(a) * radius), t])
				for k: int in [0, 1, 2, 0, 2, 3]:
					st.set_normal(Vector3.UP)
					st.set_color(Color(quad[k][1], 0, 0))
					st.add_vertex(quad[k][0])
		_instance(st.commit(), false, ArtKit.material("water"))
		var showcase := pond.distance_to(SHOWCASE_POND * TILE) < 2.0
		for i in 30:  # orilla de rocas con musgo y juncos
			var a := TAU * i / 30.0 + _rng.randf_range(-0.07, 0.07)
			var spot := pond + Vector2(cos(a), sin(a)) * (POND_RADIUS + _rng.randf_range(0.0, 0.22))
			var at := Vector3(spot.x, 0.0, spot.y)
			var big := _rng.randf() < 0.28
			_rock(_fixed(at, _rng.randf() * TAU), Vector3.ZERO, _rng.randf_range(0.24, 0.36) if big else _rng.randf_range(0.11, 0.18))
			if _rng.randf() < (0.8 if showcase else 0.45):
				var reed := pond + Vector2(cos(a + 0.1), sin(a + 0.1)) * (POND_RADIUS + 0.34)
				_place("reeds", Vector3(reed.x, 0.0, reed.y), _rng.randf() * TAU, _rng.randf_range(0.8, 1.2))
		for i in (14 if showcase else 6):  # nenúfares
			var a := _rng.randf() * TAU
			var spot := pond + Vector2(cos(a), sin(a)) * _rng.randf_range(0.55 if showcase else 0.2, 1.7)
			var kit := _fixed(Vector3(spot.x, 0.035, spot.y), _rng.randf() * TAU)
			var r := _rng.randf_range(0.11, 0.2)
			var pad: Array = [Vector3.ZERO]
			for k in 8:
				var b := 0.35 + TAU * k / 8.0 * 0.9
				pad.append(Vector3(cos(b) * r, 0.0, sin(b) * r))
			kit.leaf(pad, Vector3.UP, LEAF_LIGHT)
			if i % 3 == 0:
				_bloom(kit, Vector3(0, 0.05, 0), 0.08, Color("ffb3c7"))


# ── Vegetación y rocas ───────────────────────────────────────────────────

func _rock(kit: Kit, at: Vector3, r: float) -> void:
	var tone := STONE.lerp(STONE_LIGHT, kit.rng.randf() * 0.45)
	kit.ball(at + Vector3(0, r * 0.25, 0), Vector3(r, r * 0.72, r * 0.9), tone, 0.16, 1, 0, -r * 0.3)
	if r > 0.16:  # musgo encima
		kit.ball(at + Vector3(0, r * 0.62, 0), Vector3(r * 0.82, r * 0.42, r * 0.74), Color("7eae26"), 0.2, 1, 0, -r * 0.02)


func _bloom(kit: Kit, head: Vector3, size: float, petal: Color) -> void:
	for i in 5:
		var a := TAU * i / 5.0
		var d := Vector3(cos(a), 0.15, sin(a)) * size
		var side := Vector3(-sin(a), 0, cos(a)) * size * 0.45
		kit.leaf([head, head + d * 0.55 + side, head + d, head + d * 0.55 - side], Vector3.UP, petal, Kit.Kind.FLOWER, false)
	var heart := head + Vector3(0, size * 0.22, 0)
	var r := size * 0.3
	kit.leaf([heart + Vector3(r, 0, 0), heart + Vector3(0, 0, r), heart + Vector3(-r, 0, 0), heart + Vector3(0, 0, -r)],
			Vector3.UP, Color("f7a21c"), Kit.Kind.FLOWER, false)


func _tuft(kit: Kit, base: Vector3, size: float, color: Color) -> void:
	for i in 6:
		var a := TAU * i / 6.0 + kit.rng.randf()
		var out := Vector3(cos(a), 0, sin(a))
		var side := out.cross(Vector3.UP) * 0.035 * size
		var tip := base + out * 0.14 * size + Vector3.UP * kit.rng.randf_range(0.13, 0.27) * size
		kit.leaf([base + out * 0.03 - side, base + out * 0.03 + side, tip], out + Vector3.UP * 1.5, color)


## Árbol completo (los de dentro de la ciudad).
func _tree_proto(leaves: Color, core: Color, seed_value: int) -> ArrayMesh:
	var kit := Kit.new()
	kit.rng.seed = seed_value
	kit.cyl(Vector3.ZERO, 0.42, 0.24, 0.35, WOOD, 9)
	kit.cyl(Vector3(0, 0.3, 0), 0.25, 0.17, 1.6, WOOD, 9, 0, Basis(Vector3.BACK, -0.07))
	for branch: Vector3 in [Vector3(-0.55, 2.3, 0.15), Vector3(0.6, 2.2, -0.1), Vector3(0.1, 2.4, 0.5)]:
		var from := Vector3(0.1, 1.55, 0)
		var dir := branch - from
		kit.cyl(from, 0.12, 0.05, dir.length(), WOOD, 6, 0, Basis(Quaternion(Vector3.UP, dir.normalized())))
	for clump: Array in CLUMPS:
		var c := Vector3(clump[0], clump[1], clump[2])
		var r: float = clump[3]
		kit.ball(c, Vector3(r, r * 0.82, r), core, 0.1, 1)
		for i in 40:
			var d := Vector3(kit.rng.randfn(), kit.rng.randfn(), kit.rng.randfn()).normalized()
			if d.y < -0.4:
				continue
			var p := c + d * Vector3(r, r * 0.82, r) * 1.03
			var side := d.cross(Vector3.UP).normalized().rotated(d, kit.rng.randf_range(-0.9, 0.9)) * 0.1
			var down := d.cross(side).normalized() * 0.15
			kit.leaf([p - down + d * 0.03, p - down * 0.2 + side, p + down + d * 0.08, p - down * 0.2 - side], d,
					leaves.lerp(core, kit.rng.randf() * 0.65), Kit.Kind.PLANT, false)
	return kit.commit()


## Árbol barato: el bosque del borde (`leafy`) y, sin hojas, el que solo proyecta la sombra.
func _forest_proto(leaves: Color, core: Color, seed_value: int, leafy: bool) -> ArrayMesh:
	var kit := Kit.new()
	kit.rng.seed = seed_value
	kit.cyl(Vector3.ZERO, 0.38, 0.17, 1.9, WOOD, 5)
	for i in CLUMPS.size():
		if i >= 5 and not leafy:
			break
		var c := Vector3(CLUMPS[i][0], CLUMPS[i][1], CLUMPS[i][2])
		var r: float = CLUMPS[i][3]
		kit.ball(c, Vector3(r, r * 0.82, r) * 1.04, core, 0.1, 1 if leafy else 0)
		if not leafy:
			continue
		for k in 9:  # solo hacia arriba y hacia la cámara del juego
			var d := Vector3(kit.rng.randfn(0.4, 0.8), absf(kit.rng.randfn(0.4, 0.7)), kit.rng.randfn(0.4, 0.8)).normalized()
			var p := c + d * Vector3(r, r * 0.82, r) * 1.06
			var side := d.cross(Vector3.UP).normalized().rotated(d, kit.rng.randf_range(-0.9, 0.9)) * 0.14
			var down := d.cross(side).normalized() * 0.2
			kit.leaf([p - down, p - down * 0.2 + side, p + down + d * 0.1, p - down * 0.2 - side], d,
					leaves.lerp(core, kit.rng.randf() * 0.5), Kit.Kind.PLANT, false)
	return kit.commit()


func _make_protos() -> void:
	_protos["tree0"] = _tree_proto(LEAF_LIGHT, LEAF, 3)
	_protos["tree1"] = _tree_proto(Color("8eca37"), Color("55a032"), 11)
	_protos["tree2"] = _tree_proto(Color("e24535"), Color("b32925"), 17)
	_protos["forest0"] = _forest_proto(LEAF_LIGHT, LEAF, 3, true)
	_protos["forest1"] = _forest_proto(Color("8eca37"), Color("55a032"), 11, true)
	_protos["forest2"] = _forest_proto(Color("e24535"), Color("b32925"), 17, true)
	_protos["shade"] = _forest_proto(LEAF, LEAF, 3, false)
	for i in 2:  # arbustos con flores
		var kit := Kit.new()
		kit.rng.seed = 31 + i
		for blob: Array in [[0.0, 0.26, 0.0, 0.34], [-0.28, 0.18, 0.08, 0.24], [0.26, 0.19, -0.06, 0.26]]:
			var c := Vector3(blob[0], blob[1], blob[2])
			var r: float = blob[3]
			kit.ball(c, Vector3(r, r * 0.85, r), LEAF, 0.14, 1 if r > 0.3 else 0)
			for k in 12:
				var d := Vector3(kit.rng.randfn(), absf(kit.rng.randfn()), kit.rng.randfn()).normalized()
				var p := c + d * r * 1.02
				var side := d.cross(Vector3.UP).normalized() * 0.085
				var down := d.cross(side).normalized() * 0.11
				kit.leaf([p - down, p + side, p + down + d * 0.05, p - side], d, LEAF_LIGHT, Kit.Kind.PLANT, false)
		if i == 1:
			for k in 6:
				_bloom(kit, Vector3(kit.rng.randf_range(-0.3, 0.3), kit.rng.randf_range(0.42, 0.55), kit.rng.randf_range(-0.2, 0.25)), 0.07, PETALS[k % 2 * 2])
		_protos["shrub%d" % i] = kit.commit()
	for i in 4:  # matas de hierba con flores
		var kit := Kit.new()
		kit.rng.seed = 57 + i
		for k in 7:
			var p := Vector3(kit.rng.randfn(0.0, 0.3), 0.0, kit.rng.randfn(0.0, 0.3))
			_tuft(kit, p, kit.rng.randf_range(0.7, 1.15), Color("72bd30"))
			if i > 0 and k < 4:
				var head := p + Vector3(kit.rng.randf_range(-0.08, 0.08), kit.rng.randf_range(0.12, 0.24), 0.05)
				_bloom(kit, head, 0.075, PETALS[i - 1])
		_protos["patch%d" % i] = kit.commit()
	var reeds := Kit.new()
	reeds.rng.seed = 91
	for k in 3:
		_tuft(reeds, Vector3(k * 0.12 - 0.12, 0.0, (k % 2) * 0.1), 1.7, Color("5a9e2c"))
	_protos["patch_reeds"] = reeds.commit()
	_protos["reeds"] = _protos["patch_reeds"]


## Matas y piedrecitas por la hierba: densas junto a los bordes, ninguna en calles ni plaza.
func _scatter() -> void:
	var grid := _layout.grid
	for r in range(3, grid.rows - 3):
		for c in range(3, grid.cols - 3):
			if grid.get_cell(c, r) != TileGrid.FLOOR:
				continue
			var color := _ground_color(Vector2(c + 0.5, r + 0.5) * TILE)
			if color.r > 0.15 or color.g > 0.5:
				continue
			var rich := 0.13
			for d: Vector2i in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
				var other := _tile_at((Vector2(c, r) + Vector2(d) + Vector2(0.5, 0.5)) * TILE)
				if other in [TileGrid.WALL, TileGrid.WATER, TileGrid.SOLID]:
					rich = 0.4
			if _rng.randf() > rich:
				continue
			var at := _cell(c + _rng.randf(), r + _rng.randf())
			_place("patch%d" % (_rng.randi() % 4), at, _rng.randf() * TAU, _rng.randf_range(0.75, 1.15))
			if _rng.randf() < 0.14:
				_rock(_fixed(at, _rng.randf() * TAU), Vector3(0.3, 0, 0.2), _rng.randf_range(0.05, 0.1))


## Marco del mapa: bosque alto al norte y al oeste; al sur y al este, bajo delante y bosque detrás,
## para que nada tape al héroe.
func _edges() -> void:
	var size := _layout.size * PX
	var inner := 3.0 * TILE
	var sides := [  # [origen, avance, hacia fuera, árboles pegados al borde]
		[Vector2(0, inner), Vector2(1, 0), Vector2(0, -1), true], [Vector2(inner, 0), Vector2(0, 1), Vector2(-1, 0), true],
		[Vector2(0, size.y - inner), Vector2(1, 0), Vector2(0, 1), false], [Vector2(size.x - inner, 0), Vector2(0, 1), Vector2(1, 0), false]]
	for side: Array in sides:
		var origin: Vector2 = side[0]
		var along: Vector2 = side[1]
		var out: Vector2 = side[2]
		var length := size.x if along.x > 0.0 else size.y
		var s := -MARGIN * 0.6
		while s < length + MARGIN * 0.6:  # primera línea: rocas y arbustos
			var p := origin + along * s + out * _rng.randf_range(0.2, 0.8)
			var at := Vector3(p.x, 0.0, p.y)
			if _rng.randf() < 0.45:
				_rock(_fixed(at, _rng.randf() * TAU), Vector3.ZERO, _rng.randf_range(0.28, 0.55))
			else:
				_place("shrub%d" % (_rng.randi() % 2), at, _rng.randf() * TAU, _rng.randf_range(0.9, 1.5))
			if _rng.randf() < 0.8:
				var q := p - out * _rng.randf_range(0.4, 0.9)
				_place("patch%d" % (_rng.randi() % 4), Vector3(q.x, 0.0, q.y), _rng.randf() * TAU)
			s += _rng.randf_range(0.7, 1.1)
		var rows: Array = [1.7, 4.0, 6.6] if side[3] else [4.6, 7.2]
		for depth: float in rows:
			s = -MARGIN
			while s < length + MARGIN:
				var p := origin + along * (s + _rng.randf_range(-0.5, 0.5)) + out * (depth + _rng.randf_range(-0.5, 0.5))
				var kind := "forest2" if _rng.randf() < 0.09 else "forest%d" % (_rng.randi() % 2)
				_place(kind, Vector3(p.x, 0.0, p.y), _rng.randf() * TAU, _rng.randf_range(0.8, 1.15))
				s += 2.3


func _showcase() -> void:
	var pond := SHOWCASE_POND * TILE
	var center := Vector3(pond.x, 0.0, pond.y)
	var kit := _fixed(center)
	kit.ball(Vector3(0, -0.02, 0), Vector3(0.62, 0.2, 0.62), Color("5ca82f"), 0.12, 2, 0, 0.0)
	for i in 9:
		var a := TAU * i / 9.0
		_rock(kit, Vector3(cos(a) * 0.6, 0.0, sin(a) * 0.6), kit.rng.randf_range(0.11, 0.2))
	for i in 10:
		var a := TAU * i / 10.0 + 0.3
		_place("patch%d" % (1 + i % 3), center + Vector3(cos(a) * 0.32, 0.15, sin(a) * 0.32), a, 0.6)
	_place("tree2", center + Vector3(0, 0.12, 0), 0.6, 0.82)
	for i in 34:  # parterre silvestre alrededor
		var a := TAU * i / 34.0 + _rng.randf_range(-0.1, 0.1)
		var spot := pond + Vector2(cos(a), sin(a)) * _rng.randf_range(2.55, 3.25)
		if _tile_at(spot) == TileGrid.FLOOR:
			_place("patch%d" % (_rng.randi() % 4), Vector3(spot.x, 0.0, spot.y), _rng.randf() * TAU, _rng.randf_range(0.9, 1.25))
	for offset: Vector3 in [Vector3(2.7, 0, -1.2), Vector3(-2.3, 0, 1.9)]:  # farolillos de piedra
		var lantern := _fixed(center + offset)
		lantern.cyl(Vector3.ZERO, 0.17, 0.11, 0.5, STONE_LIGHT, 7)
		lantern.box(Vector3(0, 0.62, 0), Vector3(0.24, 0.22, 0.24), GLASS, Basis.IDENTITY, Kit.Kind.WINDOW)
		lantern.cyl(Vector3(0, 0.74, 0), 0.28, 0.0, 0.2, STONE, 7)
		_lamp(center + offset + Vector3(0, 0.8, 0), 3.0)
	var falling := CPUParticles3D.new()
	falling.position = center + Vector3(0, 2.6, 0)
	falling.amount = 22
	falling.lifetime = 5.0
	falling.preprocess = 5.0
	falling.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	falling.emission_sphere_radius = 1.0
	falling.gravity = Vector3(0.06, -0.55, 0.03)
	falling.damping_min = 0.6
	falling.damping_max = 0.9
	falling.angular_velocity_min = -90.0
	falling.angular_velocity_max = 90.0
	falling.particle_flag_rotate_y = true
	var petal := QuadMesh.new()
	petal.size = Vector2(0.11, 0.07)
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.cull_mode = BaseMaterial3D.CULL_DISABLED
	look.albedo_color = Color("e8503c")
	petal.material = look
	falling.mesh = petal
	add_child(falling)
	var dot := SphereMesh.new()
	dot.radius = 0.025
	dot.height = 0.05
	dot.radial_segments = 6
	dot.rings = 3
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(2.4, 2.1, 0.9)
	dot.material = glow
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = dot
	multi.instance_count = 40
	for i in 40:
		var spot := center + Vector3(_rng.randfn(0.0, 1.5), _rng.randf_range(0.25, 1.4), _rng.randfn(0.0, 1.5))
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, spot))
	_fireflies = MultiMeshInstance3D.new()
	_fireflies.multimesh = multi
	_fireflies.visible = false
	add_child(_fireflies)


# ── Edificios ────────────────────────────────────────────────────────────

## Ventana con marco, cruceta y cristal cálido. `turn` 0 mira al frente (+Z); PI/2, al lado (+X).
func _window(kit: Kit, at: Vector3, turn := 0.0, w := 0.46, h := 0.5, flowers := false) -> void:
	var b := Basis(Vector3.UP, turn)
	kit.box(at, Vector3(w + 0.14, h + 0.14, 0.08), WOOD, b)
	(_glass if _glass else kit).box(at + b * Vector3(0, 0, 0.035), Vector3(w, h, 0.04), GLASS, b, Kit.Kind.WINDOW)
	if _dark:
		_dark.box(at + b * Vector3(0, 0, 0.035), Vector3(w, h, 0.04), DARK_GLASS, b)
	kit.box(at + b * Vector3(0, 0, 0.06), Vector3(0.045, h, 0.03), WOOD, b)
	kit.box(at + b * Vector3(0, 0, 0.06), Vector3(w, 0.045, 0.03), WOOD, b)
	if flowers:
		kit.box(at + b * Vector3(0, -h * 0.5 - 0.13, 0.09), Vector3(w + 0.2, 0.12, 0.18), WOOD_LIGHT, b)
		for i in 5:
			var p := at + b * Vector3(-w * 0.5 + i * w / 4.0, -h * 0.5 - 0.04, 0.1)
			kit.ball(p, Vector3.ONE * 0.065, LEAF, 0.2, 0)
			_bloom(kit, p + Vector3(0, 0.06, 0.02), 0.055, PETALS[i % 3])


func _door(kit: Kit, at: Vector3, w := 0.6, h := 1.1) -> void:
	kit.box(at + Vector3(0, h * 0.5, 0), Vector3(w + 0.18, h + 0.1, 0.08), STONE_LIGHT)
	kit.box(at + Vector3(0, h * 0.5, 0.04), Vector3(w, h, 0.05), Color("5a3018"))
	for x in 3:
		kit.box(at + Vector3((x - 1) * w * 0.32, h * 0.5, 0.07), Vector3(0.025, h - 0.08, 0.02), WOOD)
	kit.ball(at + Vector3(w * 0.3, h * 0.45, 0.1), Vector3.ONE * 0.045, GOLD, 0.0, 0, Kit.Kind.METAL)
	kit.box(at + Vector3(0, 0.05, 0.16), Vector3(w + 0.3, 0.1, 0.3), STONE)


## Tejado a dos aguas con hileras de tejas sobre una caja de semiancho `hx` y semifondo `hz`.
func _roof(kit: Kit, c: Vector3, hx: float, hz: float, eave: float, rise: float, color: Color, wall: Color, front: bool) -> void:
	# Se construye con la cumbrera en Z y, si el faldón mira al frente, se gira un cuarto de vuelta.
	var turn := Basis.IDENTITY if front else Basis(Vector3.UP, PI / 2)
	var half := hx if front else hz
	var deep := hz if front else hx
	var run := half + 0.22
	var slope := Vector2(run, rise).length()
	var angle := atan2(rise, run)
	const ROWS := 5
	var columns := maxi(4, int((deep * 2.0 + 0.3) / 0.34))
	for side: float in [1.0, -1.0]:
		var tilt := Basis(Vector3.BACK, -angle * side)
		var normal := tilt * Vector3.UP
		kit.box(c + turn * (Vector3(side * run * 0.5, eave - 0.1 + rise * 0.5, 0)), Vector3(slope, 0.06, deep * 2.0 + 0.24), color.darkened(0.25), turn * tilt)
		for row in ROWS:
			var t := (row + 0.5) / ROWS
			var p := Vector3(side * run * (1.0 - t), eave - 0.1 + rise * t, 0) + normal * (0.06 + 0.004 * row)
			for k in columns:
				var z := -deep - 0.14 + (deep * 2.0 + 0.28) * (k + 0.5) / columns + (0.05 if row % 2 else -0.05)
				var shade := color.lightened(kit.rng.randf() * 0.14) if kit.rng.randf() < 0.6 else color.darkened(kit.rng.randf() * 0.14)
				kit.box(c + turn * (p + Vector3(0, 0, z)), Vector3(slope / ROWS + 0.07, 0.07, (deep * 2.0 + 0.28) / columns - 0.025),
						shade, turn * tilt * Basis(Vector3.BACK, side * 0.1), 0, 0.5)
	kit.box(c + turn * Vector3(0, eave + rise - 0.04, 0), Vector3(0.16, 0.14, deep * 2.0 + 0.36), WOOD, turn)
	for end: float in [deep, -deep]:  # hastiales
		var a := c + turn * Vector3(-half, eave - 0.02, end)
		var b := c + turn * Vector3(half, eave - 0.02, end)
		var top := c + turn * Vector3(0, eave + rise - 0.14, end)
		var n := turn * Vector3(0, 0, signf(end))
		kit.tri(a, b, top, n, n, n, wall)
		for side: float in [1.0, -1.0]:
			var from := Vector3(side * run, eave - 0.14, end + signf(end) * 0.07)
			var to := Vector3(0, eave + rise - 0.1, end + signf(end) * 0.07)
			kit.box(c + turn * ((from + to) * 0.5), Vector3(from.distance_to(to), 0.09, 0.07), WOOD,
					turn * Basis(Vector3.BACK, atan2((to - from).y * -side, (to - from).x * -side)))


func _building(spec: Dictionary) -> void:
	var shop := String(spec["id"])
	var lamps := _lamps.size()
	if TownMind.data()["workshops"].has(shop):
		_glass = Kit.new()
		_dark = Kit.new()
	_raise(spec)
	if _glass:
		var open := _instance(_glass.commit(), false)
		var shut := _instance(_dark.commit(), false)
		shut.visible = false
		_live[shop] = [open, shut, _lamps.slice(lamps)]
		_glass = null
		_dark = null


func _raise(spec: Dictionary) -> void:
	var id: String = spec["id"]
	var foot := _at(spec["foot"])
	var style: Array = STYLES.get(id, STYLES["house"])
	var wall: Color = style[0]
	var roof: Color = style[1]
	var h: float = style[2]
	# Los talleres retiran la fachada para dejar sitio a sus enseres dentro de su propia colisión.
	var porch := 0.6 if id in WORKSHOPS else 0.22
	var hx := 1.1
	var hz := (2.3 - porch) * 0.5
	var c := Vector3(foot.x, 0.0, foot.z - porch - hz)
	var front := foot.z - porch
	var kit := Kit.new()
	kit.rng.seed = id.hash()
	kit.box(c + Vector3(0, 0.14, 0), Vector3(hx * 2 + 0.14, 0.28, hz * 2 + 0.14), STONE)
	for i in 14:  # sillares sueltos en el zócalo
		var x := -hx + i * hx * 2.0 / 13.0
		kit.box(Vector3(c.x + x, 0.13 + (i % 2) * 0.05, front + 0.06), Vector3(0.17, 0.13, 0.06), STONE.lerp(STONE_LIGHT, kit.rng.randf()))
	kit.box(c + Vector3(0, h * 0.5 + 0.2, 0), Vector3(hx * 2, h, hz * 2), wall, Basis.IDENTITY, 0, 0.12)
	var timber := WOOD if id not in ["church", "bank", "guard", "guild", "blacksmith"] else STONE_DARK
	for corner: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1)]:
		kit.box(c + Vector3(corner.x * hx, h * 0.5 + 0.2, corner.y * hz), Vector3(0.16, h, 0.16), timber)
	for y: float in [0.34, h + 0.14]:
		kit.box(c + Vector3(0, y, hz), Vector3(hx * 2 + 0.1, 0.11, 0.1), timber)
		kit.box(c + Vector3(hx, y, 0), Vector3(0.1, 0.11, hz * 2 + 0.1), timber)
	var door := Vector3(foot.x + (0.28 if id in WORKSHOPS else 0.0), 0.0, front + 0.02)
	_door(kit, door)
	var windows_y := 1.05
	if id in WORKSHOPS:
		_window(kit, Vector3(foot.x - 0.62, windows_y, front + 0.02), 0.0, 0.4, 0.46, id in ["tailor", "tavern", "merchant"])
	else:
		for x: float in [-0.7, 0.7]:
			_window(kit, Vector3(foot.x + x, windows_y, front + 0.02), 0.0, 0.36, 0.5, id in ["house", "cottage_a", "town_house", "bakery"])
	for z: float in [-0.42, 0.42]:
		_window(kit, c + Vector3(hx + 0.02, windows_y, z), PI / 2, 0.34, 0.46)
	if h > 2.0:
		for x: float in [-0.55, 0.55]:
			_window(kit, Vector3(foot.x + x, h - 0.28, front + 0.02), 0.0, 0.34, 0.36)
	var eave := h + 0.2
	var top := eave + 1.05
	match String(style[3]):
		"torre":
			top = eave + 1.9
			kit.box(c + Vector3(0, eave + 0.04, 0), Vector3(hx * 2 + 0.3, 0.14, hz * 2 + 0.3), WOOD)
			var cone := minf(hx, hz) * 1.45
			for step in 5:  # cono escalonado y algo torcido
				var t := step / 5.0
				kit.cyl(c + Vector3(t * t * 0.3, eave + 0.08 + t * 1.7, 0), cone * (1.0 - t * 0.86), cone * (1.0 - (t + 0.2) * 0.86) * 0.9, 0.38,
						roof.lightened(t * 0.2), 12)
		"frente":
			_roof(kit, c, hx, hz, eave, 1.0, roof, wall, true)
			_window(kit, Vector3(c.x, eave + 0.32, front + 0.04), 0.0, 0.24, 0.24)
		_:
			_roof(kit, c, hx, hz, eave, 0.9, roof, wall, false)
	match id:
		"blacksmith": _smithy(kit, foot, c, front, eave, door)
		"tailor": _sewing(kit, foot, front, door, wall)
		"carpenter": _woodshop(kit, foot, c, front, h)
		"alchemist": _alchemy(kit, foot, c, front, h)
		"tavern": _inn(kit, foot, c, front, eave)
		"guild": _guild(kit, foot, c, front, h, eave)
		"merchant": _market(kit, foot, front)
		"bank": _bank(kit, foot, front, h, eave)
		_: _home(kit, id, foot, c, front, hx, hz, h, eave)
	if id in WORKSHOPS:
		_emblem(kit, id, Vector3(c.x - 0.1, top + 0.2, front - 0.15), top - eave)
	_instance(kit.commit())
	var label := Label3D.new()
	label.text = String(spec["label"])
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = 44
	label.outline_size = 14
	label.pixel_size = 0.004
	label.position = Vector3(foot.x, top + (1.75 if id in WORKSHOPS else 0.3), front)
	label.visibility_range_end = 40.0
	add_child(label)


## Emblema grande sobre el tejado, de cara a la cámara: cada taller se reconoce de un vistazo.
func _emblem(kit: Kit, id: String, at: Vector3, drop: float) -> void:
	var base := kit.xf
	kit.cyl(at + Vector3(0, -drop, 0), 0.05, 0.05, drop + 0.1, WOOD, 7)
	kit.xf = Transform3D(Basis(Vector3.UP, PI / 4).scaled(Vector3.ONE * 1.3), at + Vector3(0, 0.45, 0))
	var steel := Color("c5cfe0")
	var flat := Basis(Vector3.RIGHT, PI / 2)
	if id not in ["blacksmith", "alchemist", "tavern"]:  # medallón de fondo
		kit.cyl(Vector3(0, 0, -0.08), 0.44, 0.44, 0.08, WOOD, 20, 0, flat)
		var field: Color = {"tailor": Color("f0d3d0"), "carpenter": Color("e0b67c"), "guild": Color("2e4f93"),
				"merchant": Color("2f8a82"), "bank": Color("2f6b4a")}[id]
		kit.cyl(Vector3(0, 0, -0.01), 0.36, 0.36, 0.04, field, 20, 0, flat)
	match id:
		"blacksmith":  # yunque y martillo
			kit.box(Vector3(0, -0.28, 0), Vector3(0.34, 0.14, 0.26), IRON, Basis.IDENTITY, Kit.Kind.METAL)
			kit.box(Vector3(0, -0.13, 0), Vector3(0.2, 0.18, 0.18), IRON, Basis.IDENTITY, Kit.Kind.METAL)
			kit.box(Vector3(0.04, 0.02, 0), Vector3(0.62, 0.18, 0.28), Color("7b8298"), Basis.IDENTITY, Kit.Kind.METAL)
			kit.cyl(Vector3(-0.27, 0.02, 0), 0.1, 0.0, 0.3, Color("7b8298"), 8, Kit.Kind.METAL, Basis(Vector3.BACK, PI / 2))
			kit.box(Vector3(0.05, 0.33, 0), Vector3(0.09, 0.46, 0.09), WOOD_LIGHT, Basis(Vector3.BACK, -0.75))
			kit.box(Vector3(0.21, 0.5, 0), Vector3(0.38, 0.2, 0.17), Color("c5cfe0"), Basis(Vector3.BACK, -0.75), Kit.Kind.METAL)
		"tailor":  # carrete y aguja
			kit.cyl(Vector3(0, -0.2, 0.14), 0.17, 0.17, 0.4, Color("c22b26"), 14)
			for y: float in [-0.27, 0.19]:
				kit.cyl(Vector3(0, y, 0.14), 0.25, 0.25, 0.08, WOOD_LIGHT, 16)
			kit.cyl(Vector3(-0.3, -0.38, 0.22), 0.032, 0.006, 0.82, steel, 7, Kit.Kind.METAL, Basis(Vector3.BACK, -0.75))
		"carpenter":  # hacha
			var tilt := Basis(Vector3.BACK, -0.6)
			kit.box(tilt * Vector3(0, -0.06, 0.1), Vector3(0.1, 0.8, 0.07), WOOD, tilt)
			kit.box(tilt * Vector3(0.15, 0.22, 0.11), Vector3(0.24, 0.2, 0.08), steel, tilt, Kit.Kind.METAL)
			kit.box(tilt * Vector3(0.29, 0.22, 0.11), Vector3(0.08, 0.38, 0.06), Color("eef4ff"), tilt, Kit.Kind.METAL)
			kit.box(tilt * Vector3(-0.09, 0.22, 0.11), Vector3(0.1, 0.14, 0.09), IRON, tilt, Kit.Kind.METAL)
		"alchemist":  # matraz gigante
			_flask(kit, Vector3(0, -0.36, 0), 0.34, Color("7ef05a"))
			for i in 3:
				kit.ball(Vector3(0.2 + i * 0.1, 0.62 + i * 0.17, 0), Vector3.ONE * (0.09 - i * 0.022), Color("a8ff8a"), 0.0, 1, Kit.Kind.GLOW)
		"tavern":  # jarra de cerveza
			kit.cyl(Vector3(0, -0.32, 0), 0.26, 0.26, 0.56, GOLD, 14, Kit.Kind.METAL)
			for y: float in [-0.24, 0.1]:
				kit.cyl(Vector3(0, y, 0), 0.275, 0.275, 0.07, WOOD, 14)
			for blob: Vector3 in [Vector3(-0.13, 0.28, 0.05), Vector3(0.12, 0.29, 0.02), Vector3(0, 0.36, -0.03), Vector3(0.02, 0.27, 0.17), Vector3(-0.2, 0.12, 0.2)]:
				kit.ball(blob, Vector3.ONE * 0.14, Color("fdf6e0"), 0.1, 1)
			for offset: Array in [[Vector3(0.38, 0.1, 0), 0.0], [Vector3(0.38, -0.2, 0), 0.0], [Vector3(0.45, -0.05, 0), PI / 2]]:
				kit.box(offset[0], Vector3(0.22, 0.08, 0.1), GOLD, Basis(Vector3.BACK, offset[1]), Kit.Kind.METAL)
		"guild":  # espadas cruzadas
			for side: float in [1.0, -1.0]:
				var b := Basis(Vector3.BACK, side * 0.75)
				kit.box(b * Vector3(0, 0.12, 0.08), Vector3(0.1, 0.72, 0.04), steel, b, Kit.Kind.METAL)
				kit.box(b * Vector3(0, -0.24, 0.1), Vector3(0.3, 0.09, 0.06), GOLD, b, Kit.Kind.METAL)
				kit.box(b * Vector3(0, -0.36, 0.09), Vector3(0.07, 0.18, 0.05), WOOD_LIGHT, b)
		"merchant":  # balanza
			kit.box(Vector3(0, -0.02, 0.08), Vector3(0.06, 0.46, 0.05), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
			kit.box(Vector3(0, 0.2, 0.08), Vector3(0.58, 0.06, 0.05), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
			for x: float in [-0.24, 0.24]:
				kit.box(Vector3(x, 0.08, 0.08), Vector3(0.025, 0.24, 0.025), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
				kit.ball(Vector3(x, -0.04, 0.09), Vector3(0.14, 0.08, 0.08), GOLD, 0.0, 1, Kit.Kind.METAL, -0.01)
			kit.box(Vector3(0, -0.26, 0.08), Vector3(0.28, 0.07, 0.08), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
		"bank":  # moneda
			kit.cyl(Vector3(0, 0, 0.03), 0.27, 0.27, 0.08, GOLD, 20, Kit.Kind.METAL, flat)
			var ink := Color("9a6a10")
			kit.box(Vector3(0, 0, 0.12), Vector3(0.06, 0.38, 0.02), ink)
			for y: float in [-0.1, 0.0, 0.1]:
				kit.box(Vector3(0.0, y, 0.12), Vector3(0.2, 0.05, 0.02), ink)
	kit.xf = base


func _chimney(kit: Kit, at: Vector3, h: float, color := STONE) -> void:
	kit.box(at + Vector3(0, h * 0.5, 0), Vector3(0.36, h, 0.36), color)
	kit.box(at + Vector3(0, h + 0.05, 0), Vector3(0.46, 0.12, 0.46), STONE_DARK)
	for i in 3:
		(_glass if _glass else kit).ball(at + Vector3(i * 0.08, h + 0.32 + i * 0.26, -i * 0.05), Vector3.ONE * (0.14 + i * 0.05), Color("d6d3da"), 0.15, 1, Kit.Kind.PLANT)


func _barrel(kit: Kit, at: Vector3, size := 1.0) -> void:
	kit.cyl(at, 0.19 * size, 0.24 * size, 0.28 * size, WOOD_LIGHT, 10)
	kit.cyl(at + Vector3(0, 0.28 * size, 0), 0.24 * size, 0.19 * size, 0.28 * size, WOOD_LIGHT, 10)
	for y: float in [0.1, 0.46]:
		kit.cyl(at + Vector3(0, y * size, 0), 0.235 * size, 0.235 * size, 0.05 * size, IRON, 10, Kit.Kind.METAL)


func _crate(kit: Kit, at: Vector3, size := 0.44, turn := 0.0) -> void:
	var b := Basis(Vector3.UP, turn)
	kit.box(at + Vector3(0, size * 0.5, 0), Vector3.ONE * size * 0.92, WOOD_LIGHT, b)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			kit.box(at + b * Vector3(x * size, size * 0.5, z * size), Vector3(0.07, size, 0.07), WOOD, b)
	for y: float in [0.02, 1.0]:
		kit.box(at + Vector3(0, y * size, 0) + b * Vector3(0, 0, size * 0.48), Vector3(size, 0.07, 0.07), WOOD, b)
		kit.box(at + Vector3(0, y * size, 0) + b * Vector3(size * 0.48, 0, 0), Vector3(0.07, 0.07, size), WOOD, b)


## Cartel colgado de un brazo sobre la puerta; devuelve el centro de la tabla para el emblema.
func _sign(kit: Kit, at: Vector3, board: Color) -> Vector3:
	kit.box(at + Vector3(0, 0.3, 0.14), Vector3(0.05, 0.05, 0.4), IRON)
	var center := at + Vector3(0, -0.02, 0.3)
	for x: float in [-0.18, 0.18]:
		kit.box(center + Vector3(x, 0.27, 0), Vector3(0.02, 0.1, 0.02), IRON)
	kit.box(center, Vector3(0.62, 0.48, 0.06), WOOD)
	kit.box(center + Vector3(0, 0, 0.025), Vector3(0.52, 0.38, 0.04), board)
	return center + Vector3(0, 0, 0.07)


## Toldo de rayas inclinado.
func _awning(kit: Kit, at: Vector3, width: float, depth: float, a: Color, b: Color) -> void:
	var tilt := Basis(Vector3.RIGHT, 0.34)
	var stripes := maxi(3, int(width / 0.24))
	for i in stripes:
		var x := -width * 0.5 + (i + 0.5) * width / stripes
		var color := a if i % 2 == 0 else b
		kit.box(at + Vector3(x, 0, 0) + tilt * Vector3(0, 0, depth * 0.5), Vector3(width / stripes, 0.05, depth), color, tilt)
		var edge := at + Vector3(x, 0, 0) + tilt * Vector3(0, -0.02, depth)
		kit.leaf([edge + Vector3(-width / stripes * 0.5, 0, 0), edge + Vector3(width / stripes * 0.5, 0, 0), edge + Vector3(0, -0.16, 0.02)],
				Vector3(0, 0.3, 1), color, Kit.Kind.PLAIN)


func _smithy(kit: Kit, foot: Vector3, c: Vector3, front: float, eave: float, door: Vector3) -> void:
	_chimney(kit, c + Vector3(-0.75, eave, -0.2), 1.45, Color("7a5a50"))
	# Fragua abierta en la fachada.
	var forge := Vector3(foot.x - 0.64, 0.0, front + 0.14)
	kit.box(forge + Vector3(0, 0.3, 0), Vector3(0.74, 0.6, 0.34), Color("8a5a48"))
	kit.box(forge + Vector3(0, 0.66, 0.02), Vector3(0.62, 0.14, 0.3), Color("2a1a16"))
	for i in 9:
		_glass.ball(forge + Vector3(-0.22 + i * 0.055, 0.74 + (i % 3) * 0.03, 0.05), Vector3.ONE * 0.075, FLAME if i % 3 else Color("ffd35a"), 0.3, 0, Kit.Kind.GLOW)
	kit.box(forge + Vector3(0, 1.62, -0.02), Vector3(0.82, 0.16, 0.42), STONE_DARK)
	_lamp(forge + Vector3(0, 1.0, 0.45), 3.4)
	# Yunque sobre su tocón.
	var anvil := Vector3(foot.x + 0.9, 0.0, foot.z - 0.24)
	kit.cyl(anvil, 0.2, 0.17, 0.3, WOOD, 9)
	kit.box(anvil + Vector3(0, 0.36, 0), Vector3(0.18, 0.12, 0.2), IRON, Basis.IDENTITY, Kit.Kind.METAL)
	kit.box(anvil + Vector3(0, 0.49, 0), Vector3(0.46, 0.14, 0.24), Color("6d7386"), Basis.IDENTITY, Kit.Kind.METAL)
	kit.cyl(anvil + Vector3(-0.22, 0.49, 0), 0.08, 0.0, 0.2, Color("6d7386"), 8, Kit.Kind.METAL, Basis(Vector3.BACK, PI / 2))
	# Cartel: martillo. Armas colgadas junto a la puerta.
	var sign_at := _sign(kit, Vector3(door.x, 1.75, front), Color("c9b48a"))
	kit.box(sign_at + Vector3(0, -0.04, 0), Vector3(0.06, 0.3, 0.04), WOOD, Basis(Vector3.BACK, 0.7))
	kit.box(sign_at + Vector3(-0.08, 0.07, 0.01), Vector3(0.24, 0.12, 0.06), IRON, Basis(Vector3.BACK, 0.7), Kit.Kind.METAL)
	for i in 3:
		var x := foot.x + 0.78 + i * 0.13
		kit.box(Vector3(x, 1.02, front + 0.07), Vector3(0.055, 0.66, 0.035), Color("c5cfe0"), Basis.IDENTITY, Kit.Kind.METAL)
		kit.box(Vector3(x, 0.68, front + 0.07), Vector3(0.16, 0.05, 0.05), GOLD, Basis.IDENTITY, Kit.Kind.METAL)


func _sewing(kit: Kit, foot: Vector3, front: float, door: Vector3, wall: Color) -> void:
	_awning(kit, Vector3(foot.x - 0.5, 1.62, front), 1.3, 0.55, Color("8a4a9e"), Color("f4f1e6"))
	# Rollos de tela apilados en un caballete.
	var colors: Array[Color] = [Color("c22b26"), Color("2e4378"), Color("e8b136"), Color("3c8a37"), Color("b35951")]
	for i in 5:
		var row := 0 if i < 3 else 1
		var at := Vector3(foot.x - 0.98 + (i % 3) * 0.24 + row * 0.12, 0.16 + row * 0.22, foot.z - 0.46)
		kit.cyl(at, 0.11, 0.11, 0.56, colors[i], 9, 0, Basis(Vector3.RIGHT, PI / 2))
	# Maniquí de sastre con vestido.
	var bust := Vector3(foot.x + 0.92, 0.0, foot.z - 0.22)
	kit.cyl(bust, 0.14, 0.04, 0.06, WOOD, 8)
	kit.cyl(bust, 0.025, 0.025, 0.55, WOOD, 6)
	kit.cyl(bust + Vector3(0, 0.36, 0), 0.27, 0.11, 0.44, Color("c8457a"), 12)
	kit.ball(bust + Vector3(0, 0.92, 0), Vector3(0.15, 0.18, 0.12), Color("d9658f"))
	kit.cyl(bust + Vector3(0, 1.08, 0), 0.04, 0.04, 0.1, WOOD, 6)
	# Cartel: carrete de hilo.
	var sign_at := _sign(kit, Vector3(door.x, 1.75, front), wall)
	kit.cyl(sign_at + Vector3(0, -0.09, 0.02), 0.075, 0.075, 0.18, Color("c22b26"), 9)
	for y: float in [-0.12, 0.09]:
		kit.cyl(sign_at + Vector3(0, y, 0.02), 0.13, 0.13, 0.035, WOOD_LIGHT, 10)


func _woodshop(kit: Kit, foot: Vector3, c: Vector3, front: float, h: float) -> void:
	for i in 9:  # tablones de la fachada
		kit.box(Vector3(foot.x - 0.96 + i * 0.24, h * 0.5 + 0.24, front + 0.012), Vector3(0.21, h - 0.14, 0.025), Color("b9834a").darkened((i % 3) * 0.09))
	_door(kit, Vector3(foot.x + 0.28, 0.0, front + 0.05))
	_window(kit, Vector3(foot.x - 0.62, 1.05, front + 0.05), 0.0, 0.4, 0.4)
	# Pila de troncos.
	for i in 6:
		var row := 0 if i < 3 else (1 if i < 5 else 2)
		var x: float = foot.x - 0.98 + [0.0, 0.27, 0.54, 0.135, 0.405, 0.27][i]
		var at := Vector3(x, 0.13 + row * 0.22, foot.z - 0.52)
		kit.cyl(at, 0.13, 0.13, 0.5, WOOD, 9, 0, Basis(Vector3.RIGHT, PI / 2))
		kit.cyl(at + Vector3(0, 0, 0.5), 0.1, 0.1, 0.015, Color("d8a86a"), 9, 0, Basis(Vector3.RIGHT, PI / 2))
	# Caballete con tablón y sierra.
	var horse := Vector3(foot.x + 0.84, 0.0, foot.z - 0.22)
	for x: float in [-0.22, 0.22]:
		for z: float in [-0.1, 0.1]:
			kit.box(horse + Vector3(x, 0.22, z), Vector3(0.06, 0.46, 0.06), WOOD, Basis(Vector3.RIGHT, -z * 1.8))
	kit.box(horse + Vector3(0, 0.47, 0), Vector3(0.66, 0.07, 0.14), WOOD_LIGHT)
	kit.box(horse + Vector3(0.02, 0.6, 0), Vector3(0.36, 0.16, 0.015), Color("c5cfe0"), Basis(Vector3.BACK, 0.2), Kit.Kind.METAL)
	kit.box(horse + Vector3(-0.2, 0.63, 0), Vector3(0.11, 0.12, 0.04), Color("c22b26"), Basis(Vector3.BACK, 0.2))
	# Rueda de carro en el costado.
	var hub := c + Vector3(1.19, 0.62, 0.0)
	for i in 14:
		var a := TAU * i / 14.0
		kit.box(hub + Vector3(0, sin(a) * 0.46, cos(a) * 0.46), Vector3(0.09, 0.09, 0.23), WOOD, Basis(Vector3.RIGHT, a + PI / 2))
	for i in 4:
		kit.box(hub, Vector3(0.05, 0.86, 0.06), WOOD_LIGHT, Basis(Vector3.RIGHT, PI * i / 4.0))
	for i in 12:  # virutas y tablas sueltas
		kit.box(Vector3(foot.x + kit.rng.randf_range(-0.9, 0.9), 0.02, foot.z - kit.rng.randf_range(0.0, 0.5)), Vector3(0.09, 0.02, 0.05), Color("e0b67c"),
				Basis(Vector3.UP, kit.rng.randf() * TAU))


func _flask(kit: Kit, at: Vector3, size: float, liquid: Color) -> void:
	kit.ball(at + Vector3(0, size, 0), Vector3.ONE * size, liquid, 0.0, 1, Kit.Kind.GLOW)
	kit.cyl(at + Vector3(0, size * 1.7, 0), size * 0.38, size * 0.3, size * 0.9, Color("cfe8e4"), 8)
	kit.cyl(at + Vector3(0, size * 2.55, 0), size * 0.42, size * 0.42, size * 0.3, WOOD, 8)


func _alchemy(kit: Kit, foot: Vector3, c: Vector3, front: float, h: float) -> void:
	_chimney(kit, c + Vector3(-0.8, h, -0.35), 1.1, Color("6a8a72"))
	for i in 4:  # frascos en una repisa bajo la ventana
		kit.box(Vector3(foot.x - 0.62, 0.62, front + 0.1), Vector3(0.62, 0.05, 0.18), WOOD)
		_flask(kit, Vector3(foot.x - 0.85 + i * 0.16, 0.64, front + 0.12), 0.06 + (i % 2) * 0.015, [Color("7ef05a"), Color("55c8ff"), Color("ff6ac2"), Color("ffd35a")][i])
	# Caldero burbujeante.
	var pot := Vector3(foot.x + 0.88, 0.0, foot.z - 0.26)
	for i in 3:
		kit.box(pot + Vector3(cos(TAU * i / 3.0) * 0.2, 0.06, sin(TAU * i / 3.0) * 0.2), Vector3(0.07, 0.14, 0.07), IRON)
	kit.ball(pot + Vector3(0, 0.32, 0), Vector3(0.29, 0.25, 0.29), Color("2c2e3a"), 0.0, 2, Kit.Kind.METAL)
	kit.cyl(pot + Vector3(0, 0.5, 0), 0.23, 0.26, 0.07, IRON, 12, Kit.Kind.METAL)
	_glass.cyl(pot + Vector3(0, 0.53, 0), 0.21, 0.21, 0.04, Color("6de84a"), 12, Kit.Kind.GLOW)
	for i in 6:
		_glass.ball(pot + Vector3(kit.rng.randf_range(-0.13, 0.13), 0.62 + i * 0.09, kit.rng.randf_range(-0.1, 0.1)), Vector3.ONE * (0.045 - i * 0.004), Color("a8ff8a"), 0.0, 1, Kit.Kind.GLOW)
	_lamp(pot + Vector3(0, 0.9, 0.2), 2.4)
	for i in 5:  # manojos de hierbas colgando
		var at := Vector3(foot.x - 0.95 + i * 0.2, 1.58, front + 0.1)
		kit.cyl(at + Vector3(0, -0.2, 0), 0.07, 0.015, 0.2, Color("6a9a3a") if i % 2 else Color("9a7ab0"), 6, Kit.Kind.PLANT)
	var sign_at := _sign(kit, Vector3(foot.x + 0.28, 1.78, front), Color("2f4a40"))
	_flask(kit, sign_at + Vector3(0, -0.16, 0.02), 0.1, Color("7ef05a"))


func _inn(kit: Kit, foot: Vector3, c: Vector3, front: float, eave: float) -> void:
	_chimney(kit, c + Vector3(0.72, eave + 0.1, -0.3), 1.0, Color("8a5a48"))
	kit.box(Vector3(foot.x, 1.5, front + 0.07), Vector3(2.34, 0.14, 0.16), WOOD)  # forjado de la planta alta
	for x: float in [-0.72, 0.0, 0.72]:
		kit.box(Vector3(foot.x + x, 1.98, front + 0.035), Vector3(0.08, 0.88, 0.04), WOOD, Basis(Vector3.BACK, x * 0.55))
	_barrel(kit, Vector3(foot.x - 0.96, 0.0, foot.z - 0.38))
	_barrel(kit, Vector3(foot.x - 0.56, 0.0, foot.z - 0.46), 0.9)
	_barrel(kit, Vector3(foot.x - 0.78, 0.55, foot.z - 0.42), 0.85)
	# Mesa con jarras y un banco.
	var table := Vector3(foot.x + 0.86, 0.0, foot.z - 0.24)
	kit.cyl(table, 0.04, 0.04, 0.44, WOOD, 7)
	kit.cyl(table + Vector3(0, 0.44, 0), 0.3, 0.3, 0.06, WOOD_LIGHT, 12)
	for offset: Vector3 in [Vector3(-0.1, 0.5, 0.05), Vector3(0.12, 0.5, -0.06)]:
		kit.cyl(table + offset, 0.055, 0.055, 0.12, Color("d8a84a"), 8)
		kit.ball(table + offset + Vector3(0, 0.14, 0), Vector3(0.062, 0.035, 0.062), Color("fbf3dc"), 0.2, 1)
	# Cartel: jarra con espuma.
	var sign_at := _sign(kit, Vector3(foot.x + 0.28, 1.72, front), Color("7a2c24"))
	kit.cyl(sign_at + Vector3(-0.02, -0.14, 0.02), 0.1, 0.1, 0.22, GOLD, 9, Kit.Kind.METAL)
	kit.ball(sign_at + Vector3(-0.02, 0.1, 0.02), Vector3(0.13, 0.07, 0.1), Color("fbf3dc"), 0.2, 1)
	kit.box(sign_at + Vector3(0.12, -0.03, 0.02), Vector3(0.05, 0.14, 0.04), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
	for x: float in [-0.16, 0.74]:  # farolillos
		kit.box(Vector3(foot.x + x, 1.3, front + 0.12), Vector3(0.14, 0.18, 0.14), GLASS, Basis.IDENTITY, Kit.Kind.WINDOW)
		kit.cyl(Vector3(foot.x + x, 1.39, front + 0.12), 0.12, 0.0, 0.1, IRON, 6)
	_lamp(Vector3(foot.x + 0.3, 1.3, front + 0.7), 3.4)


func _guild(kit: Kit, foot: Vector3, c: Vector3, front: float, h: float, eave: float) -> void:
	for x: float in [-1.14, 1.14]:  # dos torreones
		var base := Vector3(foot.x + x, 0.0, front - 0.02)
		kit.cyl(base, 0.26, 0.23, h + 0.5, STONE_LIGHT, 10)
		kit.cyl(base + Vector3(0, h + 0.5, 0), 0.34, 0.34, 0.14, STONE, 10)
		kit.cyl(base + Vector3(0, h + 0.64, 0), 0.34, 0.0, 0.75, Color("2e4f93"), 10)
		kit.ball(base + Vector3(0, h + 1.42, 0), Vector3.ONE * 0.07, GOLD, 0.0, 1, Kit.Kind.METAL)
	for x: float in [-0.72, 0.98]:  # estandartes largos
		kit.box(Vector3(foot.x + x, 2.06, front + 0.1), Vector3(0.5, 0.05, 0.05), WOOD)
		kit.box(Vector3(foot.x + x, 1.6, front + 0.09), Vector3(0.36, 0.9, 0.03), Color("c22b26"))
		kit.leaf([Vector3(foot.x + x - 0.18, 1.15, front + 0.1), Vector3(foot.x + x + 0.18, 1.15, front + 0.1), Vector3(foot.x + x, 0.95, front + 0.1)],
				Vector3(0, 0, 1), Color("c22b26"), Kit.Kind.PLAIN)
		kit.ball(Vector3(foot.x + x, 1.62, front + 0.13), Vector3(0.09, 0.09, 0.02), GOLD, 0.0, 1, Kit.Kind.METAL)
	# Escudo con dos espadas cruzadas sobre la puerta.
	var crest := Vector3(foot.x + 0.28, 1.6, front + 0.12)
	for side: float in [1.0, -1.0]:
		var b := Basis(Vector3.BACK, side * 0.75)
		kit.box(crest + b * Vector3(0, 0.1, 0), Vector3(0.07, 0.82, 0.04), Color("c5cfe0"), b, Kit.Kind.METAL)
		kit.box(crest + b * Vector3(0, -0.3, 0.01), Vector3(0.22, 0.06, 0.05), GOLD, b, Kit.Kind.METAL)
	kit.ball(crest + Vector3(0, 0, 0.04), Vector3(0.24, 0.28, 0.07), Color("2e4f93"), 0.0, 2)
	kit.ball(crest + Vector3(0, 0, 0.11), Vector3(0.09, 0.09, 0.03), GOLD, 0.0, 1, Kit.Kind.METAL)
	# Tablón de encargos.
	var board := Vector3(foot.x - 0.72, 0.0, foot.z - 0.2)
	for x: float in [-0.34, 0.34]:
		kit.box(board + Vector3(x, 0.45, 0), Vector3(0.07, 0.9, 0.07), WOOD)
	kit.box(board + Vector3(0, 0.66, 0), Vector3(0.74, 0.5, 0.05), WOOD_LIGHT)
	for i in 5:
		kit.box(board + Vector3(-0.22 + (i % 3) * 0.22, 0.76 - (i / 3) * 0.2, 0.035), Vector3(0.15, 0.17, 0.01), Color("f4ead0"), Basis(Vector3.BACK, kit.rng.randf_range(-0.15, 0.15)))
	for i in 5:  # armero
		kit.cyl(Vector3(foot.x + 0.72 + i * 0.1, 0.0, foot.z - 0.3), 0.018, 0.018, 1.05, WOOD_LIGHT, 6)
		kit.cyl(Vector3(foot.x + 0.72 + i * 0.1, 1.05, foot.z - 0.3), 0.045, 0.0, 0.17, Color("c5cfe0"), 6, Kit.Kind.METAL)
	kit.box(Vector3(foot.x + 0.92, 0.55, foot.z - 0.3), Vector3(0.56, 0.06, 0.08), WOOD)


func _market(kit: Kit, foot: Vector3, front: float) -> void:
	_awning(kit, Vector3(foot.x - 0.02, 1.62, front), 2.34, 0.62, Color("c22b26"), Color("f4f1e6"))
	for x: float in [-1.13, 1.1]:
		kit.cyl(Vector3(foot.x + x, 0.0, foot.z - 0.05), 0.04, 0.04, 1.42, WOOD, 7)
	# Mostrador con género.
	var counter := Vector3(foot.x - 0.7, 0.0, foot.z - 0.24)
	kit.box(counter + Vector3(0, 0.26, 0), Vector3(0.8, 0.52, 0.36), WOOD_LIGHT)
	for i in 12:
		kit.ball(counter + Vector3(-0.3 + (i % 4) * 0.2, 0.58, -0.1 + (i / 4) * 0.1), Vector3.ONE * 0.075,
				[Color("e83f3a"), Color("f7a21c"), Color("7eae26")][i / 4], 0.1, 1)
	_crate(kit, Vector3(foot.x + 0.86, 0.0, foot.z - 0.3), 0.4, 0.3)
	_crate(kit, Vector3(foot.x + 0.92, 0.4, foot.z - 0.34), 0.3, -0.2)
	for offset: Vector3 in [Vector3(1.02, 0.17, 0.0), Vector3(0.64, 0.14, -0.04)]:  # sacos
		var at := Vector3(foot.x, 0.0, foot.z - 0.1) + offset
		kit.ball(at, Vector3(0.18, 0.2, 0.16), Color("cbb078"), 0.1, 1, 0, -0.14)
		kit.cyl(at + Vector3(0, 0.17, 0), 0.07, 0.1, 0.1, Color("b89a60"), 8)
	var sign_at := _sign(kit, Vector3(foot.x + 0.28, 2.1, front), Color("2f8a82"))
	kit.box(sign_at + Vector3(0, -0.02, 0.01), Vector3(0.03, 0.26, 0.02), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
	kit.box(sign_at + Vector3(0, 0.1, 0.01), Vector3(0.34, 0.025, 0.02), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
	for x: float in [-0.15, 0.15]:
		kit.ball(sign_at + Vector3(x, -0.04, 0.01), Vector3(0.09, 0.035, 0.05), GOLD, 0.0, 1, Kit.Kind.METAL, -0.01)


func _bank(kit: Kit, foot: Vector3, front: float, h: float, eave: float) -> void:
	for x: float in [-1.0, -0.38, 0.94]:  # columnas
		var base := Vector3(foot.x + x, 0.0, foot.z - 0.3)
		kit.box(base + Vector3(0, 0.08, 0), Vector3(0.34, 0.16, 0.34), STONE_LIGHT)
		kit.cyl(base + Vector3(0, 0.16, 0), 0.11, 0.095, h - 0.34, Color("f2efe6"), 12)
		kit.box(base + Vector3(0, h - 0.12, 0), Vector3(0.32, 0.12, 0.32), STONE_LIGHT)
	kit.box(Vector3(foot.x, h + 0.02, front + 0.24), Vector3(2.4, 0.2, 0.62), STONE_LIGHT)
	var n := Vector3(0, 0, 1)
	var z := foot.z - 0.12
	kit.tri(Vector3(foot.x - 1.2, h + 0.12, z), Vector3(foot.x + 1.2, h + 0.12, z), Vector3(foot.x, h + 0.72, z), n, n, n, Color("e4e2dc"))
	for side: float in [1.0, -1.0]:
		var from := Vector3(foot.x + side * 1.26, h + 0.14, z + 0.02)
		var to := Vector3(foot.x, h + 0.78, z + 0.02)
		kit.box((from + to) * 0.5, Vector3(from.distance_to(to), 0.1, 0.16), STONE_LIGHT, Basis(Vector3.BACK, atan2((from - to).y * side, (from - to).x * side)))
	var coin := Vector3(foot.x, h + 0.34, z + 0.04)
	kit.cyl(coin, 0.21, 0.21, 0.05, GOLD, 16, Kit.Kind.METAL, Basis(Vector3.RIGHT, PI / 2))
	kit.box(coin + Vector3(0, 0, 0.07), Vector3(0.05, 0.22, 0.02), Color("b8821c"), Basis.IDENTITY, Kit.Kind.METAL)
	for y: float in [-0.06, 0.06]:
		kit.box(coin + Vector3(0, y, 0.07), Vector3(0.14, 0.035, 0.02), Color("b8821c"), Basis.IDENTITY, Kit.Kind.METAL)
	# Arca con monedas.
	var chest := Vector3(foot.x + 0.82, 0.0, foot.z - 0.2)
	kit.box(chest + Vector3(0, 0.15, 0), Vector3(0.44, 0.3, 0.28), WOOD)
	kit.cyl(chest + Vector3(-0.22, 0.3, 0), 0.14, 0.14, 0.44, WOOD_LIGHT, 10, 0, Basis(Vector3.BACK, -PI / 2))
	for x: float in [-0.14, 0.14]:
		kit.box(chest + Vector3(x, 0.23, 0.0), Vector3(0.05, 0.42, 0.31), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
	for i in 9:
		kit.cyl(chest + Vector3(-0.3 + (i % 3) * 0.07, 0.02 + (i / 3) * 0.025, 0.2), 0.055, 0.055, 0.022, GOLD, 9, Kit.Kind.METAL)


func _home(kit: Kit, id: String, foot: Vector3, c: Vector3, front: float, hx: float, hz: float, h: float, eave: float) -> void:
	if id in ["house", "cottage_a", "town_house", "bakery", "hall"]:
		_chimney(kit, c + Vector3(-0.66, eave + 0.15, -0.35), 0.95)
	match id:
		"church":
			var tower := c + Vector3(0, eave + 0.55, hz - 0.35)
			kit.box(tower + Vector3(0, 0.4, 0), Vector3(0.6, 0.9, 0.6), Color("ece7da"))
			kit.cyl(tower + Vector3(0, 0.85, 0), 0.5, 0.0, 0.9, Color("5a6a92"), 4, 0, Basis(Vector3.UP, PI / 4))
			kit.box(tower + Vector3(0, 0.45, 0.31), Vector3(0.22, 0.34, 0.03), GLASS, Basis.IDENTITY, Kit.Kind.WINDOW)
			kit.box(tower + Vector3(0, 1.95, 0), Vector3(0.07, 0.46, 0.07), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
			kit.box(tower + Vector3(0, 2.02, 0), Vector3(0.28, 0.07, 0.07), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
		"library":
			var sign_at := _sign(kit, Vector3(foot.x, 1.75, front), Color("47508f"))
			for side: float in [1.0, -1.0]:
				kit.box(sign_at + Vector3(side * 0.09, 0, 0), Vector3(0.17, 0.2, 0.03), Color("f4ead0"), Basis(Vector3.UP, side * 0.35))
		"bakery":
			_awning(kit, Vector3(foot.x, 1.55, front), 1.9, 0.4, Color("c46a2a"), Color("f4f1e6"))
			for i in 4:
				kit.ball(Vector3(foot.x - 0.95 + (i % 2) * 0.18, 0.4 + (i / 2) * 0.12, front + 0.14), Vector3(0.12, 0.08, 0.09), Color("d89a44"), 0.1, 1)
			_crate(kit, Vector3(foot.x - 0.86, 0.0, front + 0.14), 0.3)
		"store":
			_awning(kit, Vector3(foot.x, 1.6, front), 2.0, 0.42, Color("2f8a82"), Color("f4f1e6"))
			_crate(kit, Vector3(foot.x + 0.92, 0.0, front + 0.14), 0.34, 0.2)
			_barrel(kit, Vector3(foot.x - 0.95, 0.0, front + 0.1), 0.75)
		"guard":
			for i in 6:
				kit.box(Vector3(foot.x - 1.0 + i * 0.4, h + 0.36, front + 0.02), Vector3(0.24, 0.26, 0.18), STONE)
			kit.ball(Vector3(foot.x, 1.6, front + 0.06), Vector3(0.24, 0.3, 0.06), Color("8c2f2b"), 0.0, 2)
			kit.ball(Vector3(foot.x, 1.6, front + 0.12), Vector3(0.08, 0.08, 0.03), GOLD, 0.0, 1, Kit.Kind.METAL)
		"hall":
			var clock := Vector3(foot.x, eave + 0.36, front + 0.12)
			kit.cyl(clock, 0.3, 0.3, 0.05, GOLD, 18, Kit.Kind.METAL, Basis(Vector3.RIGHT, PI / 2))
			kit.cyl(clock + Vector3(0, 0, 0.03), 0.24, 0.24, 0.04, Color("f4ead0"), 18, 0, Basis(Vector3.RIGHT, PI / 2))
			kit.box(clock + Vector3(0, 0.07, 0.09), Vector3(0.035, 0.18, 0.01), IRON)
			kit.box(clock + Vector3(0.05, 0, 0.09), Vector3(0.14, 0.035, 0.01), IRON)
			for x: float in [-1.0, 1.0]:
				kit.box(Vector3(foot.x + x * 0.98, 1.5, front + 0.08), Vector3(0.28, 0.8, 0.03), Color("2e4f93"))
		"wizard":
			kit.ball(c + Vector3(0.3, eave + 2.1, 0), Vector3.ONE * 0.19, Color("8ad8ff"), 0.0, 2, Kit.Kind.GLOW)
			for i in 7:
				var a := TAU * i / 7.0
				kit.ball(c + Vector3(0.3 + cos(a) * 0.46, eave + 2.1 + sin(a * 2.0) * 0.12, sin(a) * 0.46), Vector3.ONE * 0.045, Color("c9a8ff"), 0.0, 0, Kit.Kind.GLOW)
			_lamp(c + Vector3(0.3, eave + 1.9, hz), 4.0)


# ── La Torre ─────────────────────────────────────────────────────────────

func _tower(foot: Vector3) -> void:
	var stone := Color("8c8a9e")
	var dark := Color("67657c")
	var center := foot + Vector3(0, 0, -4.8)
	var kit := Kit.new()
	kit.rng.seed = 100
	kit.box(center + Vector3(0, 1.6, 0), Vector3(11.7, 3.2, 9.2), stone, Basis.IDENTITY, 0, 0.08)
	kit.box(center + Vector3(0, 3.35, 0), Vector3(12.1, 0.35, 9.6), dark)
	for i in 30:  # almenas
		kit.box(center + Vector3(-5.8 + i * 0.4, 3.72, 4.7), Vector3(0.24, 0.42, 0.24), stone)
		if i < 23:
			kit.box(center + Vector3(5.95, 3.72, -4.5 + i * 0.4), Vector3(0.24, 0.42, 0.24), stone)
	for i in 260:  # sillares sueltos que rompen los planos
		var on_front := kit.rng.randf() < 0.55
		var y := 0.25 + float(kit.rng.randi_range(0, 8)) * 0.34
		var tone := stone.lightened(kit.rng.randf() * 0.16) if kit.rng.randf() < 0.5 else stone.darkened(kit.rng.randf() * 0.16)
		if on_front:
			var x := kit.rng.randf_range(-5.6, 5.6)
			if absf(x) > 1.9:
				kit.box(Vector3(foot.x + x, y, foot.z - 0.2), Vector3(0.62, 0.27, 0.07), tone)
		else:
			kit.box(Vector3(center.x + 5.86, y, center.z + kit.rng.randf_range(-4.3, 4.3)), Vector3(0.07, 0.27, 0.62), tone)
	for x: float in [-5.85, -3.55, 3.55, 5.85]:  # contrafuertes
		kit.box(Vector3(foot.x + x, 1.3, foot.z - 0.22), Vector3(0.5, 2.6, 0.42), dark)
		kit.cyl(Vector3(foot.x + x, 2.6, foot.z - 0.22), 0.36, 0.0, 0.5, stone, 4, 0, Basis(Vector3.UP, PI / 4))
	kit.cyl(center + Vector3(0, 3.5, 0), 4.2, 3.6, 8.0, stone, 16)
	kit.cyl(center + Vector3(0, 11.4, 0), 4.0, 4.0, 0.4, dark, 16)
	kit.cyl(center + Vector3(0, 11.8, 0), 3.2, 2.4, 10.0, stone, 14)
	# Arco de entrada y portón.
	kit.box(foot + Vector3(0, 1.3, -0.2), Vector3(2.5, 2.6, 0.12), Color("20142e"))
	for x: float in [-0.62, 0.62]:
		kit.box(foot + Vector3(x, 1.2, -0.12), Vector3(1.16, 2.4, 0.1), Color("3a2418"))
		for y: float in [0.6, 1.6]:
			kit.box(foot + Vector3(x, y, -0.05), Vector3(1.12, 0.12, 0.04), IRON, Basis.IDENTITY, Kit.Kind.METAL)
		kit.ball(foot + Vector3(x * 0.18, 1.15, 0.0), Vector3.ONE * 0.09, GOLD, 0.0, 1, Kit.Kind.METAL)
	for i in 13:  # dovelas
		var a := PI * i / 12.0
		kit.box(foot + Vector3(cos(a) * 1.5, 2.1 + sin(a) * 1.0, -0.06), Vector3(0.36, 0.4, 0.24), GOLD if i == 6 else STONE_LIGHT, Basis(Vector3.BACK, a - PI / 2))
	for x: float in [-1.5, 1.5]:
		kit.box(foot + Vector3(x, 1.05, -0.06), Vector3(0.4, 2.1, 0.24), STONE_LIGHT)
	for i in 6:
		kit.box(foot + Vector3(0, 0.02 + i * 0.001, 0.15 + i * 0.17), Vector3(2.6 - i * 0.16, 0.05, 0.15), STONE.lightened(0.1 * (i % 2)))
	for x: float in [-4.6, -2.55, 2.55, 4.6]:  # ventanas azules
		kit.box(foot + Vector3(x, 1.75, -0.19), Vector3(0.56, 1.05, 0.1), dark)
		kit.box(foot + Vector3(x, 1.75, -0.13), Vector3(0.4, 0.9, 0.06), Color("8ac4ff"), Basis.IDENTITY, Kit.Kind.GLOW)
		kit.box(foot + Vector3(x, 1.75, -0.09), Vector3(0.05, 0.92, 0.02), dark)
	for i in 90:  # hiedra
		var x := (-1.0 if i % 2 else 1.0) * kit.rng.randf_range(4.0, 5.6)
		var p := foot + Vector3(x + sin(i * 1.7) * 0.2, kit.rng.randf() * kit.rng.randf() * 2.9, -0.12)
		kit.ball(p, Vector3(0.17, 0.14, 0.07), LEAF if i % 3 else LEAF_LIGHT, 0.25, 0, Kit.Kind.PLANT)
	_lamp(foot + Vector3(0, 2.6, 0.7), 5.0)
	_instance(kit.commit())


# ── Fuente, portales y adornos ───────────────────────────────────────────

func _fountain(at: Vector3) -> void:
	var kit := _fixed(at)
	kit.cyl(Vector3.ZERO, 1.22, 1.18, 0.1, STONE, 20)
	for i in 20:  # brocal de sillares
		var a := TAU * i / 20.0
		kit.box(Vector3(cos(a) * 0.98, 0.3, sin(a) * 0.98), Vector3(0.3, 0.42, 0.24), STONE_LIGHT.darkened((i % 3) * 0.07), Basis(Vector3.UP, -a - PI / 2))
	kit.cyl(Vector3(0, 0.1, 0), 0.3, 0.2, 0.55, STONE_LIGHT, 10)
	kit.cyl(Vector3(0, 0.65, 0), 0.22, 0.5, 0.2, STONE_LIGHT, 14)
	kit.cyl(Vector3(0, 0.85, 0), 0.45, 0.45, 0.03, Color("37d3ce"), 14, Kit.Kind.GLOW)
	kit.cyl(Vector3(0, 0.86, 0), 0.11, 0.08, 0.5, STONE_LIGHT, 8)
	kit.ball(Vector3(0, 1.48, 0), Vector3.ONE * 0.17, Color("8ad8ff"), 0.0, 2, Kit.Kind.GLOW)
	for i in 8:  # chorros
		var a := TAU * i / 8.0
		for k in 5:
			var t := (k + 1) / 6.0
			kit.ball(Vector3(cos(a) * (0.45 + t * 0.34), 0.86 + 0.24 * sin(t * PI) - t * 0.4, sin(a) * (0.45 + t * 0.34)), Vector3.ONE * 0.032,
					Color("cdf4ff"), 0.0, 0, Kit.Kind.GLOW)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 28:
		for point: Array in [[0.0, 0], [1.0, 0], [1.0, 1]]:
			var a := TAU * (i + int(point[1])) / 28.0
			st.set_normal(Vector3.UP)
			st.set_color(Color(point[0], 0, 0))
			st.add_vertex(at + Vector3(cos(a), 0, sin(a)) * 0.9 * float(point[0]) + Vector3(0, 0.4, 0))
	_instance(st.commit(), false, ArtKit.material("water"))
	_lamp(at + Vector3(0, 1.8, 0), 4.0)


## Arco de piedra al final de la calle, con su círculo de runas en el suelo.
func _portal(at: Vector3, arena: bool) -> void:
	var color := Color("ff7a4a") if arena else Color("6ac8ff")
	var kit := _fixed(at)
	for i in 24:
		var a := TAU * i / 24.0
		kit.box(Vector3(cos(a) * 0.85, 0.025, sin(a) * 0.85), Vector3(0.19, 0.03, 0.09), color if i % 2 else STONE_LIGHT, Basis(Vector3.UP, -a - PI / 2),
				Kit.Kind.GLOW if i % 2 else Kit.Kind.PLAIN)
	for z: float in [-1.85, 1.85]:  # pilares a los lados de la calle
		kit.box(Vector3(0, 0.12, z), Vector3(0.6, 0.24, 0.6), STONE)
		kit.cyl(Vector3(0, 0.2, z), 0.22, 0.18, 1.8, STONE_LIGHT, 8)
		kit.box(Vector3(0, 2.08, z), Vector3(0.5, 0.18, 0.5), STONE)
		kit.ball(Vector3(0, 2.34, z), Vector3.ONE * 0.17, color, 0.0, 1, Kit.Kind.GLOW)
		var cloth := Color("c22b26") if arena else Color("2e4f93")
		kit.box(Vector3(0.24, 1.35, z), Vector3(0.03, 0.9, 0.3), cloth)
	_lamp(at + Vector3(0, 1.6, 0), 4.0)


func _prop(kind: String, at: Vector3, variant: int) -> void:
	var turn := _rng.randf() * TAU
	match kind:
		"tree":
			_place("tree2" if _rng.randf() < 0.16 else "tree%d" % (_rng.randi() % 2), at, turn, _rng.randf_range(0.68, 0.82))
			for i in 2:
				_place("patch%d" % (_rng.randi() % 4), at + Vector3(cos(turn + i * 2.6) * 0.55, 0, sin(turn + i * 2.6) * 0.55), turn + i, 0.85)
		"bush":
			_place("shrub%d" % (1 if _rng.randf() < 0.35 else 0), at, turn, _rng.randf_range(0.6, 0.85))
		"barrel":
			_barrel(_fixed(at, turn), Vector3.ZERO, 1.1)
		"crate":
			_crate(_fixed(at, turn), Vector3.ZERO, 0.52)
		"brazier":
			var kit := _fixed(at)
			for i in 3:
				kit.box(Vector3(cos(TAU * i / 3.0) * 0.2, 0.3, sin(TAU * i / 3.0) * 0.2), Vector3(0.08, 0.66, 0.08), IRON)
			kit.cyl(Vector3(0, 0.55, 0), 0.16, 0.34, 0.26, IRON, 10, Kit.Kind.METAL)
			for i in 7:
				kit.cyl(Vector3(_rng.randf_range(-0.16, 0.16), 0.76, _rng.randf_range(-0.16, 0.16)), 0.1, 0.0, _rng.randf_range(0.22, 0.46),
						FLAME if i % 2 else Color("ffd35a"), 6, Kit.Kind.GLOW)
			_lamp(at + Vector3(0, 1.4, 0), 4.5)
		"banner":
			var kit := _fixed(at)
			kit.cyl(Vector3.ZERO, 0.16, 0.1, 0.16, STONE, 8)
			kit.cyl(Vector3.ZERO, 0.045, 0.045, 2.5, WOOD, 7)
			kit.ball(Vector3(0, 2.55, 0), Vector3.ONE * 0.08, GOLD, 0.0, 1, Kit.Kind.METAL)
			kit.box(Vector3(0.32, 2.38, 0), Vector3(0.66, 0.05, 0.05), WOOD)
			kit.box(Vector3(0.34, 1.82, 0), Vector3(0.52, 1.02, 0.03), Color("c22b26"))
			kit.leaf([Vector3(0.08, 1.31, 0.02), Vector3(0.6, 1.31, 0.02), Vector3(0.34, 1.08, 0.02)], Vector3(0, 0, 1), Color("c22b26"), Kit.Kind.PLAIN)
			kit.ball(Vector3(0.34, 1.9, 0.02), Vector3(0.13, 0.13, 0.02), GOLD, 0.0, 1, Kit.Kind.METAL)
		"planter":
			var kit := _fixed(at)
			kit.cyl(Vector3.ZERO, 0.26, 0.36, 0.34, STONE_LIGHT, 8)
			kit.cyl(Vector3(0, 0.32, 0), 0.39, 0.39, 0.07, STONE, 8)
			kit.ball(Vector3(0, 0.44, 0), Vector3(0.3, 0.2, 0.3), LEAF, 0.16, 1)
			for i in 7:
				var a := TAU * i / 7.0
				_bloom(kit, Vector3(cos(a) * 0.2, 0.6, sin(a) * 0.2), 0.08, PETALS[absi(variant) % 4])
			_bloom(kit, Vector3(0, 0.68, 0), 0.1, PETALS[(absi(variant) + 1) % 4])
		"flowerbed":
			var kit := _fixed(at)
			kit.box(Vector3(0, 0.03, 0), Vector3(1.5, 0.07, 0.95), Color("6a4a30"))
			for x: float in [-0.75, 0.75]:
				kit.box(Vector3(x, 0.07, 0), Vector3(0.08, 0.14, 1.03), WOOD)
			for z: float in [-0.48, 0.48]:
				kit.box(Vector3(0, 0.07, z), Vector3(1.58, 0.14, 0.08), WOOD)
			for i in 15:
				var p := Vector3(-0.58 + (i % 5) * 0.29, 0.07, -0.29 + (i / 5) * 0.29)
				_tuft(kit, p, 0.75, LEAF_LIGHT)
				_bloom(kit, p + Vector3(0, 0.17 + (i % 2) * 0.05, 0), 0.085, PETALS[(absi(variant) + i / 5) % 4])
		"bench":
			var kit := _fixed(at)
			for i in 3:
				kit.box(Vector3(0, 0.42, -0.14 + i * 0.14), Vector3(1.6, 0.06, 0.12), WOOD_LIGHT)
			for i in 2:
				kit.box(Vector3(0, 0.62 + i * 0.17, -0.22), Vector3(1.6, 0.12, 0.05), WOOD_LIGHT)
			for x: float in [-0.7, 0.7]:
				kit.box(Vector3(x, 0.2, 0), Vector3(0.09, 0.42, 0.42), IRON)
				kit.box(Vector3(x, 0.62, -0.22), Vector3(0.09, 0.44, 0.08), IRON)
		"lamppost":
			var kit := _fixed(at)
			kit.cyl(Vector3.ZERO, 0.17, 0.11, 0.24, STONE, 8)
			kit.cyl(Vector3(0, 0.2, 0), 0.065, 0.045, 2.0, IRON, 8, Kit.Kind.METAL)
			kit.box(Vector3(0, 2.34, 0), Vector3(0.24, 0.3, 0.24), GLASS, Basis.IDENTITY, Kit.Kind.WINDOW)
			for x: float in [-0.13, 0.13]:
				for z: float in [-0.13, 0.13]:
					kit.box(Vector3(x, 2.34, z), Vector3(0.035, 0.34, 0.035), IRON)
			kit.cyl(Vector3(0, 2.5, 0), 0.24, 0.0, 0.2, IRON, 4, 0, Basis(Vector3.UP, PI / 4))
			kit.box(Vector3(0, 2.17, 0), Vector3(0.3, 0.05, 0.3), IRON)
			_lamp(at + Vector3(0, 2.3, 0), 4.5)
		"statue":
			var kit := _fixed(at)
			var marble := Color("d5d2c8")
			kit.box(Vector3(0, 0.12, 0), Vector3(0.86, 0.24, 0.86), STONE)
			kit.box(Vector3(0, 0.45, 0), Vector3(0.66, 0.5, 0.66), STONE_LIGHT)
			kit.cyl(Vector3(0, 0.7, 0), 0.3, 0.17, 0.62, marble, 10)
			kit.ball(Vector3(0, 1.4, 0), Vector3(0.22, 0.24, 0.16), marble)
			kit.ball(Vector3(0, 1.76, 0), Vector3.ONE * 0.14, marble, 0.0, 2)
			kit.cyl(Vector3(0, 1.82, 0), 0.16, 0.02, 0.18, marble, 8)
			kit.cyl(Vector3(0.36, 0.72, 0.1), 0.035, 0.035, 1.35, marble, 6)
			kit.cyl(Vector3(0.36, 2.07, 0.1), 0.09, 0.0, 0.3, GOLD, 4, Kit.Kind.METAL)
			kit.ball(Vector3(-0.3, 1.2, 0.16), Vector3(0.2, 0.3, 0.06), STONE_LIGHT)
			_place("patch%d" % (1 + absi(variant) % 3), at + Vector3(0.5, 0, 0.45), turn)
		"stall":
			var kit := _fixed(at)
			var cloth: Color = [Color("c22b26"), Color("2e6ab0")][absi(variant) % 2]
			kit.box(Vector3(0, 0.4, 0), Vector3(1.9, 0.8, 0.8), WOOD_LIGHT)
			for i in 8:
				kit.box(Vector3(-0.83 + i * 0.237, 0.38, 0.41), Vector3(0.2, 0.7, 0.02), WOOD.lightened((i % 2) * 0.12))
			kit.box(Vector3(0, 0.83, 0), Vector3(2.0, 0.07, 0.9), WOOD)
			for x: float in [-0.93, 0.93]:
				for z: float in [-0.36, 0.36]:
					kit.cyl(Vector3(x, 0.8, z), 0.035, 0.035, 1.3 if z < 0.0 else 1.05, WOOD, 7)
			_awning(kit, Vector3(0, 2.16, -0.55), 2.2, 1.2, cloth, Color("f4f1e6"))
			var goods: Array = [Color("e83f3a"), Color("f7a21c"), Color("7eae26"), Color("b06ad6")]
			for i in 28:
				var x := -0.8 + (i % 7) * 0.26
				kit.ball(Vector3(x, 0.93 + _rng.randf() * 0.05, -0.2 + (i / 7) * 0.13), Vector3.ONE * 0.075, goods[(i % 7 / 2 + variant) % 4], 0.12, 1)
			_crate(kit, Vector3(1.2, 0.0, 0.25), 0.34, 0.4)
			_barrel(kit, Vector3(-1.22, 0.0, 0.2), 0.8)
		"wagon":
			var kit := _fixed(at)
			kit.box(Vector3(0, 0.55, 0), Vector3(1.8, 0.14, 1.0), WOOD)
			for z: float in [-0.48, 0.48]:
				kit.box(Vector3(0, 0.78, z), Vector3(1.8, 0.34, 0.07), WOOD_LIGHT)
			kit.box(Vector3(-0.88, 0.78, 0), Vector3(0.07, 0.34, 1.0), WOOD_LIGHT)
			for i in 5:  # lona abombada
				kit.cyl(Vector3(-0.72 + i * 0.27, 0.9, 0), 0.47, 0.47, 0.27, Color("e8dcc0").darkened((i % 2) * 0.08), 12, 0, Basis(Vector3.BACK, -PI / 2))
			for x: float in [-0.6, 0.6]:
				for z: float in [-0.56, 0.56]:
					var hub := Vector3(x, 0.34, z)
					for i in 10:
						var a := TAU * i / 10.0
						kit.box(hub + Vector3(cos(a) * 0.3, sin(a) * 0.3, 0), Vector3(0.21, 0.07, 0.09), WOOD, Basis(Vector3.BACK, a + PI / 2))
					for i in 3:
						kit.box(hub, Vector3(0.56, 0.045, 0.045), WOOD_LIGHT, Basis(Vector3.BACK, PI * i / 3.0))
			kit.box(Vector3(1.3, 0.45, 0), Vector3(0.9, 0.08, 0.08), WOOD, Basis(Vector3.BACK, -0.2))
		"plaza_ring":
			for i in 64:
				var a := TAU * i / 64.0
				var p := at + Vector3(cos(a) * 4.18, 0.012, sin(a) * 4.18)
				_fixed(p, -a - PI / 2).box(Vector3.ZERO, Vector3(0.39, 0.03, 0.34), Color("d9c9a0") if i % 8 else GOLD)
