class_name CombatFx
extends Node3D
## Efectos de combate de la arena y el duelo: tajos, chispas, números, contador de golpes y temblor.
## Solo dibuja lo que cuentan los eventos del servidor. Las mallas se comparten y los nodos se reciclan.

const PX := 1.0 / 40.0
const SLASH := preload("res://client/fx/slash.gdshader")
const MAX_PIECES := 260   # por tipo de material; al llenarse se reutiliza la más vieja
const MAX_LABELS := 32
const COMBO_RESET := 1.5

# --- Aspecto: todos los colores, aquí (para cambiar de estilo de arte sin tocar la lógica) ---
const GOLD := Color(1.0, 0.82, 0.22)
const ORANGE := Color(1.0, 0.58, 0.08)
const STEEL := Color(0.45, 0.8, 1.0)
const WHITE := Color.WHITE
const M1_FINISH := Color(1.0, 0.66, 0.12)
const M1_FINISH_EDGE := Color(1, 0.97, 0.8)
const M1_FINISH_UNDER := Color(1.0, 0.35, 0.05, 0.8)
const HEAVY := Color(1.0, 0.36, 0.05)
const HEAVY_EDGE := Color(1, 0.9, 0.45)
const HEAVY_UNDER := Color(0.85, 0.12, 0.05, 0.85)
const HEAVY_SHARD := Color(0.95, 0.55, 0.15)
const HIT := Color(1.0, 0.93, 0.6)
const HURT_FLASH := Color(1.0, 0.2, 0.1)
const HURT_SPARK := Color(1.0, 0.25, 0.15)
const HURT_NUMBER := Color(1.0, 0.22, 0.18)
const BLOCK_FILL := Color(0.25, 0.65, 1.0, 0.55)
const BLOCK_LINE := Color(0.8, 0.95, 1.0, 1.0)
const BLOCK_SPARK := Color(0.6, 0.85, 1.0)
const PARRY := Color(1.0, 0.95, 0.65)
const STREAK := Color(0.45, 0.75, 1.0, 0.9)
const STREAK_ALT := Color(1, 1, 1, 0.8)
const DUST := Color(0.75, 0.68, 0.5, 0.7)
const CHARGE_FLASH := Color(0.7, 0.9, 1.0)
const CHARGE_SHARD := Color(0.7, 0.75, 0.8)
const CRY_FLASH := Color(1.0, 0.7, 0.2)
const CRY_AURA := Color(1.0, 0.5, 0.1, 0.55)
const ROCK := Color(0.82, 0.62, 0.32)
const WAVE_FRONT := Color(1.0, 0.75, 0.25, 0.9)
const WAVE_DUST := Color(1.0, 0.85, 0.5, 0.7)
const ULT_DISC := Color(1.0, 0.5, 0.08, 0.75)
const ULT_PILLAR := Color(1.0, 0.72, 0.2, 0.55)
const ULT_FLASH := Color(1.0, 0.85, 0.45)
const ULT_ROCK := Color(0.55, 0.36, 0.22)
const ULT_BURN := Color(1.0, 0.35, 0.05, 0.6)
const TEXT_OUTLINE := Color(0.08, 0.04, 0.02)
const COMBO_OUTLINE := Color(0.22, 0.09, 0.0)
const CRY_WAVE := Color(1.0, 0.45, 0.08)
const FLAME := Color(1.0, 0.3, 0.05)

## Pieza reciclable: una malla con su propio material, animada a mano.
class Piece:
	var node: MeshInstance3D
	var material: Material
	var age := 0.0
	var life := 0.0
	var delay := 0.0
	var velocity := Vector3.ZERO
	var gravity := 0.0
	var size_from := Vector3.ONE
	var size_to := Vector3.ONE
	var color := Color.WHITE
	var sweep := 0.0  # segundos que tarda el tajo en recorrer el arco (solo estelas)
	var hold := 0.3   # fracción de la vida antes de empezar a desvanecerse


class Text:
	var node: Label3D
	var age := 0.0
	var life := 0.0
	var from := Vector3.ZERO
	var drift := Vector3.ZERO
	var color := Color.WHITE
	var size := 1.0


