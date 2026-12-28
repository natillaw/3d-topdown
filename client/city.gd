extends Node3D
## Cliente de la ciudad: dibuja el plano y a sus habitantes y muestra lo que responde el servidor.

const Loading := preload("res://client/art/loading.gd")
const CityServer := preload("res://net/city_server.gd")
const Scenery := preload("res://client/city_scenery.gd")
const NpcLife := preload("res://client/npc_life.gd")
const GearLook := preload("res://client/gear_look.gd")
const InventoryPanel := preload("res://client/inventory_panel.gd")
const CraftPanel := preload("res://client/craft_panel.gd")
const ShopPanel := preload("res://client/shop_panel.gd")
const TalentPanel := preload("res://client/talent_panel.gd")
const XpBar := preload("res://client/xp_bar.gd")
const LevelUpToast := preload("res://client/level_up_toast.gd")
const DialogPanel := preload("res://client/dialog_panel.gd")
const TownSigns := preload("res://client/town_signs.gd")
const TownProps := preload("res://client/town_props.gd")
const JournalPanel := preload("res://client/journal_panel.gd")
const Guide := preload("res://client/guide.gd")
const PX := 1.0 / 40.0
## La misma cámara isométrica que la arena.
const CAM_PITCH := deg_to_rad(-35.264)
const CAM_YAW := deg_to_rad(45.0)
const CAM_SIZE := 9.75
const CAM_DISTANCE := 30.0
## Más lejos de esto (metros) un habitante no se dibuja ni se anima.
const NPC_RANGE := 13.0
## Distancia (metros) a la que se lee el nombre de un habitante.
const NAME_RANGE := 7.0
const HINT := "WASD moverse · E hablar o entrar · F taller o tienda · I mochila · T talentos · J encargos · Esc menú"

const SKINS: Array[Color] = [Color(0.91, 0.75, 0.64), Color(0.81, 0.63, 0.51), Color(0.62, 0.43, 0.30), Color(0.38, 0.25, 0.18)]
const HAIR_TONES := {"black": Color(0.09, 0.08, 0.08), "dark_brown": Color(0.22, 0.14, 0.09), "chestnut": Color(0.40, 0.22, 0.12),
	"ginger": Color(0.55, 0.22, 0.08), "blonde": Color(0.76, 0.60, 0.30), "white": Color(0.82, 0.82, 0.84), "gray": Color(0.62, 0.62, 0.64)}
## Ropa por color del vestuario original. Se tiñen las piezas de armadura como si fueran tela.
const CLOTH := {"tan": Color(0.66, 0.55, 0.38), "navy": Color(0.18, 0.24, 0.42), "charcoal": Color(0.24, 0.23, 0.24),
	"brown": Color(0.34, 0.23, 0.15), "walnut": Color(0.40, 0.27, 0.17), "walnut_iron": Color(0.40, 0.29, 0.20),
	"leather": Color(0.38, 0.25, 0.14), "black": Color(0.12, 0.11, 0.11), "black_iron": Color(0.18, 0.17, 0.18),
	"iron": Color(0.45, 0.46, 0.50), "steel": Color(0.62, 0.65, 0.70), "maroon": Color(0.46, 0.13, 0.15), "forest": Color(0.19, 0.34, 0.20)}

var server := CityServer.new()
var state: Dictionary = {}
var hero: LowpolyCharacter
var camera := Camera3D.new()
var scenery := Scenery.new()
## Sustituye al teclado (capturas y pruebas): func() -> Dictionary.
var scripted_input: Callable
## Archivo del progreso. Vacío = el del jugador, salvo con entrada automática (capturas), que no guarda nada.
var save_path := ""
## Aspecto del héroe; vacío = el guardado (las capturas ponen otro sin tocar la partida).
var look: Dictionary = {}

var inventory := InventoryPanel.new()
var workshop := CraftPanel.new()
var shop := ShopPanel.new()
var talents := TalentPanel.new()
var _talent_hint := Label.new()
var _craft_orders: Array = []  # órdenes del taller pendientes de mandar
var _shop_orders: Array = []  # y las de la tienda
var toast := LevelUpToast.new()
var _xp := XpBar.new()
var _hud := Control.new()  # todo lo que se esconde con la mochila abierta
var _orders: Array = []  # órdenes de inventario pendientes de mandar
var _dressed := {}

