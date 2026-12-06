extends Node3D

var world: FoundryWorld
var player: Player
var hud: HUD
var menu_cam: Camera3D

var entities_node: Node3D
var fx_node: Node3D

var enemies: Array[Enemy] = []
var remote_players: Dictionary = {}
var online_mode := false
var last_attacker := ""
var respawn_t := 0.0
var wave_queue: Array[String] = []
var spawn_t := 0.0
var state_t := 0.0
var wave_cap := 6
var spawn_interval := 1.5
var menu_t := 0.0
var dead_t := 0.0

func _ready() -> void:
	world = FoundryWorld.new()
	world.barrel_exploded.connect(_explode)
	add_child(world)

	entities_node = Node3D.new()
	add_child(entities_node)

	fx_node = Node3D.new()
	add_child(fx_node)

	player = Player.new()
	player.fx_parent = fx_node
	player.fired.connect(_on_player_fired)
	player.shot_world.connect(func(f: Vector3, t: Vector3):
		if online_mode:
			NetManager.send_shoot(f, t)
	)
	player.remote_hit.connect(func(tid: String, dmg: float):
		if online_mode:
			NetManager.send_hit(tid, dmg)
	)
	player.grenade_thrown.connect(_on_grenade_thrown)
	player.died.connect(_on_player_died)
	add_child(player)

	NetManager.room_joined.connect(_on_online_room_joined)
	NetManager.player_joined.connect(_on_online_player_joined)
	NetManager.player_left.connect(_on_online_player_left)
	NetManager.player_state.connect(_on_online_player_state)
	NetManager.remote_shoot.connect(_on_online_remote_shoot)
	NetManager.damage_received.connect(_on_online_damage_received)
	NetManager.score_updated.connect(_on_online_score_updated)
	NetManager.team_changed.connect(_on_online_team_changed)

	menu_cam = Camera3D.new()
	menu_cam.current = true
	menu_cam.fov = 65.0
	add_child(menu_cam)

	hud = HUD.new()
	hud.player_ref = player
	hud.deploy_pressed.connect(_start_run)
	hud.next_wave_pressed.connect(_next_wave)
	hud.resume_pressed.connect(func(): _toggle_pause(false))
	hud.restart_pressed.connect(_start_run)
	hud.quit_menu_pressed.connect(_to_menu)
	hud.settings_updated.connect(func(): world.apply_quality_settings())
	add_child(hud)

	_to_menu()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_mute"):
		GameState.save.settings.muted = not GameState.save.settings.muted
		GameState.store_save()
	elif event.is_action_pressed("toggle_fullscreen"):
		var mode := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif event.is_action_pressed("toggle_inventory") and GameState.screen == "play" and not GameState.paused:
		hud.toggle_inventory()
	elif event.is_action_pressed("switch_team") and GameState.screen == "play" and not GameState.paused and online_mode:
		NetManager.switch_team()
	elif event.is_action_pressed("pause_game") and GameState.screen == "play":
		if GameState.run.state in ["intro", "fight", "clear"]:
			_toggle_pause(not GameState.paused)

func _toggle_pause(p: bool) -> void:
	GameState.paused = p
	hud.set_paused(p)

func _to_menu() -> void:
	if online_mode:
		NetManager.leave_room()
		online_mode = false
	GameState.screen = "menu"
	GameState.paused = false
	_clear_field()
	world.spawn_barrels()
	player.visible = false
	player.camera.current = false
	menu_cam.current = true
	hud.show_menu()

func _start_run() -> void:
	if online_mode:
		NetManager.leave_room()
		online_mode = false
	GameState.new_run()
	GameState.screen = "play"
	GameState.paused = false
	GameState.save.stats.runs += 1
	GameState.store_save()

	_clear_field()
	world.spawn_barrels()
	player.visible = true
	player.reset_for_run()
	menu_cam.current = false
	player.camera.current = true
	hud.show_play()
	_start_wave(1)

func _clear_field() -> void:
	for c in entities_node.get_children():
		c.queue_free()
	for c in fx_node.get_children():
		c.queue_free()
	enemies.clear()
	remote_players.clear()
	wave_queue.clear()

