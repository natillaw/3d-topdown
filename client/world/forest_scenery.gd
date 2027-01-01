extends "res://client/city_scenery.gd"
## Escenario de un piso de bosque, a partir del mapa que manda el servidor (`floor_view()`). Solo dibuja.
## El bosque se cambia por dato (`theme` del piso): `day` (hora, como ArtKit), `vivid` (1 vivo, 0 apagado) y `tint`.
## Regla de colisión: cada casilla de muro pegada al suelo lleva algo macizo encima (arbusto, roca o tronco), y lo
## que se cruza entre la cámara y un sitio por el que se anda es bajo.

const CELL := 32.0 * PX
const DEEP := 9             # más adentro del bosque no se ve: no se planta nada
const BORDER := 10          # casillas de bosque que se pintan más allá del mapa
const FALLS := preload("res://client/world/waterfall.gdshader")
const Props := preload("res://client/world/mission_props.gd")
const SPARE_MARKS := 96     # señales libres para lo que aparece después

var theme := {}
var _cols := 0
var _rows := 0
var _cells := PackedByteArray()
var _bridge := {}           # casillas de puente: se anda por encima del agua
var _decks: Array = []      # el puente arreglado, mientras no toque
var _depth := {}            # casilla de muro -> casillas hasta el suelo más cercano
var _objects := {}          # id -> {open: Node3D, closed: Node3D, mark: int}
var _marks := MultiMesh.new()
var _mark_spots: Array = []  # [posición, color, visible]
var _free_marks: Array[int] = []
var _variants := {}         # casilla -> qué piedra es cada mojón
var _flames: Array[Node3D] = []
var _noise := FastNoiseLite.new()
var _clock := 0.0


func build_floor(view: Dictionary) -> void:
	theme = view.get("theme", {})
	_cols = view["cols"]
	_rows = view["rows"]
	_cells = view["cells"]
	for bridge: Dictionary in view["bridges"]:
		var rect: Array = bridge["rect"]
		if not bridge.get("broken", false):
			for r in range(rect[1], rect[1] + rect[3]):
				for c in range(rect[0], rect[0] + rect[2]):
					_bridge[Vector2i(c, r)] = true
	_rng.seed = 7301
	_noise.seed = 11
	_noise.frequency = 0.11
	ArtKit.set_dapple(0.55)
	_measure_depth()
	_make_protos()
	_make_forest_protos()
	_read_variants()
	_ground()
	_river()
	for bridge: Dictionary in view["bridges"]:
		var rect: Array = bridge["rect"]
		if bridge.get("broken", false):
			_ruin(rect)
			_mended(rect)
		else:
			_deck(rect)
	for spec: Dictionary in view["waterfalls"]:
		_waterfall(spec)
	_woods(view)
	for camp: Dictionary in view["camps"]:
		_camp(camp)
	for object: Dictionary in view["objects"]:
		_object(object)
	_exit_arch(_at(Vector2(view["exit"][0], view["exit"][1])))
	for key: Array in _places:
		_protos[key[0]] = _protos.get(key[0])
	_grade()
	_commit()
	_make_marks()


## Hechos: cofres abiertos, vetas agotadas, hogueras encendidas; y qué está en juego según el acto.
func update_objects(states: Array) -> void:
	for state: Dictionary in states:
		var object: Dictionary = _objects.get(int(state["id"]), {})
		if object.is_empty():
			continue
		var at := _at(Vector2(state["pos"][0], state["pos"][1]))
		var moved: Vector3 = at - object["at"]
		if not moved.is_zero_approx():
			object["at"] = at
			for node: Node3D in [object["open"], object["closed"]]:
				if node != null:
					node.position += moved
			if object["mark"] >= 0:
				_mark_spots[object["mark"]][0] += moved
		if object["done"] == state["done"] and object["on"] == state["on"]:
			continue
		object["done"] = state["done"]
		object["on"] = state["on"]
		if object["open"] != null:
			object["open"].visible = state["done"]
		if object["closed"] != null:
			object["closed"].visible = not state["done"]
		if object["mark"] >= 0:
			_mark_spots[object["mark"]][2] = not state["done"] and state["on"]


## Abre la ventana punteada en lo que tape al héroe o a un enemigo a la vista (hasta 8).
func reveal_foes(spots: Array) -> void:
	var more := PackedVector4Array()
	for i in 8:
		var at: Vector3 = spots[i] if i < spots.size() else Vector3.ZERO
		more.append(Vector4(at.x, at.y, at.z, 0.95 if i < spots.size() else 0.0))
	ArtKit.scenery_material().set_shader_parameter("reveal_more", more)


func _process(delta: float) -> void:
	_clock += delta
	for i in _flames.size():
		var beat := 1.0 + 0.14 * sin(_clock * 11.0 + i) + 0.08 * sin(_clock * 23.0 + i * 3.0)
		_flames[i].scale = Vector3(1.0, beat, 1.0)
	for i in _mark_spots.size():
		var spot: Array = _mark_spots[i]
		var at: Vector3 = spot[0] + Vector3.UP * (0.08 * sin(_clock * 3.0 + i))
		var size := 1.0 if spot[2] else 0.0
		_marks.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _clock * 1.6 + i).scaled(Vector3.ONE * size), at))


# ── Casillas ─────────────────────────────────────────────────────────────

func _kind(c: int, r: int) -> int:
	if c < 0 or r < 0 or c >= _cols or r >= _rows:
		return TileGrid.WALL
	return _cells[r * _cols + c]


func _walk(c: int, r: int) -> bool:
	var kind := _kind(c, r)
	return kind == TileGrid.FLOOR or kind == TileGrid.ROAD


func _wet(c: int, r: int) -> bool:
	return _kind(c, r) == TileGrid.WATER or _bridge.has(Vector2i(c, r))


func _tile_at(p: Vector2) -> int:
	return _kind(floori(p.x / CELL), floori(p.y / CELL))


func _measure_depth() -> void:
	var front: Array[Vector2i] = []
	for r in _rows:
		for c in _cols:
			if _kind(c, r) != TileGrid.WALL:
				front.append(Vector2i(c, r))
				_depth[Vector2i(c, r)] = 0
	var head := 0
	while head < front.size():
		var at := front[head]
		head += 1
		for dr in range(-1, 2):
			for dc in range(-1, 2):
				var next := at + Vector2i(dc, dr)
				if _depth.has(next) or next.x < -BORDER or next.y < -BORDER or next.x >= _cols + BORDER or next.y >= _rows + BORDER:
					continue
				_depth[next] = int(_depth[at]) + 1
				front.append(next)


func _open(c: int, r: int) -> bool:
	return _walk(c, r) or _kind(c, r) == TileGrid.WATER


## Cuántas casillas tiene detrás (vistas desde la cámara) antes de un sitio por el que se anda; 99 si ninguna.
func _behind(c: int, r: int) -> int:
	for k in range(1, 8):
		if _open(c - k, r - k) or _open(c - k + 1, r - k) or _open(c - k, r - k + 1):
			return k
	return 99


# ── Suelo y agua ─────────────────────────────────────────────────────────