var _npcs: Array = []  # {data, node: LowpolyCharacter|null, bubble}
var _blobs := MultiMesh.new()  # sombra falsa de los habitantes, en una sola llamada
var _cloth := {}
var _art: Node3D
var _prompt: Label
var _clock: Label
var _dialog := DialogPanel.new()
var _choice := -1  # respuesta elegida pendiente de mandar
var _signs := TownSigns.new()
var _talk_at := Vector2.ZERO
var _talk_far := 40.0  # alejarse más cierra el diálogo
var _guide := Guide.new()
var _props := TownProps.new()
static var _wardrobe: Dictionary = {}
var _journal := JournalPanel.new()
var _shut: Array = []  # talleres que se ven apagados


func _ready() -> void:
	_lights()
	add_child(scenery)
	scenery.build(server.layout)
	hero = _hero()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CAM_SIZE
	camera.far = 80.0
	add_child(camera)
	camera.make_current()
	_make_blobs()
	add_child(_signs)
	_signs.setup(server.layout)
	_props.dress = _resident
	_props.hero = hero
	add_child(_props)
	for data: Dictionary in server.layout.npcs:
		_npcs.append({"data": data, "node": null})
	if save_path.is_empty() and not scripted_input.is_valid():
		save_path = ProgressStore.client_path()
	if not save_path.is_empty():
		server.open_save(save_path)
	server.craft.author = String(look.get("name", ""))
	_interface()
	state = server.snapshot()
	_place_hero(0.0)
	for npc: Dictionary in _npcs:
		_build_npc(npc)
	_show_town()
	_update_npcs(0.0)


func _lights() -> void:
	_art = ArtKit.environment(GameClock.light())
	_art.day_glow = false  # en la ciudad de día casi no se ve y cuesta lo mismo
	add_child(_art)


## Puertas, ventanas y humo según quién esté.
func _show_town() -> void:
	_signs.apply(state["town"])
	_props.apply(state["town"])
	_journal.show_entries(state["town"]["jobs"])
	if state["town"]["closed"] != _shut:
		_shut = (state["town"]["closed"] as Array).duplicate()
		scenery.set_closed(_shut)


## La hora del mundo solo cambia la luz.
func _daylight() -> void:
	var light := GameClock.light()
	_art.set_day(light)
	scenery.set_day(light)
	_props.set_day(light)


## Los habitantes no proyectan sombra real (duplicaba las llamadas de dibujo): un disco bajo cada uno.
func _make_blobs() -> void:
	var disc := CylinderMesh.new()
	disc.top_radius = 0.32
	disc.bottom_radius = 0.32
	disc.height = 0.01
	disc.radial_segments = 12
	disc.rings = 0
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_color = Color(0, 0, 0, 0.3)
	disc.material = shade
	_blobs.transform_format = MultiMesh.TRANSFORM_3D
	_blobs.mesh = disc
	_blobs.instance_count = server.layout.npcs.size()
	_blobs.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = _blobs
	instance.custom_aabb = AABB(Vector3.ZERO, Vector3(server.layout.size.x * PX, 1.0, server.layout.size.y * PX))
	add_child(instance)


func _hero() -> LowpolyCharacter:
	if look.is_empty():
		look = CharacterSave.load_character()
	var data := look
	var character := LowpolyCharacter.new()
	character.sex = data["sex"]
	add_child(character)
	character.build()
	CharacterSave.apply(character, data)
	for slot: String in LowpolyCharacter.SLOTS:
		character.equip(slot, "")  # la ropa sale del equipo guardado
	ArtKit.apply_character(character, false)  # a tamaño de juego la versión fina no se distingue
	_loop(character, ["ual1/Idle", "ual1/Jog_Fwd"])
	character.play("ual1/Idle", 0.0)
	return character


func _loop(character: LowpolyCharacter, anims: Array) -> void:
	for anim: String in anims:
		character.player.get_animation(anim).loop_mode = Animation.LOOP_LINEAR