func _build_wave_queue(n: int) -> Array[String]:
	var q: Array[String] = []
	if n == 1:
		for i in 6:
			q.append("scout")
		return q

	var budget := 5.0 + n * 3.4
	var has_brute := (n % 5 == 0)
	if has_brute:
		budget *= 0.55

	var opts := [["scout", 1.3, 3.0]]
	if n >= 2:
		opts.append(["gunner", 2.6, 1.6 if n < 4 else 2.2])
	if n >= 3:
		opts.append(["drone", 2.2, 1.6])
	if n >= 4:
		opts.append(["crawler", 1.1, 1.4])
	if n >= 5:
		opts.append(["bomber", 1.6, 1.1])

	var total_w := 0.0
	for o in opts:
		total_w += o[2]

	while budget > 0.9:
		var x := randf() * total_w
		var chosen = opts[0]
		for o in opts:
			x -= o[2]
			if x <= 0.0:
				chosen = o
				break
		if chosen[1] > budget + 0.4:
			chosen = opts[0]
		q.append(chosen[0])
		budget -= chosen[1]

	q.shuffle()
	if has_brute:
		q.insert(floori(q.size() * 0.35), "brute")
	if n >= 15 and n % 5 == 0:
		q.insert(maxi(0, q.size() - 2), "brute")
	return q

func _start_wave(n: int) -> void:
	GameState.run.wave = n
	GameState.run.sc = GameState.wave_scale(n)
	wave_queue = _build_wave_queue(n)
	GameState.run.state = "intro"
	state_t = 2.6 if n == 1 else 2.2
	wave_cap = mini(5 + n, 15)
	spawn_interval = maxf(0.5, 1.5 - n * 0.06)
	spawn_t = 0.2

	var news := "%d machines" % wave_queue.size()
	if n == 1:
		news = "Scouts shoot back. Sidestep the bolts."
	elif n == 2:
		news = "Walkers incoming. Hit the head."
	elif n == 3:
		news = "Drones incoming. Look up."
	elif n % 5 == 0:
		news = "A Brute is coming. Hit its glowing core."
	hud.show_banner("WAVE %d" % n, news, 2.4)
	AudioManager.play("siren")

func _next_wave() -> void:
	var st := GameState.gun_stats()
	player.hp = minf(100.0, player.hp + 35.0)
	player.ammo = st.mag
	player.reload_t = 0.0
	player.nades = mini(st.nades, player.nades + 1)
	world.spawn_barrels()
	GameState.screen = "play"
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_start_wave(GameState.run.wave + 1)

func _pick_gate() -> Vector3:
	if world.gates.is_empty():
		return Vector3(0, 0, -38)
	var g: Dictionary = world.gates[randi() % world.gates.size()]
	return g.spawn + Vector3(randf_range(-1.4, 1.4), 0.0, randf_range(-1.4, 1.4))

func _spawn_enemy(type: String) -> void:
	var e := Enemy.new()
	e.setup(type, _pick_gate(), player, GameState.run.sc)
	e.killed.connect(_on_enemy_killed)
	e.fire_bolt_req.connect(_on_fire_bolt)
	e.fire_mortar_req.connect(_on_fire_mortar)
	e.bomber_exploded.connect(_explode)
	entities_node.add_child(e)
	enemies.append(e)

