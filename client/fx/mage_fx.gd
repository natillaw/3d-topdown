extends ClassFx
## Efectos del mago: los orbes que giran a su alrededor, el muro de hielo, el vórtice, el meteoro, el rayo y la cadena.
## Azul arcano y hielo; el fuego, solo en el meteoro. Solo dibuja lo que cuenta el servidor (view["kit"]).
## Pocas piezas y materiales compartidos: nada de nubes de partículas.

const PX := 1.0 / 40.0
const DRY_BELOW := 20.0
const ORB_HEIGHT := 1.35
const ORB_RADIUS := 0.62
const ARCANE := [Color("f2fdff"), Color("63c8ff"), Color("2b4fc4")]  # núcleo, medio, borde
const FROST := [Color("ffffff"), Color("a9dcff"), Color("4b86c9")]
const RAY_CHARGE := 0.84  # segundos desde que alza el bastón hasta la carga completa

## Lo plano y pintado del mago (llama, mancha, rayo, orbe): una malla cuadrada y un solo material.
const PAINT_CODE := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D brush_tex : filter_linear_mipmap, repeat_enable;
instance uniform vec4 core : source_color = vec4(1.0);
instance uniform vec4 mid : source_color = vec4(1.0);
instance uniform vec4 edge : source_color = vec4(0.0, 0.0, 0.0, 1.0);
instance uniform vec4 data = vec4(0.0); // x forma, y opacidad, z largo/ancho del rayo, w semilla

void fragment() {
	int shape = int(data.x + 0.5);
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float n = texture(brush_tex, UV * 0.6 + vec2(data.w, -TIME * 0.5)).r - 0.5;
	float heat = 0.0;
	float alpha = 0.0;
	if (shape == 0) { // llama: gota que sube y se deshilacha
		float h = (p.y + 1.0) * 0.5;
		float lick = texture(brush_tex, vec2(p.x * 0.9 + data.w * 3.1, h * 0.7 - TIME * 1.9)).r - 0.5;
		float width = 0.85 * sqrt(max(h, 0.0)) * (1.0 - h) * 1.7;
		float body = width + lick * 0.75 * h - abs(p.x + lick * 0.5 * h);
		alpha = smoothstep(-0.02, 0.05, body) * (1.0 - smoothstep(0.82, 1.0, h));
		heat = body * 1.5 + (0.45 - h) * 0.7;
	} else if (shape == 1) { // mancha suave: sombra, chamusco
		float r = length(p) + n * 0.45;
		alpha = 1.0 - smoothstep(0.35, 1.0, r);
		heat = 1.0 - r * 1.3;
	} else if (shape == 2) { // rayo: núcleo vivo, borde que se funde y puntas redondas
		float along = UV.x * (data.z + 2.0) - 1.0; // en semianchos, desde el origen
		float across = p.y;
		float d = length(vec2(max(max(-along, along - data.z), 0.0), across));
		float wave = texture(brush_tex, vec2(along * 0.09 - TIME * 3.0, across * 0.35 + data.w)).r - 0.5;
		d += wave * 0.32;
		alpha = 1.0 - smoothstep(0.45, 1.0, d);
		heat = 1.0 - d * 1.55;
	} else { // orbe: bola con brillo arriba a la izquierda, canto claro y halo
		float r = length(p);
		float ball = 1.0 - smoothstep(0.52, 0.58, r);
		float halo = (1.0 - smoothstep(0.55, 1.0, r)) * 0.4;
		alpha = max(ball, halo);
		float light = 1.0 - smoothstep(0.0, 0.3, length(p - vec2(-0.18, 0.2)));
		heat = ball * (0.3 + light * 1.2 + smoothstep(0.34, 0.56, r) * 0.25 + n * 0.3);
	}
	vec3 color = mix(edge.rgb, mid.rgb, smoothstep(0.08, 0.3, heat));
	ALBEDO = mix(color, core.rgb, smoothstep(0.55, 0.75, heat));
	ALPHA = alpha * data.y * edge.a;
}
"""
## Roca del meteoro: oscura, pintada a caras y con grietas al rojo.
const ROCK_CODE := """shader_type spatial;
render_mode unshaded;
uniform sampler2D brush_tex : filter_linear_mipmap, repeat_enable;
varying vec3 at;
varying vec3 face;