func _tone(color: Color) -> Color:
	var grey := color.get_luminance()
	var out := Color(grey, grey, grey).lerp(color, clampf(0.25 + 0.75 * float(theme.get("vivid", 1.0)), 0.0, 1.0))
	return out * Color(String(theme.get("tint", "ffffff")))


## Material de ArtKit con los colores del piso.
func _painted(role: String) -> ShaderMaterial:
	var out := ArtKit.material(role).duplicate() as ShaderMaterial
	for name: String in ["albedo", "albedo2", "albedo3"]:
		var color: Variant = out.get_shader_parameter(name)
		if color != null:
			out.set_shader_parameter(name, _tone(color))
	return out


## Cuánto hay de una clase de casilla alrededor de un punto (en casillas, centros en .5): 0..1.
func _weight(u: float, v: float, test: Callable) -> float:
	var x := u - 0.5
	var y := v - 0.5
	var c := floori(x)
	var r := floori(y)
	var fx := x - c
	var fy := y - r
	return lerpf(lerpf(float(test.call(c, r)), float(test.call(c + 1, r)), fx),
			lerpf(float(test.call(c, r + 1)), float(test.call(c + 1, r + 1)), fx), fy)


## r = camino de tierra, g = orilla. Los claros pegados al camino se manchan un poco.
func _ground_color(p: Vector2) -> Color:
	var u := p.x / CELL
	var v := p.y / CELL
	var road := _weight(u, v, func(c: int, r: int) -> bool: return _kind(c, r) == TileGrid.ROAD)
	var bank := smoothstep(0.02, 0.45, _weight(u, v, _wet))
	return Color(road * (1.0 - bank), bank, 0.0)


func _ground() -> void:
	const STEP := 0.5
	const BLOCK := 32
	var material := _painted("grass")
	var from := Vector2i(floori(-BORDER * CELL / (BLOCK * STEP)), floori(-BORDER * CELL / (BLOCK * STEP)))
	var to := Vector2i(ceili((_cols + BORDER) * CELL / (BLOCK * STEP)), ceili((_rows + BORDER) * CELL / (BLOCK * STEP)))
	for cz in range(from.y, to.y):
		for cx in range(from.x, to.x):
			var v := PackedVector3Array()
			var n := PackedVector3Array()
			var c := PackedColorArray()
			var index := PackedInt32Array()
			for j in BLOCK + 1:
				for i in BLOCK + 1:
					var p := Vector2(cx * BLOCK + i, cz * BLOCK + j) * STEP
					v.append(Vector3(p.x, 0.0, p.y))
					n.append(Vector3.UP)
					c.append(_ground_color(p))
			for j in BLOCK:
				for i in BLOCK:
					var a := j * (BLOCK + 1) + i
					var d := a + BLOCK + 1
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


## El agua sigue las casillas con la orilla ondulada: la línea de la orilla es la del muro de la simulación.
func _river() -> void:
	const PARTS := 3
	var material := _painted("water")
	var blocks := {}
	for r in range(-1, _rows + 1):
		for c in range(-1, _cols + 1):
			var near := false
			for dr in range(-1, 2):
				for dc in range(-1, 2):
					near = near or _wet(c + dc, r + dr)
			if not near:
				continue
			var key := Vector2i(floori(c / 16.0), floori(r / 16.0))
			if not blocks.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				blocks[key] = st
			var surface: SurfaceTool = blocks[key]
			for j in PARTS:
				for i in PARTS:
					var quad: Array = []
					var any := false
					for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var u := c + float(i + corner.x) / PARTS
						var v := r + float(j + corner.y) / PARTS
						var wet := _weight(u, v, _wet) + 0.1 * _noise.get_noise_2d(u * 6.0, v * 6.0)
						any = any or wet > 0.45
						var shore := 1.0 - smoothstep(0.5, 1.0, wet)
						quad.append([Vector3(u * CELL, clampf((wet - 0.5) * 0.3, -0.05, 0.015) + 0.012, v * CELL), shore])
					if not any:
						continue
					for k: int in [0, 1, 2, 0, 2, 3]:
						surface.set_normal(Vector3.UP)
						surface.set_color(Color(quad[k][1], 0, 0))
						surface.add_vertex(quad[k][0])
	for key: Vector2i in blocks:
		_instance((blocks[key] as SurfaceTool).commit(), false, material)
	for r in _rows:
		for c in _cols:
			if _kind(c, r) != TileGrid.WATER:
				continue
			var center := Vector3((c + 0.5) * CELL, 0.0, (r + 0.5) * CELL)
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if _wet(c + d.x, r + d.y):
					continue
				var side := Vector3(d.x, 0, d.y)
				var at := center + side * CELL * 0.42 + Vector3(d.y, 0, d.x) * _rng.randf_range(-0.3, 0.3)
				var roll := _rng.randf()
				if roll < 0.4:
					_place("rock%d" % (_rng.randi() % 3), at, _rng.randf() * TAU, _rng.randf_range(0.35, 0.75))
				elif roll < 0.62:
					_place("reeds", at, _rng.randf() * TAU, _rng.randf_range(0.8, 1.3))
			if _rng.randf() < 0.14:
				_place("lily%d" % (_rng.randi() % 2), center + Vector3(_rng.randf_range(-0.3, 0.3), 0.04, _rng.randf_range(-0.3, 0.3)), _rng.randf() * TAU)


## Puente de tablas: `rect` = [columna, fila, ancho, alto]. Las barandas, solo donde al lado hay agua.
func _deck(rect: Array) -> void:
	var from := Vector3(rect[0] * CELL, 0, rect[1] * CELL)
	var size := Vector3(rect[2] * CELL, 0, rect[3] * CELL)
	var along := Vector3.RIGHT if size.x >= size.z else Vector3.BACK
	var side := Vector3.BACK if size.x >= size.z else Vector3.RIGHT
	var length := size.dot(along)
	var width := size.dot(side)
	var kit := _fixed(from)
	var s := -0.25
	while s < length + 0.25:
		var tone := WOOD_LIGHT.lerp(WOOD, _rng.randf() * 0.7)
		kit.box(along * (s + 0.13) + side * (width * 0.5 + _rng.randf_range(-0.04, 0.04)) + Vector3(0, 0.0, 0),
				along.abs() * 0.24 + side.abs() * (width + 0.1) + Vector3(0, 0.09, 0), tone)
		s += 0.27
	for end: float in [0.0, width]:
		kit.box(along * length * 0.5 + side * end + Vector3(0, -0.04, 0), along.abs() * (length + 0.5) + side.abs() * 0.14 + Vector3(0, 0.14, 0), WOOD)
		var posts := int(length / 0.8)
		var was := false
		for i in posts + 1:
			var p := along * (length * i / posts) + side * end
			var out := from + p + side * (0.2 if end > 0.0 else -0.2)
			var open := _kind(floori(out.x / CELL), floori(out.z / CELL)) == TileGrid.WATER
			if open:
				kit.cyl(p, 0.075, 0.06, 0.55, WOOD, 7)
				kit.ball(p + Vector3(0, 0.58, 0), Vector3.ONE * 0.085, WOOD_LIGHT)
				if was:
					kit.box(p - along * (length / posts * 0.5) + Vector3(0, 0.45, 0),
							along.abs() * (length / posts) + side.abs() * 0.05 + Vector3(0, 0.06, 0), WOOD_LIGHT)
			was = open


