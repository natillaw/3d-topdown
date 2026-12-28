class_name CombatFx
extends Node3D
## Efectos de combate de la arena y el duelo. Es la única puerta entre lo que cuenta el servidor y los dibujos de
## ArtFx: quien juega solo llama a estas funciones. El color llega en el evento (`ramp`), así que una evolución no
## necesita nada aquí. También los números, el total del combo y el temblor de cámara.

const PX := 1.0 / 40.0
const MAX_LABELS := 24
const COMBO_RESET := 1.5
const TRAIL_BEFORE := 0.05  # la estela empieza un poco antes del contacto
const WHITE := Color("f2ede4")
const GOLD := Color("ffc85e")
const RED := Color("ff5a4a")
const SOFT_DUST := [Color("d9c9a4"), Color("cdb98f"), Color("bda680")]
const TEXT_OUTLINE := Color("17151e")

class Text:
	var node: Label3D
	var age := 0.0
	var life := 0.0
	var from := Vector3.ZERO
	var drift := Vector3.ZERO
	var color := Color.WHITE
	var size := 1.0


var art := ArtFx.new()

var _texts: Array[Text] = []
var _next_text := 0
var _font := FontVariation.new()
var _view := Basis(Vector3.UP, deg_to_rad(45.0)) * Basis(Vector3.RIGHT, deg_to_rad(-35.264))  # la cámara fija
var _rng := RandomNumberGenerator.new()  # solo presentación
var _later: Array[Array] = []  # [segundos, Callable]
var _spinning := {}            # personaje -> torbellino en curso
var _trails := {}              # personaje -> BladeTrail
var _marks := {}               # personaje -> marca de "abierto"
var _auras := {}
var _combo: Label3D
var _combo_target: Node3D
var _combo_hits := 0
var _combo_total := 0.0
var _combo_left := 0.0
var _combo_lift := 0.0
var keep_clear: Node3D  # nuestro personaje: el rótulo de combo no lo tapa
var _shake := 0.0
var _shake_time := 0.0


func _ready() -> void:
	process_priority = 900  # con la pose del cuadro ya puesta
	add_child(art)
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 1.0
	_combo = _label(110, 34)
	_combo.visible = false


# --- Lo que pide el cliente --------------------------------------------------

## Empieza una animación de golpe: la estela sigue a la hoja real mientras corta.
func swing(fighter: Fighter, clip: String, at: float, ramp: String) -> void:
	_spinning.erase(fighter)
	var info: Dictionary = WarriorAnims.clips().get(clip, {})
	if fighter.sword == null or info.get("contact", []).is_empty() or info["loop"] or clip in ["war_cry", "stomp", "thrust"]:
		return
	var start := maxf(0.0, float(info["contact"][0]) - at - TRAIL_BEFORE)
	var length: float = float(info["contact"][1]) - at - start + 0.05
	_later.append([start, func() -> void:
		fighter.trail_side = "l" if clip == "ber_basic_2" else "r"
		trail(fighter, ramp, maxf(length, 0.08))])


## Estela en la hoja de `fighter` durante `seconds`.
func trail(fighter: Fighter, ramp: Variant, seconds: float) -> void:
	if not _trails.has(fighter):
		_trails[fighter] = BladeTrail.new(fighter, art)
	(_trails[fighter] as BladeTrail).start(art, ramp, seconds)


