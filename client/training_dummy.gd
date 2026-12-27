class_name TrainingDummy
extends Node3D
## Poste de práctica: madera, cuerpo de paja y cabeza de saco. Se dobla hacia donde lo empujan y vuelve; nunca muere.

const WOOD := Color(0.40, 0.31, 0.22)
const STRAW := Color(0.80, 0.64, 0.32)
const ROPE := Color(0.55, 0.40, 0.24)
const SACK := Color(0.72, 0.62, 0.46)

static var _materials := {}

var hits := 0  # golpes recibidos

var _body := Node3D.new()
var _head := Node3D.new()
var _lean := Vector2.ZERO       # inclinación actual (rad) hacia x, z
var _speed := Vector2.ZERO
var _spin := 0.0
var _spin_speed := 0.0
var _squash := 0.0


func _ready() -> void:
	_cylinder(self, 0.34, 0.40, 0.10, 8, WOOD, Vector3(0, 0.05, 0))
	for i in 3:
		var brace := _cylinder(self, 0.035, 0.045, 0.62, 5, WOOD, Vector3(0, 0.26, 0.20).rotated(Vector3.UP, TAU * i / 3.0))
		brace.rotation = Vector3(-0.72, TAU * i / 3.0, 0)
	add_child(_body)
	_body.position.y = 0.10
	_cylinder(_body, 0.075, 0.085, 1.55, 7, WOOD, Vector3(0, 0.78, 0))
	_cylinder(_body, 0.24, 0.20, 0.34, 9, STRAW, Vector3(0, 1.10, 0))
	_cylinder(_body, 0.20, 0.25, 0.30, 9, STRAW, Vector3(0, 0.78, 0))
	for y: float in [0.68, 0.94, 1.22]:
		_cylinder(_body, 0.235, 0.235, 0.045, 9, ROPE, Vector3(0, y, 0))
	var arms := _cylinder(_body, 0.045, 0.045, 1.15, 6, WOOD, Vector3(0, 1.17, 0))
	arms.rotation.z = PI / 2.0
	for side: float in [-1.0, 1.0]:
		var bundle := _cylinder(_body, 0.09, 0.07, 0.24, 7, STRAW, Vector3(side * 0.46, 1.17, 0))
		bundle.rotation.z = PI / 2.0 * side
	_body.add_child(_head)
	_head.position.y = 1.34
	_cylinder(_head, 0.10, 0.13, 0.10, 8, SACK, Vector3(0, 0.05, 0))
	_cylinder(_head, 0.13, 0.12, 0.14, 8, SACK, Vector3(0, 0.17, 0))
	_cylinder(_head, 0.05, 0.13, 0.08, 8, SACK, Vector3(0, 0.28, 0))
	_cylinder(_head, 0.125, 0.115, 0.03, 8, ROPE, Vector3(0, 0.02, 0))
	for side: float in [-1.0, 1.0]:
		_cylinder(_head, 0.022, 0.022, 0.02, 6, Color(0.12, 0.09, 0.07), Vector3(side * 0.05, 0.18, 0.125)).rotation.x = PI / 2.0


## Golpe desde `from` (posición en el mundo). `strength`: 1 = básico, 2 = pesado.
func hit(from: Vector3, strength := 1.0) -> void:
	hits += 1
	var away := global_position - from
	var local := global_basis.inverse() * Vector3(away.x, 0, away.z).normalized()
	_speed += Vector2(local.x, local.z) * 5.5 * strength
	_spin_speed += (7.0 if fposmod(from.x * 7.3 + from.z * 3.1, 1.0) > 0.5 else -7.0) * strength
	_squash = minf(0.16, 0.07 * strength)


func reset() -> void:
	_lean = Vector2.ZERO
	_speed = Vector2.ZERO
	_spin = 0.0
	_spin_speed = 0.0
	_squash = 0.0


func _process(delta: float) -> void:
	# Muelle amortiguado: se dobla, se pasa un poco y queda quieto en cosa de medio segundo.
	var step := minf(delta, 0.033)
	_speed += (-_lean * 260.0 - _speed * 11.0) * step
	_lean = (_lean + _speed * step).limit_length(0.55)
	_spin_speed += (-_spin * 190.0 - _spin_speed * 8.0) * step
	_spin = clampf(_spin + _spin_speed * step, -0.7, 0.7)
	_squash = move_toward(_squash, 0.0, delta * 0.9)
	_body.rotation = Vector3(_lean.y, _spin * 0.5, -_lean.x)
	_body.scale = Vector3(1.0 + _squash, 1.0 - _squash * 0.6, 1.0 + _squash)
	_head.rotation = Vector3(_lean.y * 1.1, _spin, -_lean.x * 1.1)  # la cabeza llega más lejos que el cuerpo


func _cylinder(parent: Node3D, top: float, bottom: float, height: float, sides: int, color: Color, at: Vector3) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 1.0
		_materials[color] = material
	mesh.material = _materials[color]
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	parent.add_child(part)
	return part
