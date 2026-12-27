extends SceneTree
## godot --headless --path . -s res://tests/test_pvp.gd

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func input(actions := {}, aim := Vector2.RIGHT) -> Dictionary:
	var message := InputMessage.new()
	message.actions = actions
	message.aim_dir = aim
	return message.to_dict()


## Coloca a los dos frente a frente y devuelve cuánta vida pierde el segundo tras un golpe del primero.
func strike(server: LocalServer, a: Vector2, b: Vector2, rival_actions := {}) -> float:
	var me := server.players[0]
	var rival := server.players[1]
	server._new_round()
	me.position = a
	rival.position = b
	me.z = server.world.floor_height(a)
	rival.z = server.world.floor_height(b)
	rival.resource.generate(60.0)  # aguantar el escudo gasta Furia
	for i in 30:
		server.tick_duel([input(), input(rival_actions, Vector2.LEFT)])
	var before := rival.health
	server.tick_duel([input({"basic": true}), input(rival_actions, Vector2.LEFT)])
	for i in 60:
		server.tick_duel([input(), input(rival_actions, Vector2.LEFT)])
	return before - rival.health


func _initialize() -> void:
	var server := LocalServer.new(1, true)
	server.join_rival()
	var me := server.players[0]
	var rival := server.players[1]
	check(me.max_health == rival.max_health and me.loadout.keys() == rival.loadout.keys() and me.loadout.has("S3"),
			"los dos guerreros son iguales: %.0f de vida, %s" % [me.max_health, me.loadout.keys()])
	var open := strike(server, Vector2(480, 600), Vector2(525, 600))
	check(open > 0.0, "un golpe hace daño al rival (%.0f)" % open)
	var blocked := strike(server, Vector2(480, 600), Vector2(525, 600), {"dodge": true})
	check(blocked < open, "bloqueando recibe menos (%.0f)" % blocked)
	check(strike(server, Vector2(220, 250), Vector2(265, 250)) > 0.0, "los dos subidos a una plataforma se pueden pegar")
	check(strike(server, Vector2(330, 350), Vector2(330, 310)) == 0.0, "desde el suelo no se alcanza al que está arriba")

	server._new_round()
	server.score = [0, 0]
	rival.take_damage(99999.0, rival.position)
	var state := server.tick_duel([input(), input()])
	check(state["score"] == [1, 0], "al caer un jugador puntúa el otro")
	for i in 200:
		state = server.tick_duel([input(), input()])
	check(rival.alive and rival.health == rival.max_health and state["score"] == [1, 0], "empieza otra ronda")
	var copy: Variant = bytes_to_var(var_to_bytes(state))
	check(copy is Dictionary and (copy["players"] as Array).size() == 2, "el estado del duelo viaja por red")
	server.leave_rival()
	server.tick_duel([input()])
	check(server.players.size() == 1, "si el rival se va, la partida sigue")
	quit(1 if failures else 0)