## El golpe cae ahora. `event` es el "strike" del servidor; `style` dice qué clase de golpe es.
func strike(event: Dictionary, fighter: Node3D) -> void:
	var feet := fighter.position
	var dir := Vector3(event["dir"][0], 0, event["dir"][1])
	var reach: float = event["range"] * PX
	var ramp: String = event["ramp"]
	match String(event["style"]):
		"cut":
			# El corte lo dibuja la estela de la hoja (`swing`): así siempre coincide con el gesto.
			if event["charged"]:
				art.cracks(feet + dir * 1.4, 1.0, "ground")
				_dust(feet + dir * 1.4, 1.1)
				shake(0.05)
		"thrust":
			art.thrust(feet + Vector3.UP * 1.0 + dir * 0.5, dir, reach - 0.3, ramp, 0.42, 0.2)
			_dust(feet, 0.8)
		"rush":
			_dust(feet, 1.1)
		"spin":
			_spinning[fighter] = {"ramp": ramp, "reach": reach + 0.2, "every": event["spin_time"], "next": 0.0}
		"slam":
			art.cracks(feet, reach * 0.75, "ground")
			art.shockwave(feet, reach, ramp, 0.4, false)
			_dust(feet, 1.3, 6)
			shake(0.08)
		"cry":
			art.shockwave(feet, reach, "gold", 0.45, false)
			if _auras.has(fighter):
				art.stop(_auras[fighter])
			_auras[fighter] = art.aura(fighter, "gold", event["buff_time"], 0.8, true)
			shake(0.04)


## Un golpe nuestro ha dado en `target`; `from` es de dónde viene.
func hit(target: Node3D, from: Vector3, event: Dictionary) -> void:
	# En el costado por el que entra la hoja, por debajo de la cara.
	var chest := target.position + Vector3.UP * 1.0 + _flat_dir(target.position, from) * 0.28
	var strong: bool = event["slot"] != "M1" or event["combo"] >= 2
	if event["finisher"]:
		# El Meteoro ya trae su estallido y sus grietas: encima, la estrella y los tajos tapaban a quien lo recibe.
		_finish(target, chest, from, event["damage"], event["id"] == "sky_meteor")
		_count(target, event["damage"])
		return
	var big: bool = event["finisher"] or event["critical"]
	art.impact(chest, "gold" if event["ramp"] == "steel" else event["ramp"], 0.8 if big else (0.65 if strong else 0.5))
	if strong:
		_dust(target.position, 0.8)
	shake(0.07 if big else (0.045 if strong else 0.0))
	_number(target.position + Vector3.UP * 1.7, ("%d!" if event["critical"] else "%d") % roundi(event["damage"]), WHITE,
			1.0 if big else (0.85 if strong else 0.7))
	_count(target, event["damage"])


## Remate sobre un abierto: el golpe grande de cada combo. Estrella doble, tajo de oro, suelo roto, dos ondas, sacudida
## y el número en dorado; la pausa del golpe la pone el cliente.
## `open_centre` deja libre el cuerpo (solo ondas, número y sacudida) para golpes que ya lo llenan.
func _finish(target: Node3D, chest: Vector3, from: Vector3, damage: float, open_centre := false) -> void:
	var feet := target.position
	var dir := _flat_dir(from, feet)
	if not open_centre:
		art.impact(chest, "gold", 1.5)
		art.slash(chest, dir, 1.7, 160.0, "gold", false, 0.6, 0.28)
		art.slash(chest, dir, 1.7, 160.0, "fire", true, -0.6, 0.28)
		art.cracks(feet, 1.2, "ground")
		_dust(feet, 1.6, 7)
	art.shockwave(feet, 2.2, "gold", 0.4, false)
	_later.append([0.1, func() -> void:
			art.shockwave(feet, 1.5, "fire", 0.3, false)
			if not open_centre:
				art.impact(chest + Vector3.UP * 0.2, "fire", 1.2)])
	shake(0.17)
	# Ya no está abierto: su aviso sale al instante, y «¡Remate!» va pegado debajo del número (lejos del rótulo del combo).
	for entry in _texts:
		if entry.node.text == "¡Abierto!":
			entry.life = 0.0
			entry.node.visible = false
	var number := _number(feet + Vector3.UP * 1.9, "%d!" % roundi(damage), GOLD, 1.6)
	var word := _number(number.from, "¡Remate!", GOLD, 0.6)
	word.from = number.from + Vector3.DOWN * 0.55
	_place(word)


## Daño recibido por nuestro personaje.
func hurt(at: Vector3, amount: float) -> void:
	art.impact(at + Vector3.UP * 1.0, "hurt", 0.6)
	_number(at + Vector3.UP * 1.8, "-%d" % roundi(amount), RED, 0.8)
	shake(0.05)