## El tablero entero, escondido hasta que se arregle.
func _mended(rect: Array) -> void:
	var others := _chunks
	_chunks = {}
	_deck(rect)
	for kit: Kit in _chunks.values():
		var node := _solo(kit)
		node.visible = false
		_decks.append(node)
	_chunks = others


## El `look` del objeto que está en `at` (para el verbo de quien no tiene nombre); "" si no hay ninguno.
func look_near(at: Vector3) -> String:
	for object: Dictionary in _objects.values():
		if Vector2(object["at"].x - at.x, object["at"].z - at.z).length() < 0.05:
			return object["look"]
	return ""


func mend_bridge() -> void:
	for node: Node3D in _decks:
		node.visible = true


## Puente roto: quedan los dos arranques y unos tablones a la deriva.
func _ruin(rect: Array) -> void:
	var stub := 3
	_deck([rect[0], rect[1], stub, rect[3]])
	_deck([rect[0] + rect[2] - stub, rect[1], stub, rect[3]])
	for i in 6:
		var at := Vector3((rect[0] + stub + _rng.randf() * (rect[2] - stub * 2)) * CELL, 0.03, (rect[1] + _rng.randf() * rect[3]) * CELL)
		_fixed(at, _rng.randf() * TAU).box(Vector3.ZERO, Vector3(_rng.randf_range(0.5, 0.9), 0.05, 0.2), WOOD_LIGHT.lerp(WOOD, _rng.randf()))


## Cascada al principio del río: risco detrás, lámina que cae y espuma.
func _waterfall(spec: Dictionary) -> void:
	var width := float(spec["width"]) * CELL
	var at := Vector3((spec["at"][0] + float(spec["width"]) * 0.5) * CELL, 0, float(spec["at"][1]) * CELL)
	var kit := _fixed(at)
	for i in 9:
		var x := (i - 4) * width / 5.0
		var tall := 2.4 if absf(x) < width * 0.55 else _rng.randf_range(1.6, 3.0)
		_crag(kit, Vector3(x, 0, -0.75 - _rng.randf() * 0.3), Vector3(0.6, tall, 0.55))
	for side: float in [-1.0, 1.0]:
		_crag(kit, Vector3(side * (width * 0.5 + 0.35), 0, -0.1), Vector3(0.45, 1.3, 0.5))
		_rock(kit, Vector3(side * width * 0.45, 0, 0.45), 0.34)
	for i in 5:  # piedras que rompen el borde de arriba
		_rock(kit, Vector3((i - 2) * width * 0.2 + _rng.randf_range(-0.1, 0.1), 2.25 + _rng.randf_range(-0.08, 0.08), -0.2), _rng.randf_range(0.16, 0.26))
	var sheet := QuadMesh.new()
	sheet.size = Vector2(width * 0.82, 2.35)
	var material := ShaderMaterial.new()
	material.shader = FALLS
	material.set_shader_parameter("brush", ArtKit.brush_texture())
	material.set_shader_parameter("water", _tone(ArtKit.PALETTE.water))
	material.set_shader_parameter("deep", _tone(ArtKit.PALETTE.water_deep))
	material.set_shader_parameter("foam", ArtKit.PALETTE.foam)
	_instance(sheet, false, material).position = at + Vector3(0, 1.17, -0.12)
	var spray := CPUParticles3D.new()
	spray.position = at + Vector3(0, 0.1, 0.1)
	spray.amount = 30
	spray.lifetime = 0.9
	spray.preprocess = 1.0
	spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	spray.emission_box_extents = Vector3(width * 0.4, 0.02, 0.15)
	spray.direction = Vector3(0, 1, 0.5)
	spray.initial_velocity_min = 0.5
	spray.initial_velocity_max = 1.3
	spray.gravity = Vector3(0, -3.0, 0)
	var drop := SphereMesh.new()
	drop.radius = 0.07
	drop.height = 0.14
	drop.radial_segments = 6
	drop.rings = 3
	drop.material = _flat(ArtKit.PALETTE.foam)
	spray.mesh = drop
	add_child(spray)


# ── Bosque ───────────────────────────────────────────────────────────────

func _crag(kit: Kit, at: Vector3, size: Vector3) -> void:
	var tone := STONE_DARK.lerp(STONE, _rng.randf())
	kit.ball(at + Vector3(0, size.y * 0.35, 0), Vector3(size.x, size.y * 0.65, size.z), tone, 0.14, 1, 0, -size.y * 0.35)
	kit.ball(at + Vector3(0, size.y * 0.9, 0), Vector3(size.x * 0.85, size.y * 0.16, size.z * 0.85), Color("7eae26"), 0.2, 1, 0, -0.05)


func _pine_proto(leaves: Color, core: Color, seed_value: int, clumps: int, sprigs: int) -> ArrayMesh:
	var kit := Kit.new()
	kit.rng.seed = seed_value
	kit.cyl(Vector3.ZERO, 0.38, 0.17, 1.9, WOOD, 5)
	for i in clumps:
		var c := Vector3(CLUMPS[i][0], CLUMPS[i][1], CLUMPS[i][2])
		var r: float = CLUMPS[i][3] * (1.0 if clumps >= 5 else 1.25)
		kit.ball(c, Vector3(r, r * 0.82, r) * 1.06, core, 0.1, 1 if clumps >= 5 and i < 3 or i == 0 else 0)
		for k in sprigs:  # solo hacia arriba y hacia la cámara del juego
			var d := Vector3(kit.rng.randfn(0.4, 0.8), absf(kit.rng.randfn(0.4, 0.7)), kit.rng.randfn(0.4, 0.8)).normalized()
			var p := c + d * Vector3(r, r * 0.82, r) * 1.08
			var side := d.cross(Vector3.UP).normalized().rotated(d, kit.rng.randf_range(-0.9, 0.9)) * 0.17
			var down := d.cross(side).normalized() * 0.24
			kit.leaf([p - down, p + side, p + down + d * 0.1, p - side], d, leaves.lerp(core, kit.rng.randf() * 0.5), Kit.Kind.PLANT, false)
	return kit.commit()