var _pools := {"add": [], "mix": [], "top": [], "slash": []}
var _next := {"add": 0, "mix": 0, "top": 0, "slash": 0}
var _meshes := {}
var _texts: Array[Text] = []
var _next_text := 0
var _font := FontVariation.new()
var _view := Basis(Vector3.UP, deg_to_rad(45.0)) * Basis(Vector3.RIGHT, deg_to_rad(-35.264))  # la cámara fija
var _rng := RandomNumberGenerator.new()  # solo presentación

var _ribbon := MeshInstance3D.new()
var _ribbon_materials: Array[ShaderMaterial] = []
var _blades: Array[Dictionary] = []
var _swords := {}  # fighter -> puntos (ángulo, altura) del corte en curso
var _combo: Label3D
var _combo_target: Node3D
var _combo_hits := 0
var _combo_total := 0.0
var _combo_left := 0.0
var _shake := 0.0
var _shake_time := 0.0


func _ready() -> void:
	_ribbon.mesh = ImmediateMesh.new()
	_ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ribbon)
	for i in 4:
		var material := ShaderMaterial.new()
		material.shader = SLASH
		_ribbon_materials.append(material)
	_rng.randomize()
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 1.1
	_combo = _label(150, 40)
	_combo.visible = false


# --- Lo que pide el cliente --------------------------------------------------

## El golpe de una habilidad cae ahora. `event` es el "strike" del servidor.
func strike(event: Dictionary, fighter: Node3D) -> void:
	var at := Vector3(event["pos"][0] * PX, event["z"] * PX, event["pos"][1] * PX)
	var from := Vector3(event["from"][0] * PX, at.y, event["from"][1] * PX)
	var dir := Vector3(event["dir"][0], 0, event["dir"][1]).normalized()
	var reach: float = event["range"] * PX
	var arc: float = event["arc"]
	match String(event["slot"]):
		"M1":
			if event["combo"] == 2:  # remate
				_blade(fighter, reach * 1.08, 0.35, M1_FINISH, M1_FINISH_EDGE, 0.26)
				_sparks(at + dir * reach * 0.8 + Vector3.UP * 0.9, GOLD, 8, 4.0, 0.9)
			else:
				_blade(fighter, reach, 0.45, STEEL, WHITE, 0.2)
		"M2":
			_blade(fighter, reach * 1.15, 0.2, HEAVY, HEAVY_EDGE, 0.4)
			var tip := at + dir * reach * 0.75
			_ring(tip, 0.2, 1.5, ORANGE, 0.35)
			_shards(tip, 9, 1.1, HEAVY_SHARD)
			_sparks(tip + Vector3.UP * 0.3, GOLD, 16, 6.0, 1.2)
			shake(0.07)
		"ULTIMATE":
			_ultimate(at, reach, event["zone_radius"] * PX, event["zone_time"])
		_:
			match String(event["id"]):
				"charge":
					_charge(from, at, maxf(reach, 1.0))
				"war_cry":
					_war_cry(at, fighter)
				"shockwave":
					_shockwave(at, dir, reach, event["width"] * PX)
				_:
					if event["shape"] in ["cone", "circle"]:
						_slash(at + Vector3.UP, dir, reach, arc, 0.45, STEEL, WHITE, false, 0.09, 0.3, 0.1)


## Aviso corto sobre un personaje ("¡Interrumpido!").
func note(at: Vector3, text: String) -> void:
	_number(at + Vector3.UP * 2.5, text, GOLD, 0.8)


## Estela que sigue a la espada de verdad: ángulo y altura de la punta, alcance del golpe.
func _blade(fighter: Node3D, reach: float, inner: float, color: Color, edge: Color, life: float) -> void:
	_blades.append({"fighter": fighter, "reach": reach, "inner": inner, "color": color, "edge": edge, "life": life,
			"age": 0.0, "points": _swords.get(fighter, []).duplicate()})