## Aspecto de un habitante, siempre el mismo para el mismo id.
func _resident(data: Dictionary) -> LowpolyCharacter:
	var rng := RandomNumberGenerator.new()
	rng.seed = String(data.get("seed_id", data["id"])).hash()
	var look: Dictionary = data["look"]
	var character := LowpolyCharacter.new()
	character.sex = "female" if String(look.get("body", "male")) == "female" else "male"
	character.face = LowpolyCharacter.FACES[rng.randi() % LowpolyCharacter.FACES.size()]
	var female := character.sex == "female"
	character.hair = (["media", "largo", "coleta", "mono", "corto"] if female else ["calvo", "corto", "peinado", "media", "coleta"])[rng.randi() % 5]
	character.beard = "sin" if female or String(look.get("beard", "")).is_empty() else ["bigote", "corta", "larga"][rng.randi() % 3]
	character.skin = SKINS[rng.randi() % SKINS.size()]
	character.hair_color = HAIR_TONES.get(String(look.get("hair_color", "")), HAIR_TONES.values()[rng.randi() % HAIR_TONES.size()])
	add_child(character)
	character.build()
	if String(data["id"]) == "res_child":
		character.scale = Vector3.ONE * 0.68
		character.beard = "sin"
		character.refresh()
	elif data.has("scale"):
		character.scale = Vector3.ONE * float(data["scale"])
	var equipment: Dictionary = data["equipment"]
	var clothes := _clothes(String(data.get("seed_id", data["id"])))
	var armored: bool = equipment.has("head") and String(equipment["head"][0]).begins_with("helmet")
	var wear := {"chest": "chest", "legs": "legs", "boots": "feet"}
	if armored:
		wear["shoulders"] = "chest"
		wear["head"] = "head"
	for slot: String in wear:
		character.equip(slot, "knight")
		var source: Array = equipment.get(wear[slot], ["", "brown"])
		var tone := String(clothes.get(wear[slot], source[1]))
		_paint(character, slot, ArtKit.PALETTE.get(tone, CLOTH.get(tone, Color(0.4, 0.3, 0.2))))
	ArtKit.apply_character(character, false)
	_loop(character, ["ual1/Idle", "ual1/Walk"])
	character.play("ual1/Idle", 0.0)
	# Cada uno empieza en un punto distinto del ciclo para que no respiren a la vez.
	character.player.seek(rng.randf() * 2.0, true)
	return character


## La ropa de cada uno (data/town_clothes.json): color según su oficio y su carácter, con la paleta de ESTILO.md.
static func _clothes(id: String) -> Dictionary:
	if _wardrobe.is_empty():
		_wardrobe = JSON.parse_string(FileAccess.get_file_as_string("res://data/town_clothes.json"))
	var colors: Array = _wardrobe["people"].get(id, [])
	return {} if colors.is_empty() else {"chest": colors[0], "legs": colors[1], "feet": colors[2]}


## Repinta la pieza recién puesta como tela: el color pedido, conservando el claroscuro de la pieza.
func _paint(character: LowpolyCharacter, slot: String, color: Color) -> void:
	for mi: MeshInstance3D in character._armor[slot]:
		for i in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(i) as StandardMaterial3D
			var shade := 0.7 + 0.5 * (base.albedo_color.get_luminance() if base != null else 0.5)
			var tone := Color(color.r * shade, color.g * shade, color.b * shade)
			var key := tone.to_html()
			if not _cloth.has(key):
				var material := StandardMaterial3D.new()
				material.albedo_color = tone
				material.roughness = 1.0
				_cloth[key] = material
			mi.set_surface_override_material(i, _cloth[key])


func _label3d(text: String, height: float, size := 40) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = size
	label.outline_size = 12
	label.pixel_size = 0.004
	label.position.y = height
	return label


