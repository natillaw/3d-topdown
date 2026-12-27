extends Node
## CAPTURE_DIR=... godot --path . --position 12000,12000 res://tools/capture_ui.tscn
## Guarda el menú, el creador, el HUD en varios estados, el minimapa y el cuadro de diálogo. No guarda partida.

const DialogBox := preload("res://client/ui/dialog_box.gd")
const Minimap := preload("res://client/ui/minimap.gd")

var dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	await _scene("res://client/menu.tscn", "menu")
	await _scene("res://client/creator.tscn", "creador")
	await _scene("res://client/creator.tscn", "creador_mujer", func(c: Node) -> void: c._set_sex("female"))
	await _hud()
	await _extras()
	get_tree().quit()


func _scene(path: String, id: String, prepare := Callable()) -> void:
	var scene := (load(path) as PackedScene).instantiate()
	add_child(scene)
	if prepare.is_valid():
		prepare.call(scene)
	await _shot(id, 1.0)
	scene.free()


## La arena de fondo, parada, y el HUD alimentado con estados inventados.
func _hud() -> void:
	var arena := (load("res://client/arena.tscn") as PackedScene).instantiate()
	add_child(arena)
	await get_tree().create_timer(0.3).timeout
	arena.set_physics_process(false)
	arena.set_process(false)
	var hud: ArenaHud = arena.hud
	var me: Dictionary = arena.state["player"].duplicate(true)
	var foe: Dictionary = arena.state["enemies"][0].duplicate(true)
	me["health"] = me["max_health"]
	me["resource"] = me["max_resource"]
	foe["health"] = foe["max_health"]
	await _state(hud, me, foe, "", "hud_lleno")

	me["health"] = me["max_health"] * 0.62
	me["resource"] = 10.0
	me["ultimate"] = 45.0
	foe["health"] = foe["max_health"] * 0.4
	hud.say("Falta Furia", 5.0)
	await _state(hud, me, foe, "", "hud_danado", 0.15)

	me["resource"] = 70.0
	for slot: String in ["M1", "S1", "S2", "S3"]:
		me["skills"][slot]["cooldown"] = 8.0
	hud.refresh(0.016, me, foe, "")
	me["skills"]["M1"]["cooldown"] = 0.4
	me["skills"]["S1"]["cooldown"] = 6.0
	me["skills"]["S2"]["cooldown"] = 3.2
	me["skills"]["S3"]["cooldown"] = 0.0
	me["blocking"] = true
	await _state(hud, me, foe, "", "hud_recargas", 0.1)

	me["blocking"] = false
	me["ultimate"] = 100.0
	for slot: String in ["M1", "S1", "S2", "S3"]:
		me["skills"][slot]["cooldown"] = 0.0
	await _state(hud, me, foe, "", "hud_definitiva")
	await _state(hud, me, {}, "", "hud_sin_enemigo")
	hud.say("¡Parry!", 5.0)
	await _state(hud, me, foe, "◀ ¡Ataque!", "hud_aviso")
	await _state(hud, me, foe, "¡Ataque! ▶", "hud_aviso_derecha")
	hud.toggle_help()
	await _state(hud, me, foe, "", "hud_ayuda")
	arena.free()


func _state(hud: ArenaHud, me: Dictionary, foe: Dictionary, threat: String, id: String, wait := 1.0) -> void:
	hud.refresh(0.016, me, foe, threat)
	await _shot(id, wait)


## Minimapa de ejemplo de ciudad (centrado en el jugador) y cuadro de diálogo.
func _extras() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var back := ColorRect.new()
	back.color = Color(0.30, 0.40, 0.28)
	back.size = Vector2(1280, 720)
	layer.add_child(back)
	var map := Minimap.new()
	map.diameter = 220.0
	map.place = "Plaza del Mercado"
	map.view_radius = 500.0
	map.position = Vector2(1030, 16)
	layer.add_child(map)
	map.set_world(Vector2(1600, 1600), [{"kind": "water", "rect": Rect2(0, 950, 1600, 180)},
		{"kind": "road", "rect": Rect2(740, 0, 120, 1600)}, {"kind": "road", "rect": Rect2(0, 640, 1600, 90)},
		{"kind": "rect", "rect": Rect2(480, 380, 200, 160)}, {"kind": "rect", "rect": Rect2(920, 420, 160, 160)},
		{"kind": "platform", "rect": Rect2(900, 780, 220, 100)}])
	map.set_player(Vector2(800, 700), Vector2(1, 0))
	map.set_points([{"position": Vector2(580, 560), "type": "shop"}, {"position": Vector2(900, 650), "type": "npc"},
		{"position": Vector2(100, 100), "type": "quest", "edge": true}])
	var dialog := DialogBox.new()
	layer.add_child(dialog)
	dialog.say("Herrera Ilda", "¿Otra vez sin armadura? Tráeme hierro de la Torre y te forjo algo que aguante más de un golpe.")
	await _shot("minimapa_y_dialogo", 0.5)
	layer.free()


func _shot(id: String, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, id])
