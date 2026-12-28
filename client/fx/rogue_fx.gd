extends ClassFx
## Efectos del pícaro: violeta oscuro y acero frío; la huella son dos cortes finos cruzados y un jirón de humo.
## También lo que se lee en el suelo: el arco de Espalda, las cargas de veneno, la daga ancla y la nube de humo.

const PX := 1.0 / 40.0
const VIOLET := [Color("efe4ff"), Color("9a63e0"), Color("3b2260")]
const STEEL := [Color("f2fbff"), Color("aebdd6"), Color("4c5578")]
const VENOM := [Color("f0ffb8"), Color("7fd23c"), Color("2c5c22")]
const SMOKE := [Color("cfc6e6"), Color("8a7fa8"), Color("4a4260")]
const DAGGER := "res://assets/models/lowpoly/dagger.glb"
## Qué manos cortan en cada clip.
const HANDS := {"rog_basic_1": "r", "rog_basic_2": "l", "rog_basic_3": "r", "rog_basic_4": "rl", "rog_cross_strike": "rl",
		"rog_throat": "r", "rog_dance_loop": "rl", "rog_anchor_dash": "rl", "rog_step": ""}

var _later: Array[Array] = []      # [segundos, Callable]
var _backs: Array[MeshInstance3D] = []
var _sectors := {}                 # [radio, encendido] -> ArrayMesh
var _pips: Array[Node3D] = []
var _anchor: Node3D
var _overlay := StandardMaterial3D.new()
var _perfect := -1
var _step_shown := false
var _hidden := false
var _wisp := 0.0
var _quad := QuadMesh.new()
var _blot := GradientTexture2D.new()
var _shade := StandardMaterial3D.new()


func _ready() -> void:
	var fade := Gradient.new()
	fade.offsets = [0.0, 0.55, 1.0]
	fade.colors = [Color(1, 1, 1, 1), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)]
	_blot.gradient = fade
	_blot.fill = GradientTexture2D.FILL_RADIAL
	_blot.fill_from = Vector2(0.5, 0.5)
	_blot.fill_to = Vector2(0.5, 0.0)
	_shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shade.albedo_color = Color(0.45, 0.35, 0.75, 0.55)
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = Color(0.45, 0.95, 0.25, 0.55)


func _process(delta: float) -> void:
	for entry in _later:
		entry[0] -= delta
		if entry[0] <= 0.0:
			entry[1].call()
	_later = _later.filter(func(entry: Array) -> bool: return entry[0] > 0.0)


func event(e: Dictionary) -> bool:
	match String(e["t"]):
		"clip":
			_clip(e["clip"], float(e["at"]))
			return true
		"strike":
			_strike(e)
			return true
		"hit":
			_hit(e)
		"skill":
			if e["id"] == "rog_shadow_step":
				_puff(fighter.position, 1.4)
	return false


func tick(view: Dictionary, _foe: Dictionary, delta: float) -> void:
	var kit: Dictionary = view.get("kit", {})
	_show_backs(kit.get("backs", []), bool(view.get("alive", true)))
	_show_stacks(kit.get("stacks", []))
	_show_anchor(kit.get("anchor", []), float(kit.get("anchor_time", 0.0)), bool(kit.get("anchor_stuck", false)))
	var venom: bool = int(kit.get("venom", 0)) > 0
	for blade in _blades():
		blade.material_overlay = _overlay if venom else null
	var perfect := int(kit.get("perfect", 0))
	if _perfect >= 0 and perfect > _perfect:
		fx.note(fighter.position, "¡Esquiva!")
		fx.art.parry(fighter.position + Vector3.UP * 1.1, fighter.global_basis.z, VIOLET, 0.6)
	_perfect = perfect
	if kit.has("step"):
		if not _step_shown:  # el aviso: humo donde va a aparecer
			var spot := Vector3(kit["step"][0] * PX, fighter.position.y, kit["step"][1] * PX)
			_puff(spot, 1.2)
			fx.art.shockwave(spot, 0.9, VIOLET, 0.25, false)
		_step_shown = true
	elif _step_shown:
		_step_shown = false
		_puff(fighter.position, 1.0)
	var hidden := bool(kit.get("hidden", false))
	_wisp -= delta
	if hidden and _wisp <= 0.0:
		_wisp = 0.18
		_puff(fighter.position, 0.45)
	if hidden != _hidden:
		_hidden = hidden
		var blades := _blades()
		for mesh: MeshInstance3D in fighter.find_children("*", "MeshInstance3D", true, false):
			if mesh not in blades:
				mesh.material_overlay = _shade if hidden else null