func _interface() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)  # el diálogo se ancla a su borde de abajo
	layer.add_child(_hud)
	var help := Label.new()
	help.text = HINT
	help.position = Vector2(14, 10)
	help.add_theme_font_size_override("font_size", 13)
	help.add_theme_constant_override("outline_size", 4)
	help.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_child(help)
	_clock = help.duplicate()
	_clock.position = Vector2(14, 30)
	_hud.add_child(_clock)
	_guide.camera = camera
	_hud.add_child(_guide)
	if not save_path.is_empty() and not server.tower.has_flag("controls_seen"):
		_guide.show_controls()
		_guide.closed.connect(func() -> void:
			server.tower.set_flag("controls_seen")
			server.save())
	_prompt = help.duplicate()
	_prompt.position = Vector2(0, 520)
	_prompt.size = Vector2(1280, 30)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 20)
	_hud.add_child(_prompt)
	_hud.add_child(_journal)
	_hud.add_child(_dialog)
	_dialog.chosen.connect(func(index: int) -> void: _choice = index)
	_xp.position = Vector2(14, 56)
	_hud.add_child(_xp)
	_talent_hint.text = "Talento por elegir (T)"
	_talent_hint.position = Vector2(14, 118)
	_talent_hint.add_theme_color_override("font_color", Color("ffd47a"))
	_talent_hint.add_theme_font_size_override("font_size", 14)
	_talent_hint.add_theme_constant_override("outline_size", 4)
	_talent_hint.add_theme_color_override("font_outline_color", Color("101018"))
	_hud.add_child(_talent_hint)
	layer.add_child(toast)
	layer.add_child(inventory)
	inventory.setup(look)
	inventory.order.connect(func(command: Dictionary) -> void: _orders.append(command))
	layer.add_child(workshop)
	workshop.order.connect(func(command: Dictionary) -> void: _craft_orders.append(command))
	layer.add_child(talents)
	talents.order.connect(func(command: Dictionary) -> void: _orders.append(command))
	layer.add_child(shop)
	shop.order.connect(func(command: Dictionary) -> void: _shop_orders.append(command))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_F or (event.physical_keycode == KEY_ESCAPE and (workshop.visible or shop.visible)):
		toggle_workshop()
	elif workshop.visible or shop.visible:
		return
	elif event.physical_keycode == KEY_T or (event.physical_keycode == KEY_ESCAPE and talents.visible):
		talents.visible = not talents.visible
		inventory.visible = false
	elif talents.visible:
		if event.physical_keycode == KEY_I:
			talents.visible = false
			inventory.visible = true
	elif event.physical_keycode == KEY_ESCAPE and _dialog.visible and not inventory.visible:
		_dialog.visible = false
	elif event.physical_keycode == KEY_J:
		_journal.visible = not _journal.visible
	elif event.physical_keycode == KEY_ESCAPE and _journal.visible and not inventory.visible:
		_journal.visible = false
	elif event.physical_keycode == KEY_I:
		inventory.visible = not inventory.visible
	elif event.physical_keycode == KEY_ESCAPE and inventory.visible:
		inventory.visible = false
	elif event.physical_keycode == KEY_ESCAPE:
		get_tree().change_scene_to_file("res://client/menu.tscn")


func _read_input() -> Dictionary:
	if scripted_input.is_valid():
		return scripted_input.call()
	var message := InputMessage.new()
	if inventory.visible or talents.visible or workshop.visible or shop.visible:
		return message.to_dict()  # con la mochila abierta, el personaje se queda quieto
	message.move_dir = Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).normalized().rotated(-CAM_YAW)
	if message.move_dir != Vector2.ZERO:
		message.aim_dir = message.move_dir
	message.actions = {"interact": Input.is_physical_key_pressed(KEY_E)}
	return message.to_dict()


func _physics_process(delta: float) -> void:
	var input := _read_input()
	if not _orders.is_empty():
		input["actions"] = (input["actions"] as Dictionary).duplicate()
		input["actions"]["inventory"] = _orders.pop_front()
	if not _craft_orders.is_empty():
		input["actions"] = (input["actions"] as Dictionary).duplicate()
		input["actions"]["craft"] = _craft_orders.pop_front()
	if not _shop_orders.is_empty():
		input["actions"] = (input["actions"] as Dictionary).duplicate()
		input["actions"]["shop"] = _shop_orders.pop_front()
	if _choice >= 0:
		input["actions"] = (input["actions"] as Dictionary).duplicate()
		input["actions"]["choose"] = _choice
		_choice = -1
	state = server.tick(input, delta)
	_show_town()
	for event: Dictionary in state["events"]:
		match String(event["t"]):
			"talk":
				_dialog.show_talk(event["name"], event["line"], event["options"])
				_talk_at = Vector2(state["player"]["position"][0], state["player"]["position"][1])
				_talk_far = float(event.get("far", 40.0))
			"level_up":
				toast.show_level(int(event["level"]), event["gains"], event["pick"])
			"inventory_denied":
				inventory.deny(String(event["reason"]))
			"craft_denied":
				workshop.deny(String(event["reason"]))
			"shop_denied":
				shop.deny(String(event["reason"]))
			"bought", "sold":
				shop.done(event)
			"crafted":
				workshop.made(event)
			"goto":
				if String(event["scene"]) == "res://client/floor.tscn":
					Loading.change_scene(get_tree(), event["scene"])  # el bosque tarda en montarse
				else:
					get_tree().change_scene_to_file.call_deferred(String(event["scene"]))


