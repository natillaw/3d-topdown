extends "res://client/arena.gd"
## Cliente del duelo 1 contra 1. `options` lo rellena el menú: {join, lag}. Sin `join`, es el anfitrión.

static var options: Dictionary = {}

var net := NetMatch.new()
var _me := 0


func _local_player() -> int:
	return _me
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


## El ritmo de un duelo es el del anfitrión y llega con su estado: aquí no se frena nada por cuenta propia.
func _set_pace(_value: float) -> void:
	Engine.time_scale = 1.0


func _exit_tree() -> void:
	super()
	net.close()


func _has_practice() -> bool:
	return false


func _physics_process(delta: float) -> void:
	for packet: Dictionary in net.step(_read_input(), delta / Engine.time_scale):
		var players: Array = packet["players"]
		if _me >= players.size():
			continue  # el anfitrión todavía no ha registrado nuestra entrada
		state = {"player": players[_me], "rival": players[1 - _me] if players.size() > 1 else {}, "score": packet["score"]}
		_sync_class(hero, state["player"])
		Engine.time_scale = float(state["player"].get("pace", 1.0))
		if not (state["rival"] as Dictionary).is_empty():
			_sync_class(foe, state["rival"])
		for event: Dictionary in packet["events"]:
			_on_duel_event(event)
		_tick_class(hero, state["player"], state["rival"], delta)
		if not (state["rival"] as Dictionary).is_empty():
			_tick_class(foe, state["rival"], state["player"], delta)
		world_fx.apply(packet, {_me: _class_fx.get(hero), 1 - _me: _class_fx.get(foe)})


func _on_duel_event(event: Dictionary) -> void:
	match String(event["t"]):
		"round":
			_banner = ""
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
	var own: ClassFx = _class_fx.get(foe)
	var custom := own != null and own.event(event)
	match String(event["t"]):
		"clip":
			foe.start_clip(event["clip"], event["at"])
			if not custom:
				fx.swing(foe, event["clip"], event["at"], event["ramp"])
			if event["clip"] in ["heavy_release", "whirl_end"] or event["clip"] == "":
				fx.stop(_warning)
		"skill":
			# Solo se avisa en el suelo de lo que da tiempo a leer.
			if event["windup"] >= 0.2 and event["slot"] != "M2":
				_warning = fx.warn(event, foe.position, event["windup"])
		"strike":
			if not custom:
				fx.strike(event, foe)
		"hit":
			_impact(foe, hero, event)
		"hurt":
			if not state["rival"]["alive"]:
				foe.die(_at(event["from"], 0.0))
		"parry":
			foe.start_clip("parry")
			fx.parry(foe.position, _at(event["from"], 0.0))
		"counter":
			fx.counter(foe.position, _at(event["from"], 0.0))
		"blocked":
			foe.guard_hit()
			fx.block(foe.position, _at(event["from"], 0.0))


func _process(delta: float) -> void:
	var me: Dictionary = state["player"]
	var rival: Dictionary = state["rival"]
	_pose_player(hero, me, delta)
	fx.opened(hero, me["opened"] if me["alive"] else 0.0)
	foe.visible = not rival.is_empty()
	var threat := ""
	if not rival.is_empty():
		_pose_player(foe, rival, delta)
		fx.opened(foe, rival["opened"] if rival["alive"] else 0.0)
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