## La daga ancla en vuelo, con su estela.
func make_projectile(data: Dictionary) -> Node3D:
	if data["visual"] != "rog_dagger":
		return null
	var holder := Node3D.new()
	var blade := _dagger()
	blade.rotation.x = PI / 2.0
	blade.scale = Vector3.ONE * 1.3
	holder.add_child(blade)
	_wake(blade.find_children("*", "MeshInstance3D", true, false)[0], Vector3(-0.02, -0.05, 0), Vector3(0.02, 0.42, 0), VIOLET, 0.35)
	return holder


## La nube: jirones blandos alrededor del borde, bajos y casi transparentes, para no tapar a nadie.
func make_zone(data: Dictionary) -> Node3D:
	if data["visual"] != "rog_smoke":
		return null
	var radius: float = data["radius"] * PX
	var holder := Node3D.new()
	for i in 44:
		var outer := i < 30
		var angle := TAU * i / (30.0 if outer else 14.0) + fposmod(i * 0.37, 0.3)
		var away := radius * ((0.92 if outer else 0.55) + 0.14 * fposmod(i * 0.618, 1.0) - 0.07)
		var puff := _soft(0.55 if outer else 0.3, i)
		var size := (1.15 if outer else 0.9) * (0.75 + 0.5 * fposmod(i * 0.414, 1.0))
		puff.position = Vector3(cos(angle) * away, 0.2 + 0.25 * fposmod(i * 0.732, 1.0), sin(angle) * away)
		puff.scale = Vector3.ONE * 0.1
		holder.add_child(puff)
		var tween := puff.create_tween()
		tween.tween_property(puff, "scale", Vector3.ONE * size, 0.18).set_ease(Tween.EASE_OUT)
		tween.tween_property(puff, "position", puff.position + Vector3(cos(angle + 1.6) * 0.25, 0.2, sin(angle + 1.6) * 0.25), 1.8).set_trans(Tween.TRANS_SINE)
		tween.tween_property(puff, "scale", Vector3.ONE * 0.05, 0.5)
	return holder


# --- Interior ----------------------------------------------------------------

func _clip(clip: String, at: float) -> void:
	var info: Dictionary = WarriorAnims.clips().get(clip, {})
	var hands: String = HANDS.get(clip, "")
	if hands.is_empty() or info.get("contact", []).is_empty():
		return
	var start := maxf(0.0, float(info["contact"][0]) - at - 0.04)
	var length: float = float(info["contact"][1]) - float(info["contact"][0]) + 0.08
	if info.get("loop", false):
		length = float(info["length"])
	var blades := _blades()
	for i in blades.size():
		if ("r" if i == 0 else "l") in hands:
			var ramp: Array = VENOM if blades[i].material_overlay != null else (STEEL if i == 0 else VIOLET)
			_later.append([start, _trail.bind(blades[i], ramp, length)])


func _trail(blade: MeshInstance3D, ramp: Array, seconds: float) -> void:
	if not is_instance_valid(blade):
		return
	_wake(blade, Vector3(0, 0.12, 0), Vector3(0, 0.56, 0), ramp, seconds)


## Estela de una hoja. Guarda su número y no el nodo: la daga puede desaparecer antes que la estela.
func _wake(blade: Node3D, from: Vector3, to: Vector3, ramp: Array, seconds: float) -> void:
	var id := blade.get_instance_id()
	fx.art.trail(func() -> Array:
			var node := instance_from_id(id) as Node3D
			if node == null or not node.is_inside_tree():
				return []
			var xf := node.global_transform
			return [xf * from, xf * to], ramp, seconds)


