extends Control
## Aviso de subida de nivel: `show_level(n)` desde cualquier escena. Se borra solo.

const UiTheme := preload("res://client/ui/ui_theme.gd")
const SECONDS := 2.8

var pick_text := "Talento por elegir: pulsa T"  # en el piso solo se puede junto a una hoguera
var _level := 0
var _gains := ""
var _pick := false
var _time := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2(440, 120)
	size = Vector2(400, 118)
	pivot_offset = size / 2.0
	visible = false


## `gains`: lo que suben las estadísticas; `pick`: queda un talento por elegir.
func show_level(level: int, gains := "", pick := false) -> void:
	_level = level
	_gains = gains
	_pick = pick
	_time = SECONDS
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_time -= delta
	var age := SECONDS - _time
	scale = Vector2.ONE * (1.0 + 0.35 * maxf(0.0, 1.0 - age / 0.2))
	modulate.a = clampf(_time / 0.5, 0.0, 1.0)
	visible = _time > 0.0


func _draw() -> void:
	draw_style_box(UiTheme.box(UiTheme.NAVY, UiTheme.GOLD, 16, 3), Rect2(Vector2.ZERO, size))
	UiTheme.text(self, Vector2(0, 46), "¡Subes de nivel!", 30, UiTheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	UiTheme.text(self, Vector2(0, 72), ("Ahora eres de nivel %d" % _level) + (" · nueva habilidad: R" if _level == int(PlayerSim.SLOT_UNLOCK["S3"]) else ""), 17, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	UiTheme.text(self, Vector2(0, 94), _gains, 14, UiTheme.BETTER, HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if _pick:
		UiTheme.text(self, Vector2(0, 112), pick_text, 13, UiTheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER, size.x)