## Cada cuadro: guarda por dónde pasa cada espada mientras corta y redibuja las estelas.
func _update_blades(delta: float) -> void:
	for fighter: Node3D in _swords.keys():
		if not is_instance_valid(fighter):
			_swords.erase(fighter)
	for child in get_parent().get_children():
		var fighter := child as Fighter
		if fighter == null or fighter.sword == null:
			continue
		if fighter.swinging():
			var local := fighter.sword.global_transform * Vector3(0, 0.85, 0) - fighter.global_position
			var sample := Vector3(atan2(local.x, local.z), clampf(local.y, 0.35, 1.9), 0)
			var points: Array = _swords.get(fighter, [])
			points.append(sample)
			_swords[fighter] = points
		else:
			_swords.erase(fighter)
	var mesh := _ribbon.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var index := 0
	for blade: Dictionary in _blades.duplicate():
		blade["age"] += delta
		var fighter: Node3D = blade["fighter"]
		if blade["age"] >= blade["life"] or not is_instance_valid(fighter):
			_blades.erase(blade)
			continue
		if _swords.has(fighter):
			blade["points"] = _swords[fighter].duplicate()
		var points: Array = blade["points"]
		if points.size() < 2 or index >= _ribbon_materials.size():
			continue
		var material: ShaderMaterial = _ribbon_materials[index]
		material.set_shader_parameter("color", blade["color"])
		material.set_shader_parameter("edge", blade["edge"])
		material.set_shader_parameter("head", 1.0)
		material.set_shader_parameter("trail", 1.05)
		material.set_shader_parameter("fade", clampf((1.0 - blade["age"] / blade["life"]) / 0.6, 0.0, 1.0))
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
		var steps := (points.size() - 1) * 6
		for i in steps + 1:
			var at := float(i) / 6.0
			var a := int(minf(at, points.size() - 2))
			var angle := lerp_angle(points[a].x, points[a + 1].x, at - a)
			var height := lerpf(points[a].y, points[a + 1].y, at - a)
			var out := Vector3(sin(angle), 0, cos(angle)) * float(blade["reach"])
			for v: float in [0.0, 1.0]:
				mesh.surface_set_uv(Vector2(float(i) / steps, v))
				mesh.surface_add_vertex(fighter.position + Vector3.UP * height + out * lerpf(blade["inner"], 1.0, v))
		mesh.surface_end()
		index += 1


## Impacto de un golpe propio sobre `target`; `from` es donde está quien pega.
func hit(target: Node3D, from: Vector3, damage: float, critical: bool, heavy: bool) -> void:
	if damage <= 0.0:
		return
	var toward := from - target.position
	toward.y = 0.0
	var contact := target.position + toward.normalized() * 0.3 + Vector3.UP * 1.15
	var color := ORANGE if critical else HIT
	var big := 1.6 if critical or heavy else 1.0
	_flash(contact, 0.75 * big, color)
	_sparks(contact, color, int(9 * big), 4.5 * big, big)
	_number(target.position + Vector3.UP * 2.0, str(int(round(damage))) + ("!" if critical else ""),
			ORANGE if critical else WHITE, 1.6 if critical else (1.3 if heavy else 1.0))
	_count(target, damage)
	if critical or heavy:
		shake(0.09 if critical and heavy else 0.06)


func hurt(at: Vector3, amount: float) -> void:
	if amount <= 0.0:
		return
	var contact := at + Vector3.UP * 1.1
	_flash(contact, 0.7, HURT_FLASH)
	_sparks(contact, HURT_SPARK, 8, 3.5, 1.0)
	_number(at + Vector3.UP * 1.9, str(int(round(amount))), HURT_NUMBER, 1.1)


## Golpe parado con el escudo: un hexágono azul del lado de donde venía.
func block(at: Vector3, source: Vector3) -> void:
	var dir := _flat_dir(at, source)
	var center := at + dir * 0.6 + Vector3.UP * 1.1
	var facing := Basis(Vector3.UP, atan2(dir.x, dir.z))
	for layer: Array in [["hex", 0.75, BLOCK_FILL], ["hexline", 0.85, BLOCK_LINE]]:
		var piece := _piece("top", _mesh(layer[0]), center, layer[2], 0.3)
		piece.node.basis = facing
		piece.size_from = Vector3.ONE * layer[1] * 0.6
		piece.size_to = Vector3.ONE * layer[1]
	_sparks(center, BLOCK_SPARK, 10, 4.0, 0.9)