func _strike(e: Dictionary) -> void:
	var feet := fighter.position
	var dir := Vector3(e["dir"][0], 0, e["dir"][1])
	var reach: float = e["range"] * PX
	var chest := feet + Vector3.UP * 0.9
	match String(e["id"]):
		"rog_m1":
			var k := int(e["combo"])
			if k < 3:
				fx.art.slash(chest + dir * 0.2, dir, reach + 0.1, 95.0, VIOLET, k == 1, [0.3, -0.3, -0.55][k], 0.13)
			else:
				_cross(chest + dir * 0.45, dir, reach * 0.85)
				fx.art.dust(feet + dir * 0.5, 0.7)
		"rog_throat":
			fx.art.slash(feet + Vector3.UP * 1.15 + dir * 0.25, dir, reach + 0.45, 170.0, VIOLET, false, 0.12, 0.26)
			fx.art.slash(feet + Vector3.UP * 1.18 + dir * 0.25, dir, reach + 0.25, 150.0, STEEL, false, 0.12, 0.18)
			fx.shake(0.08)
		"rog_m2", "rog_anchor_dash":
			var from := Vector3(e["pos"][0] * PX, feet.y, e["pos"][1] * PX)
			_puff(from, 1.1)
			fx.art.thrust(from + Vector3.UP * 0.9, dir, maxf(reach, 0.6), VIOLET, 0.5, 0.3)
			_later.append([0.07, func() -> void:
					_cross(from + dir * reach * 0.55 + Vector3.UP * 0.95, dir, 1.0)
					fx.art.dust(fighter.position, 0.9)])
		"rog_dance":
			fx.art.slash(chest, dir, reach, 200.0, VIOLET, false, 0.35, 0.14)
			_puff(feet, 0.6)
		"rog_venom":
			fx.art.parry(feet + Vector3.UP * 1.4 + dir * 0.3, dir, VENOM, 0.45)
		"rog_smoke":
			_puff(feet, 1.6)


## Dos cortes finos en aspa: la firma del pícaro.
func _cross(at: Vector3, dir: Vector3, radius: float) -> void:
	fx.art.slash(at, dir, radius, 110.0, VIOLET, false, 0.75, 0.16)
	fx.art.slash(at, dir, radius, 110.0, STEEL, true, -0.75, 0.16)


func _hit(e: Dictionary) -> void:
	var at := Vector3(e["pos"][0] * PX, e["z"] * PX + 1.05, e["pos"][1] * PX)
	var dir := at - fighter.position
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.001 else fighter.global_basis.z
	if e["critical"]:  # por la espalda (o con suerte): aspa sobre el blanco y jirón de humo
		_cross(at - dir * 0.3, dir, 0.75)
		_puff(at - Vector3.UP * 0.6, 0.4)
	if e["finisher"]:  # remate del pícaro: aspa enorme violeta y acero sobre el oro común
		_cross(at - dir * 0.2, dir, 1.7)
		_later.append([0.09, _cross.bind(at + Vector3.UP * 0.2, dir, 1.2)])
		_puff(at - Vector3.UP * 0.8, 1.1)
	if e["id"] == "rog_throat":
		fx.art.blood(at, "blood", 1.0, at.y - 1.05, 2.0)


## Jirón de humo: manchas blandas que suben, crecen y se deshacen (el polvo pintado parecía un arbusto).
func _puff(at: Vector3, scale_by: float) -> void:
	for i in 7:
		var puff := _soft(0.8, i)
		var angle := TAU * i / 7.0
		var from := at + Vector3(cos(angle) * 0.18, 0.2 + 0.16 * i, sin(angle) * 0.18) * Vector3(scale_by, 1.0, scale_by)
		puff.position = from
		puff.scale = Vector3.ONE * 0.3 * scale_by
		add_child(puff)
		var tween := puff.create_tween().set_parallel()
		tween.tween_property(puff, "scale", Vector3.ONE * (0.95 - 0.04 * i) * scale_by, 0.3).set_ease(Tween.EASE_OUT)
		tween.tween_property(puff, "position", from + Vector3(cos(angle) * 0.3, 0.45, sin(angle) * 0.3) * scale_by, 0.45).set_ease(Tween.EASE_OUT)
		tween.tween_property(puff.material_override, "albedo_color:a", 0.0, 0.3).set_delay(0.15)
		tween.chain().tween_callback(puff.queue_free)


## Una mancha redonda de borde difuso que mira a la cámara.
func _soft(alpha: float, i: int) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_texture = _blot
	var tint: Color = SMOKE[0] if i % 3 == 0 else (SMOKE[1] if i % 3 == 1 else SMOKE[2])
	material.albedo_color = Color(tint, alpha)
	var node := MeshInstance3D.new()
	node.mesh = _quad
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _blades() -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for child in fighter.skeleton.get_children():
		if child is BoneAttachment3D and not child.is_queued_for_deletion():
			for mesh: MeshInstance3D in child.find_children("*", "MeshInstance3D", true, false):
				out.append(mesh)
	return out


func _dagger() -> Node3D:
	return (load(DAGGER) as PackedScene).instantiate() as Node3D