func _process(delta: float) -> void:
	if GameState.screen == "menu":
		menu_t += delta
		var ang := menu_t * 0.14
		menu_cam.position = Vector3(cos(ang) * 28.0, 9.5, sin(ang) * 28.0)
		menu_cam.look_at(Vector3(0, 3.0, 0), Vector3.UP)
		return

	if GameState.screen != "play" or GameState.paused:
		return

	if online_mode:
		NetManager.send_state(delta, player.global_position, player.yaw, player.hp)
		hud.remote_players_ref = remote_players
		if not player.alive:
			respawn_t -= delta
			if respawn_t <= 0.0:
				_respawn_online()
		return

	var r := GameState.run
	r.time += delta
	if r.combo_t > 0.0:
		r.combo_t -= delta
		if r.combo_t <= 0.0:
			r.combo = 0

	# Clean up dead enemy refs
	for i in range(enemies.size() - 1, -1, -1):
		if not is_instance_valid(enemies[i]) or not enemies[i].alive:
			enemies.remove_at(i)

	hud.enemies_ref = enemies
	hud.remaining_count = wave_queue.size() + enemies.size()

	match r.state:
		"intro":
			state_t -= delta
			if state_t <= 0.0:
				r.state = "fight"
		"fight":
			spawn_t -= delta
			if not wave_queue.is_empty() and spawn_t <= 0.0 and enemies.size() < wave_cap:
				var et: String = wave_queue.pop_front()
				_spawn_enemy(et)
				spawn_t = spawn_interval * (2.5 if et == "brute" else randf_range(0.7, 1.3))
			if wave_queue.is_empty() and enemies.is_empty():
				r.state = "clear"
				state_t = 2.6
				var bonus: int = 20 + int(r.wave) * 6
				r.scrap += bonus
				hud.show_banner("WAVE %d CLEARED" % r.wave, "+%d scrap bonus" % bonus, 2.4)
				AudioManager.play("clear")
				if r.wave > GameState.save.best.wave:
					GameState.save.best.wave = r.wave
					GameState.store_save()
		"clear":
			state_t -= delta
			if state_t <= 0.0:
				r.state = "armory"
				hud.open_armory()
		"dead":
			dead_t += delta
			if dead_t > 2.2:
				dead_t = -999.0
				hud.show_gameover()

func _on_player_fired(hit_enemy: bool, weak: bool) -> void:
	if hit_enemy:
		hud.trigger_hit(weak)
		AudioManager.play("weak" if weak else "hit")

func _on_grenade_thrown(pos: Vector3, vel: Vector3) -> void:
	var g := Grenade.new()
	g.setup(pos, vel)
	g.exploded.connect(_explode)
	entities_node.add_child(g)

func _on_fire_bolt(pos: Vector3, vel: Vector3, dmg: float) -> void:
	var p := Projectile.new()
	p.setup_bolt(pos, vel, dmg, player)
	p.hit_barrel.connect(func(b: Barrel, d: float): b.take_damage(d))
	entities_node.add_child(p)

func _on_fire_mortar(pos: Vector3, target: Vector3, dur: float, dmg: float) -> void:
	var p := Projectile.new()
	p.setup_mortar(pos, target, dur, dmg, player)
	p.mortar_exploded.connect(_explode)
	entities_node.add_child(p)

func _on_enemy_killed(e: Enemy, weak: bool, _how: String) -> void:
	var r := GameState.run
	r.kills += 1
	r.combo += 1
	r.combo_t = 3.5
	var mult := 1.0 + minf(float(r.combo - 1), 20.0) * 0.1
	var pts := roundi(float(e.stats.score) * (1.5 if weak else 1.0) * mult / 10.0) * 10
	r.score += pts
	r.scrap += e.stats.scrap
	if weak:
		r.heads += 1
	if e.type == "brute":
		r.brutes += 1

	AudioManager.play("kill")
	AudioManager.play("boom_big" if e.type == "brute" else "boom_small", e.global_position.distance_to(player.global_position))
	VFX.spawn_explosion(fx_node, e.global_position + Vector3(0, e.stats.h * 0.5, 0), 2.4 if e.type == "brute" else 1.0)

	var roll := randf()
	if roll < 0.13 or e.type == "brute":
		_spawn_pickup("hp", e.global_position)
	elif roll < 0.20 or e.type == "brute":
		_spawn_pickup("ar", e.global_position + Vector3(1, 0, 0))

func _spawn_pickup(kind: String, pos: Vector3) -> void:
	var pk := Pickup.new()
	pk.setup(kind, Vector3(pos.x, 0.0, pos.z), player)
	entities_node.add_child(pk)

func _explode(pos: Vector3, radius: float, dmg_enemy: float, dmg_player: float, _source: String) -> void:
	VFX.spawn_explosion(fx_node, pos, radius / 2.2)
	AudioManager.play("boom_big" if radius > 5.0 else "boom", pos.distance_to(player.global_position))

	for e in enemies:
		if not is_instance_valid(e) or not e.alive:
			continue
		var d := e.global_position.distance_to(pos)
		if d < radius + e.stats.r:
			var k := pow(clampf(1.0 - (d - e.stats.r * 0.5) / radius, 0.0, 1.0), 0.7)
			if k > 0.0:
				var dir2 := Vector2(e.global_position.x - pos.x, e.global_position.z - pos.z).normalized()
				e.take_damage(dmg_enemy * k, false, dir2)

	for b in world.barrels_node.get_children():
		if b is Barrel and b.alive and b.global_position.distance_to(pos) < radius * 0.85:
			b.take_damage(999.0)

	if player.alive:
		var pd := (player.global_position + Vector3(0, 1.0, 0)).distance_to(pos)
		if pd < radius:
			var k := clampf(1.0 - pd / radius, 0.0, 1.0)
			player.take_damage(dmg_player * (0.35 + 0.65 * k), pos)