func _make_forest_protos() -> void:
	# Cerca del claro, copas con hojas; al fondo, las mismas copas sin ellas.
	var tones := [[LEAF_LIGHT, LEAF, 3], [Color("8eca37"), Color("55a032"), 11], [Color("e24535"), Color("b32925"), 17]]
	for i in 3:
		_protos["forest%d" % i] = _pine_proto(tones[i][0], tones[i][1], tones[i][2], 6, 8)
	for i in 2:
		_protos["forestfar%d" % i] = _pine_proto(tones[i][0], tones[i][1], tones[i][2], 4, 5)
	for i in 3:
		var kit := Kit.new()
		kit.rng.seed = 201 + i
		var big := 0.46 + 0.04 * i
		var tone := STONE.lerp(STONE_DARK, 0.25 * i)
		kit.ball(Vector3(0, big * 0.45, 0), Vector3(big, big * 0.72, big * 0.9), tone, 0.16, 1, 0, -big * 0.45)
		kit.ball(Vector3(-0.04, big * 0.98, 0), Vector3(big * 0.7, big * 0.24, big * 0.65), Color("8cc236"), 0.22, 0)
		kit.ball(Vector3(0.36, 0.12, 0.18 - 0.2 * i), Vector3(0.2, 0.16, 0.19), tone.lightened(0.1), 0.2, 0)
		_protos["rock%d" % i] = kit.commit()
	for i in 2:  # troncos caídos, con musgo
		var kit := Kit.new()
		kit.rng.seed = 251 + i
		var length := 1.05 + 0.2 * i
		var lie := Basis(Vector3.BACK, PI / 2)
		kit.cyl(Vector3(length * 0.5, 0.24, 0), 0.24, 0.2, length, WOOD.lightened(0.08), 8, Kit.Kind.PLAIN, lie)
		for x: float in [-length * 0.5 - 0.012, length * 0.5 + 0.012]:
			kit.cyl(Vector3(x, 0.24, 0), 0.19, 0.19, 0.012, WOOD_LIGHT, 8, Kit.Kind.PLAIN, lie)
		for x: float in [-0.25, 0.2]:
			kit.ball(Vector3(x, 0.44, 0.02), Vector3(0.22, 0.09, 0.2), Color("8cc236"), 0.2, 0)
		kit.cyl(Vector3(0.15, 0.3, 0.1), 0.06, 0.03, 0.34, WOOD, 6, Kit.Kind.PLAIN, Basis(Vector3.RIGHT, 0.9))
		_protos["log%d" % i] = kit.commit()
	var tall := Kit.new()
	tall.rng.seed = 261
	for k in 6:
		_tuft(tall, Vector3(tall.rng.randfn(0.0, 0.2), 0.0, tall.rng.randfn(0.0, 0.2)), tall.rng.randf_range(1.7, 2.5), Color("8fc93a") if k % 3 else Color("b8d24a"))
	_protos["patchtall"] = tall.commit()
	for i in 2:  # arbustos tupidos del borde: ocupan la casilla entera
		var kit := Kit.new()
		kit.rng.seed = 211 + i
		var leaf := Color("55a838") if i == 0 else Color("479a46")
		var tip := Color("8bd03e") if i == 0 else Color("6fbb48")
		for blob: Array in [[0.0, 0.34, 0.0, 0.46], [-0.3, 0.24, 0.2, 0.33], [0.3, 0.26, -0.18, 0.35], [0.1, 0.62, 0.05, 0.28]]:
			var c := Vector3(blob[0], blob[1], blob[2])
			var r: float = blob[3]
			kit.ball(c, Vector3(r, r * 0.9, r), leaf, 0.13, 1 if r > 0.4 else 0)
			for k in 8:
				var d := Vector3(kit.rng.randfn(0.3, 0.8), absf(kit.rng.randfn(0.4, 0.7)), kit.rng.randfn(0.3, 0.8)).normalized()
				var p := c + d * r * 1.03
				var side := d.cross(Vector3.UP).normalized() * 0.11
				var down := d.cross(side).normalized() * 0.15
				kit.leaf([p - down, p + side, p + down + d * 0.07, p - side], d, tip, Kit.Kind.PLANT, false)
		_protos["patchbush%d" % i] = kit.commit()
	var fern := Kit.new()
	fern.rng.seed = 221
	for i in 9:
		var a := TAU * i / 9.0 + fern.rng.randf() * 0.4
		var out := Vector3(cos(a), 0, sin(a))
		var side := out.cross(Vector3.UP) * 0.09
		var mid := out * 0.3 + Vector3.UP * 0.34
		fern.leaf([Vector3.ZERO, mid + side, out * 0.62 + Vector3.UP * 0.18, mid - side], Vector3.UP + out * 0.4, Color("4fa53a"))
	_protos["fern"] = fern.commit()
	for i in 2:
		var kit := Kit.new()
		kit.rng.seed = 231 + i
		var cap := Color("e83f3a") if i == 0 else Color("dbad52")
		for spot: Vector3 in [Vector3(0, 0, 0), Vector3(0.17, 0, 0.1), Vector3(-0.1, 0, 0.16)]:
			var h := kit.rng.randf_range(0.1, 0.2)
			kit.cyl(spot, 0.035, 0.025, h, Color("f4f1e6"), 6)
			kit.ball(spot + Vector3(0, h, 0), Vector3(h * 0.65, h * 0.45, h * 0.65), cap, 0.0, 0, 0, -0.01)
		_protos["shroom%d" % i] = kit.commit()
	for i in 2:  # hojas y nenúfares flotando
		var kit := Kit.new()
		kit.rng.seed = 241 + i
		for k in 3 + i:
			var p := Vector3(kit.rng.randfn(0.0, 0.22), 0.0, kit.rng.randfn(0.0, 0.22))
			var r := kit.rng.randf_range(0.07, 0.15)
			var pad: Array = [p]
			for s in 8:
				var b := 0.35 + TAU * s / 8.0 * 0.9
				pad.append(p + Vector3(cos(b) * r, 0.0, sin(b) * r))
			kit.leaf(pad, Vector3.UP, LEAF_LIGHT if k % 3 else Color("e24535"), Kit.Kind.PLANT, false)
		_protos["lily%d" % i] = kit.commit()
	var stump := Kit.new()
	stump.cyl(Vector3.ZERO, 0.34, 0.26, 0.4, WOOD, 9)
	stump.cyl(Vector3(0, 0.4, 0), 0.22, 0.22, 0.015, WOOD_LIGHT, 9)
	stump.ball(Vector3(-0.2, 0.12, 0.16), Vector3(0.16, 0.12, 0.14), Color("7eae26"), 0.2)
	_protos["stump"] = stump.commit()