func _process(delta: float) -> void:
	_show_inventory()
	workshop.show_state(state["craft"])
	shop.show_state(state["shop"])
	talents.show_state(state["inventory"]["talents"])
	_talent_hint.visible = state["inventory"]["talents"]["free"] > 0 and not (state["inventory"]["talents"]["offer"] as Array).is_empty()
	_hud.visible = not (inventory.visible or talents.visible or workshop.visible or shop.visible)
	_place_hero(delta)
	_update_npcs(delta)
	_daylight()
	var me: Dictionary = state["player"]
	_guide.show_objective(state["objective"])
	if _dialog.visible and _talk_at.distance_to(Vector2(me["position"][0], me["position"][1])) > _talk_far:
		_dialog.visible = false
	var near: Dictionary = state["near"]
	_prompt.visible = not near.is_empty() and not _dialog.visible
	if _prompt.visible:
		_prompt.text = "E · " + String(near["label"])
		if not _near_workshop().is_empty():
			_prompt.text += "   F · Taller"
		elif _near_shop():
			_prompt.text += "   F · Comprar y vender"
	_clock.text = "Es de día" if state["day"] else "Es de noche"


## Taller cuya puerta está al lado y abierta ("" si no hay).
func _near_workshop() -> String:
	var action := String((state["near"] as Dictionary).get("action", ""))
	var id := action.get_slice(":", 1)
	return id if CraftApi.workshops().has(id) and not id in state["town"]["closed"] else ""


## La Tienda abre siempre; el puesto de la mercader, cuando llegan sus caravanas.
func _near_shop() -> bool:
	var id := String((state["near"] as Dictionary).get("action", "")).get_slice(":", 1)
	return id == "store" or (id == "merchant" and not id in state["town"]["closed"])


## F: abre el taller o la tienda de al lado, o cierra lo que esté abierto.
func toggle_workshop() -> void:
	if not (state["craft"] as Dictionary).is_empty():
		_craft_orders.append({"op": "close"})
	elif not (state["shop"] as Dictionary).is_empty():
		_shop_orders.append({"op": "close"})
	elif _near_shop():
		inventory.visible = false
		_dialog.visible = false
		_shop_orders.append({"op": "open"})
	elif not _near_workshop().is_empty():
		inventory.visible = false
		_dialog.visible = false
		_craft_orders.append({"op": "open", "station": _near_workshop()})


## Nivel en el HUD, la mochila si está abierta y el equipo puesto sobre el héroe.
func _show_inventory() -> void:
	var view: Dictionary = state["inventory"]
	_xp.show_xp(view["level"], view["xp"], view["xp_next"])
	_hud.visible = not inventory.visible
	if inventory.visible:
		inventory.show_state(view)
	var equipment: Dictionary = view["equipment"]
	if hero.has_meta("dressed") and equipment == _dressed:
		return
	_dressed = equipment.duplicate(true)
	hero.set_meta("dressed", true)
	GearLook.dress(hero, equipment)
	Wearables.carry(hero, equipment)


func _exit_tree() -> void:
	server.save()


func _place_hero(delta: float) -> void:
	var me: Dictionary = state["player"]
	hero.position = Vector3(me["position"][0] * PX, me["z"] * PX, me["position"][1] * PX)
	var velocity := Vector2(me["velocity"][0], me["velocity"][1]) * PX
	if velocity.length() > 0.2:
		hero.rotation.y = lerp_angle(hero.rotation.y, atan2(velocity.x, velocity.y), minf(1.0, 14.0 * delta))
	if velocity.length() > 0.3:
		hero.play("ual1/Jog_Fwd", 0.15, clampf(velocity.length() / 3.6, 0.5, 1.6))
	else:
		hero.play("ual1/Idle", 0.2)
	var look := Basis(Vector3.UP, CAM_YAW) * Basis(Vector3.RIGHT, CAM_PITCH)
	camera.global_transform = Transform3D(look, Vector3(hero.position.x, 0.8, hero.position.z) + look.z * CAM_DISTANCE)
	# Cámara a píxeles enteros: si no, los contornos hierven al caminar.
	ArtKit.snap_camera(camera, get_viewport().get_visible_rect().size.y)
	scenery.fade_occluders(hero.position + Vector3.UP, look.z)


