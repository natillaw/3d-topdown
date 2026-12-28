class_name NetMatch
extends RefCounted
## Duelo en red (ENet). El anfitrión ejecuta el servidor autoritativo; el invitado manda entradas y recibe
## estado. `lag_ms` es un retraso de ida y vuelta simulado que cada jugador aplica a sus propios paquetes.

const PORT := 24565

var is_host := false
var server: LocalServer
var connected := false
var error := ""
var lag_ms := 0

var _peer := ENetMultiplayerPeer.new()
var _outgoing: Array = []  # [momento de entrega, datos]
var _incoming: Array = []
var _guest_queue: Array = []
var _guest_last: Dictionary = {}


func host(port := PORT) -> bool:
	is_host = true
	if _peer.create_server(port, 1) != OK:
		error = "No se pudo abrir el puerto %d (¿ya hay una partida abierta?)" % port
		return false
	server = LocalServer.new(randi(), true)
	server.world.pace = CombatTuning.pace()
	_peer.peer_connected.connect(func(_id: int) -> void:
		connected = true
		_guest_queue.clear()
		_guest_last = {}
		server.join_rival())
	_peer.peer_disconnected.connect(func(_id: int) -> void:
		connected = false
		server.leave_rival())
	return true


func join(address: String, port := PORT) -> bool:
	if _peer.create_client(address, port) != OK:
		error = "Dirección no válida: %s" % address
		return false
	_peer.peer_connected.connect(func(_id: int) -> void: connected = true)
	_peer.peer_disconnected.connect(func(_id: int) -> void:
		connected = false
		error = "Se perdió la conexión con el anfitrión")
	return true


func close() -> void:
	_peer.close()


## Un tick: entrega la entrada propia y devuelve los estados que ya han llegado (0 o más).
func step(input: Dictionary, delta: float) -> Array:
	var now := Time.get_ticks_msec()
	_outgoing.append([now + lag_ms / 2, input])
	_peer.poll()
	while _peer.get_available_packet_count() > 0:
		var data: Variant = bytes_to_var(_peer.get_packet())  # sin objetos: no ejecuta nada de la red
		if data is Dictionary:
			if is_host:
				_guest_queue.append(data)
			else:
				_incoming.append([now + lag_ms / 2, data])
	if is_host:
		var own := _due(_outgoing, now)
		if not own.is_empty():
			_host_tick(_merge(own), delta, now)
	else:
		for packet: Dictionary in _due(_outgoing, now):
			_send(packet)
	return _due(_incoming, now)


func _host_tick(own: Dictionary, delta: float, now: int) -> void:
	# Una entrada del invitado por tick; si se acumulan, se juntan para no arrastrar retraso ni perder clics.
	if _guest_queue.size() > 3:
		_guest_last = _merge(_guest_queue)
		_guest_queue.clear()
	elif not _guest_queue.is_empty():
		_guest_last = _guest_queue.pop_front()
	var state := server.tick_duel([own, _guest_last], delta)
	if connected:
		_send(state)
	_incoming.append([now + lag_ms / 2, state])


func _send(data: Dictionary) -> void:
	if not connected:
		return
	_peer.set_target_peer(MultiplayerPeer.TARGET_PEER_SERVER if not is_host else MultiplayerPeer.TARGET_PEER_BROADCAST)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE
	_peer.put_packet(var_to_bytes(data))


func _due(queue: Array, now: int) -> Array:
	var due: Array = []
	while not queue.is_empty() and queue[0][0] <= now:
		due.append(queue.pop_front()[1])
	return due


## La entrada más reciente, con los botones pulsados en cualquiera de ellas.
func _merge(inputs: Array) -> Dictionary:
	var merged: Dictionary = (inputs.back() as Dictionary).duplicate()
	var actions := {}
	for input: Dictionary in inputs:
		var pressed: Variant = input.get("actions", {})
		if pressed is Dictionary:
			for action: String in pressed:
				actions[action] = actions.get(action, false) or bool(pressed[action])
	merged["actions"] = actions
	return merged