func _on_player_died() -> void:
	if online_mode:
		NetManager.send_kill(last_attacker)
		respawn_t = 3.0
		hud.show_banner("ELIMINATED", "Respawning in 3s...", 2.8)
		return
	GameState.run.state = "dead"
	dead_t = 0.0
	GameState.record_run()

func _on_online_room_joined(_room_id: String, room_name: String, team: int, _my_id: String, scores: Dictionary, others: Array) -> void:
	online_mode = true
	GameState.new_run()
	GameState.run.state = "fight"
	GameState.screen = "play"
	GameState.paused = false
	_clear_field()
	world.spawn_barrels()
	player.visible = true
	_respawn_online()
	menu_cam.current = false
	player.camera.current = true
	hud.online_scores = scores
	hud.show_play()
	hud.show_banner(room_name, "TEAM RED" if team == 0 else "TEAM BLUE", 2.6)
	for o in others:
		_on_online_player_joined(o)

func _respawn_online() -> void:
	var z_pos := 28.0 if NetManager.my_team == 0 else -28.0
	var start_yaw := 0.0 if NetManager.my_team == 0 else PI
	player.reset_for_run(Vector3(randf_range(-6.0, 6.0), 0.05, z_pos), start_yaw)

func _on_online_player_joined(info: Dictionary) -> void:
	var pid := str(info.get("id", ""))
	if pid.is_empty() or remote_players.has(pid):
		return
	var rp := RemotePlayer.new()
	rp.setup(info)
	entities_node.add_child(rp)
	remote_players[pid] = rp

func _on_online_player_left(pid: String) -> void:
	if remote_players.has(pid):
		var rp: RemotePlayer = remote_players[pid]
		if is_instance_valid(rp):
			rp.queue_free()
		remote_players.erase(pid)

func _on_online_player_state(data: Dictionary) -> void:
	var pid := str(data.get("id", ""))
	if remote_players.has(pid):
		var rp: RemotePlayer = remote_players[pid]
		if is_instance_valid(rp):
			rp.apply_state(data)

func _on_online_remote_shoot(data: Dictionary) -> void:
	var f := Vector3(float(data.get("fx", 0.0)), float(data.get("fy", 1.5)), float(data.get("fz", 0.0)))
	var t := Vector3(float(data.get("tx", 0.0)), float(data.get("ty", 1.5)), float(data.get("tz", 0.0)))
	VFX.spawn_tracer(fx_node, f, t)

func _on_online_damage_received(from_id: String, dmg: float, src_pos: Vector3) -> void:
	if not player.alive:
		return
	last_attacker = from_id
	player.take_damage(dmg, src_pos)

func _on_online_score_updated(red: int, blue: int, killer: String, victim: String, killer_nick: String, victim_nick: String) -> void:
	hud.online_scores = {"red": red, "blue": blue}
	var kn := killer_nick if not killer_nick.is_empty() else killer
	var vn := victim_nick if not victim_nick.is_empty() else victim
	hud.add_kill_feed(kn, vn)
	if killer == NetManager.my_id:
		hud.show_banner("ÖLDÜRDÜN!", "%s elendi" % vn, 1.8)
	elif victim == NetManager.my_id:
		hud.show_banner("ELENDİN", "%s tarafından vuruldun (3s)" % kn, 2.5)

func _on_online_team_changed(pid: String, new_team: int) -> void:
	if pid == NetManager.my_id:
		NetManager.my_team = new_team
		_respawn_online()
		hud.show_banner("TAKIM DEĞİŞTİ", "TEAM RED" if new_team == 0 else "TEAM BLUE", 1.8)
	elif remote_players.has(pid):
		var rp: RemotePlayer = remote_players[pid]
		if is_instance_valid(rp):
			rp.set_team(new_team)