func block(at: Vector3, source: Vector3) -> void:
	art.block(at + Vector3.UP * 1.05, _flat_dir(at, source), "steel")
	shake(0.02)


func parry(at: Vector3, source: Vector3) -> void:
	art.parry(at + Vector3.UP * 1.15, _flat_dir(at, source), "gold", 0.6)
	note(at, "¡Parry!")
	shake(0.06)


func counter(at: Vector3, source: Vector3) -> void:
	art.parry(at + Vector3.UP * 1.1, _flat_dir(at, source), "steel", 0.6)
	note(at, "¡Contra!")


## Carga del golpe pesado completa: destello en la hoja.
func charged(fighter: Fighter) -> void:
	art.impact(fighter.sword.global_position, "gold", 0.7)


func landed(at: Vector3) -> void:
	_dust(at, 0.7)


## Marca de "abierto" sobre `target` mientras `left` > 0.
func opened(target: Node3D, left: float) -> void:
	if left > 0.0 and not _marks.has(target):
		_marks[target] = art.vulnerable(target, left, "gold")
		# Se abre: que se vea desde lejos antes de rematar.
		art.impact(target.position + Vector3.UP * 1.3, "gold", 1.2)
		art.shockwave(target.position, 1.4, "gold", 0.35, false)
		note(target.position, "¡Abierto!")
		shake(0.06)
	elif left <= 0.0 and _marks.has(target):
		art.stop(_marks[target])
		_marks.erase(target)


## Aviso en el suelo que se llena en `seconds`. Devuelve su número para quitarlo con `stop`.
func warn(attack: Dictionary, at: Vector3, seconds: float) -> int:
	var dir := Vector3(attack["dir"][0], 0, attack["dir"][1])
	var reach: float = attack["range"] * PX
	match String(attack["shape"]):
		"circle":
			return art.telegraph_circle(at, reach, seconds)
		"line":
			return art.telegraph_line(at, dir, reach, float(attack["width"]) * PX, seconds)
		"cone":
			return art.telegraph_cone(at, dir, reach, attack["arc"], seconds)
	return 0


func stop(id: int) -> void:
	art.stop(id)


## Aviso corto sobre un personaje ("¡Interrumpido!").
func note(at: Vector3, text: String) -> void:
	_number(at + Vector3.UP * 2.1, text, GOLD, 0.6)


## Temblor pequeño de cámara (metros).
func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


## Desplazamiento de la vista en este cuadro; se aplica a h_offset / v_offset, sin tocar el apuntado.
func shake_offset() -> Vector2:
	if _shake <= 0.001:
		return Vector2.ZERO
	return Vector2(sin(_shake_time * 83.0), cos(_shake_time * 67.0)) * _shake


# --- Interior ----------------------------------------------------------------

func _process(delta: float) -> void:
	for entry in _later:
		entry[0] -= delta
		if entry[0] <= 0.0:
			entry[1].call()
	_later = _later.filter(func(entry: Array) -> bool: return entry[0] > 0.0)
	for fighter: Node3D in _spinning:
		var spin: Dictionary = _spinning[fighter]
		spin["next"] -= delta
		if spin["next"] <= 0.0:
			spin["next"] += spin["every"]
			# Media vuelta por delante de la hoja y la estela real detrás: se lee el sentido del giro.
			art.slash(fighter.position + Vector3.UP * 0.95, fighter.global_basis.z, spin["reach"], 230.0, spin["ramp"], true, 0.0, spin["every"] * 0.8)
			trail(fighter, spin["ramp"], spin["every"])
			_dust(fighter.position, 0.7, 2)
	for fighter: Fighter in _trails:
		(_trails[fighter] as BladeTrail).advance(delta)
	_shake_time += delta
	_shake = move_toward(_shake, 0.0, delta * 0.45)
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
			_place_combo(delta)
			_combo.scale = Vector3.ONE * (1.0 + 0.3 * maxf(0.0, 1.0 - since / 0.14))
			_combo.modulate.a = clampf(_combo_left / 0.35, 0.0, 1.0)
			_combo.outline_modulate.a = _combo.modulate.a


