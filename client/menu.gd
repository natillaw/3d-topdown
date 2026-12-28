extends Control
## Menú de inicio. También admite argumentos: `-- --host`, `-- --join=IP`, `--lag=100`.

const Duel := preload("res://client/duel.gd")
const Quality := preload("res://client/art/quality.gd")
const Loading := preload("res://client/art/loading.gd")
const Pace := preload("res://client/pace.gd")

var _address := LineEdit.new()
var _lag := SpinBox.new()
static var _args_used := false


func _ready() -> void:
	Quality.apply(get_viewport())
	# La ciudad se va leyendo del disco mientras el jugador está en el menú.
	ResourceLoader.load_threaded_request("res://client/city.tscn")
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(360, 0)
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title := Label.new()
	title.text = "PixelCombat 3D"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	box.add_child(title)
	_button(box, "Jugar", func() -> void:
		Loading.change_scene(get_tree(), "res://client/city.tscn" if CharacterSave.exists() else "res://client/creator.tscn"))
	_button(box, "Personaje", func() -> void: get_tree().change_scene_to_file("res://client/creator.tscn"))
	_button(box, "Practicar contra el bot", func() -> void: get_tree().change_scene_to_file("res://client/arena.tscn"))
	_button(box, "Duelo: crear partida", func() -> void: _duel(""))
	_address.placeholder_text = "IP del anfitrión"
	_address.text = "127.0.0.1"
	box.add_child(_address)
	_button(box, "Duelo: unirse", func() -> void: _duel(_address.text.strip_edges()))
	_lag.max_value = 400
	_lag.step = 10
	_lag.prefix = "Retraso simulado:"
	_lag.suffix = "ms"
	_lag.visible = OS.is_debug_build() and "--lag-menu" in OS.get_cmdline_user_args()  # herramienta de pruebas
	box.add_child(_lag)
	var quality := OptionButton.new()
	for name: String in Quality.LEVELS:
		quality.add_item("Gráficos: " + name)
	quality.selected = Quality.LEVELS.keys().find(Quality.level())
	quality.item_selected.connect(func(i: int) -> void: Quality.set_level(Quality.LEVELS.keys()[i], get_viewport()))
	box.add_child(quality)
	var pace := OptionButton.new()
	for value: float in Pace.CHOICES:
		pace.add_item("Ritmo del combate: %s" % str(snappedf(value, 0.01)).replace(".", ","))
	pace.selected = Pace.CHOICES.find(Pace.chosen())
	pace.item_selected.connect(func(i: int) -> void: Pace.choose(Pace.CHOICES[i]))
	box.add_child(pace)
	_button(box, "Salir", func() -> void: get_tree().quit())
	if not _args_used:
		_args_used = true
		_from_args.call_deferred()


func _button(box: VBoxContainer, text: String, action: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 40
	button.pressed.connect(action)
	box.add_child(button)


func _duel(address: String) -> void:
	Duel.options = {"join": address, "lag": int(_lag.value)}
	get_tree().change_scene_to_file("res://client/duel.tscn")


func _from_args() -> void:
	var target: Variant = null
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--lag="):
			_lag.value = float(arg.trim_prefix("--lag="))
		elif arg == "--host":
			target = ""
		elif arg.begins_with("--join="):
			target = arg.trim_prefix("--join=")
	if target != null:
		_duel(target)
