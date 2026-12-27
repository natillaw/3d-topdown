extends Node
## Hojas de contacto de los clips del guerrero: cámara de juego arriba y cámara de lado, más cerca, abajo.
## CAPTURE_DIR=... godot --path . --position 12000,12000 --audio-driver Dummy res://tools/warrior_sheet.tscn -- clip,clip [opciones]
## Opciones: sex=female gear=knight evo=ber|muro|cab back (de espaldas) name=prefijo

const COLUMNS := 6
const CELL := 2.75        # metros entre figuras
const PX_GAME := 105.0    # px por metro (en juego son 74 a 720p)
const PX_SIDE := 112.0
const SIZE := Vector2i(1740, 640)

var _view := SubViewport.new()
var _camera := Camera3D.new()
var _labels := Control.new()
var _figures: Array[LowpolyCharacter] = []
var _marks: Array[Node3D] = []
var _trails: Array[MeshInstance3D] = []
var _options := {"sex": "male", "gear": "", "evo": "", "name": ""}
var _dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	var wanted: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if "=" in arg:
			_options[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
		elif arg == "back":
			_options["back"] = true
		else:
			wanted.append_array(arg.split(","))
	if wanted.is_empty() or wanted[0] == "all":
		wanted = PackedStringArray(WarriorAnims.clips().keys())
	_view.size = SIZE
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_stage()
	_view.add_child(_labels)
	for i in COLUMNS * 2:
		_figures.append(_figure())
		var trail := MeshInstance3D.new()
		trail.mesh = ImmediateMesh.new()
		_view.add_child(trail)
		_trails.append(trail)
	for clip in wanted:
		await _sheet(clip)
	get_tree().quit()


func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.42, 0.50, 0.40)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.84, 0.92)
	env.environment.ambient_light_energy = 0.6
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 15, 0)
	sun.shadow_enabled = true
	_view.add_child(sun)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(80, 80)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.40, 0.48, 0.34)
	floor_mesh.material = material
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	_view.add_child(ground)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.far = 80.0
	_view.add_child(_camera)
	_camera.make_current()
	for i in COLUMNS * 2:  # disco = donde estaba al empezar el clip
		var disc := CylinderMesh.new()
		disc.top_radius = 0.30
		disc.bottom_radius = 0.30
		disc.height = 0.012
		var tint := StandardMaterial3D.new()
		tint.albedo_color = Color(0.30, 0.37, 0.27)
		disc.material = tint
		var mark := MeshInstance3D.new()
		mark.mesh = disc
		_view.add_child(mark)
		_marks.append(mark)


func _figure() -> LowpolyCharacter:
	var figure := LowpolyCharacter.new()
	figure.sex = _options["sex"]
	_view.add_child(figure)
	figure.build()
	if not String(_options["gear"]).is_empty():
		for slot: String in LowpolyCharacter.SLOTS:
			figure.equip(slot, _options["gear"])
	WarriorAnims.install(figure)
	WarriorAnims.arm(figure, _options["evo"])
	figure.set_process(false)
	return figure


## Instantes: más densos alrededor del contacto, que es donde se decide si el golpe se lee.
func _times(info: Dictionary, length: float) -> Array[float]:
	var out: Array[float] = []
	var count := COLUMNS * 2
	if info.has("contact") and not info["loop"]:
		var a: float = info["contact"][0]
		var b: float = info["contact"][1]
		for i in 4:
			out.append(a * i / 4.0)
		for i in 3:
			out.append(lerpf(a, b, i / 2.0))
		for i in 5:
			out.append(lerpf(b, length, pow((i + 1) / 5.0, 1.35)))
	else:
		for i in count:
			out.append(length * i / float(count if info.get("loop", false) else count - 1))
	return out


