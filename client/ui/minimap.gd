extends Control
## Minimapa redondo reutilizable. Solo recibe datos simples, en las unidades 2D del mundo (px de simulación).
##   set_world(tamaño, formas)   formas: {kind: "rect"|"road"|"water"|"platform", rect: Rect2 | points: PackedVector2Array,
##                               color?: Color}
##   set_player(posición, hacia)
##   set_points(puntos)          puntos: {position: Vector2, type?: "enemy"|"ally"|"npc"|"shop"|"quest",
##                               color?: Color, edge?: bool (se queda en el borde si cae fuera)}
## `place` es el nombre del lugar (encima). `view_radius` > 0 centra el mapa en el jugador; 0 enseña todo el mundo.
## Gira 45° como la cámara isométrica: arriba en el mapa es arriba en pantalla.

const UiTheme := preload("res://client/ui/ui_theme.gd")
const YAW := PI / 4.0
const TITLE := 26.0
const COLORS := {"rect": Color(0.42, 0.36, 0.30), "road": Color(0.62, 0.54, 0.40), "water": Color(0.22, 0.48, 0.74),
	"platform": Color(0.55, 0.53, 0.47)}
const POINTS := {"enemy": Color(0.95, 0.28, 0.24), "ally": Color(0.40, 0.90, 0.45), "npc": Color(0.95, 0.95, 0.95),
	"shop": Color(0.35, 0.80, 0.95), "quest": Color(1.0, 0.82, 0.25)}

var place := "":
	set(v):
		if v != place:
			place = v
			queue_redraw()
var view_radius := 0.0
var diameter := 150.0:
	set(v):
		diameter = v
		custom_minimum_size = Vector2(v, v + TITLE)
		size = custom_minimum_size
		queue_redraw()

var _world := Vector2(960, 960)
var _shapes: Array = []
var _points: Array = []
var _at := Vector2.ZERO
var _facing := Vector2.UP


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	diameter = 150.0


func set_world(world_size: Vector2, shapes: Array = []) -> void:
	_world = world_size
	_shapes = shapes
	queue_redraw()


func set_player(at: Vector2, facing: Vector2) -> void:
	# Menos de un píxel de mapa o unos pocos grados no se notan.
	if at.distance_to(_at) * _scale() < 0.5 and absf(facing.angle_to(_facing)) < 0.08:
		return
	_at = at
	_facing = facing
	queue_redraw()


func set_points(points: Array) -> void:
	if points == _points:
		return
	_points = points.duplicate(true)
	queue_redraw()


func _scale() -> float:
	return (diameter / 2.0 - 5.0) / (view_radius if view_radius > 0.0 else _world.length() / 2.0)


func _center() -> Vector2:
	return Vector2(size.x / 2.0, TITLE + diameter / 2.0)


func _to_map(at: Vector2) -> Vector2:
	var focus := _at if view_radius > 0.0 else _world / 2.0
	return _center() + (at - focus).rotated(YAW) * _scale()


func _draw() -> void:
	var center := _center()
	var radius := diameter / 2.0
	if not place.is_empty():
		var width := minf(size.x, UiTheme.font().get_string_size(place, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24.0)
		var tag := Rect2((size.x - width) / 2.0, 0, width, 22)
		draw_style_box(UiTheme.box(UiTheme.NAVY, UiTheme.GOLD_DIM, 11), tag)
		UiTheme.text(self, Vector2(tag.position.x, 16), place, 14, UiTheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER, width)
	draw_circle(center, radius, UiTheme.NAVY_DARK, true, -1.0, true)
	var clip := PackedVector2Array()
	for i in 48:
		clip.append(center + Vector2.from_angle(TAU * i / 48.0) * (radius - 4.0))
	var full := Rect2(Vector2.ZERO, _world)
	_shape(_corners(full), Color(0.20, 0.29, 0.22), clip)
	for shape: Dictionary in _shapes:
		var local: PackedVector2Array = shape["points"] if shape.has("points") else _corners(shape["rect"])
		var color: Color = shape.get("color", COLORS.get(shape.get("kind", "rect"), COLORS["rect"]))
		_shape(local, color, clip)
	for point: Dictionary in _points:
		var at := _to_map(point["position"])
		var limit := radius - 8.0
		if at.distance_to(center) > limit:
			if not point.get("edge", false):
				continue
			at = center + (at - center).limit_length(limit)
		var color: Color = point.get("color", POINTS.get(point.get("type", "npc"), Color.WHITE))
		draw_circle(at, 4.5, Color(0, 0, 0, 0.8), true, -1.0, true)
		draw_circle(at, 3.2, color, true, -1.0, true)
	var me := _to_map(_at)
	me = center + (me - center).limit_length(radius - 9.0)
	var dir := _facing.rotated(YAW).normalized() if _facing.length_squared() > 0.001 else Vector2.UP
	var side := dir.orthogonal()
	var arrow := PackedVector2Array([me + dir * 8.0, me - dir * 5.0 + side * 5.5, me - dir * 2.0, me - dir * 5.0 - side * 5.5])
	draw_colored_polygon(arrow, Color.WHITE)
	arrow.append(arrow[0])
	draw_polyline(arrow, Color(0, 0, 0, 0.85), 1.2, true)
	draw_circle(center, radius - 2.0, UiTheme.GOLD, false, 2.5, true)
	draw_circle(center, radius, Color(0, 0, 0, 0.7), false, 1.0, true)


func _corners(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


func _shape(world_points: PackedVector2Array, color: Color, clip: PackedVector2Array) -> void:
	var mapped := PackedVector2Array()
	for point in world_points:
		mapped.append(_to_map(point))
	for polygon in Geometry2D.intersect_polygons(mapped, clip):
		if polygon.size() < 3 or Geometry2D.triangulate_polygon(polygon).is_empty():
			continue
		draw_colored_polygon(polygon, color)
		var outline := polygon.duplicate()
		outline.append(polygon[0])
		draw_polyline(outline, Color(0, 0, 0, 0.45), 1.0, true)