## Todos se construyen al cargar: crearlos al acercarse daba tirones al caminar.
func _build_npc(npc: Dictionary) -> void:
	var data: Dictionary = npc["data"]
	if npc.get("sub", false):
		data = _stand_in(data)
	var node := _resident(data)
	npc["node"] = node
	for mi in node.meshes:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	npc["label"] = _label3d(String(data["name"]), 2.15, 40)
	(npc["label"] as Label3D).pixel_size /= node.scale.x  # Pip es pequeño; su nombre y su signo, no
	node.add_child(npc["label"])
	if not data.has("wander"):
		npc["mood"] = _label3d("", 2.15 + 0.3 / node.scale.x, 72)
		(npc["mood"] as Label3D).pixel_size /= node.scale.x
		node.add_child(npc["mood"])
	var life := NpcLife.new()
	life.setup(node, String(data["id"]), {"down": 0.0, "up": PI, "left": -PI / 2, "right": PI / 2}.get(String(data.get("face", "down")), 0.0))
	npc["life"] = life
	# Su equipo ya no cambia: se funde una vez (con sus trastos) y no se revisa cada fotograma.
	var paint := node.get_node("ArtPaint")
	paint.update()
	paint.set_process(false)


## Quien ocupa el puesto de otro no es la misma persona: sin yelmo, otra cara, pelirrojo y más menudo.
func _stand_in(data: Dictionary) -> Dictionary:
	var out := data.duplicate(true)
	out["seed_id"] = "rufo"
	out["look"]["beard"] = ""
	out["look"]["hair_color"] = "ginger"
	out["equipment"].erase("head")
	out["equipment"]["chest"] = ["armour_leather", "forest"]
	out["scale"] = 0.9
	return out


## Muestra y mueve a los habitantes cercanos.
func _update_npcs(delta: float) -> void:
	var folk: Dictionary = state["folk"]
	var near_action := String((state["near"] as Dictionary).get("action", ""))
	var blobs := 0
	for npc: Dictionary in _npcs:
		var data: Dictionary = npc["data"]
		var id: String = data["id"]
		var spot: Vector2 = data["position"]
		var walking: Array = folk.get(id, [])
		var gathered: Array = state["town"].get("gather", {}).get(CityServer.mind_id(id), [])
		if not gathered.is_empty():
			spot = (Vector2(gathered[0], gathered[1]) + Vector2(0.5, 0.5)) * 32.0
		if not walking.is_empty():
			spot = Vector2(walking[0], walking[1])
		var life: NpcLife = npc["life"]
		var at := Vector3(spot.x * PX, 0.0, spot.y * PX) + life.offset
		var who := CityServer.mind_id(id)
		var town: Dictionary = state["town"]
		if bool(npc.get("sub", false)) != (who in town["subs"]):
			npc["sub"] = who in town["subs"]
			(npc["node"] as Node).queue_free()
			npc.erase("mood")
			_build_npc(npc)
			life = npc["life"]
		var shown: bool = CityServer.present(String(data.get("hours", "always")), state["day"]) \
				and not who in town["absent"] \
				and at.distance_to(hero.position) < NPC_RANGE
		var node: LowpolyCharacter = npc["node"]
		node.visible = shown
		node.player.active = shown
		life.active = shown
		if not shown:
			continue
		node.position = at
		_blobs.set_instance_transform(blobs, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * node.scale.x), at + Vector3(0, 0.04, 0)))
		blobs += 1
		# Los nombres, solo de cerca: menos ruido en pantalla y menos llamadas de dibujo.
		var close := at.distance_to(hero.position) < NAME_RANGE
		(npc["label"] as Label3D).visible = close
		var talking := near_action == "talk:" + id.trim_prefix("res_") or near_action == "building:" + id.trim_prefix("npc_")
		life.update(delta, walking, talking, hero.position)
		if npc.has("mood"):
			(npc["label"] as Label3D).text = String(town["names"].get(who, data["name"]))
			TownSigns.show_mood(npc["mood"], String(town["moods"].get(who, "")), at.distance_to(hero.position), talking and _dialog.visible)
	_blobs.visible_instance_count = blobs