func _woods(view: Dictionary) -> void:
	var taken := {}  # casillas que ocupa otra cosa: campamentos, cascada
	for camp: Dictionary in view["camps"]:
		for p: Array in [camp["fire"], camp["banner"]] + camp["tents"] + camp["crates"]:
			var cell := Vector2i(floori(p[0] / 32.0), floori(p[1] / 32.0))
			for dr in range(-1, 2):
				for dc in range(-1, 2):
					taken[cell + Vector2i(dc, dr)] = true
	for object: Dictionary in view["objects"]:
		taken[Vector2i(floori(object["pos"][0] / 32.0), floori(object["pos"][1] / 32.0))] = true
	for spec: Dictionary in view["waterfalls"]:
		for dr in range(-3, 1):
			for dc in range(-2, int(spec["width"]) + 2):
				taken[Vector2i(spec["at"][0] + dc, spec["at"][1] + dr)] = true
	for r in range(-BORDER, _rows + BORDER):
		for c in range(-BORDER, _cols + BORDER):
			var cell := Vector2i(c, r)
			var center := Vector3((c + 0.5) * CELL, 0.0, (r + 0.5) * CELL)
			var jitter := Vector3(_rng.randf_range(-0.14, 0.14), 0.0, _rng.randf_range(-0.14, 0.14))
			if _walk(c, r):
				_meadow(c, r, center)
				continue
			if _kind(c, r) != TileGrid.WALL or taken.has(cell):
				continue
			var depth: int = _depth.get(cell, 99)
			if depth > DEEP:
				continue
			var behind := _behind(c, r)
			var turn := _rng.randf() * TAU
			var high := _noise.get_noise_2d(c, r)
			var tree := "forest2" if _rng.randf() < 0.025 else "forest%d" % (_rng.randi() % 2)
			var spaced := posmod(c * 2 + r, 5) == 0  # una rejilla suelta: un árbol cada cinco casillas
			var at := center + jitter
			if depth >= 6 and tree != "forest2":
				tree = tree.replace("forest", "forestfar")
			var extra := at + Vector3(_rng.randf_range(-0.35, 0.35), 0, _rng.randf_range(-0.35, 0.35))
			if depth == 1:
				# Primera fila: siempre algo macizo que llene la casilla.
				var roll := _rng.randf()
				if roll < 0.36:
					_place("patchbush%d" % int(high > 0.0), at, turn, _rng.randf_range(0.8, 1.05))
				elif roll < 0.56:
					_place("rock%d" % (_rng.randi() % 3), at, turn, _rng.randf_range(0.8, 1.2))
				elif roll < 0.72:
					_place("log%d" % (_rng.randi() % 2), at, turn, _rng.randf_range(0.85, 1.05))
				elif roll < 0.82:
					_place("stump", at, turn, _rng.randf_range(0.9, 1.3))
					_place("shroom%d" % (_rng.randi() % 2), at + Vector3(0.28, 0, 0.2), turn)
				else:  # arbolito: tronco que corta el paso, copa pequeña
					_place("forestfar%d" % (_rng.randi() % 2), at, turn, _rng.randf_range(0.42, 0.55))
				if _rng.randf() < 0.45:
					_place("patchtall" if _rng.randf() < 0.65 else "fern", extra, turn, _rng.randf_range(0.7, 1.1))
				if spaced and behind > 3:
					_place(tree, at, turn, _rng.randf_range(0.6, 0.8))
				continue
			if high > 0.38 and behind > 4:  # riscos
				if posmod(c + r * 2, 4) == 0:
					_crag(_fixed(at, turn), Vector3.ZERO, Vector3(0.75, _rng.randf_range(1.1, 2.2) * (1.0 + high), 0.7))
				continue
			var glade := high < -0.42 and depth <= 5  # claros dentro del bosque: hierba alta y helechos
			if not glade and (spaced or (posmod(c * 2 + r, 5) == 2 and depth > 3)):
				if behind <= 1:
					_place("patchbush%d" % int(high > 0.0), at, turn, _rng.randf_range(0.9, 1.15))
				else:
					var size := 0.42 if behind <= 3 else (0.64 if behind <= 5 else _rng.randf_range(0.76, 1.05))
					_place(tree, at, turn, size)
				continue
			var roll := _rng.randf()
			if depth <= 3 or glade:
				if roll < 0.3:
					_place("patchtall", at, turn, _rng.randf_range(0.8, 1.3))
				elif roll < 0.45:
					_place("fern", at, turn, _rng.randf_range(0.9, 1.5))
				elif roll < 0.52:
					_place("patchbush%d" % int(high > 0.0), at, turn, _rng.randf_range(0.8, 1.2))
				elif roll < 0.55:
					_place("log%d" % (_rng.randi() % 2), at, turn)


## El suelo por el que se anda: flores y setas pegadas al borde, el centro y el camino despejados.
func _meadow(c: int, r: int, center: Vector3) -> void:
	if _kind(c, r) != TileGrid.FLOOR:
		return
	var edge := false
	var near := false
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		edge = edge or _kind(c + d.x, r + d.y) == TileGrid.WALL
		near = near or _kind(c + d.x * 3, r + d.y * 3) == TileGrid.WALL
	var at := center + Vector3(_rng.randf_range(-0.3, 0.3), 0.0, _rng.randf_range(-0.3, 0.3))
	var roll := _rng.randf()
	if roll < (0.45 if edge else (0.12 if near else 0.025)):
		# Las matas sin flor (patch0) en el centro; las floridas, en el borde.
		_place("patch%d" % (_rng.randi() % 4 if edge or near else 0), at, _rng.randf() * TAU, _rng.randf_range(0.7, 1.1))
	elif edge and roll < 0.62:
		_place("patchtall", at, _rng.randf() * TAU, _rng.randf_range(0.5, 0.75))
	elif edge and roll < 0.66:
		_place("shroom%d" % (_rng.randi() % 2), at, _rng.randf() * TAU, _rng.randf_range(0.8, 1.2))


# ── Campamentos, objetos y salida ────────────────────────────────────────

func _camp(camp: Dictionary) -> void:
	var fire := _at(Vector2(camp["fire"][0], camp["fire"][1]))
	_fire_pit(fire, 0.3)
	add_child(_flame(fire + Vector3.UP * 0.1, FLAME, 1.0))
	_lamp(fire + Vector3.UP * 0.9, 3.5)
	_ashes(fire)
	for p: Array in camp["tents"]:
		var at := _at(Vector2(p[0], p[1]))
		var toward := fire - at
		_tent(at, atan2(toward.x, toward.z))
	var pole := _fixed(_at(Vector2(camp["banner"][0], camp["banner"][1])))
	pole.cyl(Vector3.ZERO, 0.08, 0.06, 2.0, WOOD, 7)
	pole.ball(Vector3(0, 2.05, 0), Vector3.ONE * 0.09, GOLD, 0.0, 1, Kit.Kind.METAL)
	pole.box(Vector3(0.26, 1.9, -0.26), Vector3(0.05, 0.05, 0.8), WOOD, Basis(Vector3.UP, PI / 4 * 3))
	var cloth := [Vector3(0, 1.88, 0), Vector3(0.55, 1.88, -0.55), Vector3(0.55, 0.95, -0.55), Vector3(0.28, 1.15, -0.28), Vector3(0, 0.95, 0)]
	pole.leaf(cloth, Vector3(1, 0.3, 1), ArtKit.PALETTE.foliage_red, Kit.Kind.PLAIN)
	# El cuervo: alas, cuerpo y pico, delante de la tela.
	var off := Vector3(0.015, 0, 0.015)
	for wing: Array in [[Vector3(0.28, 1.45, -0.28), Vector3(0.08, 1.68, -0.08), Vector3(0.14, 1.42, -0.14)],
			[Vector3(0.28, 1.45, -0.28), Vector3(0.48, 1.68, -0.48), Vector3(0.42, 1.42, -0.42)],
			[Vector3(0.2, 1.52, -0.2), Vector3(0.36, 1.52, -0.36), Vector3(0.28, 1.24, -0.28)]]:
		pole.leaf(wing.map(func(v: Vector3) -> Vector3: return v + off), Vector3(1, 0.3, 1), Color("2e141c"), Kit.Kind.PLAIN, false)
	if not (camp["sick"] as Array).is_empty():
		_sickbay(_at(Vector2(camp["sick"][0], camp["sick"][1])))
	for p: Array in camp["crates"]:
		var kit := _fixed(_at(Vector2(p[0], p[1])), 0.4)
		_camp_crate(kit, Vector3(0, 0.24, 0), 0.48)
		_camp_crate(kit, Vector3(0.06, 0.64, 0.03), 0.32)


