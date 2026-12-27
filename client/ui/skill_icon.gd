extends Control
## Casilla de habilidad: icono vectorial, tecla, nombre, recarga radial, destello al estar lista.

const UiTheme := preload("res://client/ui/ui_theme.gd")
const SIDE := 62.0
const FLASH := 0.4

var icon := "combo"  # combo, block, charge, shout, wave, ultimate, jump
var key := ""
var title := ""

var _cooldown := 0.0
var _total := 0.0
var _affordable := true
var _active := false
var _charge := -1.0  # 0..1 en la definitiva
var _flash := 0.0
var _pulse := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SIDE + 8, SIDE + 30)
	size = custom_minimum_size
	set_process(false)


## `active`: se está usando (bloqueo o salto). `charge`: carga de la definitiva o -1.
func set_state(cooldown: float, affordable := true, active := false, charge := -1.0) -> void:
	if cooldown <= 0.05:
		cooldown = 0.0
	var finished := _cooldown > 0.0 and cooldown == 0.0
	var filled := charge >= 1.0 and _charge >= 0.0 and _charge < 1.0
	if cooldown > _cooldown + 0.05:
		_total = cooldown
	# Solo se redibuja si se nota el cambio.
	var changed := ceili(cooldown * 30.0) != ceili(_cooldown * 30.0) or affordable != _affordable \
			or active != _active or int(charge * 100.0) != int(_charge * 100.0)
	_cooldown = cooldown
	_affordable = affordable
	_active = active
	_charge = charge
	if finished or filled:
		_flash = FLASH
	set_process(_flash > 0.0 or _charge >= 1.0)
	if changed:
		queue_redraw()


func _is_ready() -> bool:
	return _cooldown == 0.0 and _affordable and (_charge < 0.0 or _charge >= 1.0)


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	_pulse += delta
	queue_redraw()
	if _flash == 0.0 and _charge < 1.0:
		set_process(false)


func _draw() -> void:
	var rect := Rect2(4, 8, SIDE, SIDE)
	var full := _charge >= 1.0
	if full:
		var glow := 0.55 + 0.45 * sin(_pulse * 5.0)
		for i in 4:
			draw_style_box(UiTheme.box(Color.TRANSPARENT, Color(1.0, 0.82, 0.35, (0.5 - i * 0.11) * (0.5 + glow * 0.5)), 12 + i * 2, 2),
					rect.grow(2.0 + i * 2.0))
	var base := UiTheme.NAVY_LIGHT if _is_ready() else UiTheme.NAVY_DARK
	if _active:
		base = Color(0.25, 0.42, 0.68)
	draw_style_box(UiTheme.box(base, Color.TRANSPARENT, 10, 0), rect)
	if _charge >= 0.0 and not full:
		var h := (SIDE - 6.0) * _charge
		draw_rect(Rect2(rect.position.x + 3, rect.end.y - 3 - h, SIDE - 6, h), Color(UiTheme.ULT, 0.45))

	var tint := Color.WHITE if _is_ready() else Color(0.55, 0.60, 0.75, 0.8)
	draw_set_transform(rect.position, 0.0, Vector2.ONE * (SIDE / 64.0))
	_draw_icon(tint)
	draw_set_transform(Vector2.ZERO)

	if _cooldown > 0.0 and _total > 0.0:
		_draw_sweep(rect.grow(-1.0), clampf(_cooldown / _total, 0.0, 1.0))
		var number := "%.1f" % _cooldown if _cooldown < 10.0 else str(ceili(_cooldown))
		UiTheme.text(self, Vector2(rect.position.x, rect.get_center().y + 8), number, 21, Color.WHITE,
				HORIZONTAL_ALIGNMENT_CENTER, SIDE)
	elif _charge >= 0.0 and not full:
		UiTheme.text(self, Vector2(rect.position.x, rect.end.y - 6), "%d %%" % int(_charge * 100.0), 13,
				UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER, SIDE)

	var border := UiTheme.GOLD if _is_ready() else Color(0.42, 0.44, 0.55, 0.8)
	if not _affordable and _cooldown == 0.0:
		border = Color(0.75, 0.30, 0.20)
	if full or _active:
		border = Color(1.0, 0.90, 0.55)
	draw_style_box(UiTheme.box(Color.TRANSPARENT, border, 10, 2 if _is_ready() else 1), rect)
	if _flash > 0.0:
		var f := _flash / FLASH
		draw_style_box(UiTheme.box(Color(1, 1, 0.85, 0.6 * f), Color(1, 1, 1, f), 10, 2), rect.grow(3.0 * (1.0 - f)))

	var width := maxf(22.0, UiTheme.font().get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 10.0)
	var badge := Rect2(0, 0, width, 18)
	draw_style_box(UiTheme.box(UiTheme.NAVY_DARK, UiTheme.GOLD_DIM, 6), badge)
	UiTheme.text(self, Vector2(0, 13.5), key, 13, UiTheme.GOLD.lightened(0.25), HORIZONTAL_ALIGNMENT_CENTER, width)
	UiTheme.text(self, Vector2(0, SIDE + 25), title, 13, UiTheme.TEXT if _is_ready() else UiTheme.MUTED,
			HORIZONTAL_ALIGNMENT_CENTER, SIDE + 8)


