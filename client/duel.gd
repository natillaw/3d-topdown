extends "res://client/arena.gd"
## Cliente del duelo 1 contra 1. `options` lo rellena el menú: {join, lag}. Sin `join`, es el anfitrión.

static var options: Dictionary = {}

var net := NetMatch.new()
var _me := 0
var _foe_attack: Dictionary = {}
var _foe_left := 0.0
var _score: Label
var _banner := ""


func _ready() -> void:
	var address := String(options.get("join", ""))
	net.lag_ms = int(options.get("lag", 0))
	var ok := net.host() if address.is_empty() else net.join(address)
	_me = 0 if address.is_empty() else 1
	super()
	_score = Label.new()
	_score.position = Vector2(0, 74)
	_score.size = Vector2(1280, 30)
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_score.add_theme_font_size_override("font_size", 22)
	_score.add_theme_constant_override("outline_size", 6)
	_score.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_child(_score)
	if not ok:
		_banner = net.error
	foe.visible = false


func _initial_state() -> Dictionary:
	var spawn: Vector2 = LocalServer.DUEL_SPAWNS[_me]
	var view: Dictionary = LocalServer.new(1, true).duel_snapshot()["players"][0]
	view["position"] = [spawn.x, spawn.y]
	return {"player": view, "rival": {}, "score": [0, 0]}


func _exit_tree() -> void:
	net.close()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://client/menu.tscn")


func _physics_process(delta: float) -> void:
	for packet: Dictionary in net.step(_read_input(), delta):
		var players: Array = packet["players"]
		if _me >= players.size():
			continue  # el anfitrión todavía no ha registrado nuestra entrada
		state = {"player": players[_me], "rival": players[1 - _me] if players.size() > 1 else {}, "score": packet["score"]}
		for event: Dictionary in packet["events"]:
			_on_duel_event(event)


func _on_duel_event(event: Dictionary) -> void:
	match String(event["t"]):
		"round":
			_banner = ""
			_own_left = 0.0
			_foe_left = 0.0
		"round_over":
			var winner: int = event["winner"]
			_banner = "Empate" if winner < 0 else ("¡Ganas la ronda!" if winner == _me else "Has caído")
		_:
			if event.get("who", _me) == _me:
				_on_event(event)
			else:
				_on_rival_event(event)


## Lo que hace el rival y se tiene que ver (sus golpes a nuestro personaje llegan como nuestro "hurt").
func _on_rival_event(event: Dictionary) -> void:
	match String(event["t"]):
		"skill":
			_foe_attack = event
			_foe_left = event["windup"] + event["active"] + event["recovery"]
			_play_skill(foe, event)
		"strike":
			foe.release()
			fx.strike(event, foe)
		"parry":
			fx.parry(foe.position, _at(event["from"], 0.0))
		"blocked":
			fx.block(foe.position, _at(event["from"], 0.0))


func _process(delta: float) -> void:
	var me: Dictionary = state["player"]
	var rival: Dictionary = state["rival"]
	_pose_player(hero, me, delta)
	_own_left = maxf(0.0, _own_left - delta)
	_foe_left = maxf(0.0, _foe_left - delta)
	_telegraph_own(me)
	foe.visible = not rival.is_empty()
	var threat := ""
	if rival.is_empty():
		(_foe_area.mesh as ImmediateMesh).clear_surfaces()
	else:
		_pose_player(foe, rival, delta)
		_telegraph(_foe_area, _foe_attack, _foe_left, foe, rival)
		if rival["state"] == 1 and not get_viewport().get_visible_rect().has_point(camera.unproject_position(foe.position + Vector3.UP)):
			var local := camera.global_transform.affine_inverse() * foe.position
			threat = "◀ ¡Ataque!" if local.x < 0.0 else "¡Ataque! ▶"
	_update_camera()
	hud.refresh(delta, me, rival, threat)
	var score: Array = state["score"]
	var waiting := "Esperando rival… (puerto %d)" % NetMatch.PORT if _me == 0 else "Conectando…"
	var head := waiting if rival.is_empty() else "Tú %d  ·  %d Rival" % [score[_me], score[1 - _me]]
	if not net.error.is_empty():
		head = net.error
	_score.text = head + ("\n" + _banner if not _banner.is_empty() else "") + "\nEsc: menú" + ("   ·   retraso simulado %d ms" % net.lag_ms if net.lag_ms > 0 else "")