## Los once enfermos, en jergones bajo un toldo caído: a cielo abierto para que se vean desde la cámara.
func _sickbay(at: Vector3) -> void:
	var back := _fixed(at + Vector3(0, 0, -2.5))
	for x: float in [-2.6, 0.0, 2.6]:
		back.cyl(Vector3(x, 0, 0), 0.07, 0.05, 1.5, WOOD, 6)
	back.box(Vector3(0, 1.1, -0.12), Vector3(5.2, 0.7, 0.05), Color("b9834a"), Basis(Vector3.RIGHT, -0.25))
	for i in 11:
		var spot := at + Vector3((i % 4 - 1.5) * 1.3 + (0.5 if i >= 8 else 0.0), 0, (i / 4 - 1) * 1.55)
		var kit := _fixed(spot, _rng.randf_range(-0.2, 0.2))
		var blanket := Color("8a6a9a") if i % 3 == 0 else (Color("6a8a9a") if i % 3 == 1 else Color("a08a62"))
		kit.box(Vector3(0, 0.05, 0), Vector3(0.66, 0.08, 1.3), Color("d8c48a"))
		kit.ball(Vector3(0, 0.18, 0.14), Vector3(0.27, 0.16, 0.5), blanket, 0.06, 1)
		kit.ball(Vector3(0, 0.2, -0.45), Vector3.ONE * 0.15, Color("e8b48c"), 0.0, 1)
		kit.box(Vector3(0, 0.25, -0.5), Vector3(0.2, 0.06, 0.14), Color("eef2f4"))  # paño en la frente
		if i % 4 == 2:
			_camp_crate(kit, Vector3(0.52, 0.12, -0.4), 0.2)


func _camp_crate(kit: Kit, at: Vector3, size: float) -> void:
	kit.box(at, Vector3.ONE * size, WOOD_LIGHT)
	for y: float in [-0.5, 0.5]:
		kit.box(at + Vector3(0, y * size, 0), Vector3(size * 1.08, size * 0.12, size * 1.08), WOOD)


func _tent(at: Vector3, turn: float) -> void:
	var kit := _fixed(at, turn)
	var canvas := Color("b9834a")
	var apex_front := Vector3(0, 1.35, 0.5)
	var apex_back := Vector3(0, 1.2, -0.65)
	for side: float in [-1.0, 1.0]:
		var normal := Vector3(side, 0.7, 0).normalized()
		kit.leaf([apex_front, apex_back, Vector3(side * 0.82, 0, -0.75), Vector3(side * 0.82, 0, 0.55)], normal, canvas if side > 0 else canvas.darkened(0.12), Kit.Kind.PLAIN)
		kit.leaf([apex_front + Vector3(0, 0, 0.02), Vector3(side * 0.82, 0, 0.57), Vector3(side * 0.38, 0, 0.57)], Vector3(0, 0.2, 1), canvas.darkened(0.06), Kit.Kind.PLAIN)
	kit.leaf([Vector3(-0.82, 0, -0.75), apex_back, Vector3(0.82, 0, -0.75)], Vector3(0, 0.3, -1), canvas.darkened(0.2), Kit.Kind.PLAIN)
	kit.leaf([Vector3(-0.4, 0.02, 0.45), Vector3(0, 0.95, 0.46), Vector3(0.4, 0.02, 0.45)], Vector3(0, 0, 1), Color("2e141c"), Kit.Kind.PLAIN, false)
	kit.box(Vector3(0, 1.36, -0.08), Vector3(0.09, 0.09, 1.3), WOOD, Basis(Vector3.RIGHT, -0.13))


## Tierra pisada alrededor de un fuego.
func _ashes(at: Vector3) -> void:
	var kit := _fixed(at)
	var ring: Array = []
	for i in 14:
		ring.append(Vector3(cos(TAU * i / 14.0), 0, sin(TAU * i / 14.0)) * _rng.randf_range(0.55, 0.75) + Vector3(0, 0.012, 0))
	kit.leaf(ring, Vector3.UP, Color("8a6a45"), Kit.Kind.PLAIN, false)


func _fire_pit(at: Vector3, radius: float) -> void:
	var kit := _fixed(at)
	for i in 9:
		var a := TAU * i / 9.0
		kit.ball(Vector3(cos(a) * radius, 0.05, sin(a) * radius), Vector3(0.09, 0.07, 0.09), STONE.lerp(STONE_LIGHT, _rng.randf()), 0.15)
	for i in 3:
		kit.cyl(Vector3(cos(i * 2.1) * 0.22, 0.03, sin(i * 2.1) * 0.22), 0.05, 0.04, 0.4, WOOD, 6, 0,
				Basis(Vector3(-sin(i * 2.1), 0, cos(i * 2.1)), 1.15))


func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


## Llama que late (nodo propio: se enciende y se apaga).
func _flame(at: Vector3, color: Color, size: float) -> Node3D:
	var kit := Kit.new()
	for i in 7:
		var a := TAU * i / 7.0
		var out := Vector3(cos(a), 0, sin(a))
		var tall := 0.24 + 0.14 * float((i * 3) % 4) / 3.0
		kit.cyl(out * 0.11, 0.075, 0.0, tall, color, 5, Kit.Kind.GLOW, Basis(out.cross(Vector3.UP), -0.22))
	kit.cyl(Vector3.ZERO, 0.12, 0.0, 0.52, color.lightened(0.15), 6, Kit.Kind.GLOW, Basis(Vector3.RIGHT, 0.08))
	for spot: Vector3 in [Vector3(0.05, 0.02, 0.07), Vector3(-0.06, 0.02, 0.03)]:
		kit.cyl(spot, 0.065, 0.0, 0.24, color.lightened(0.6), 5, Kit.Kind.GLOW)
	for spot: Vector3 in [Vector3(0.1, 0.62, 0.0), Vector3(-0.08, 0.76, 0.05), Vector3(0.02, 0.9, -0.06)]:
		kit.ball(spot, Vector3.ONE * 0.022, color.lightened(0.3), 0.0, 0, Kit.Kind.GLOW)
	var out_node := _solo(kit, false)
	out_node.position = at
	out_node.scale = Vector3.ONE * size
	_flames.append(out_node)
	remove_child(out_node)
	return out_node


func _solo(kit: Kit, shadows := true) -> MeshInstance3D:
	return _instance(kit.commit(), shadows)