void vertex() {
	at = VERTEX;
	face = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float n = texture(brush_tex, at.xy * 1.1 + at.zz * 0.6).r;
	float m = texture(brush_tex, at.zy * 0.9 + 0.37).r;
	float crack = 1.0 - smoothstep(0.012, 0.05, abs(n - m));
	float light = clamp(dot(face, normalize(vec3(-0.3, 0.9, 0.3))) * 0.5 + 0.5, 0.0, 1.0);
	vec3 stone = mix(vec3(0.015, 0.008, 0.008), vec3(0.14, 0.06, 0.035), smoothstep(0.35, 0.8, light + (n - 0.5) * 0.5));
	vec3 glow = mix(vec3(1.0, 0.13, 0.01), vec3(1.0, 0.72, 0.18), smoothstep(0.6, 1.0, crack));
	ALBEDO = mix(stone, glow, crack);
}
"""
static var _paint_material: ShaderMaterial
static var _rock_material: ShaderMaterial

static var _materials := {}
static var _meshes := {}

var _orbs: Array[Node3D] = []
var _nodes := {}   # "muro:3" -> Node3D vivo mientras el servidor lo cuente
var _seen := {}    # destellos ya dibujados
var _time := 0.0
var _shield: Node3D
var _orb_count := 0
var _dry: Label3D
var _charge := 0.0      # segundos cargando el rayo (0 = no carga)
var _gather: Node3D     # la luz que se junta en la punta del bastón
var _trail: Array = [[], [], []]  # sitios por los que pasó cada orbe


func _ready() -> void:
	for i in 3:
		# El orbe y tres copias menguantes que lo siguen.
		var orb := Node3D.new()
		for j in 4:
			var ball := _quad(3.0, ARCANE, 1.0 if j == 0 else 0.5 - 0.13 * j)
			ball.top_level = true
			orb.add_child(ball)
		orb.visible = false
		add_child(orb)
		_orbs.append(orb)
	_dry = Label3D.new()
	_dry.text = "SIN MANÁ"
	_dry.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_dry.no_depth_test = true
	_dry.pixel_size = 0.005
	_dry.font_size = 44
	_dry.outline_size = 14
	_dry.modulate = Color("8fc4ff")
	_dry.outline_modulate = Color("0d1433")
	_dry.visible = false
	add_child(_dry)
	if fighter != null:
		_dress()


## Lo que lo distingue de lejos: sombrero de pico, esclavina y faldón. Cuelgan de sus huesos.
func _dress() -> void:
	var blue := ArtKit.material("holy_deep", Color(0.75, 0.75, 0.95), true)
	var dark := ArtKit.material("holy_deep", Color(0.45, 0.45, 0.68), true)
	var gold := ArtKit.material("gold", Color.WHITE, true)
	_hang("Head", [[_tube(0.3, 0.3, 0.025), dark, Vector3(0, 0.17, 0), 0.0], [_tube(0.125, 0.165, 0.06), gold, Vector3(0, 0.2, 0), 0.0],
			[_tube(0.055, 0.14, 0.24), blue, Vector3(0, 0.34, -0.01), -0.12], [_tube(0.0, 0.058, 0.2), blue, Vector3(0, 0.53, -0.08), -0.6]])
	_hang("spine_03", [[_tube(0.11, 0.3, 0.19), dark, Vector3(0, 0.13, -0.01), 0.0]])
	_hang("pelvis", [[_tube(0.165, 0.3, 0.5), blue, Vector3(0, -0.19, 0), 0.0], [_tube(0.297, 0.31, 0.05), gold, Vector3(0, -0.43, 0), 0.0],
			[_tube(0.18, 0.185, 0.07), gold, Vector3(0, 0.07, 0), 0.0]])


## `pieces`: [malla, material, sitio desde el hueso en reposo, inclinación].
func _hang(bone: String, pieces: Array) -> void:
	var skeleton := fighter.skeleton
	var id := skeleton.find_bone(bone)
	if id < 0:
		return
	var holder := BoneAttachment3D.new()
	holder.bone_name = bone
	skeleton.add_child(holder)
	var rest := skeleton.get_bone_global_rest(id)
	for piece: Array in pieces:
		var node := MeshInstance3D.new()
		node.mesh = piece[0]
		node.material_override = piece[1]
		node.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, piece[3]), rest.origin + piece[2])
		holder.add_child(node)


static func _tube(top: float, bottom: float, height: float) -> Mesh:
	var key := "tube %.3f %.3f %.3f" % [top, bottom, height]
	if not _meshes.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = top
		mesh.bottom_radius = bottom
		mesh.height = height
		mesh.radial_segments = 9
		mesh.rings = 0
		mesh.cap_top = top > 0.01 and height < 0.08
		mesh.cap_bottom = height < 0.08
		_meshes[key] = mesh
	return _meshes[key]


func event(e: Dictionary) -> bool:
	# Sus golpes no dejan estela ni tajo: los dibuja este guion.
	if e["t"] == "clip":
		return true
	if e["t"] == "charged":
		fx.art.impact(fighter.sword.global_position, ARCANE, 0.8)
		return true
	return e["t"] == "strike"


func tick(view: Dictionary, _foe: Dictionary, delta: float) -> void:
	_time += delta
	if fighter == null or fx == null:
		return
	var kit: Dictionary = view.get("kit", {})
	var charging := fighter._clip.contains("mag_ray_raise") or fighter._clip.contains("mag_ray_hold")
	_charge = _charge + delta if charging else 0.0
	_draw_charge()
	_draw_orbs(int(kit.get("orbs", 0)), delta)
	# Por debajo de lo que cuesta el hechizo más barato: se lee sin mirar la barra, también en el rival.
	_dry.visible = float(view.get("resource", 100.0)) < DRY_BELOW
	_dry.global_position = fighter.global_position + Vector3.UP * (2.75 + 0.04 * sin(_time * 5.0))
	var alive := {}
	for wall: Dictionary in kit.get("walls", []):
		_draw_wall(wall, alive)
	for vortex: Dictionary in kit.get("vortices", []):
		_draw_vortex(vortex, alive)
	for meteor: Dictionary in kit.get("meteors", []):
		_draw_meteor(meteor, alive)
	_draw_casting(kit.get("casting", {}), alive)
	_draw_ghost(kit.get("ghost", {}), alive)
	_draw_shield(float(kit.get("shield", 0.0)))
	for effect: Dictionary in kit.get("effects", []):
		if not _seen.has(int(effect["id"])):
			_seen[int(effect["id"])] = true
			_burst(effect)
	for key: String in _nodes.keys():
		if not alive.has(key):
			var node: Node3D = _nodes[key]
			_nodes.erase(key)
			if key.begins_with("wall:"):
				_shatter(node)
			else:
				node.queue_free()


func make_projectile(data: Dictionary) -> Node3D:
	if not String(data["visual"]).begins_with("arcane"):
		return null
	var big := String(data["visual"]) == "arcane_dart_big"
	var node := Node3D.new()
	var body := Node3D.new()
	node.add_child(body)
	var head := _mesh("dart", _material("dart", Color("eafcff")))
	head.scale = Vector3.ONE * (1.7 if big else 1.0)
	body.add_child(head)
	var tail := _mesh("tail", _material("tail", Color(0.3, 0.68, 1.0, 0.55), true))
	tail.scale = Vector3(1.7, 1.7, 1.4) if big else Vector3.ONE
	body.add_child(tail)
	# Solo dibujo: sale de la mano (primer dardo) o del cristal y en un instante alcanza el camino del servidor.
	var from := _hand() if fighter._clip.ends_with("bolt_1") else _tip()
	var at := Vector3(data["position"][0] * PX, float(data["z"]) * PX + WorldFx.HEIGHT, data["position"][1] * PX)
	body.position = Basis(Vector3.UP, atan2(data["direction"][0], data["direction"][1])).inverse() * (from - at)
	body.tree_entered.connect(func() -> void:
		body.create_tween().tween_property(body, "position", Vector3.ZERO, 0.16).set_ease(Tween.EASE_OUT), CONNECT_ONE_SHOT)
	fx.art.impact(from, ARCANE, 0.5 if big else 0.3)
	if big:
		node.tree_exiting.connect(func() -> void:
			if is_instance_valid(fx) and is_inside_tree():
				fx.art.shockwave(Vector3(node.position.x, 0.0, node.position.z), 0.8, ARCANE, 0.3, false))
	return node


# --- Lo que sigue vivo -----------------------------------------------------------

func _draw_orbs(count: int, delta: float) -> void:
	var centre := fighter.position + Vector3.UP * ORB_HEIGHT
	var pull := clampf(_charge / RAY_CHARGE, 0.0, 1.0)
	for i in 3:
		var orb := _orbs[i]
		var was := orb.visible
		orb.visible = i < count
		if not orb.visible:
			continue
		var angle := _time * (2.6 + 6.0 * pull) + TAU * float(i) / float(maxi(count, 1))
		var out := ORB_RADIUS * (1.0 - 0.85 * pull * pull)
		var home := centre.lerp(_tip(), pull * pull) if _charge > 0.0 else centre
		var target := home + Vector3(cos(angle) * out, sin(_time * 3.0 + i * 2.0) * 0.09 * (1.0 - pull), sin(angle) * out)
		if not was:
			orb.position = target
			_trail[i] = []
		orb.position = target if orb.position.distance_to(target) > 1.5 else orb.position.lerp(target, minf(delta * 22.0, 1.0))
		var past: Array = _trail[i]
		past.push_front(orb.position)
		past.resize(mini(past.size(), 10))
		var size := 0.34 * (1.0 + sin(_time * 7.0 + i * 2.1) * 0.12 + (0.14 if count == 3 else 0.0))
		for j in 4:
			_face(orb.get_child(j), past[mini(j * 3, past.size() - 1)], Vector2.ONE * size * (1.0 - 0.2 * j))
	if count > _orb_count:
		fx.art.impact(_orbs[count - 1].position, ARCANE, 0.45)
	_orb_count = count


## Cargando el rayo: una luz que crece en la punta y motas que entran en espiral.
func _draw_charge() -> void:
	if _charge <= 0.0:
		if _gather != null:
			_gather.visible = false
		return
	if _gather == null:
		_gather = Node3D.new()
		for i in 7:
			var mote := _quad(3.0, ARCANE, 1.0)
			mote.top_level = true
			_gather.add_child(mote)
		add_child(_gather)
	_gather.visible = true
	var full := clampf(_charge / RAY_CHARGE, 0.0, 1.0)
	var tip := _tip()
	_face(_gather.get_child(0), tip, Vector2.ONE * (0.2 + 0.55 * full) * (1.0 + 0.12 * sin(_time * (20.0 + 20.0 * full))))
	var view := fx.art.view_basis
	for i in range(1, 7):
		var phase := fposmod(_time * (1.1 + 1.2 * full) + i / 6.0, 1.0)
		var angle := i * TAU / 6.0 + phase * 4.0 + _time
		var away := (view.x * cos(angle) + view.y * sin(angle)) * (1.0 - phase) * (0.55 + 0.45 * full)
		_face(_gather.get_child(i), tip + away, Vector2.ONE * (0.07 + 0.11 * phase))


func _tip() -> Vector3:
	return fighter.blade()[1]


func _hand() -> Vector3:
	var skeleton := fighter.skeleton
	return (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("hand_l"))).origin


func _keep(key: String, alive: Dictionary, build: Callable) -> Node3D:
	alive[key] = true
	if not _nodes.has(key):
		var node: Node3D = build.call()
		add_child(node)
		_nodes[key] = node
	return _nodes[key]


## Una fila de cristales que brotan del suelo; cada uno donde el servidor puso un obstáculo.
func _draw_wall(wall: Dictionary, alive: Dictionary) -> void:
	var key := "wall:%d" % int(wall["id"])
	var node := _keep(key, alive, func() -> Node3D:
		var holder := Node3D.new()
		var i := 0
		for block: Array in wall["blocks"]:
			var at := _at(block)
			var shard := _mesh("shard", _material("ice", Color(0.66, 0.86, 1.0, 0.9), false, true))
			shard.position = at + Vector3(0, -1.4, 0)
			shard.rotation = Vector3(sin(i * 2.3) * 0.12, i * 1.7, cos(i * 1.9) * 0.12)
			var tall := 1.0 + 0.28 * absf(sin(i * 1.37))
			shard.scale = Vector3(1.15, tall, 1.15)
			holder.add_child(shard)
			var rise := shard.create_tween()
			rise.tween_property(shard, "position:y", 0.0, 0.14).set_delay(i * 0.012).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			if i % 3 == 1:
				fx.art.dust(at, 0.8, FROST, 2)
			i += 1
		var a := _at(wall["a"])
		var b := _at(wall["b"])
		var frost := _mesh("strip", _material("frost_floor", Color(0.75, 0.93, 1.0, 0.5), true))
		frost.position = (a + b) * 0.5 + Vector3.UP * 0.035
		frost.rotation.y = atan2(-(b.z - a.z), b.x - a.x)
		frost.scale = Vector3(a.distance_to(b) + 0.3, 1.0, 0.75)
		holder.add_child(frost)
		return holder)
	# Avisa de que se va a romper.
	var left: float = float(wall["duration"]) - float(wall["age"])
	node.position.x = sin(_time * 55.0) * 0.015 if left < 0.45 else 0.0


func _shatter(node: Node3D) -> void:
	var i := 0
	for shard in node.get_children():
		var sink := create_tween().set_parallel()
		sink.tween_property(shard, "scale", Vector3(0.05, 0.05, 0.05), 0.22).set_delay(i * 0.008)
		sink.tween_property(shard, "position:y", -0.3, 0.22).set_delay(i * 0.008)
		if i % 2 == 0:
			fx.art.impact((shard as Node3D).position + Vector3.UP * 0.7, FROST, 0.45)
		i += 1
	get_tree().create_timer(0.45).timeout.connect(node.queue_free)


func _draw_vortex(vortex: Dictionary, alive: Dictionary) -> void:
	var at := _at(vortex["at"])
	var radius: float = float(vortex["radius"]) * PX
	var node := _keep("vortex:%d" % int(vortex["id"]), alive, func() -> Node3D:
		var holder := Node3D.new()
		holder.position = at
		var ring := _mesh("ring", _material("mark", Color(0.45, 0.75, 1.0, 0.95), true))
		ring.scale = Vector3(radius, 1.0, radius)
		ring.position.y = 0.045
		holder.add_child(ring)
		var swirl := _mesh("spiral", _material("swirl", Color(0.3, 0.55, 1.0, 0.75), true))
		swirl.name = "swirl"
		swirl.position.y = 0.06
		holder.add_child(swirl)
		var inner := _mesh("spiral", _material("swirl_light", Color(0.75, 0.95, 1.0, 0.7), true))
		inner.name = "inner"
		inner.position.y = 0.09
		holder.add_child(inner)
		return holder)
	var t: float = clampf(float(vortex["age"]) / float(vortex["duration"]), 0.0, 1.0)
	var swirl: Node3D = node.get_node("swirl")
	var inner: Node3D = node.get_node("inner")
	swirl.rotation.y = _time * 7.0
	inner.rotation.y = _time * 11.0 + 1.0
	# Se cierra: el remolino se aprieta, y eso es el reloj que se lee.
	var size := radius * (1.0 - 0.45 * t)
	swirl.scale = Vector3(size, 1.0, size)
	inner.scale = Vector3(size * 0.6, 1.0, size * 0.6)


func _draw_meteor(meteor: Dictionary, alive: Dictionary) -> void:
	var at := _at(meteor["at"])
	var radius: float = float(meteor["radius"]) * PX
	var age: float = meteor["age"]
	var delay: float = meteor["delay"]
	var key := "meteor:%d" % int(meteor["id"])
	var node := _keep(key, alive, func() -> Node3D:
		var holder := Node3D.new()
		holder.position = at
		var mark := _mesh("ring", _material("fire_mark", Color(1.0, 0.45, 0.15, 0.95), true))
		mark.name = "mark"
		mark.scale = Vector3(radius, 1.0, radius)
		mark.position.y = 0.05
		holder.add_child(mark)
		var fill := _mesh("disc", _material("fire_fill", Color(1.0, 0.35, 0.1, 0.22), true))
		fill.name = "fill"
		fill.position.y = 0.04
		holder.add_child(fill)
		var shadow := _ground(Color(0.08, 0.03, 0.05), 0.0)
		shadow.name = "shadow"
		holder.add_child(shadow)
		# Estela en tres capas: roja ancha, naranja y corazón amarillo.
		for layer: Array in [["trail0", ["e8531f", "b8231c", "6d0f14"]], ["trail1", ["ffc23a", "f4761e", "c9321a"]],
				["trail2", ["fff6c8", "ffd24a", "f4761e"]]]:
			var flame := _quad(0.0, layer[1].map(func(c: String) -> Color: return Color(c)), 0.95)
			flame.name = layer[0]
			flame.top_level = true
			flame.visible = false
			holder.add_child(flame)
		var rock := MeshInstance3D.new()
		rock.name = "rock"
		rock.mesh = _rock()
		rock.material_override = _rock_paint()
		rock.visible = false
		holder.add_child(rock)
		return holder)
	var rock: Node3D = node.get_node("rock")
	var fill: Node3D = node.get_node("fill")
	var mark: Node3D = node.get_node("mark")
	var shadow: MeshInstance3D = node.get_node("shadow")
	if age < delay:
		var t := age / delay
		fill.scale = Vector3(radius * t, 1.0, radius * t)
		# La sombra crece y se oscurece: es la altura a la que viene.
		shadow.scale = Vector3.ONE * radius * (0.35 + 1.15 * t * t)
		shadow.set_instance_shader_parameter("data", Vector4(1, 0.25 + 0.55 * t, 0, 0.3))
		var falling := age > delay - 0.55
		var fall := clampf((age - (delay - 0.55)) / 0.55, 0.0, 1.0)
		var start := Vector3(-2.4, 6.5, -0.8)
		rock.visible = falling
		rock.position = start.lerp(Vector3(0, 0.35, 0), fall * fall)
		rock.rotation = Vector3(_time * 4.0, _time * 5.5, 0.4)
		var view := fx.art.view_basis
		var up := start - Vector3(0, 0.35, 0)
		up = (up - view.z * up.dot(view.z)).normalized()
		var basis := Basis(up.cross(view.z), up, view.z)
		for i in 3:
			var flame: MeshInstance3D = node.get_node("trail%d" % i)
			flame.visible = falling
			var long: float = [3.0, 2.2, 1.3][i] * (0.35 + 0.65 * fall) * (1.0 + 0.08 * sin(_time * 30.0 + i * 2.0))
			var wide: float = [1.5, 1.1, 0.7][i]
			# La boca ancha de la llama abraza la roca y la cola queda atrás.
			flame.global_transform = Transform3D(basis * Basis.from_scale(Vector3(wide, long, 1.0)),
					at + rock.position + up * (long * 0.5 - 0.42) + view.z * (0.02 * i - 0.5))
		return
	if rock.visible or not node.has_node("flame0"):
		rock.visible = false
		mark.visible = false
		fill.visible = false
		for i in 3:
			(node.get_node("trail%d" % i) as Node3D).visible = false
		shadow.scale = Vector3.ONE * radius * 1.9
		shadow.set_instance_shader_parameter("core", Color(0.45, 0.17, 0.05))
		shadow.set_instance_shader_parameter("mid", Color(0.2, 0.09, 0.05))
		shadow.set_instance_shader_parameter("edge", Color(0.11, 0.06, 0.05))
		fx.art.shockwave(at, radius * 1.15, "fire", 0.45)
		# El estallido va en la corona: en el centro se ve a quién le ha dado.
		for i in 8:
			fx.art.impact(at + Vector3(cos(i * TAU / 8.0), 0.2, sin(i * TAU / 8.0)) * radius * 0.95, "fire", 0.9)
		fx.shake(0.14)
		for i in 9:
			var flame := _quad(0.0, [Color("fff0b0"), Color("ff9420"), Color("c22f18")], 0.95)
			flame.name = "flame%d" % i
			node.add_child(flame)
	var out: float = clampf((float(meteor["duration"]) - age) / 0.6, 0.0, 1.0)
	shadow.set_instance_shader_parameter("data", Vector4(1, 0.85 * out, 0, 0.3))
	for i in 9:
		var flame: MeshInstance3D = node.get_node("flame%d" % i)
		var angle := i * 2.4
		var spot := Vector3(cos(angle), 0.0, sin(angle)) * radius * (0.3 + 0.62 * fmod(i * 0.37, 1.0))
		var tall := (0.42 + 0.16 * fmod(i * 0.61, 1.0)) * (1.0 + 0.3 * sin(_time * 14.0 + i * 2.0)) * out
		flame.transform = Transform3D(fx.art.view_basis * Basis.from_scale(Vector3(0.34 * out, tall, 1.0)), spot + Vector3.UP * tall * 0.45)


## Dónde va a caer lo que está lanzando (para él y para el rival).
func _draw_casting(casting: Dictionary, alive: Dictionary) -> void:
	if casting.is_empty():
		return
	var id := String(casting["id"])
	var at := _at(casting["at"])
	var fire := id == "sky_meteor"
	var material := _material("fire_mark", Color(1.0, 0.45, 0.15, 0.95), true) if fire else _material("mark", Color(0.45, 0.75, 1.0, 0.95), true)
	var radius: float = float(casting["radius"]) * PX
	var length: float = float(casting["length"]) * PX
	var node := _keep("cast:" + id, alive, func() -> Node3D:
		var mesh := _mesh("strip" if length > 0.0 else "ring",
				_material("wall_mark", Color(0.45, 0.75, 1.0, 0.5), true) if length > 0.0 else material)
		return mesh)
	node.position = at + Vector3.UP * 0.045
	if length > 0.0:
		var aim: Array = casting["aim"]
		node.rotation.y = atan2(-aim[0], -aim[1])
		node.scale = Vector3(length, 1.0, 0.18 + 0.25 * float(casting["progress"]))
	else:
		var size := maxf(radius, 0.45)
		node.scale = Vector3(size, 1.0, size)


## Copia de hielo donde estaba al destellar.
func _draw_ghost(ghost: Dictionary, alive: Dictionary) -> void:
	if ghost.is_empty():
		return
	var key := "ghost:%d" % int(ghost["id"])
	var node := _keep(key, alive, func() -> Node3D:
		var holder := Node3D.new()
		holder.position = _at(ghost["at"])
		var copy := fighter.skeleton.duplicate() as Node3D
		copy.transform = Transform3D(fighter.global_basis, Vector3.ZERO) * fighter.global_transform.affine_inverse() * fighter.skeleton.global_transform
		copy.position = fighter.skeleton.global_position - fighter.global_position
		var ice := _material("ghost", Color(0.62, 0.85, 1.0, 0.6), false, true)
		for mesh: MeshInstance3D in copy.find_children("*", "MeshInstance3D", true, false):
			mesh.material_override = ice
		holder.add_child(copy)
		fx.art.dust(holder.position, 1.1, FROST, 5)
		return holder)
	var age: float = ghost["age"]
	node.visible = float(ghost["burst"]) < 0.0 and (age < 0.7 or fmod(age, 0.1) < 0.06)


func _draw_shield(left: float) -> void:
	if left <= 0.0:
		if _shield != null:
			_shield.visible = false
		return
	if _shield == null:
		_shield = Node3D.new()
		for i in 6:
			var plate := _mesh("plate", _material("plate", Color(0.55, 0.82, 1.0, 0.55), true))
			var angle := TAU * i / 6.0
			plate.position = Vector3(cos(angle), 0.0, sin(angle)) * 0.68
			plate.rotation.y = -angle + PI / 2.0
			_shield.add_child(plate)
		var ring := _mesh("ring", _material("mark", Color(0.45, 0.75, 1.0, 0.95), true))
		ring.scale = Vector3(0.72, 1.0, 0.72)
		ring.position.y = -0.95
		_shield.add_child(ring)
		add_child(_shield)
	_shield.visible = true
	_shield.position = fighter.position + Vector3.UP * 1.0
	_shield.rotation.y = _time * 2.2
	# Cada placa que falta es escudo gastado.
	for i in 6:
		(_shield.get_child(i) as Node3D).visible = float(i) < left * 6.0


# --- Destellos de un solo uso ----------------------------------------------------

func _burst(effect: Dictionary) -> void:
	var at := _at(effect["at"])
	match String(effect["kind"]):
		"nova":
			var radius: float = float(effect["radius"]) * PX
			fx.art.shockwave(at, radius, FROST, 0.45, false)
			fx.art.shockwave(at, radius * 0.6, ARCANE, 0.35, false)
			_crown(at, radius * 0.8, 14, 0.55)
			fx.shake(0.06)
		"ray":
			_ray(at, _at(effect["to"]), int(effect["orbs"]), bool(effect["full"]))
		"chain":
			_chain(effect["points"])
		"implosion":
			var size: float = float(effect["radius"]) * PX
			fx.art.shockwave(at, size * 0.7, ARCANE, 0.3, false)
			fx.art.impact(at + Vector3.UP * 0.6, ARCANE, 1.7)
			_crown(at, size * 0.35, 7, 0.4)
			fx.shake(0.06)
		"burst":
			fx.art.shockwave(at, float(effect["radius"]) * PX, ARCANE, 0.35)
			fx.art.impact(at + Vector3.UP, ARCANE, 1.3)
		"shatter":
			for i in 5:
				fx.art.impact(at + Vector3(sin(i * 2.1) * 0.35, 0.3 + i * 0.3, cos(i * 2.1) * 0.35), FROST, 0.9)
			fx.art.shockwave(at, 1.2, FROST, 0.35, false)
		"crash":
			fx.art.impact(at + Vector3.UP * 1.0, FROST, 1.4)


## Anillo de puntas de hielo que brotan y se hunden.
func _crown(at: Vector3, radius: float, count: int, size: float) -> void:
	for i in count:
		var angle := TAU * i / count
		var shard := _mesh("shard", _material("ice", Color(0.66, 0.86, 1.0, 0.9), false, true))
		var out := Vector3(cos(angle), 0.0, sin(angle))
		shard.position = at + out * radius
		shard.rotation = Vector3(out.z, 0.0, -out.x) * 0.55  # inclinadas hacia fuera
		shard.scale = Vector3(size, 0.02, size)
		add_child(shard)
		var grow := shard.create_tween()
		grow.tween_property(shard, "scale:y", size * (0.8 + 0.3 * (i % 2)), 0.09)
		grow.tween_interval(0.22)
		grow.tween_property(shard, "scale", Vector3(0.02, 0.02, 0.02), 0.2)
		grow.tween_callback(shard.queue_free)


func _ray(_from: Vector3, to: Vector3, orbs: int, full: bool) -> void:
	var start := _tip()
	var end := to + Vector3.UP * 1.15
	var width := (0.3 if full else 0.18) + 0.13 * orbs
	_shaft(start, end, width, 0.36)
	if orbs > 0:
		# Dos hilos que se enroscan en el rayo: se ve cuántos orbes llevaba.
		_beam([start, end], 0.05, Color(0.55, 0.9, 1.0, 0.9), 0.3, 0.22 + 0.04 * orbs)
	_flash(start, 0.7 + 0.2 * orbs, 0.22)
	_flash(end, 1.0 + 0.35 * orbs, 0.3)
	fx.art.impact(end, ARCANE, 0.9 + 0.4 * orbs)
	fx.art.impact(start, FROST, 0.7 + 0.2 * orbs)
	fx.shake(0.06 + 0.03 * orbs)


## Haz pintado entre dos puntos, de cara a la cámara.
func _shaft(a: Vector3, b: Vector3, width: float, seconds: float) -> void:
	var view := fx.art.view_basis
	var along := b - a
	along -= view.z * along.dot(view.z)
	var length := along.length()
	if length < 0.01:
		return
	var x := along / length
	var node := _quad(2.0, ARCANE, 1.0)
	add_child(node)
	node.global_transform = Transform3D(Basis(x * (length + width), view.z.cross(x) * width, view.z), (a + b) * 0.5)
	var span := length / (width * 0.5)
	var fade := node.create_tween()
	fade.tween_method(func(t: float) -> void:
		node.set_instance_shader_parameter("data", Vector4(2, 1.0 - t * t, span, 0.2))
		node.scale.y = 1.0 - 0.6 * t, 0.0, 1.0, seconds)
	fade.tween_callback(node.queue_free)


## Fogonazo redondo que se apaga.
func _flash(at: Vector3, size: float, seconds: float) -> void:
	var node := _quad(3.0, ARCANE, 1.0)
	add_child(node)
	_face(node, at + fx.art.view_basis.z * 0.3, Vector2.ONE * size)
	var fade := node.create_tween().set_parallel()
	fade.tween_property(node, "scale", node.scale * 0.2, seconds).set_ease(Tween.EASE_IN)
	fade.chain().tween_callback(node.queue_free)


## Cuadrado pintado con PAINT_CODE. `shape`: 0 llama, 1 mancha, 2 rayo, 3 orbe.
func _quad(shape: float, colors: Array, alpha: float) -> MeshInstance3D:
	if _paint_material == null:
		var shader := Shader.new()
		shader.code = PAINT_CODE
		_paint_material = ShaderMaterial.new()
		_paint_material.shader = shader
		_paint_material.set_shader_parameter("brush_tex", ArtKit.brush_texture())
		_paint_material.render_priority = 1
		_meshes["quad"] = QuadMesh.new()
	var node := MeshInstance3D.new()
	node.mesh = _meshes["quad"]
	node.material_override = _paint_material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 3:
		node.set_instance_shader_parameter(["core", "mid", "edge"][i], colors[i])
	node.set_instance_shader_parameter("data", Vector4(shape, alpha, 0.0, randf()))
	return node


## Mancha redonda pegada al suelo, de radio 1 al escalarla.
func _ground(color: Color, alpha: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	if not _meshes.has("floor"):
		var plane := PlaneMesh.new()
		plane.size = Vector2(2, 2)
		_meshes["floor"] = plane
	var painted := _quad(1.0, [color, color, color], alpha)
	painted.mesh = _meshes["floor"]
	painted.position.y = 0.03
	return painted


func _face(node: Node3D, at: Vector3, size: Vector2) -> void:
	node.global_transform = Transform3D(fx.art.view_basis * Basis.from_scale(Vector3(size.x, size.y, 1.0)), at)


static func _rock_paint() -> ShaderMaterial:
	if _rock_material == null:
		var shader := Shader.new()
		shader.code = ROCK_CODE
		_rock_material = ShaderMaterial.new()
		_rock_material.shader = shader
		_rock_material.set_shader_parameter("brush_tex", ArtKit.brush_texture())
	return _rock_material


## Peñasco de caras planas: una esfera basta con cada vértice movido por su sitio.
static func _rock() -> Mesh:
	if not _meshes.has("boulder"):
		var sphere := SphereMesh.new()
		sphere.radius = 0.5
		sphere.height = 1.0
		sphere.radial_segments = 8
		sphere.rings = 4
		var arrays := sphere.get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			var point := points[index]
			var bump := sin(snappedf(point.x, 0.01) * 23.0) * sin(snappedf(point.y, 0.01) * 17.0 + 1.0) + sin(snappedf(point.z, 0.01) * 29.0 + 2.0)
			tool.add_vertex(point * (1.0 + 0.16 * bump))
		tool.generate_normals()
		_meshes["boulder"] = tool.commit()
	return _meshes["boulder"]


func _chain(points: Array) -> void:
	for i in range(1, points.size()):
		var a := _hand() if i == 1 else _at(points[i - 1]) + Vector3.UP
		var b := _at(points[i]) + Vector3.UP * 1.0
		_beam([a, b], 0.2, Color(0.3, 0.6, 1.0, 0.6), 0.32, 0.3)
		_beam([a, b], 0.07, Color(0.95, 1.0, 1.0, 1.0), 0.28, 0.3)
		fx.art.impact(b, ARCANE, 1.1)
	if points.size() > 1:
		# El rayo cae del cielo sobre el primero.
		var first := _at(points[1])
		_beam([first + Vector3(-0.3, 4.5, 0.2), first + Vector3.UP * 1.0], 0.11, Color(0.9, 0.98, 1.0, 0.95), 0.2, 0.45)
		fx.shake(0.06)


## Cinta entre dos puntos, de cara a la cámara; con `jitter` hace quiebros de rayo. Se apaga en `seconds`.
func _beam(ends: Array, width: float, color: Color, seconds: float, jitter: float) -> void:
	var a: Vector3 = ends[0]
	var b: Vector3 = ends[1]
	var toward := Basis(Vector3.UP, deg_to_rad(45.0)) * Basis(Vector3.RIGHT, deg_to_rad(-35.264))
	var side := (b - a).cross(toward.z).normalized()
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var steps := maxi(2, int(a.distance_to(b) / 0.4))
	for i in steps + 1:
		var t := float(i) / steps
		var bend := 0.0
		if jitter > 0.0 and i > 0 and i < steps:
			# Quiebros secos, no una onda: es un rayo.
			bend = (fposmod(sin(i * 12.9898 + _time * 7.0 + width * 3.0) * 43758.5453, 1.0) - 0.5) * 2.0 * jitter
		var point := a.lerp(b, t) + side * bend
		var half := width * 0.5 * (0.45 + 0.55 * sin(PI * clampf(t * 0.9 + 0.05, 0.0, 1.0)))
		mesh.surface_add_vertex(point + side * half)
		mesh.surface_add_vertex(point - side * half)
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var material := _material("beam" + color.to_html(), color, true).duplicate() as StandardMaterial3D
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var fade := node.create_tween()
	fade.tween_interval(seconds * 0.35)
	fade.tween_property(material, "albedo_color:a", 0.0, seconds * 0.65)
	fade.tween_callback(node.queue_free)


# --- Mallas y materiales compartidos ---------------------------------------------

func _at(pair: Array) -> Vector3:
	return Vector3(float(pair[0]) * PX, 0.0, float(pair[1]) * PX)


static func _material(name: String, color: Color, clear := false, lit := false) -> StandardMaterial3D:
	if not _materials.has(name):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		if not lit:
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		else:
			material.roughness = 0.25
			material.emission_enabled = true
			material.emission = Color(color.r, color.g, color.b) * 0.35
		if clear or color.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[name] = material
	return _materials[name]


static func _mesh(name: String, material: Material) -> MeshInstance3D:
	if not _meshes.has(name):
		_meshes[name] = _build(name)
	var node := MeshInstance3D.new()
	node.mesh = _meshes[name]
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Formas pequeñas hechas a mano. Las planas miran arriba con radio o lado 1, para escalarlas.
static func _build(name: String) -> Mesh:
	match name:
		"plate":
			var plate := CylinderMesh.new()
			plate.top_radius = 0.23
			plate.bottom_radius = 0.23
			plate.height = 0.035
			plate.radial_segments = 6
			plate.rings = 0
			var turned := SurfaceTool.new()
			turned.append_from(plate, 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO))
			turned.generate_normals()
			return turned.commit()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	match name:
		"dart":  # punta alargada hacia +Z
			_spike(tool, Vector3(0, 0, 0.3), Vector3(0, 0, -0.14), 0.085, 4)
		"tail":  # estela hacia -Z
			_spike(tool, Vector3(0, 0, -0.75), Vector3(0, 0, -0.02), 0.075, 5)
		"shard":  # cristal: cuerpo de seis caras y punta
			for i in 6:
				var a := TAU * i / 6.0
				var b := TAU * (i + 1) / 6.0
				var low_a := Vector3(cos(a) * 0.2, 0.0, sin(a) * 0.2)
				var low_b := Vector3(cos(b) * 0.2, 0.0, sin(b) * 0.2)
				var high_a := Vector3(cos(a) * 0.15, 0.82, sin(a) * 0.15)
				var high_b := Vector3(cos(b) * 0.15, 0.82, sin(b) * 0.15)
				for point: Vector3 in [low_a, low_b, high_b, low_a, high_b, high_a, high_a, high_b, Vector3(0.03, 1.28, 0.02)]:
					tool.add_vertex(point)
		"strip":
			for point: Vector3 in [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5),
					Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]:
				tool.add_vertex(point)
		"disc", "ring":
			var inner := 0.0 if name == "disc" else 0.9
			for i in 40:
				var a := Vector3(cos(TAU * i / 40.0), 0, sin(TAU * i / 40.0))
				var b := Vector3(cos(TAU * (i + 1) / 40.0), 0, sin(TAU * (i + 1) / 40.0))
				for point: Vector3 in [a * inner, a, b, a * inner, b, b * inner]:
					tool.add_vertex(point)
		"spiral":  # tres brazos que se enroscan hacia el centro
			for arm in 3:
				for i in 16:
					var quad: Array[Vector3] = []
					for j in [i, i + 1]:
						var t: float = j / 16.0
						var angle := TAU * arm / 3.0 + t * 3.4
						var out := Vector3(cos(angle), 0, sin(angle))
						var width := 0.16 * t + 0.01
						quad.append(out * (0.08 + 0.92 * t))
						quad.append(out * maxf(0.08 + 0.92 * t - width, 0.0))
					for point: int in [0, 1, 2, 1, 3, 2]:
						tool.add_vertex(quad[point])
	tool.generate_normals()
	return tool.commit()


## Pirámide de `sides` caras desde una base de radio `radius` en `base` hasta `tip`.
static func _spike(tool: SurfaceTool, tip: Vector3, base: Vector3, radius: float, sides: int) -> void:
	var axis := (tip - base).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	for i in sides:
		var a := base + (u * cos(TAU * i / sides) + v * sin(TAU * i / sides)) * radius
		var b := base + (u * cos(TAU * (i + 1) / sides) + v * sin(TAU * (i + 1) / sides)) * radius
		for point: Vector3 in [a, b, tip]:
			tool.add_vertex(point)
