extends Node3D
## Luz, cielo, brillo y acabado de color del estilo. Se crea con ArtKit.environment().

const VIGNETTE := preload("res://client/art/shaders/vignette.gdshader")
const Quality := preload("res://client/art/quality.gd")
## Dirección hacia el sol vista desde la cámara fija: desde la izquierda, algo de frente y alto.
const SUN_FROM := Vector3(-0.184, 0.68, 0.665)

var day := 1.0
var environment := Environment.new()
var sun := DirectionalLight3D.new()
var grade := ColorRect.new()
var day_glow := true  # false: sin brillo de día (la ciudad); el combate lo necesita


func _init() -> void:
	environment.background_mode = Environment.BG_COLOR
	# El material pintado ignora la luz ambiente; esto es para materiales estándar que queden.
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_energy = 0.5
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.05
	environment.glow_intensity = 0.4
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.05
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	sun.transform = Transform3D(Basis.looking_at(-SUN_FROM.normalized()), Vector3.ZERO)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 45.0  # pensado para una cámara a 25-30 m
	sun.shadow_bias = 0.09
	sun.shadow_normal_bias = 3.0
	sun.shadow_blur = 1.5
	add_child(sun)

	var layer := CanvasLayer.new()
	layer.layer = -1  # encima del 3D y por debajo de la interfaz
	grade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grade.material = ShaderMaterial.new()
	(grade.material as ShaderMaterial).shader = VIGNETTE
	layer.add_child(grade)
	add_child(layer)


func _ready() -> void:
	Quality.apply(get_viewport())
	# La escala del 3D depende del alto: se recalcula al maximizar o cambiar la ventana.
	get_viewport().size_changed.connect(func() -> void: Quality.apply(get_viewport()))
	set_day(day)


## 1 = día (el aspecto de referencia), 0 = noche.
func set_day(amount: float) -> void:
	day = clampf(amount, 0.0, 1.0)
	sun.light_color = Color(0.42, 0.52, 0.95).lerp(Color.WHITE, day)
	sun.light_energy = lerpf(0.75, 1.0, day)
	environment.background_color = Color("101428").lerp(ArtKit.PALETTE.sky, day)
	environment.ambient_light_color = Color(0.40, 0.48, 0.75).lerp(Color(0.75, 0.8, 0.9), day)
	environment.adjustment_saturation = lerpf(0.9, 1.05, day)
	environment.glow_enabled = Quality.values().glow and (day_glow or day < 0.7 or Quality.level() == "alta")
	(grade.material as ShaderMaterial).set_shader_parameter("vignette", lerpf(0.4, 0.28, day))