## Cosas que se usan: cada una con su nodo (cambia al usarla) y una señal flotante de su color.
func _object(object: Dictionary) -> void:
	var at := _at(Vector2(object["pos"][0], object["pos"][1]))
	var closed: Node3D = null
	var open: Node3D = null
	var mark := Color.TRANSPARENT
	var height := 1.25
	match String(object["kind"]):
		"chest":
			closed = _chest(at, false)
			open = _chest(at, true)
			mark = ArtKit.PALETTE.gold
		"ore":
			var base := _fixed(at)
			_rock(base, Vector3.ZERO, 0.4)
			_rock(base, Vector3(-0.3, 0, 0.2), 0.2)
			var kit := Kit.new()
			for i in 6:
				var a := TAU * i / 6.0 + 0.4
				var spot := Vector3(cos(a) * 0.22, 0.28 + (0.12 if i % 2 else 0.0), sin(a) * 0.22)
				kit.cyl(spot, 0.085, 0.0, 0.3, Color("ff8a3c"), 5, Kit.Kind.GLOW if i % 3 == 0 else Kit.Kind.METAL,
						Basis(Vector3(-sin(a), 0, cos(a)), -0.6))
			closed = _solo(kit)
			closed.position = at
			mark = Color("ff8a3c")
		"herb":
			var kit := Kit.new()
			kit.rng.seed = 5
			for i in 9:
				var a := TAU * i / 9.0
				var spot := Vector3(cos(a), 0, sin(a)) * (0.24 if i % 2 else 0.1)
				_tuft(kit, spot, 1.3, Color("3fae8a"))
				_bloom(kit, spot + Vector3(0, kit.rng.randf_range(0.26, 0.42), 0), 0.1, ArtKit.PALETTE.holy)
			closed = _solo(kit, false)
			closed.position = at
			var cut := _fixed(at)
			_tuft(cut, Vector3.ZERO, 0.8, Color("3fae8a"))
			mark = ArtKit.PALETTE.holy
		"wood":
			var kit := Kit.new()
			kit.cyl(Vector3.ZERO, 0.3, 0.2, 0.3, WOOD_LIGHT, 9)
			kit.cyl(Vector3(0, 0.25, 0), 0.2, 0.15, 1.3, Color("c9a36a"), 9)
			for y: float in [0.55, 1.0]:
				kit.cyl(Vector3(0, y, 0), 0.215, 0.205, 0.07, WOOD, 9)
			kit.box(Vector3(0.3, 0.86, 0.3), Vector3(0.06, 0.06, 0.6), WOOD_LIGHT, Basis(Vector3.UP, PI / 4) * Basis(Vector3.RIGHT, 0.5))
			kit.box(Vector3(0.15, 0.73, 0.15), Vector3(0.07, 0.26, 0.2), STONE_LIGHT, Basis(Vector3.UP, PI / 4), Kit.Kind.METAL)
			for clump: Array in [[0.0, 1.85, 0.0, 0.55], [0.35, 1.6, 0.15, 0.34], [-0.3, 1.66, -0.1, 0.36]]:
				kit.ball(Vector3(clump[0], clump[1], clump[2]), Vector3.ONE * float(clump[3]), Color("8eca37"), 0.16, 1)
			closed = _solo(kit)
			closed.position = at
			var stump := Kit.new()
			stump.cyl(Vector3.ZERO, 0.3, 0.2, 0.3, WOOD_LIGHT, 9)
			stump.cyl(Vector3(0, 0.3, 0), 0.19, 0.19, 0.02, Color("e6d2a6"), 9)
			open = _solo(stump)
			open.position = at
			mark = Color("d8ff7a")
			height = 2.6
		"note":
			var kit := _fixed(at, PI / 4)
			kit.cyl(Vector3.ZERO, 0.07, 0.06, 0.8, WOOD, 7)
			kit.box(Vector3(0, 0.82, 0.02), Vector3(0.56, 0.42, 0.07), WOOD_LIGHT)
			kit.box(Vector3(0.02, 0.82, 0.065), Vector3(0.34, 0.3, 0.02), ArtKit.PALETTE.flower_white, Basis(Vector3.BACK, 0.08))
			kit.ball(Vector3(0.02, 0.95, 0.09), Vector3.ONE * 0.035, ArtKit.PALETTE.accent)
			mark = ArtKit.PALETTE.flower_white
		"npc":
			mark = ArtKit.PALETTE.fx_core
			height = 2.1
		"captain":
			mark = ArtKit.PALETTE.fx_core
			height = 2.3
		"clue", "choice":
			mark = Color("ff6a4d")
			var look := String(object["look"])
			height = 1.75 if look.begins_with("cage") or look == "marker" or look == "keys" else 1.35
			var variant := _variant(object)
			closed = _mission_prop(at, look, variant, false)
			open = _mission_prop(at, look, variant, true)
			if open == null:
				open = Node3D.new()
				add_child(open)
		"bonfire":
			# Hoguera de descanso: brocal de piedra, más alta que un fuego de bandidos, y llama celeste al encenderla.
			var kit := _fixed(at)
			kit.cyl(Vector3.ZERO, 0.34, 0.28, 0.16, STONE, 10)
			for i in 8:
				var a := TAU * i / 8.0
				kit.box(Vector3(cos(a) * 0.3, 0.22, sin(a) * 0.3), Vector3(0.13, 0.17, 0.1), STONE_LIGHT, Basis(Vector3.UP, -a - PI / 2))
			kit.cyl(Vector3(0, 0.1, 0), 0.028, 0.028, 1.05, IRON, 6, Kit.Kind.METAL, Basis(Vector3.BACK, 0.12))
			kit.box(Vector3(-0.11, 0.93, 0), Vector3(0.28, 0.05, 0.06), GOLD, Basis(Vector3.BACK, 0.12), Kit.Kind.METAL)
			var lit := Node3D.new()
			add_child(lit)
			var flame := _flame(at + Vector3.UP * 0.2, ArtKit.PALETTE.holy_deep, 0.85)
			lit.add_child(flame)
			var light := OmniLight3D.new()
			light.position = at + Vector3.UP * 0.9
			light.omni_range = 3.0
			light.light_color = ArtKit.PALETTE.holy
			light.light_energy = 1.2
			lit.add_child(light)
			lit.visible = false
			open = lit
			mark = ArtKit.PALETTE.holy
			height = 1.6
		"entrance":
			var kit := _fixed(at, PI / 4)
			kit.cyl(Vector3.ZERO, 0.08, 0.07, 1.1, WOOD, 7)
			kit.box(Vector3(-0.12, 1.0, 0), Vector3(0.72, 0.24, 0.07), WOOD_LIGHT)
			kit.leaf([Vector3(-0.48, 1.16, 0), Vector3(-0.72, 1.0, 0), Vector3(-0.48, 0.84, 0)], Vector3.BACK, WOOD_LIGHT, Kit.Kind.PLAIN)
			mark = ArtKit.PALETTE.fx_core
			height = 1.6
	var index := -1
	if mark.a > 0.0:
		index = _add_mark(at + Vector3.UP * height, mark)
	if open != null:
		open.visible = false
	_objects[int(object["id"])] = {"look": String(object.get("look", "")), "open": open, "closed": closed, "done": false, "on": true, "at": at,
			"mark": index if object["kind"] != "bonfire" else -1}


