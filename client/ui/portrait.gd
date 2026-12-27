extends Control
## Retrato redondo: busto 3D del personaje guardado, renderizado una sola vez, con el nivel debajo.

const UiTheme := preload("res://client/ui/ui_theme.gd")
const PIXELS := 160

var level := 0:
	set(v):
		if v != level:
			level = v
			queue_redraw()

var _view := SubViewport.new()
var _model: LowpolyCharacter
var _frames := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.size = Vector2i(PIXELS, PIXELS)
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.24, 0.40)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.82, 0.92)
	env.environment.ambient_light_energy = 0.6
	_view.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, -35, 0)
	_view.add_child(sun)
	var data := CharacterSave.load_character()
	_model = LowpolyCharacter.new()
	_model.sex = data["sex"]
	_view.add_child(_model)
	_model.build()
	CharacterSave.apply(_model, data)
	_model.rotation_degrees.y = 18
	_model.player.get_animation("ual1/Idle").loop_mode = Animation.LOOP_LINEAR
	_model.player.play("ual1/Idle")
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.56
	camera.position = Vector3(0, 1.63, 2.0)
	_view.add_child(camera)


## Espera a que la pose se aplique, renderiza un fotograma y libera el modelo.
func _process(_delta: float) -> void:
	_frames += 1
	if _frames == 3:
		_model.player.speed_scale = 0.0
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif _frames == 6:
		_model.queue_free()
		queue_redraw()
		set_process(false)


func _draw() -> void:
	var center := size / 2.0
	var radius := size.x / 2.0
	draw_circle(center, radius, UiTheme.NAVY_DARK, true, -1.0, true)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 48:
		var dir := Vector2.from_angle(TAU * i / 48.0)
		points.append(center + dir * (radius - 3.0))
		uvs.append(Vector2(0.5, 0.5) + dir * 0.5)
	draw_polygon(points, PackedColorArray([Color.WHITE]), uvs, _view.get_texture())
	draw_circle(center, radius - 2.5, UiTheme.GOLD, false, 3.0, true)
	draw_circle(center, radius - 0.5, Color(0, 0, 0, 0.7), false, 1.0, true)
	if level > 0:
		var badge := Vector2(center.x, size.y - 6.0)
		draw_circle(badge, 13.0, UiTheme.NAVY_DARK, true, -1.0, true)
		draw_circle(badge, 13.0, UiTheme.GOLD, false, 1.5, true)
		UiTheme.text(self, badge + Vector2(-13, 5), str(level), 14, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER, 26)