func _sheet(clip: String) -> void:
	var path := clip if "/" in clip else "war/" + clip
	var length := _figures[0].player.get_animation(path).length
	var info: Dictionary = {"loop": false} if "/" in clip else WarriorAnims.clips()[clip]
	var times := _times(info, length)
	var images: Array[Image] = []
	for side in [false, true]:
		var facing := deg_to_rad(90.0)
		if side:
			_camera.rotation = Vector3(deg_to_rad(-12.0), deg_to_rad(20.0), 0)  # a su derecha, un poco de frente
			_camera.size = SIZE.y / PX_SIDE
		else:
			_camera.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0)
			_camera.size = SIZE.y / PX_GAME
			if _options.has("back"):
				facing = deg_to_rad(-90.0)
		var right := _camera.basis.x
		var down := Vector3(_camera.basis.z.x, 0, _camera.basis.z.z).normalized()
		var row_gap: float = (SIZE.y / 2.0) / (PX_SIDE if side else PX_GAME) / absf(sin(_camera.rotation.x))
		var target := Vector3(0, 0.80, 0)
		_camera.position = target + _camera.basis.z * 35.0
		for child in _labels.get_children():
			child.free()
		for i in times.size():
			var cell := right * (i % COLUMNS - (COLUMNS - 1) / 2.0) * CELL * (PX_GAME / PX_SIDE if side else 1.0) \
					+ down * ((i / COLUMNS) - 0.5) * row_gap
			var figure := _figures[i]
			_marks[i].position = cell
			var ahead: float = 0.0 if "/" in clip else WarriorAnims.travel(clip, times[i])
			figure.position = cell + Vector3(sin(facing), 0, cos(facing)) * ahead
			figure.rotation.y = facing
			_trail(i, path, times[i], info)
			figure.player.play(path)
			figure.player.pause()
			figure.player.seek(times[i], true)
			var label := Label.new()
			var hot: bool = info.has("contact") and times[i] >= info["contact"][0] - 0.001 and times[i] <= info["contact"][1] + 0.001
			label.text = "%.2f%s" % [times[i], "  GOLPE" if hot else ""]
			label.add_theme_color_override("font_color", Color(1, 0.75, 0.25) if hot else Color.WHITE)
			label.add_theme_font_size_override("font_size", 16)
			label.position = Vector2((i % COLUMNS) * SIZE.x / float(COLUMNS) + 8, (i / COLUMNS) * SIZE.y / 2.0 + 4)
			_labels.add_child(label)
		var title := Label.new()
		title.text = "%s  %s %s %s" % [clip, _options["sex"], _options["gear"], _options["evo"]]
		title.position = Vector2(110, 4)
		_labels.add_child(title)
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		images.append(_view.get_texture().get_image())
	var sheet := Image.create(SIZE.x, SIZE.y * 2, false, images[0].get_format())
	sheet.blit_rect(images[0], Rect2i(Vector2i.ZERO, SIZE), Vector2i.ZERO)
	sheet.blit_rect(images[1], Rect2i(Vector2i.ZERO, SIZE), Vector2i(0, SIZE.y))
	sheet.save_png("%s/%s%s.png" % [_dir, _options["name"], clip.replace("/", "_")])
	print("hoja ", clip)


## Estela de cada hoja en los últimos 0,07 s: enseña su arco real.
func _trail(index: int, path: String, time: float, _info: Dictionary) -> void:
	var figure := _figures[index]
	var mesh := _trails[index].mesh as ImmediateMesh
	mesh.clear_surfaces()
	if not path.begins_with("war/") or time <= 0.0:
		return
	var clip := path.trim_prefix("war/")
	var forward := Vector3(sin(figure.rotation.y), 0, cos(figure.rotation.y))
	figure.player.play(path)
	figure.player.pause()
	for side: String in (["r", "l"] if _options["evo"] == "ber" else ["r"]):
		var hand := figure.skeleton.find_child("Hand_" + side, false, false) as BoneAttachment3D
		var sword := hand.get_child(0) as Node3D
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _trail_material())
		for i in 9:
			var t := maxf(0.0, time - 0.07 * (8 - i) / 8.0)
			figure.player.seek(t, true)
			var at := figure.skeleton.global_transform * figure.skeleton.get_bone_global_pose(hand.bone_idx) * sword.transform
			at.origin += forward * (WarriorAnims.travel(clip, t) - WarriorAnims.travel(clip, time))
			for along: float in [0.45, 0.82 if _options["evo"] else WarriorAnims.TIP]:
				mesh.surface_set_color(Color(1, 1, 0.9, 0.55 * i / 8.0))
				mesh.surface_add_vertex(at * Vector3(0, along, 0))
		mesh.surface_end()


func _trail_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	return material
