extends Node
## CAPTURE_DIR=... godot --path . res://tools/capture_classes.tscn — creador con cada clase, hoja de prendas de
## cabeza y hoja de armas y escudo guardados (parado y corriendo). Con `-- solo=cabezas,guardado,creador`.
## Usa rutas propias de partida: nunca las reales.

const GearLook := preload("res://client/gear_look.gd")
const PROGRESS := "user://capture_classes_progress.json"
const CHARACTER := "user://capture_classes_character.json"

var dir := OS.get_environment("CAPTURE_DIR")
var _view := SubViewport.new()
var _cam := Camera3D.new()


func _ready() -> void:
	OS.set_environment("PIXELCOMBAT_PROGRESS", PROGRESS)
	OS.set_environment("PIXELCOMBAT_CHARACTER", CHARACTER)
	var wanted := "cabezas,guardado,creador".split(",")
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("solo="):
			wanted = arg.trim_prefix("solo=").split(",")
	_stage()
	if "cabezas" in wanted:
		await _heads()
	if "guardado" in wanted:
		await _carried()
	if "creador" in wanted:
		await _creator()
	get_tree().quit()


func _stage() -> void:
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var art := ArtKit.environment(1.0)
	_view.add_child(art)
	art.environment.background_mode = Environment.BG_COLOR
	art.environment.background_color = Color("9fc6d8")
	_view.add_child(_cam)


func _make(sex: String, hair: String, equipment: Dictionary, turn: float, anim := "ual1/Idle", at := 0.0) -> LowpolyCharacter:
	var c := LowpolyCharacter.new()
	c.sex = sex
	c.hair = hair
	c.beard = "corta" if sex == "male" else "sin"
	_view.add_child(c)
	c.build()
	GearLook.dress(c, equipment)
	Wearables.carry(c, equipment)
	ArtKit.apply_character(c)
	c.rotation_degrees.y = turn
	c.player.play(anim, 0.0)
	c.player.seek(c.length_of(anim) * at, true)
	c.player.speed_scale = 0.0
	return c


func _cell(c: LowpolyCharacter, size: Vector2i, framing: String) -> Image:
	_view.size = size
	if framing == "head":
		var head := c.bone_position("Head") + Vector3(0, 0.09, 0)
		_cam.fov = 22
		_cam.look_at_from_position(head + Vector3(0, 0.35, 1.9), head)
	else:
		_cam.fov = 24
		_cam.look_at_from_position(Vector3(0, 2.1, 5.2), Vector3(0, 1.0, 0))
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var shot := _view.get_texture().get_image()
	shot.convert(Image.FORMAT_RGB8)
	c.free()
	return shot


func _sheet(name: String, cells: Array, columns: int, size: Vector2i) -> void:
	var sheet := Image.create_empty(size.x * columns, size.y * ceili(cells.size() / float(columns)), false, Image.FORMAT_RGB8)
	for i in cells.size():
		sheet.blit_rect(cells[i], Rect2i(Vector2i.ZERO, size), Vector2i(i % columns, i / columns) * size)
	sheet.save_png("%s/%s.png" % [dir, name])


## Filas: hombre y mujer, pelo largo y cresta, de frente a tres cuartos; cada columna una prenda.
func _heads() -> void:
	var ids := ["cloth_hood", "shadow_hood", "leather_cap", "feather_cap", "tricorne_hat", "tied_band", "rogue_kerchief", "celestial_hat", "iron_barbuta"]
	var size := Vector2i(200, 230)
	var cells: Array = []
	for sex: String in ["male", "female"]:
		for set: Array in [["largo", 25.0], ["cresta", 25.0], ["largo", 110.0]]:
			for i in ids.size():
				var rarity: String = ["common", "rare", "epic"][i % 3]
				var c := _make(sex, set[0], {"head": {"id": ids[i], "rarity": rarity}}, set[1])
				cells.append(await _cell(c, size, "head"))
	await _sheet("cabezas", cells, ids.size(), size)


## Cada clase con arma y mano izquierda: de frente, de lado, de espaldas y corriendo (lado y espaldas).
func _carried() -> void:
	var kits := [["iron_sword", "wooden_shield", "knight_mantle", "leather_cap"], ["hunting_knife", "parrying_dagger", "", "leather_cap"],
			["oak_staff", "spell_tome", "scholar_mantle", "cloth_hood"], ["short_bow", "hunter_quiver", "hunter_cloak", "leather_cap"],
			["war_hammer", "spartan_shield", "", "iron_barbuta"], ["claymore", "", "", ""]]
	var size := Vector2i(260, 320)
	var cells: Array = []
	for row in kits.size():
		var kit: Array = kits[row]
		var equipment := {"chest": {"id": "padded_robe" if row == 2 else "leather_vest"}, "legs": {"id": "cloth_trousers" if row == 2 else "leather_pants"},
				"feet": {"id": "worn_boots"}}
		for i in 4:
			if not String(kit[i]).is_empty():
				equipment[["weapon", "offhand", "back", "head"][i]] = {"id": kit[i], "rarity": "rare" if i == 2 else "common"}
		var sex := "female" if row % 2 else "male"
		for view: Array in [[20.0, "ual1/Idle", 0.0], [95.0, "ual1/Idle", 0.0], [180.0, "ual1/Idle", 0.0],
				[95.0, "ual1/Jog_Fwd", 0.2], [100.0, "ual1/Jog_Fwd", 0.7], [160.0, "ual1/Jog_Fwd", 0.45]]:
			var c := _make(sex, "largo" if sex == "female" else "corto", equipment, view[0], view[1], view[2])
			cells.append(await _cell(c, size, "body"))
	await _sheet("guardado", cells, 6, size)


func _creator() -> void:
	for path: String in [PROGRESS, CHARACTER]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var creator: Node = (load("res://client/creator.tscn") as PackedScene).instantiate()
	add_child(creator)
	for sex: String in ["male", "female"]:
		creator._set_sex(sex)
		for id: String in creator.CLASSES:
			creator.set_class(id)
			for i in 30:
				RenderingServer.render_loop_enabled = i >= 27
				await get_tree().process_frame
			RenderingServer.render_loop_enabled = true
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/creador_%s_%s.png" % [dir, id, sex])
	creator.queue_free()
