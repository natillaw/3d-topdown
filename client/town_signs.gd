extends Node3D
## Lo que se ve del pueblo que cambia: puertas tapiadas en los talleres cerrados y el signo del ánimo de cada uno.

const PX := 1.0 / 40.0
## Signo -> color. "!" (quiere decirte algo) se ve de más lejos que los demás.
const MOODS := {"!": Color(1.0, 0.82, 0.25), "♥": Color(1.0, 0.45, 0.5), "★": Color(0.55, 0.8, 1.0), "#": Color(1.0, 0.35, 0.25),
	"…!": Color(0.75, 0.65, 1.0), "?": Color(0.9, 0.9, 0.9), "♪": Color(0.6, 0.95, 0.6), "…": Color(0.8, 0.8, 0.8)}
const NEAR := 4.0
const FAR := 7.0

var _shut := {}  # id de taller -> Node3D
var _closed: Array = []


func setup(layout: FloorLayout) -> void:
	var wood := ArtKit.material("wood")
	for building: Dictionary in layout.buildings:
		var id := String(building["id"])
		if not TownMind.data()["workshops"].has(id):
			continue
		var door := Node3D.new()
		# La puerta de los talleres: 0,28 m a la derecha del centro y 0,6 m por detrás de la fachada (city_scenery).
		var foot: Vector2 = building["foot"]
		door.position = Vector3(foot.x * PX + 0.28, 0.0, foot.y * PX - 0.6 + 0.16)
		door.visible = false
		for plank: Array in [[0.42, 0.5], [0.72, -0.38], [0.98, 0.12]]:
			var board := MeshInstance3D.new()
			var shape := BoxMesh.new()
			shape.size = Vector3(0.9, 0.13, 0.06)
			shape.material = wood
			board.mesh = shape
			board.position.y = plank[0]
			board.rotation.z = plank[1] * 0.45
			door.add_child(board)
		var sign := Label3D.new()
		sign.text = "Cerrado"
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sign.no_depth_test = true
		sign.font_size = 46
		sign.outline_size = 14
		sign.pixel_size = 0.004
		sign.modulate = Color(1.0, 0.72, 0.55)
		sign.position = Vector3(0.0, 1.38, 0.1)
		door.add_child(sign)
		add_child(door)
		_shut[id] = door


func apply(town: Dictionary) -> void:
	if town["closed"] == _closed:
		return
	_closed = (town["closed"] as Array).duplicate()
	for id: String in _shut:
		(_shut[id] as Node3D).visible = id in _closed


## Enseña el ánimo al acercarse; `hidden` lo quita (mientras habla).
static func show_mood(label: Label3D, mood: String, distance: float, hidden: bool) -> void:
	label.visible = not hidden and not mood.is_empty() and distance < (FAR if mood == "!" else NEAR)
	if label.visible and label.text != mood:
		label.text = mood
		label.modulate = MOODS.get(mood, Color.WHITE)
