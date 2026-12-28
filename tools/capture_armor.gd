extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_armor.tscn -- class=mage,warrior
## Hojas de la ropa de cada clase en los dos sexos: quieto (de frente, tres cuartos y espalda), corriendo, rodando y
## atacando. Una imagen por clase: arriba hombre, abajo mujer. No toca ninguna partida.

const CELL := Vector2i(300, 400)
## [giro en grados, clip, momento (s), velocidad]
const SHOTS := {
	"warrior": ["war/basic_1", "war/whirl_loop", "war/jump_land"],
	"rogue": ["war/rog_basic_3", "war/rog_roll", "war/rog_venom"],
	"mage": ["war/mag_bolt_2", "war/mag_meteor", "war/mag_blink"],
	"archer": ["war/arc_draw_hold", "war/arc_leap", "war/arc_push"],
}

var dir := OS.get_environment("CAPTURE_DIR")
var _view := SubViewport.new()
var _cam := Camera3D.new()


func _ready() -> void:
	_view.size = CELL
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var art := ArtKit.environment(1.0)
	_view.add_child(art)
	art.environment.background_mode = Environment.BG_COLOR
	art.environment.background_color = Color("9fc6d8")
	art.environment.glow_enabled = false
	_view.add_child(_cam)
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 2.3
	_cam.look_at_from_position(Vector3(0, 2.6, 4.0), Vector3(0, 0.95, 0))
	var classes := ["mage", "warrior", "rogue", "archer"]
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("class="):
			classes = Array(arg.trim_prefix("class=").split(","))
	var starter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/starter_gear.json"))
	for class_id: String in classes:
		var equipment := {}
		for id: String in starter[class_id]:
			equipment[String(ItemCatalog.item(id)["slot"])] = {"id": id}
		await _sheet(class_id, equipment, class_id)
		if class_id == "warrior":
			equipment["head"] = {"id": "iron_barbuta"}
			equipment["chest"] = {"id": "plate_cuirass"}
			equipment["legs"] = {"id": "plate_greaves"}
			equipment["feet"] = {"id": "iron_boots"}
			equipment["shoulders"] = {"id": "plate_pauldrons"}
			await _sheet(class_id, equipment, "warrior_placas")
		elif class_id != "mage":
			equipment["shoulders"] = {"id": "traveler_pads"}
			equipment["back"] = {"id": "traveler_cloak"}
			await _sheet(class_id, equipment, class_id + "_capa")
		else:
			equipment["back"] = {"id": "traveler_cloak"}
			equipment["head"] = {"id": "celestial_hat"}
			await _sheet(class_id, equipment, "mage_capa")
	get_tree().quit()


func _sheet(class_id: String, equipment: Dictionary, shot: String) -> void:
	var clips: Array = SHOTS[class_id]
	var cells := [["idle", 20.0], ["idle", 180.0], ["run", 70.0], ["run", -40.0], [clips[0], 35.0], [clips[1], 60.0], [clips[2], -60.0],
			["war/rog_roll", 25.0]]  # la voltereta, la postura más difícil para faldas y capas
	var sheet := Image.create(CELL.x * cells.size(), CELL.y * 2, false, Image.FORMAT_RGBA8)
	var row := 0
	for sex: String in ["male", "female"]:
		for i in cells.size():
			var hero := Fighter.new()
			hero.sex = sex
			hero.hair = "media" if sex == "male" else "largo"
			_view.add_child(hero)
			hero.build()
			hero.set_class(class_id)
			GearLook.dress(hero, equipment, true, class_id)
			ArtKit.apply_character(hero)
			hero.rotation_degrees.y = cells[i][1]
			await _pose(hero, String(cells[i][0]), i)
			for frame in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image := _view.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, CELL), Vector2i(i * CELL.x, row * CELL.y))
			hero.queue_free()
			await get_tree().process_frame
		row += 1
	sheet.save_png("%s/ropa_%s.png" % [dir, shot])


## Lleva al personaje a la postura pedida. Para correr avanza de verdad unos cuadros (la capa necesita moverse).
func _pose(hero: Fighter, clip: String, index: int) -> void:
	if clip == "run":
		var velocity := hero.global_basis.z * 4.6
		hero.position = -velocity * (0.6 + 0.07 * (index % 2))
		for step in int(36 + 4 * (index % 2)):
			hero.position += velocity / 60.0
			hero.pose(1.0 / 60.0, velocity, false, false, true)
			await get_tree().process_frame
		hero.set_process(false)
	elif clip == "idle":
		for step in 12:
			hero.pose(1.0 / 60.0, Vector3.ZERO, false, false, true)
			await get_tree().process_frame
	else:
		hero.start_clip(clip.trim_prefix("war/"))
		var half := float(WarriorAnims.clips()[clip.trim_prefix("war/")].get("length", 0.6)) * 0.45
		for step in maxi(int(half * 60.0), 6):
			hero.pose(1.0 / 60.0, Vector3.ZERO, false, false, true)
			await get_tree().process_frame
		hero.set_process(false)