## Parry: estrella blanca, doble anillo y lluvia de chispas doradas.
func parry(at: Vector3, source: Vector3) -> void:
	var dir := _flat_dir(at, source)
	var center := at + dir * 0.6 + Vector3.UP * 1.2
	_flash(center, 1.7, PARRY)
	_ring(at, 0.3, 1.9, GOLD, 0.35)
	_ring(at, 0.2, 1.2, WHITE, 0.25)
	_sparks(center, GOLD, 22, 7.0, 1.3)
	_number(at + Vector3.UP * 2.3, "¡PARRY!", GOLD, 1.2)
	shake(0.05)


## Temblor pequeño de cámara (metros).
func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


## Desplazamiento de la vista en este cuadro; se aplica a h_offset / v_offset, sin tocar el apuntado.
func shake_offset() -> Vector2:
	if _shake <= 0.001:
		return Vector2.ZERO
	return Vector2(sin(_shake_time * 83.0), cos(_shake_time * 67.0)) * _shake


# --- Habilidades -------------------------------------------------------------

func _charge(from: Vector3, to: Vector3, reach: float) -> void:
	var path := to - from
	var length := path.length()
	if length > 0.2:
		var dir := path / length
		var side := dir.cross(Vector3.UP)
		for i in 7:  # estelas de velocidad a distintas alturas
			var offset := side * _rng.randf_range(-0.45, 0.45) + Vector3.UP * _rng.randf_range(0.3, 1.5)
			var streak := _piece("add", _mesh("box"), from + path * 0.5 + offset,
					STREAK if i % 2 else STREAK_ALT, 0.35)
			streak.node.basis = Basis.looking_at(dir)
			streak.size_from = Vector3(0.07, 0.07, length * _rng.randf_range(0.6, 1.0))
			streak.size_to = Vector3(0.01, 0.01, length * 0.3)
		for i in 5:  # polvo por el camino
			_ring(from + path * (i / 5.0), 0.1, 0.55, DUST, 0.4)
	_ring(to, 0.3, reach * 1.5, STEEL, 0.35)
	_ring(to, 0.2, reach, WHITE, 0.25)
	_flash(to + Vector3.UP * 0.6, 1.3, CHARGE_FLASH)
	_shards(to, 7, reach * 0.8, CHARGE_SHARD)


func _war_cry(at: Vector3, fighter: Node3D) -> void:
	for i in 3:
		var wave := _ring(at + Vector3.UP * (0.05 + i * 0.01), 0.3, 2.6 - i * 0.35, CRY_WAVE.lerp(GOLD, i * 0.4), 0.5)
		wave.delay = i * 0.09
	_flash(at + Vector3.UP * 1.5, 1.6, CRY_FLASH)
	for i in 18:  # lenguas de furia subiendo alrededor
		var angle := TAU * i / 18.0
		var streak := _piece("add", _mesh("box"), at + Vector3(cos(angle) * 0.65, _rng.randf_range(0.1, 0.8), sin(angle) * 0.65),
				CRY_WAVE.lerp(GOLD, _rng.randf()), _rng.randf_range(0.4, 0.7))
		streak.delay = _rng.randf_range(0.0, 0.25)
		streak.velocity = Vector3.UP * _rng.randf_range(1.8, 3.2)
		streak.size_from = Vector3(0.08, 0.6, 0.08)
		streak.size_to = Vector3(0.02, 0.25, 0.02)
	_number(at + Vector3.UP * 2.4, "¡GRITO!", ORANGE, 1.1)
	# Aura mientras dura la mejora (6 s): anillos que siguen al guerrero.
	for i in 12:
		var aura := _ring(Vector3.ZERO, 0.75, 0.45, CRY_AURA, 0.6, fighter)
		aura.delay = 0.4 + i * 0.47


func _shockwave(at: Vector3, dir: Vector3, reach: float, width: float) -> void:
	var side := dir.cross(Vector3.UP)
	var steps := 9
	for i in steps:
		var along := reach * (i + 1) / steps
		var delay := i * 0.022
		var spot := at + dir * along
		for k: float in [-0.5, 0.0, 0.5]:  # picos de roca que brotan
			var height := _rng.randf_range(0.45, 0.8) * (1.0 if k == 0.0 else 0.7)
			var rock := _piece("mix", _mesh("spike"), spot + side * k * width * 0.8, ROCK, 0.5)
			rock.delay = delay
			rock.hold = 0.55
			rock.node.basis = Basis(dir, _rng.randf_range(-0.3, 0.3)) * Basis(side, -0.35)
			rock.size_from = Vector3(0.18, 0.05, 0.18)
			rock.size_to = Vector3(0.28, height, 0.28)
		var front := _piece("add", _mesh("chevron"), spot + Vector3.UP * 0.35, WAVE_FRONT, 0.22)
		front.delay = delay
		front.node.basis = Basis(Vector3.UP, atan2(dir.x, dir.z))
		front.size_from = Vector3(width * 0.8, 1, 0.6)
		front.size_to = Vector3(width * 1.2, 1, 0.6)
		var dust := _ring(spot, 0.1, width * 0.55, WAVE_DUST, 0.35)
		dust.delay = delay


