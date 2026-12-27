extends Node3D
## Banco de pruebas del guerrero: acciones completas contra el muñeco con la cámara real del juego.
##
## Jugar:    godot --path . res://tools/warrior_lab.tscn
## Capturar: CAPTURE_DIR=... godot --path . --position 12000,12000 --audio-driver Dummy res://tools/warrior_lab.tscn -- capture=all
##           (o capture=combo,heavy; además sex=female evo=ber gear=knight). Recorta a tamaño real de juego.
##
## Teclas: 1-0 y Q acciones · flechas izq/der clip suelto · Espacio pausa · , . fotograma · L cámara lenta · X sexo ·
##         E evolución · G armadura · R girar · C cámara de lado

## Acción: distancia al muñeco (m) y tramos [clip, segundos que dura]; 0 = hasta que enlaza, -1 = clip entero.
const ACTIONS := {
	"combo": [1.95, [["basic_1", 0.0], ["basic_2", 0.0], ["basic_3", -1.0]]],
	"heavy": [1.75, [["heavy_raise", 0.0], ["heavy_hold", 0.32], ["heavy_release", -1.0]]],
	"charge": [4.6, [["charge_start", 0.0], ["charge_run", 0.45], ["charge_hit", -1.0]]],
	"counter": [1.6, [["counter_hold", 0.4], ["counter_hit", -1.0]]],
	"war_cry": [2.0, [["war_cry", -1.0]]],
	"stomp": [1.2, [["stomp", -1.0]]],
	"thrust": [2.35, [["thrust", -1.0]]],
	"whirl": [1.2, [["whirl_start", 0.0], ["whirl_loop", 1.36], ["whirl_end", -1.0]]],
	"defence": [1.6, [["block", 0.3], ["block_hit", 0.0], ["block", 0.2], ["parry", -1.0]]],
	"opened": [1.6, [["flinch_l", 0.25], ["flinch_r", 0.25], ["stagger", 0.0], ["opened", 1.0]]],
	"jump": [1.6, [["jump_start", 0.0], ["jump_rise", 0.18], ["jump_fall", 0.18], ["jump_land", -1.0]]],
}
const KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_Q]
const SPEEDS := [1.0, 0.5, 0.25, 0.1]
const STEP := 1.0 / 60.0
const NEAREST := 1.1  # los cuerpos no se meten uno dentro del otro

var _hero: LowpolyCharacter
var _dummy := TrainingDummy.new()
var _camera := Camera3D.new()
var _text := Label.new()
var _options := {"sex": "male", "evo": "", "gear": "", "capture": ""}
var _action := "combo"
var _part := 0
var _clip := ""
var _time := 0.0       # dentro del tramo
var _ahead := 0.0      # metros avanzados antes de este tramo
var _struck := -1      # último contacto ya aplicado
var _rest := 0.0
var _single := -1      # índice de clip suelto, -1 = acciones
var _paused := false
var _speed := 0
var _facing := PI / 2.0
var _side := false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		_options[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	_stage()
	_spawn()
	_start(_action)
	if not String(_options["capture"]).is_empty():
		set_process(false)
		_capture()


func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.62, 0.75)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.5
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.34, 0.43, 0.27)
	plane.material = material
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	add_child(ground)
	add_child(_dummy)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.far = 80.0
	add_child(_camera)
	_camera.make_current()
	_aim_camera()
	var layer := CanvasLayer.new()
	add_child(layer)
	_text.position = Vector2(16, 12)
	_text.add_theme_font_size_override("font_size", 18)
	layer.add_child(_text)


## La misma cámara que client/arena.gd; con C, una de lado para revisar la silueta.
func _aim_camera() -> void:
	_camera.rotation = Vector3(deg_to_rad(-12.0), _facing - deg_to_rad(70.0) - PI / 2.0 + PI, 0) if _side \
			else Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0)
	_camera.size = 4.5 if _side else 9.75
	_camera.position = Vector3(0, 0.8, 0) + _camera.basis.z * 30.0


