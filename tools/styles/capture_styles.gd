extends Node
## CAPTURE_DIR=... godot --path . --position 12000,12000 --audio-driver Dummy res://tools/styles/capture_styles.tscn
## ONLY=1,4 limita los estilos; sin ONLY hace todo (estilos, resúmenes y proporciones).

const Diorama := preload("res://tools/styles/diorama.gd")
const Presets := preload("res://tools/styles/style_presets.gd")

const INK := Color("f2eee6")
const DIM := Color("a8a4b4")
const PAPER := Color("16141c")

var dir := OS.get_environment("CAPTURE_DIR")


func _ready() -> void:
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
	var only := OS.get_environment("ONLY")
	var wanted: Array = []
	for i in Presets.STYLES.size():
		if only.is_empty() or str(i + 1) in only.split(","):
			wanted.append(i)
	var games: Array = []
	var closes: Array = []
	for i: int in wanted:
		var game := await _shot(i, Vector2i(1280, 720), false)
		var close := await _shot(i, Vector2i(568, 720), true)
		games.append(game)
		closes.append(close)
		await _style_sheet(i, game, close)
	if only.is_empty():
		await _overview("resumen_juego.png", "Vista de juego (cámara real)", games, Vector2i(940, 529))
		await _overview("resumen_cerca.png", "Vista de cerca", closes, Vector2i(568, 720))
	if only.is_empty() or "p" in only.split(","):
		await _proportion_sheet()
	get_tree().quit()


## Renderiza el diorama con un estilo y devuelve la imagen a tamaño final.
func _shot(index: int, size: Vector2i, close: bool, proportion := "Realista", animation := "",
		framing := Callable()) -> Image:
	var view := Diorama.viewport(index, size)
	add_child(view)
	var diorama: Node3D = Diorama.new()
	view.add_child(diorama)
	diorama.build(index, proportion, animation)
	if close and diorama._outline:
		diorama._outline.set_shader_parameter("width", diorama.style.outline.close)
		diorama._face_outline().set_shader_parameter("width", 0.6)
	var cam: Camera3D = diorama.camera(close)
	if framing.is_valid():
		framing.call(cam)
	cam.make_current()
	var out := SubViewport.new()
	out.size = size
	out.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(out)
	out.add_child(diorama.display(view, Vector2(size)))
	for i in 8:
		await RenderingServer.frame_post_draw
	var image := out.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	if not close and animation.is_empty():
		var info := []
		for type: int in [RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW]:
			for what: int in [RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME,
					RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME]:
				info.append(RenderingServer.viewport_get_render_info(view.get_viewport_rid(), type, what))
		print("COSTE estilo %d: visibles %d dibujos / %d tris, sombra %d dibujos / %d tris, render %s" %
				[index + 1, info[0], info[1], info[2], info[3], view.size])
	view.queue_free()
	out.queue_free()
	return image


# ── Láminas ──────────────────────────────────────────────────────────────

func _canvas(size: Vector2i) -> SubViewport:
	var view := SubViewport.new()
	view.size = size
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	_rect(view, Rect2(Vector2.ZERO, size), PAPER)
	return view


func _rect(parent: Node, area: Rect2, color: Color) -> void:
	var rect := ColorRect.new()
	rect.position = area.position
	rect.size = area.size
	rect.color = color
	parent.add_child(rect)


func _text(parent: Node, at: Vector2, text: String, size: int, color := INK, bold := false) -> Label:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Arial"])
	font.font_weight = 700 if bold else 400
	var label := Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _image(parent: Node, at: Vector2, image: Image, size := Vector2.ZERO) -> void:
	var copy := image.duplicate() as Image
	if size != Vector2.ZERO:
		copy.resize(int(size.x), int(size.y), Image.INTERPOLATE_LANCZOS)
	var rect := TextureRect.new()
	rect.texture = ImageTexture.create_from_image(copy)
	rect.position = at
	parent.add_child(rect)


func _save(view: SubViewport, file: String) -> void:
	for i in 4:
		await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(dir + "/" + file)
	view.queue_free()
	print("GUARDADO ", file)