func _ultimate(at: Vector3, reach: float, zone: float, zone_time: float) -> void:
	_ring(at, 0.3, reach * 2.0, GOLD, 0.55)
	_ring(at + Vector3.UP * 0.02, 0.2, reach * 1.35, WHITE, 0.4)
	var disc := _piece("add", _mesh("disc"), at + Vector3.UP * 0.05, ULT_DISC, 0.5)
	disc.size_from = Vector3.ONE * reach * 0.5
	disc.size_to = Vector3.ONE * reach * 1.2
	var pillar := _piece("add", _mesh("tube"), at + Vector3.UP * 2.5, ULT_PILLAR, 0.45)
	pillar.size_from = Vector3(reach * 0.55, 5.0, reach * 0.55)
	pillar.size_to = Vector3(0.05, 5.0, 0.05)
	_flash(at + Vector3.UP * 1.0, 3.0, ULT_FLASH)
	for i in 14:
		var angle := TAU * i / 14.0 + _rng.randf_range(-0.15, 0.15)
		var out := Vector3(cos(angle), 0, sin(angle))
		var rock := _piece("mix", _mesh("spike"), at + out * reach * _rng.randf_range(0.7, 1.0), ULT_ROCK, 0.9)
		rock.hold = 0.65
		rock.node.basis = Basis(out.cross(Vector3.UP), -0.5)
		rock.size_from = Vector3(0.2, 0.1, 0.2)
		rock.size_to = Vector3(0.42, _rng.randf_range(0.6, 1.2), 0.42)
	_sparks(at + Vector3.UP * 0.5, GOLD, 36, 8.0, 1.5)
	# Grieta de fuego: llamitas mientras la zona sigue haciendo daño.
	for i in int(zone_time * 22.0):
		var angle := _rng.randf() * TAU
		var spot := at + Vector3(cos(angle), 0, sin(angle)) * zone * sqrt(_rng.randf())
		var flame := _piece("add", _mesh("spike"), spot, Color(FLAME.lerp(GOLD, _rng.randf() * 0.5), 0.85), 0.55)
		flame.delay = i / 22.0
		flame.velocity = Vector3.UP * 0.5
		flame.size_from = Vector3(0.22, _rng.randf_range(0.3, 0.6), 0.22)
		flame.size_to = Vector3(0.04, 0.12, 0.04)
	var burn := _ring(at + Vector3.UP * 0.03, zone, zone, ULT_BURN, zone_time)
	burn.hold = 0.85
	shake(0.16)


# --- Piezas ------------------------------------------------------------------

func _slash(at: Vector3, dir: Vector3, reach: float, arc: float, inner: float, color: Color, edge: Color,
		reverse: bool, sweep: float, life: float, tilt: float) -> void:
	var piece := _piece("slash", _arc_mesh(arc, inner), at, color, life)
	piece.node.basis = Basis(dir, tilt) * Basis(Vector3.UP, atan2(dir.x, dir.z))
	piece.size_from = Vector3(reach * 0.9, 1, reach * 0.9)
	piece.size_to = Vector3(reach, 1, reach)
	piece.sweep = sweep
	piece.hold = 0.45
	var material := piece.material as ShaderMaterial
	material.set_shader_parameter("color", color)
	material.set_shader_parameter("edge", edge)
	material.set_shader_parameter("reverse", reverse)


## Anillo plano en el suelo que pasa de un radio a otro.
func _ring(at: Vector3, from: float, to: float, color: Color, life: float, parent: Node3D = null) -> Piece:
	var piece := _piece("mix", _mesh("ring"), at + Vector3.UP * 0.07, color, life)
	piece.size_from = Vector3(from, 1, from)
	piece.size_to = Vector3(to, 1, to)
	if parent != null:
		piece.node.set_meta("follow", parent)
	return piece