func _spawn() -> void:
	if _hero != null:
		_hero.free()
	_hero = LowpolyCharacter.new()
	_hero.sex = _options["sex"]
	add_child(_hero)
	_hero.build()
	if not String(_options["gear"]).is_empty():
		for slot: String in LowpolyCharacter.SLOTS:
			_hero.equip(slot, _options["gear"])
	WarriorAnims.install(_hero)
	WarriorAnims.arm(_hero, _options["evo"])
	_hero.set_process(false)
	_hero.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL


func _parts() -> Array:
	if _single >= 0:
		return [[WarriorAnims.clips().keys()[_single], -1.0]]
	return ACTIONS[_action][1]


func _start(action: String) -> void:
	_action = action
	_part = -1
	_ahead = 0.0
	_rest = 0.0
	_dummy.visible = _single < 0
	var gap: float = ACTIONS[_action][0]
	var forward := Vector3(sin(_facing), 0, cos(_facing))
	_dummy.position = forward * gap / 2.0
	_dummy.rotation.y = _facing + PI
	_hero.rotation.y = _facing
	_next()


func _next() -> void:
	if _part >= 0:
		_ahead = _advanced()
	_part += 1
	_time = 0.0
	_struck = -1
	if _part >= _parts().size():
		_part = -1
		_rest = 0.5
		return
	var wanted: String = _parts()[_part][0]
	_clip = wanted if _single >= 0 else WarriorAnims.variant(wanted, _options["evo"])
	_hero.player.play("war/" + _clip, 0.05 if _part > 0 else 0.0)
	_hero.player.advance(0.0)
	_place()


func _advanced() -> float:
	var info: Dictionary = WarriorAnims.clips()[_clip]
	var gone := _ahead + (float(info["speed"]) * _time if info.has("speed") and _single < 0 else WarriorAnims.travel(_clip, _time))
	return minf(gone, float(ACTIONS[_action][0]) - NEAREST) if _single < 0 else gone


func _place() -> void:
	var gap: float = ACTIONS[_action][0]
	var height := 0.0
	if _single < 0 and _action == "jump" and _part in [1, 2]:
		var u := (_time + (0.18 if _part == 2 else 0.0)) / 0.36
		height = 4.0 * 0.9 * u * (1.0 - u)
	_hero.position = Vector3(sin(_facing), 0, cos(_facing)) * (_advanced() - gap / 2.0) + Vector3.UP * height


## Avanza la acción; es lo único que mueve el tiempo, así la captura y el juego hacen lo mismo.
func _advance(delta: float) -> void:
	if _part < 0:
		_rest -= delta
		if _rest <= 0.0:
			_start(_action)
		return
	var info: Dictionary = WarriorAnims.clips()[_clip]
	var length: float = _parts()[_part][1]
	if length == 0.0:
		length = info["chain"]
	elif length < 0.0:
		length = info["length"]
	_time += delta
	_hero.player.advance(delta)
	_place()
	if info.has("contact") and _single < 0 and _clip.trim_prefix(String(_options["evo"]) + "_") not in ["parry", "war_cry"]:
		var beat := int(_time / float(info["length"])) if info["loop"] else 0
		if _struck < beat and fposmod(_time, info["length"]) >= info["contact"][0]:
			_struck = beat
			_dummy.hit(_hero.position, 1.8 if _clip.contains("heavy") or _clip.contains("3") or _clip.contains("charge") else 1.0)
	if _time >= length:
		_next()


func _process(delta: float) -> void:
	if not _paused:
		_advance(delta * SPEEDS[_speed])
	_describe()