## El arco trasero de cada enemigo cercano: fino y apagado; encendido y con relleno cuando ya estás dentro.
func _show_backs(backs: Array, alive: bool) -> void:
	while _backs.size() < backs.size():
		var node := MeshInstance3D.new()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_backs.append(node)
	for i in _backs.size():
		var node := _backs[i]
		node.visible = alive and i < backs.size()
		if not node.visible:
			continue
		var back: Dictionary = backs[i]
		node.mesh = _sector(roundf(back["radius"]) * PX + 0.45, back["inside"])
		node.position = Vector3(back["position"][0] * PX, back["z"] * PX + 0.05, back["position"][1] * PX)
		node.rotation.y = atan2(-back["facing"][0], -back["facing"][1])


func _sector(radius: float, lit: bool) -> ArrayMesh:
	var key := [radius, lit]
	if _sectors.has(key):
		return _sectors[key]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := deg_to_rad(70.0)
	var bands: Array = [[radius - 0.09, radius, Color(0.3, 0.12, 0.55, 0.65)]]
	if lit:
		bands = [[radius - 0.16, radius + 0.06, Color(0.93, 0.85, 1.0, 0.95)], [radius * 0.45, radius - 0.16, Color(0.6, 0.3, 0.95, 0.4)]]
	for band: Array in bands:
		for i in 14:
			var a := -half + half * 2.0 * i / 14.0
			var b := -half + half * 2.0 * (i + 1) / 14.0
			for corner: Array in [[a, band[0]], [a, band[1]], [b, band[1]], [a, band[0]], [b, band[1]], [b, band[0]]]:
				surface.set_color(band[2])
				surface.add_vertex(Vector3(sin(corner[0]), 0.0, cos(corner[0])) * float(corner[1]))
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(material)
	_sectors[key] = surface.commit()
	return _sectors[key]


## Cargas de veneno: hasta cuatro rombos verdes sobre la cabeza.
func _show_stacks(marks: Array) -> void:
	while _pips.size() < marks.size():
		var row := Node3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.12
		mesh.height = 0.34
		mesh.radial_segments = 4
		mesh.rings = 1
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = VENOM[1]
		material.no_depth_test = true
		for i in 4:
			var pip := MeshInstance3D.new()
			pip.mesh = mesh
			pip.material_override = material
			pip.position = Basis(Vector3.UP, PI / 4.0) * Vector3((i - 1.5) * 0.3, 0, 0)
			row.add_child(pip)
		add_child(row)
		_pips.append(row)
	for i in _pips.size():
		_pips[i].visible = i < marks.size()
		if not _pips[i].visible:
			continue
		_pips[i].position = Vector3(marks[i]["position"][0] * PX, fighter.position.y + 2.55, marks[i]["position"][1] * PX)
		for k in 4:
			(_pips[i].get_child(k) as Node3D).visible = k < int(marks[i]["count"])


## La daga clavada (en el suelo o en el enemigo) con un anillo que se cierra con el tiempo que queda.
func _show_anchor(at: Array, left: float, stuck: bool) -> void:
	if at.is_empty():
		if _anchor != null:
			_anchor.visible = false
		return
	if _anchor == null:
		_anchor = Node3D.new()
		var blade := _dagger()
		blade.name = "Blade"
		_anchor.add_child(blade)
		var ring := MeshInstance3D.new()
		ring.name = "Ring"
		var torus := TorusMesh.new()
		torus.inner_radius = 0.36
		torus.outer_radius = 0.44
		ring.mesh = torus
		ring.scale.y = 0.15
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = VIOLET[1]
		ring.material_override = material
		_anchor.add_child(ring)
		add_child(_anchor)
		fx.art.dust(Vector3(at[0] * PX, fighter.position.y, at[1] * PX), 0.7)
	_anchor.visible = true
	_anchor.position = Vector3(at[0] * PX, fighter.position.y, at[1] * PX)
	var blade: Node3D = _anchor.get_node("Blade")
	blade.position = Vector3(0, 2.6 if stuck else 0.5, 0)  # clavada: sobre su cabeza, que se vea
	blade.rotation = Vector3(PI - 0.35, 0, 0.3)  # de punta hacia abajo
	blade.scale = Vector3.ONE * 1.4
	var ring: Node3D = _anchor.get_node("Ring")
	ring.position.y = 0.05
	ring.scale = Vector3(1, 0.15, 1) * (0.5 + 0.5 * clampf(left / 2.5, 0.0, 1.0))