## Destello en estrella mirando a la cámara.
func _flash(at: Vector3, size: float, color: Color) -> void:
	for layer: Array in [["star", size, color, 0.0], ["star", size * 0.55, WHITE, PI / 4], ["disc", size * 0.3, Color(color, 0.7), 0.0]]:
		var piece := _piece("top", _mesh(layer[0]), at, layer[2], 0.16)
		piece.node.basis = _view * Basis(Vector3.BACK, layer[3] + _rng.randf_range(-0.2, 0.2))
		if layer[0] == "disc":
			piece.node.basis = piece.node.basis * Basis(Vector3.RIGHT, PI / 2)
		piece.size_from = Vector3.ONE * layer[1]
		piece.size_to = Vector3.ONE * layer[1] * 0.45


func _sparks(at: Vector3, color: Color, count: int, speed: float, size: float) -> void:
	for i in count:
		var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 1), _rng.randf_range(-1, 1)).normalized()
		var spark := _piece("top", _mesh("box"), at, color if i % 3 else WHITE, _rng.randf_range(0.18, 0.34))
		spark.velocity = dir * speed * _rng.randf_range(0.5, 1.0)
		spark.gravity = 9.0
		spark.node.basis = Basis.looking_at(dir, Vector3.RIGHT if absf(dir.y) > 0.95 else Vector3.UP)
		spark.size_from = Vector3(0.05 * size, 0.05 * size, 0.3 * size)
		spark.size_to = Vector3(0.012, 0.012, 0.05)


## Grietas y esquirlas que saltan del suelo.
func _shards(at: Vector3, count: int, radius: float, color: Color) -> void:
	for i in count:
		var angle := TAU * i / count + _rng.randf_range(-0.25, 0.25)
		var out := Vector3(cos(angle), 0, sin(angle))
		var rock := _piece("mix", _mesh("spike"), at + out * radius * _rng.randf_range(0.4, 0.8), color, 0.45)
		rock.node.basis = Basis(out.cross(Vector3.UP), -0.8)
		rock.velocity = out * 0.8
		rock.hold = 0.5
		rock.size_from = Vector3(0.16, 0.45, 0.16)
		rock.size_to = Vector3(0.05, 0.1, 0.05)


func _number(at: Vector3, text: String, color: Color, size: float) -> void:
	var entry: Text
	if _texts.size() < MAX_LABELS:
		entry = Text.new()
		entry.node = _label(88, 30)
		_texts.append(entry)
	else:
		entry = _texts[_next_text]
		_next_text = (_next_text + 1) % MAX_LABELS
	var side := _view.x * _rng.randf_range(-0.55, 0.55)
	entry.node.text = text
	entry.from = at + side + Vector3.UP * _rng.randf_range(-0.25, 0.3)
	entry.drift = side * 0.35 + Vector3.UP * 0.9
	entry.color = color
	entry.size = size
	entry.age = 0.0
	entry.life = 0.9
	entry.node.visible = true
	_place(entry)


func _label(font_size: int, outline: int) -> Label3D:
	var label := Label3D.new()
	label.font = _font
	label.font_size = font_size
	label.outline_size = outline
	label.outline_modulate = TEXT_OUTLINE
	label.pixel_size = 0.0045
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 10
	label.outline_render_priority = 9
	add_child(label)
	return label


func _count(target: Node3D, damage: float) -> void:
	if _combo_left <= 0.0 or target != _combo_target:
		_combo_hits = 0
		_combo_total = 0.0
	_combo_target = target
	_combo_hits += 1
	_combo_total += damage
	_combo_left = COMBO_RESET
	_combo.text = "%d %s  %d" % [_combo_hits, "HIT" if _combo_hits == 1 else "HITS", int(round(_combo_total))]
	_combo.modulate = GOLD
	_combo.outline_modulate = COMBO_OUTLINE
	_combo.visible = true


# --- Animación ---------------------------------------------------------------

