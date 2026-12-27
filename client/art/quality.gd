extends RefCounted
## Calidad gráfica: baja, media (por defecto) o alta, guardada en user://settings.cfg.
##   Quality.set_level("alta")   # desde un menú: guarda y aplica
##   Quality.apply(viewport)     # al entrar en una escena (ArtKit.environment ya lo hace)

const PATH := "user://settings.cfg"
const DEFAULT := "media"
const MAX_FPS := 60  # sin tope, la integrada se calienta para nada
const LEVELS := {
	"baja": {"shadow_size": 1024, "shadow_filter": RenderingServer.SHADOW_QUALITY_HARD, "msaa": Viewport.MSAA_DISABLED,
			"glow": false, "max_height": 720},
	"media": {"shadow_size": 2048, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "msaa": Viewport.MSAA_2X,
			"glow": true, "max_height": 864},
	"alta": {"shadow_size": 4096, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, "msaa": Viewport.MSAA_2X,
			"glow": true, "max_height": 4320},
}

static var _level := ""


static func level() -> String:
	if _level.is_empty():
		var config := ConfigFile.new()
		config.load(PATH)  # si no existe, se queda vacío
		_level = String(config.get_value("graphics", "quality", DEFAULT))
		if not LEVELS.has(_level):
			_level = DEFAULT
	return _level


static func values() -> Dictionary:
	return LEVELS[level()]


static func set_level(name: String, viewport: Viewport = null) -> void:
	_level = name if LEVELS.has(name) else DEFAULT
	var config := ConfigFile.new()
	config.load(PATH)
	config.set_value("graphics", "quality", _level)
	config.save(PATH)
	if viewport:
		apply(viewport)


static func apply(viewport: Viewport) -> void:
	var v := values()
	Engine.max_fps = MAX_FPS
	viewport.msaa_3d = v.msaa
	# (FSR daba más nitidez pero costaba 1,8 ms en esta GPU.)
	# El 3D se dibuja como mucho a `max_height` líneas y se amplía; la interfaz queda nítida.
	var height := viewport.get_visible_rect().size.y
	if viewport is Window:
		height = (viewport as Window).size.y
	viewport.scaling_3d_scale = clampf(float(v.max_height) / maxf(height, 1.0), 0.6, 1.0)
	RenderingServer.directional_shadow_atlas_set_size(v.shadow_size, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(v.shadow_filter)
	RenderingServer.environment_glow_set_use_bicubic_upscale(v.shadow_size > 2048)