func _style_sheet(index: int, game: Image, close: Image) -> void:
	var style: Dictionary = Presets.STYLES[index]
	var sheet := _canvas(Vector2i(1920, 1080))
	_text(sheet, Vector2(24, 8), "%d" % (index + 1), 76, Color("ffc85e"), true)
	_text(sheet, Vector2(92, 14), style.name, 48, INK, true)
	_text(sheet, Vector2(94, 78), style.note, 23, DIM)
	_image(sheet, Vector2(24, 122), game)
	_image(sheet, Vector2(1328, 122), close)
	_text(sheet, Vector2(24, 852), "Vista de juego · 1280×720, cámara real", 22, DIM)
	_text(sheet, Vector2(1328, 852), "De cerca", 22, DIM)
	_text(sheet, Vector2(24, 900), "Paleta", 28, INK, true)
	var colors := Presets.palette(index)
	var step := 1872.0 / Presets.SWATCHES.size()
	for i in Presets.SWATCHES.size():
		var x := 24 + i * step
		_rect(sheet, Rect2(x, 946, step - 8, 86), colors[Presets.SWATCHES[i][0]])
		var label := _text(sheet, Vector2(x, 1038), Presets.SWATCHES[i][1], 18, INK)
		label.size.x = step - 8
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	await _save(sheet, "estilo_%d.png" % (index + 1))


## Tres arriba y dos centradas debajo.
func _overview(file: String, title: String, images: Array, cell: Vector2i) -> void:
	var gap := 16
	var width := cell.x * 3 + gap * 4
	var sheet := _canvas(Vector2i(width, 100 + (cell.y + 66) * 2 + gap))
	_text(sheet, Vector2(gap, 16), "PixelCombat 3D · Estilos de arte · " + title, 46, INK, true)
	for i in images.size():
		var row := i / 3
		var in_row := mini(3, images.size() - row * 3)
		var left := (width - in_row * cell.x - (in_row - 1) * gap) / 2
		var at := Vector2(left + (i % 3) * (cell.x + gap), 100 + row * (cell.y + 66))
		_text(sheet, at + Vector2(4, 8), "%d · %s" % [i + 1, Presets.STYLES[i].name], 34, INK, true)
		_image(sheet, at + Vector2(0, 60), images[i], Vector2(cell))
	await _save(sheet, file)


func _proportion_sheet() -> void:
	var names := ["Realista", "Heroico"]
	var notes := ["Las proporciones actuales.", "Cabeza, manos, pies y hombros un 17-22 % más grandes; miembros algo más gruesos."]
	var sheet := _canvas(Vector2i(1920, 1480))
	_text(sheet, Vector2(24, 8), "Proporciones · sobre el estilo 5, Pintado a mano", 44, INK, true)
	var framing := func(cam: Camera3D) -> void:
		cam.size = 2.3
		var target := preload("res://tools/styles/scenery.gd").at(-1.7, 0.4, 0.93)
		var basis := Basis.from_euler(Vector3(deg_to_rad(-13.0), deg_to_rad(55.0), 0))
		cam.transform = Transform3D(basis, target + basis.z * 25.0)
	for i in names.size():
		var x := i * 960
		_text(sheet, Vector2(x + 24, 74), "Actual: " + names[i] if i == 0 else "Alternativa: " + names[i], 36,
				Color("ffc85e"), true)
		_text(sheet, Vector2(x + 24, 124), notes[i], 21, DIM)
		var idle := await _shot(4, Vector2i(952, 520), false, names[i], "idle", framing)
		var run := await _shot(4, Vector2i(952, 520), false, names[i], "run", framing)
		var game := await _shot(4, Vector2i(1280, 720), false, names[i], "idle")
		_image(sheet, Vector2(x + 4, 160), idle)
		_image(sheet, Vector2(x + 4, 688), run)
		_image(sheet, Vector2(x + 4, 1216), game.get_region(Rect2i(160, 210, 952, 260)))
		for row: Array in [[168, "Reposo"], [696, "Carrera"], [1224, "Tamaño real en juego"]]:
			_text(sheet, Vector2(x + 20, row[0]), row[1], 24, INK, true)
	await _save(sheet, "proporciones.png")