func _process(delta: float) -> void:
	_update_blades(delta)
	_shake_time += delta
	_shake = move_toward(_shake, 0.0, delta * 0.45)
	for kind: String in _pools:
		for piece: Piece in _pools[kind]:
			if piece.life > 0.0:
				_animate(piece, delta)
	for entry in _texts:
		if entry.life > 0.0:
			entry.age += delta
			if entry.age >= entry.life:
				entry.life = 0.0
				entry.node.visible = false
			else:
				_place(entry)
	if _combo_left > 0.0:
		_combo_left -= delta
		var since := COMBO_RESET - _combo_left
		_combo.visible = _combo_left > 0.0 and is_instance_valid(_combo_target) and _combo_target.visible
		if _combo.visible:
			_combo.position = _combo_target.position + Vector3.UP * 3.45
			_combo.scale = Vector3.ONE * (1.0 + 0.45 * maxf(0.0, 1.0 - since / 0.14))
			_combo.modulate.a = clampf(_combo_left / 0.35, 0.0, 1.0)
			_combo.outline_modulate.a = _combo.modulate.a


func _place(entry: Text) -> void:
	var progress := entry.age / entry.life
	var pop := 1.0 + 0.8 * maxf(0.0, 1.0 - entry.age / 0.12)
	entry.node.position = entry.from + entry.drift * (1.0 - pow(1.0 - progress, 2.0))
	entry.node.scale = Vector3.ONE * entry.size * pop
	var alpha := clampf((1.0 - progress) / 0.3, 0.0, 1.0)
	entry.node.modulate = Color(entry.color, alpha)
	entry.node.outline_modulate = Color(TEXT_OUTLINE, alpha)


func _animate(piece: Piece, delta: float) -> void:
	if piece.delay > 0.0:
		piece.delay -= delta
		if piece.delay > 0.0:
			return
	else:
		piece.age += delta
	piece.node.visible = true
	if piece.age >= piece.life:
		piece.life = 0.0
		piece.node.visible = false
		return
	var progress := piece.age / piece.life
	piece.velocity.y -= piece.gravity * delta
	piece.node.position += piece.velocity * delta
	if piece.node.has_meta("follow"):
		var target: Node3D = piece.node.get_meta("follow")
		if is_instance_valid(target):
			piece.node.position = target.position + Vector3.UP * 0.07
	var grow := 1.0 - pow(1.0 - progress, 3.0)
	piece.node.scale = piece.size_from.lerp(piece.size_to, grow)
	var fade := clampf((1.0 - progress) / maxf(1.0 - piece.hold, 0.01), 0.0, 1.0)
	if piece.material is ShaderMaterial:
		var material := piece.material as ShaderMaterial
		material.set_shader_parameter("head", piece.age / maxf(piece.sweep, 0.01))
		material.set_shader_parameter("trail", 1.1)
		material.set_shader_parameter("fade", fade)
	else:
		(piece.material as StandardMaterial3D).albedo_color = Color(piece.color, piece.color.a * fade)


## Saca una pieza del grupo `kind` (la crea si aún cabe). `scale` se fija al animar.
func _piece(kind: String, mesh: Mesh, at: Vector3, color: Color, life: float) -> Piece:
	var pool: Array = _pools[kind]
	var piece: Piece = null
	for candidate: Piece in pool:
		if candidate.life <= 0.0:
			piece = candidate
			break
	if piece == null:
		if pool.size() < MAX_PIECES:
			piece = _new_piece(kind)
			pool.append(piece)
		else:
			piece = pool[_next[kind]]
			_next[kind] = (_next[kind] + 1) % MAX_PIECES
	piece.age = 0.0
	piece.life = life
	piece.delay = 0.0
	piece.velocity = Vector3.ZERO
	piece.gravity = 0.0
	piece.size_from = Vector3.ONE
	piece.size_to = Vector3.ONE
	piece.color = color
	piece.hold = 0.3
	piece.sweep = 0.0
	piece.node.mesh = mesh
	piece.node.transform = Transform3D(Basis.IDENTITY, at)
	piece.node.remove_meta("follow")
	piece.node.visible = false  # aparece en su primer cuadro, ya con su tamaño
	piece.delay = 0.001
	return piece