func _describe() -> void:
	var info: Dictionary = WarriorAnims.clips()[_clip]
	var at := fposmod(_time, info["length"]) if info["loop"] else _time
	var hot: bool = info.has("contact") and at >= info["contact"][0] and at <= info["contact"][1]
	_text.text = "%s   fotograma %d / %d   %.3f s%s\n%s · %s · %s · x%s%s\n1-0,Q acción  ←→ clip  Espacio pausa  , . fotograma  L lenta  X sexo  E evolución  G armadura  R girar  C cámara" % [
			_clip, roundi(at * 60.0), roundi(float(info["length"]) * 60.0), at, "   GOLPE" if hot else "", _options["sex"],
			WarriorAnims.EVOLUTIONS[_options["evo"]], "armadura" if _options["gear"] else "sin armadura", SPEEDS[_speed], "  PAUSA" if _paused else ""]


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	var key: int = event.physical_keycode
	if key in KEYS:
		_single = -1
		_start(ACTIONS.keys()[KEYS.find(key)])
		return
	match key:
		KEY_SPACE:
			_paused = not _paused
		KEY_PERIOD:
			_paused = true
			_advance(STEP)
		KEY_COMMA:  # hacia atrás: solo dentro del clip actual
			_paused = true
			_time = maxf(0.0, _time - STEP)
			_hero.player.seek(_time, true)
			_place()
		KEY_L:
			_speed = (_speed + 1) % SPEEDS.size()
		KEY_LEFT, KEY_RIGHT:
			_single = posmod(maxi(_single, 0) + (1 if key == KEY_RIGHT else -1), WarriorAnims.clips().size())
			var evolution := String(WarriorAnims.clips().keys()[_single]).get_slice("_", 0)
			_options["evo"] = evolution if WarriorAnims.EVOLUTIONS.has(evolution) else ""
			_spawn()
			_start(_action)
		KEY_X, KEY_E, KEY_G:
			if key == KEY_X:
				_options["sex"] = "female" if _options["sex"] == "male" else "male"
			elif key == KEY_G:
				_options["gear"] = "" if _options["gear"] else "knight"
			else:
				var all := WarriorAnims.EVOLUTIONS.keys()
				_options["evo"] = all[(all.find(_options["evo"]) + 1) % all.size()]
			_spawn()
			_start(_action)
		KEY_R:
			_facing = fposmod(_facing + PI / 4.0, TAU)
			_aim_camera()
			_start(_action)
		KEY_C:
			_side = not _side
			_aim_camera()


## Hoja de 12 recortes a tamaño real de juego (1280x720) por acción, repartidos por toda su duración.
func _capture() -> void:
	const CROP := Vector2i(430, 300)
	_text.visible = false
	var wanted: Array = ACTIONS.keys() if _options["capture"] == "all" else Array(String(_options["capture"]).split(","))
	for action: String in wanted:
		_start(action)
		var frames := 0
		var hits: Array[int] = []
		while _part >= 0:
			var before := _dummy.hits
			_advance(STEP)
			frames += 1
			if _dummy.hits > before:
				hits.append(frames + 1)
		var picks: Array[int] = []
		for i in 12:
			picks.append(int(i * (frames - 1) / 11.0))
		for hit in hits:  # el fotograma del golpe sustituye al más cercano del reparto
			var nearest := 0
			for i in 12:
				if absi(picks[i] - hit) < absi(picks[nearest] - hit):
					nearest = i
			picks[nearest] = hit
		_dummy.reset()
		_start(action)
		var sheet: Image
		var shot := 0
		for f in frames:
			if shot < 12 and f >= picks[shot]:
				_dummy._process(0.0)
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var image := get_viewport().get_texture().get_image()
				var corner := (image.get_size() - CROP) / 2 - Vector2i(0, 25)
				if sheet == null:
					sheet = Image.create(CROP.x * 4, CROP.y * 3, false, image.get_format())
				sheet.blit_rect(image, Rect2i(corner, CROP), Vector2i(shot % 4, shot / 4) * CROP)
				shot += 1
			_advance(STEP)
			_dummy._process(STEP)
		var suffix := ("_" + String(_options["evo"])) if _options["evo"] else ""
		sheet.save_png("%s/juego_%s%s%s.png" % [OS.get_environment("CAPTURE_DIR"), action, suffix, "_mujer" if _options["sex"] == "female" else ""])
		print("captura ", action)
	get_tree().quit()