## Encima del rival; si ahí queda nuestro personaje (está detrás en pantalla), sube hasta librar su cabeza.
## Solo se mueve en vertical y con suavidad: no baila de lado a lado.
func _place_combo(delta: float) -> void:
	var base := _combo_target.position + Vector3.UP * 3.5
	var lift := 0.0
	if is_instance_valid(keep_clear) and keep_clear != _combo_target:
		var away := keep_clear.position - base
		var up := away.dot(_view.y)  # cuánto queda su pie por encima del rótulo, en pantalla
		var wide := 2.5 if _combo_lift > 0.01 else 2.2  # el rótulo mide 3 m de ancho; con margen para que no entre y salga
		if absf(away.dot(_view.x)) < wide and up > -2.0 and up < 0.5:
			lift = (up + 2.15) / _view.y.y
	_combo_lift = move_toward(_combo_lift, lift, delta * 9.0)
	_combo.position = base + Vector3.UP * _combo_lift


func _count(target: Node3D, damage: float) -> void:
	if _combo_left <= 0.0 or target != _combo_target:
		_combo_hits = 0
		_combo_total = 0.0
		_combo_lift = 0.0
	_combo_target = target
	_combo_hits += 1
	_combo_total += damage
	_combo_left = COMBO_RESET
	_combo.visible = _combo_hits > 1
	_combo.text = "%d golpes · %d" % [_combo_hits, roundi(_combo_total)] if _combo_hits > 1 else ""
	_combo.modulate = GOLD
	_combo.outline_modulate = TEXT_OUTLINE


## Polvo bajo y suave: tonos casi iguales, pegado al suelo.
func _dust(at: Vector3, scale: float, count := 4) -> void:
	art.dust(at + Vector3.DOWN * 0.12 * scale, scale * 0.7, SOFT_DUST, count)


func _number(at: Vector3, text: String, color: Color, size: float) -> Text:
	var entry: Text
	if _texts.size() < MAX_LABELS:
		entry = Text.new()
		entry.node = _label(88, 30)
		_texts.append(entry)
	else:
		entry = _texts[_next_text]
		_next_text = (_next_text + 1) % MAX_LABELS
	var side := _view.x * _rng.randf_range(-0.2, 0.2)
	entry.node.text = text
	entry.from = _free_spot(at + side, entry)
	entry.drift = Vector3.UP * 0.3
	entry.color = color
	entry.size = size
	entry.age = 0.0
	entry.life = 0.9
	entry.node.visible = true
	_place(entry)
	return entry


## Busca un hueco sin otro número: en su sitio, a la derecha o una fila más arriba.
func _free_spot(at: Vector3, entry: Text) -> Vector3:
	for shift: Vector2 in [Vector2.ZERO, Vector2(1, 0), Vector2(0, 1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, 0)]:
		var spot := at + _view.x * shift.x * 0.95 + _view.y * shift.y * 0.6
		var free := true
		for other in _texts:
			var gap := (other.node.position - spot) * _view if other != entry and other.life > 0.0 else Vector3.INF
			free = free and (absf(gap.x) > 0.85 or absf(gap.y) > 0.55)
		if free:
			return spot
	return at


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


func _place(entry: Text) -> void:
	var progress := entry.age / entry.life
	var pop := 1.0 + 0.8 * maxf(0.0, 1.0 - entry.age / 0.12)
	entry.node.position = entry.from + entry.drift * (1.0 - pow(1.0 - progress, 2.0))
	entry.node.scale = Vector3.ONE * entry.size * pop
	var alpha := clampf((1.0 - progress) / 0.3, 0.0, 1.0)
	entry.node.modulate = Color(entry.color, alpha)
	entry.node.outline_modulate = Color(TEXT_OUTLINE, alpha)


## Dirección horizontal de `from` a `to`.
func _flat_dir(from: Vector3, to: Vector3) -> Vector3:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	return flat.normalized() if flat.length_squared() > 0.0001 else Vector3.BACK