func _new_piece(kind: String) -> Piece:
	var piece := Piece.new()
	if kind == "slash":
		var shader := ShaderMaterial.new()
		shader.shader = SLASH
		piece.material = shader
	else:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if kind != "mix":
			material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		if kind == "top":  # destellos y chispas: siempre por encima del cuerpo
			material.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
			material.no_depth_test = true
			material.render_priority = 5
		piece.material = material
	piece.node = MeshInstance3D.new()
	piece.node.material_override = piece.material
	piece.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece.node)
	return piece


func _flat_dir(from: Vector3, to: Vector3) -> Vector3:
	var dir := Vector3(to.x - from.x, 0, to.z - from.z)
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector3.BACK


# --- Mallas compartidas (todas de tamaño 1) ------------------------------------

## Abanico centrado en +Z. UV.x recorre el arco, UV.y del interior al borde.
func _arc_mesh(arc: float, inner: float) -> Mesh:
	var key := "arc %d %d" % [int(arc), int(inner * 100)]
	if not _meshes.has(key):
		var points := PackedVector3Array()
		var uvs := PackedVector2Array()
		var span := deg_to_rad(arc)
		for i in 32:
			var quad: Array[Vector2] = []
			for corner: Array in [[i, 0.0], [i, 1.0], [i + 1, 1.0], [i, 0.0], [i + 1, 1.0], [i + 1, 0.0]]:
				quad.append(Vector2(corner[0] / 32.0, corner[1]))
			for uv in quad:
				var angle := -span / 2.0 + span * uv.x
				var radius := lerpf(inner, 1.0, uv.y)
				points.append(Vector3(sin(angle) * radius, 0, cos(angle) * radius))
				uvs.append(uv)
		_meshes[key] = _triangles(points, uvs)
	return _meshes[key]


func _mesh(id: String) -> Mesh:
	if _meshes.has(id):
		return _meshes[id]
	var mesh: Mesh
	match id:
		"box":
			var box := BoxMesh.new()
			box.size = Vector3.ONE
			mesh = box
		"spike", "tube":
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0 if id == "spike" else 1.0
			cone.bottom_radius = 1.0
			cone.height = 1.0
			cone.radial_segments = 5 if id == "spike" else 16
			cone.rings = 0
			cone.cap_top = false
			cone.cap_bottom = false
			mesh = cone
		"ring":
			mesh = _polygon(32, 1.0, 0.84, Vector3.RIGHT, Vector3.BACK)
		"disc":
			mesh = _polygon(32, 1.0, 0.0, Vector3.RIGHT, Vector3.BACK)
		"hex":
			mesh = _polygon(6, 1.0, 0.0, Vector3.RIGHT, Vector3.UP)
		"hexline":
			mesh = _polygon(6, 1.0, 0.82, Vector3.RIGHT, Vector3.UP)
		"star":  # cuatro puntas en el plano XY
			var points := PackedVector3Array()
			for i in 4:
				var a := Vector3(cos(i * PI / 2), sin(i * PI / 2), 0)
				var b := Vector3(cos(i * PI / 2 + PI / 4), sin(i * PI / 2 + PI / 4), 0) * 0.16
				var c := Vector3(cos(i * PI / 2 - PI / 4), sin(i * PI / 2 - PI / 4), 0) * 0.16
				points.append_array([Vector3.ZERO, c, a, Vector3.ZERO, a, b])
			mesh = _triangles(points)
		"chevron":  # punta de la onda, mirando a +Z
			mesh = _triangles(PackedVector3Array([
				Vector3(-0.5, 0, -0.5), Vector3(0, 0, 0.5), Vector3(0, 0, 0.05),
				Vector3(0.5, 0, -0.5), Vector3(0, 0, 0.05), Vector3(0, 0, 0.5)]))
	_meshes[id] = mesh
	return mesh


## Polígono regular (o su contorno, con `inner` > 0) en el plano de los ejes dados.
func _polygon(sides: int, outer: float, inner: float, right: Vector3, up: Vector3) -> Mesh:
	var points := PackedVector3Array()
	for i in sides:
		var a := right * cos(TAU * i / sides) + up * sin(TAU * i / sides)
		var b := right * cos(TAU * (i + 1) / sides) + up * sin(TAU * (i + 1) / sides)
		points.append_array([a * inner, a * outer, b * outer, a * inner, b * outer, b * inner])
	return _triangles(points)


func _triangles(points: PackedVector3Array, uvs := PackedVector2Array()) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	if not uvs.is_empty():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