func _add_mark(at: Vector3, color: Color) -> int:
	var index := _mark_spots.size()
	if not _free_marks.is_empty():
		index = _free_marks.pop_back()
		_mark_spots[index] = [at, color, true]
	else:
		_mark_spots.append([at, color, true])
	if index < _marks.instance_count:  # antes de _make_marks no hay instancias
		_marks.set_instance_color(index, color)
	return index


## Aparece a media partida: entra creciendo.
func add_object(object: Dictionary) -> void:
	remove_object(int(object["id"]))
	_object(object)
	var made: Dictionary = _objects[int(object["id"])]
	if made["closed"] != null:
		var node: Node3D = made["closed"]
		node.scale = Vector3.ONE * 0.05
		node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func remove_object(id: int) -> void:
	var object: Dictionary = _objects.get(id, {})
	if object.is_empty():
		return
	for node: Node3D in [object["open"], object["closed"]]:
		if node != null:
			node.queue_free()
	var index: int = object["mark"]
	if index >= 0:
		_mark_spots[index][2] = false
		_free_marks.append(index)
	_objects.erase(id)


## El objeto `look` de una misión, o null si usado no queda nada.
func _mission_prop(at: Vector3, look: String, variant: String, used: bool) -> Node3D:
	var kit := Kit.new()
	if not Props.prop(kit, look, variant, used) or kit.is_empty():
		return null
	var node := _solo(kit)
	node.position = at
	return node


## El servidor no manda qué piedra es cada mojón: sale de su casilla en los datos (no revela ningún orden).
## ponytail: si el servidor llega a mandar "variant" en el objeto, manda ese.
func _variant(object: Dictionary) -> String:
	if object.has("variant"):
		return String(object["variant"])
	if String(object["look"]) != "marker":
		return ""
	return _variants.get(Vector2i(floori(object["pos"][0] / 32.0), floori(object["pos"][1] / 32.0)), "muescas")


func _read_variants() -> void:
	var path := "res://data/floors/floor_%02d_missions.json" % 1
	if not FileAccess.file_exists(path):
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var lists: Array = [(data.get("secret", {}) as Dictionary).get("steps", [])]
	for side: Dictionary in (data.get("sides", {}) as Dictionary).values():
		lists.append(side["steps"])
	for steps: Array in lists:
		for step: Dictionary in steps:
			for item: Dictionary in step.get("items", []):
				var clue := String(item.get("clue", ""))
				if item.get("look", "") != "marker" or not item["at"] is Array:
					continue
				var variant := "suelta" if clue.begins_with("beno") else (clue.trim_prefix("mojon_") if clue.begins_with("mojon_") else "muescas")
				_variants[Vector2i(int(item["at"][0]), int(item["at"][1]))] = variant


func _chest(at: Vector3, opened: bool) -> Node3D:
	var kit := Kit.new()
	kit.box(Vector3(0, 0.18, 0), Vector3(0.7, 0.36, 0.46), WOOD_LIGHT)
	for x: float in [-0.28, 0.28]:
		kit.box(Vector3(x, 0.19, 0), Vector3(0.09, 0.4, 0.5), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
	var hinge := Vector3(0, 0.36, -0.23)
	var lid := Basis(Vector3.RIGHT, -1.9 if opened else 0.0)
	kit.box(hinge + lid * Vector3(0, 0.08, 0.23), Vector3(0.72, 0.17, 0.48), WOOD, lid)
	for x: float in [-0.28, 0.28]:
		kit.box(hinge + lid * Vector3(x, 0.09, 0.23), Vector3(0.1, 0.19, 0.5), GOLD, lid, Kit.Kind.METAL)
	kit.box(Vector3(0, 0.3, 0.245), Vector3(0.13, 0.15, 0.04), GOLD, Basis.IDENTITY, Kit.Kind.METAL)
	if opened:
		kit.box(Vector3(0, 0.355, 0), Vector3(0.6, 0.02, 0.36), Color("2e141c"))
	var out := _solo(kit)
	out.position = at
	out.rotation.y = PI / 6
	return out


## Arco de piedra por el que se sube al piso siguiente.
func _exit_arch(at: Vector3) -> void:
	var kit := _fixed(at, PI / 4)
	for side: float in [-1.0, 1.0]:
		for i in 5:
			kit.box(Vector3(side * 0.95, 0.2 + i * 0.4, 0), Vector3(0.42 - 0.02 * i, 0.38, 0.42), STONE.lerp(STONE_LIGHT, _rng.randf()))
	for i in 7:
		var a := PI * i / 6.0
		kit.box(Vector3(-cos(a) * 0.95, 2.1 + sin(a) * 0.55, 0), Vector3(0.44, 0.34, 0.44), STONE_LIGHT, Basis(Vector3.BACK, PI / 2 - a))
	kit.box(Vector3(0, 2.68, 0.2), Vector3(0.24, 0.28, 0.1), GLASS, Basis(Vector3.BACK, PI / 4), Kit.Kind.GLOW)
	for i in 3:
		kit.cyl(Vector3(0, 0.0, 0), 0.8 - i * 0.18, 0.76 - i * 0.18, 0.025 + i * 0.008, STONE_LIGHT if i % 2 == 0 else STONE, 24)


## Rombos flotantes sobre lo que se puede usar.
func _make_marks() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.11
	mesh.height = 0.3
	mesh.radial_segments = 4
	mesh.rings = 1
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	_marks.use_colors = true
	_marks.mesh = mesh
	_marks.instance_count = _mark_spots.size() + SPARE_MARKS
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	for i in _marks.instance_count:
		_marks.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
	for i in _mark_spots.size():
		_marks.set_instance_color(i, _mark_spots[i][1])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = _marks
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-10, 0, -10), Vector3(_cols * CELL + 20, 5, _rows * CELL + 20))
	add_child(instance)


# ── Color del piso ───────────────────────────────────────────────────────

## Un bosque apagado o teñido: se repintan los colores ya puestos en las mallas.
func _grade() -> void:
	if is_equal_approx(float(theme.get("vivid", 1.0)), 1.0) and String(theme.get("tint", "ffffff")) == "ffffff":
		return
	for key: Vector2i in _chunks:
		var kit: Kit = _chunks[key]
		kit._c = _graded(kit._c)
	for name: String in _protos:
		var mesh: ArrayMesh = _protos[name]
		var arrays := mesh.surface_get_arrays(0)
		arrays[Mesh.ARRAY_CUSTOM2] = _graded(arrays[Mesh.ARRAY_CUSTOM2])
		mesh.clear_surfaces()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)


func _graded(data: PackedFloat32Array) -> PackedFloat32Array:
	for i in range(0, data.size(), 4):
		var color := _tone(Color(data[i], data[i + 1], data[i + 2]).linear_to_srgb()).srgb_to_linear()
		data[i] = color.r
		data[i + 1] = color.g
		data[i + 2] = color.b
	return data
