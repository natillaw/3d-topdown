extends RefCounted
## Colores, cajas y tema común de la interfaz. Se usa con `const UiTheme := preload(...)`.

## Colores de docs/ESTILO.md (Interfaz). "NAVY" es el panel morado oscuro.
const NAVY := Color("17151ef2")
const NAVY_DARK := Color("100e16f5")
const NAVY_LIGHT := Color("2c2839f5")
const GOLD := Color("ffc85e")
const GOLD_DIM := Color(1.0, 0.78, 0.37, 0.45)
const TEXT := Color("f2ede4")
const MUTED := Color("a9a3b3")
const HEALTH := Color("c22b26")
const FURY := Color("ffaf35")
const ULT := Color("2c78a9")
const BETTER := Color("8eca37")
const WORSE := Color("e24535")

static var _theme: Theme


## Caja redondeada con borde fino.
static func box(fill: Color, border := GOLD_DIM, radius := 10, width := 1, margin := 0.0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	style.corner_detail = 6
	style.anti_aliasing = true
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin * 0.6
	style.content_margin_bottom = margin * 0.6
	return style


static func font() -> Font:
	return ThemeDB.fallback_font


## Texto con contorno oscuro para dibujar a mano. `at` es el punto de la línea base; con `width` se alinea dentro.
static func text(on: CanvasItem, at: Vector2, what: String, size := 13, color := TEXT,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	on.draw_string_outline(font(), at, what, align, width, size, 4, Color(0, 0, 0, 0.85 * color.a))
	on.draw_string(font(), at, what, align, width, size, color)


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)

	var panel := box(NAVY, GOLD_DIM, 14, 1, 18.0)
	panel.shadow_color = Color(0, 0, 0, 0.35)
	panel.shadow_size = 8
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)

	for type: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, box(NAVY_LIGHT, GOLD_DIM, 9, 1, 14.0))
		t.set_stylebox("hover", type, box(NAVY_LIGHT.lightened(0.10), GOLD, 9, 1, 14.0))
		t.set_stylebox("pressed", type, box(NAVY_DARK, GOLD, 9, 2, 14.0))
		t.set_stylebox("disabled", type, box(Color(NAVY_DARK, 0.6), Color(0.4, 0.4, 0.45, 0.4), 9, 1, 14.0))
		t.set_stylebox("focus", type, box(Color.TRANSPARENT, Color(GOLD, 0.9), 9, 2))
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, Color(1.0, 0.93, 0.74))
		t.set_color("font_pressed_color", type, GOLD.lightened(0.3))
		t.set_color("font_hover_pressed_color", type, GOLD.lightened(0.3))
		t.set_color("font_focus_color", type, TEXT)
		t.set_color("font_disabled_color", type, Color(0.55, 0.58, 0.66))

	# Botón principal (dorado): theme_type_variation = "PrimaryButton".
	t.set_type_variation("PrimaryButton", "Button")
	t.set_stylebox("normal", "PrimaryButton", box(Color(0.80, 0.63, 0.28), Color(1.0, 0.88, 0.55), 10, 1, 14.0))
	t.set_stylebox("hover", "PrimaryButton", box(Color(0.91, 0.74, 0.36), Color(1.0, 0.94, 0.70), 10, 2, 14.0))
	t.set_stylebox("pressed", "PrimaryButton", box(Color(0.66, 0.51, 0.21), Color(1.0, 0.88, 0.55), 10, 2, 14.0))
	t.set_stylebox("focus", "PrimaryButton", box(Color.TRANSPARENT, Color(1, 1, 1, 0.8), 10, 2))
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(key, "PrimaryButton", Color(0.09, 0.07, 0.03))

	t.set_stylebox("normal", "LineEdit", box(NAVY_DARK, GOLD_DIM, 8, 1, 10.0))
	t.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, GOLD, 8, 2))
	t.set_stylebox("read_only", "LineEdit", box(NAVY_DARK, Color(0.4, 0.4, 0.45, 0.4), 8, 1, 10.0))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.6))
	t.set_color("caret_color", "LineEdit", GOLD)

	t.set_stylebox("panel", "PopupMenu", box(NAVY_DARK, GOLD_DIM, 8, 1, 8.0))
	t.set_stylebox("hover", "PopupMenu", box(NAVY_LIGHT, Color.TRANSPARENT, 6, 0))
	t.set_color("font_color", "PopupMenu", TEXT)

	t.set_stylebox("background", "ProgressBar", box(NAVY_DARK, GOLD_DIM, 6))
	t.set_stylebox("fill", "ProgressBar", box(GOLD, Color.TRANSPARENT, 6, 0))

	var line := StyleBoxLine.new()
	line.color = Color(GOLD, 0.35)
	line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	_theme = t
	return _theme