## Sombra en abanico que se va retirando en sentido horario.
func _draw_sweep(rect: Rect2, fraction: float) -> void:
	var shade := Color(0.0, 0.0, 0.03, 0.68)
	if fraction >= 0.999:
		draw_style_box(UiTheme.box(shade, Color.TRANSPARENT, 9, 0), rect)
		return
	var center := rect.get_center()
	var start := -PI / 2.0 + TAU * (1.0 - fraction)
	var pie := PackedVector2Array([center])
	var steps := maxi(2, ceili(40.0 * fraction))
	for i in steps + 1:
		pie.append(center + Vector2.from_angle(start + TAU * fraction * i / steps) * SIDE)
	var square := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)])
	for polygon in Geometry2D.intersect_polygons(pie, square):
		draw_colored_polygon(polygon, shade)
	draw_line(center, center + Vector2.from_angle(start) * (rect.size.x * 0.48), Color(1, 1, 1, 0.55), 1.5, true)


func _poly(points: Array, color: Color, tint: Color) -> void:
	var packed := PackedVector2Array(points)
	draw_colored_polygon(packed, color * tint)
	packed.append(packed[0])
	draw_polyline(packed, Color(0.02, 0.03, 0.06, 0.9) * tint, 1.6, true)


## Iconos en un lienzo de 64 x 64.
func _draw_icon(tint: Color) -> void:
	var steel := Color(0.88, 0.91, 0.97)
	var gold := Color(0.95, 0.76, 0.34)
	match icon:
		"combo":  # tres tajos encadenados
			var colors := [Color(0.45, 0.62, 1.0), Color(0.70, 0.82, 1.0), Color.WHITE]
			var slashes := [[Vector2(8, 34), Vector2(19, 13), Vector2(38, 6)], [Vector2(12, 52), Vector2(27, 25), Vector2(53, 13)],
				[Vector2(27, 58), Vector2(44, 41), Vector2(59, 24)]]
			for i in 3:
				var from: Vector2 = slashes[i][0]
				var bend: Vector2 = slashes[i][1]
				var to: Vector2 = slashes[i][2]
				var outer := PackedVector2Array([from])
				var inner := PackedVector2Array()
				for k in range(1, 10):
					var t := k / 10.0
					var point := from.bezier_interpolate(bend, bend, to, t)
					var out := (bend - from.lerp(to, 0.5)).normalized() * sin(t * PI) * 3.6
					outer.append(point + out)
					inner.append(point - out)
				outer.append(to)
				inner.reverse()
				draw_colored_polygon(outer + inner, colors[i] * tint)
		"block":  # escudo
			var shield := [Vector2(13, 13), Vector2(32, 8), Vector2(51, 13), Vector2(49, 34), Vector2(32, 55), Vector2(15, 34)]
			_poly(shield, steel, tint)
			_poly([Vector2(18, 17), Vector2(32, 13), Vector2(46, 17), Vector2(44, 33), Vector2(32, 48), Vector2(20, 33)],
					Color(0.22, 0.40, 0.78), tint)
			draw_rect(Rect2(29, 17, 6, 27), gold * tint)
			draw_rect(Rect2(21, 24, 22, 6), gold * tint)
		"charge":  # escudo que embiste, con estelas
			for line: Array in [[18.0, 5.0], [31.0, 2.0], [44.0, 8.0]]:
				draw_line(Vector2(line[1], line[0]), Vector2(line[1] + 20, line[0]), Color(0.60, 0.80, 1.0) * tint, 3.5, true)
			_poly([Vector2(31, 10), Vector2(52, 13), Vector2(61, 32), Vector2(52, 51), Vector2(31, 54), Vector2(37, 32)],
					steel, tint)
			_poly([Vector2(39, 18), Vector2(49, 20), Vector2(55, 32), Vector2(49, 44), Vector2(39, 46), Vector2(43, 32)],
					Color(0.22, 0.40, 0.78), tint)
			draw_circle(Vector2(49, 32), 4.0, gold * tint, true, -1.0, true)
		"shout":  # cabeza de guerrero gritando
			_poly([Vector2(7, 57), Vector2(12, 42), Vector2(9, 26), Vector2(15, 13), Vector2(27, 9), Vector2(37, 15),
					Vector2(40, 27), Vector2(30, 33), Vector2(39, 43), Vector2(34, 50), Vector2(26, 49), Vector2(28, 57)],
					gold, tint)
			_poly([Vector2(8, 27), Vector2(14, 11), Vector2(28, 6), Vector2(39, 14), Vector2(40, 21), Vector2(20, 23),
					Vector2(17, 33), Vector2(10, 34)], steel, tint)
			draw_circle(Vector2(31, 26), 2.0, Color(0.05, 0.04, 0.08) * tint, true, -1.0, true)
			for i in 3:
				draw_arc(Vector2(36, 38), 9.0 + i * 8.0, -0.65, 0.65, 12, Color(1.0, 0.50, 0.22) * tint, 3.5, true)
		"wave":  # onda de choque en el suelo
			for i in 3:
				var rx := 11.0 + i * 9.0
				var ring := PackedVector2Array()
				for s in 33:
					var a := TAU * s / 32.0
					ring.append(Vector2(32 + cos(a) * rx, 45 + sin(a) * rx * 0.42))
				draw_polyline(ring, Color(0.45, 0.85, 1.0, 1.0 - i * 0.24) * tint, 3.0 - i * 0.5, true)
			_poly([Vector2(20, 44), Vector2(23, 25), Vector2(27, 36), Vector2(32, 8), Vector2(37, 36), Vector2(42, 22),
					Vector2(45, 44), Vector2(32, 48)], steel, tint)
		"ultimate":  # espada que cae sobre un estallido
			var burst := []
			for i in 16:
				var r := 24.0 if i % 2 == 0 else 9.0
				var a := TAU * i / 16.0
				burst.append(Vector2(32 + cos(a) * r, 46 + sin(a) * r * 0.55))
			_poly(burst, Color(1.0, 0.52, 0.18), tint)
			_poly([Vector2(27, 20), Vector2(37, 20), Vector2(36, 41), Vector2(32, 51), Vector2(28, 41)], steel, tint)
			_poly([Vector2(18, 16), Vector2(46, 16), Vector2(43, 22), Vector2(21, 22)], gold, tint)
			_poly([Vector2(29, 7), Vector2(35, 7), Vector2(35, 16), Vector2(29, 16)], Color(0.62, 0.38, 0.22), tint)
			draw_circle(Vector2(32, 6), 3.5, gold * tint, true, -1.0, true)
			for x: float in [11.0, 53.0]:
				draw_line(Vector2(x, 10), Vector2(x, 30), Color(1.0, 0.85, 0.45) * tint, 2.5, true)
		"jump":  # flecha hacia arriba sobre el arco del salto
			_poly([Vector2(32, 7), Vector2(49, 26), Vector2(39, 26), Vector2(39, 42), Vector2(25, 42), Vector2(25, 26),
					Vector2(15, 26)], steel, tint)
			draw_arc(Vector2(32, 66), 24.0, -2.35, -0.79, 16, Color(0.55, 0.90, 0.55) * tint, 4.0, true)
			draw_line(Vector2(19, 49), Vector2(45, 49), Color(0.55, 0.90, 0.55) * tint, 2.0, true)
