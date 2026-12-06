class_name Enemy
extends Node3D

signal killed(enemy: Enemy, weak: bool, how: String)
signal fire_bolt_req(pos: Vector3, vel: Vector3, dmg: float)
signal fire_mortar_req(pos: Vector3, target: Vector3, dur: float, dmg: float)
signal bomber_exploded(pos: Vector3, radius: float, dmg_enemy: float, dmg_player: float, source: String)

const ETYPE := {
	"crawler": {"name": "Crawler", "hp": 45.0, "speed": 6.1, "r": 0.55, "score": 100, "scrap": 9, "eye_y": 0.6, "h": 0.9},
	"bomber": {"name": "Bomber", "hp": 36.0, "speed": 5.3, "r": 0.55, "score": 150, "scrap": 12, "eye_y": 0.7, "h": 1.0},
	"scout": {"name": "Scout", "hp": 70.0, "speed": 4.6, "r": 0.5, "score": 120, "scrap": 10, "eye_y": 1.72, "h": 1.9},
	"gunner": {"name": "Walker", "hp": 150.0, "speed": 3.3, "r": 0.6, "score": 220, "scrap": 16, "eye_y": 2.1, "h": 2.35},
	"drone": {"name": "Drone", "hp": 75.0, "speed": 7.5, "r": 0.7, "score": 200, "scrap": 15, "eye_y": 0.0, "h": 0.7},
	"brute": {"name": "Brute", "hp": 1500.0, "speed": 1.9, "r": 1.35, "score": 1600, "scrap": 150, "eye_y": 3.3, "h": 3.8},
}

var type := "scout"
var stats: Dictionary
var hp := 70.0
var max_hp := 70.0
var alive := true
var vel := Vector3.ZERO
var heading := 0.0
var t := 0.0
var cd := 1.5
var cd2 := 3.0
var cd3 := 0.0
var wind := 0.0
var burst := 0
var burst_t := 0.0
var mort_n := 0
var mort_t := 0.0
var arm_t := 0.0
var bite_t := 0.0
var strafe := 1.0
var str_t := 2.0
var alt := 5.2
var orbit := 0.0
var orb_dir := 1.0
var los := false
var los_t := 0.1
var inside := false
var flash_t := 0.0

var player_ref: Player
var visual_root: Node3D
var weak_mesh: MeshInstance3D

func setup(enemy_type: String, spawn_pos: Vector3, p: Player, sc: Dictionary) -> void:
	type = enemy_type
	stats = ETYPE[type]
	hp = stats.hp * sc.hp
	max_hp = hp
	player_ref = p
	position = spawn_pos
	if type == "drone":
		position.y = 8.5
	cd = randf_range(1.2, 2.6)
	cd2 = randf_range(2.0, 4.0)
	strafe = 1.0 if randf() < 0.5 else -1.0
	str_t = randf_range(1.5, 3.0)
	alt = randf_range(4.4, 6.4)
	orbit = randf() * TAU
	orb_dir = 1.0 if randf() < 0.5 else -1.0

	_build_visual_and_hitboxes()

func _build_visual_and_hitboxes() -> void:
	var glb_path := "res://assets/models/humanoid-robot.glb"
	var target_sz := Vector3(1.0, stats.h, 1.0)
	var tint := Color(-1, 0, 0)
	var weak_pos := Vector3(0, 1.72, 0.08)
	var weak_r := 0.24
	var body_pos := Vector3(0, 0.9, 0)
	var body_r := 0.52

	match type:
		"scout":
			glb_path = "res://assets/models/humanoid-robot.glb"
			target_sz = Vector3(1.0, 1.9, 0.8)
			weak_pos = Vector3(0, 1.72, 0.1)
			weak_r = 0.24
			body_pos = Vector3(0, 0.95, 0)
			body_r = 0.52
		"gunner":
			glb_path = "res://assets/models/humanoid-robot.glb"
			target_sz = Vector3(1.3, 2.35, 1.1)
			tint = Color("#4a5058")
			weak_pos = Vector3(0, 2.15, 0.12)
			weak_r = 0.28
			body_pos = Vector3(0, 1.15, 0)
			body_r = 0.65
		"drone":
			glb_path = "res://assets/models/quadcopter-drone.glb"
			target_sz = Vector3(1.4, 0.6, 1.4)
			weak_pos = Vector3(0, -0.15, 0.35)
			weak_r = 0.26
			body_pos = Vector3(0, 0.15, 0)
			body_r = 0.6
		"crawler":
			glb_path = "res://assets/models/robot-dog.glb"
			target_sz = Vector3(0.7, 0.8, 1.1)
			weak_pos = Vector3(0, 0.62, 0.45)
			weak_r = 0.24
			body_pos = Vector3(0, 0.45, 0)
			body_r = 0.52
		"bomber":
			glb_path = "res://assets/models/tracked-robot.glb"
			target_sz = Vector3(0.95, 0.95, 1.05)
			tint = Color("#8f3220")
			weak_pos = Vector3(0, 0.95, 0.0)
			weak_r = 0.34
			body_pos = Vector3(0, 0.48, 0)
			body_r = 0.56
		"brute":
			glb_path = "res://assets/models/walking-mech.glb"
			target_sz = Vector3(2.4, 3.8, 2.2)
			tint = Color("#3e3836")
			weak_pos = Vector3(0, 2.45, 0.85)
			weak_r = 0.45
			body_pos = Vector3(0, 1.8, 0)
			body_r = 1.3

	visual_root = ModelUtils.fit_glb(glb_path, target_sz, true)
	if tint.r >= 0.0:
		ModelUtils.tint_meshes(visual_root, tint, 0.6, 0.45)
	add_child(visual_root)

	# Glowing weak spot indicator
	weak_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = weak_r * 0.65
	sm.height = weak_r * 1.3
	weak_mesh.mesh = sm
	var wmat := StandardMaterial3D.new()
	var wcol := Color(1.0, 0.32, 0.12) if type != "bomber" else Color(1.0, 0.78, 0.15)
	wmat.albedo_color = wcol
	wmat.emission_enabled = true
	wmat.emission = wcol
	wmat.emission_energy_multiplier = 4.2
	weak_mesh.material_override = wmat
	weak_mesh.position = weak_pos
	add_child(weak_mesh)

	# Body hitbox (Layer 3 = 4)
	var body_area := Area3D.new()
	body_area.collision_layer = 4
	body_area.collision_mask = 0
	body_area.set_meta("enemy", self)
	body_area.set_meta("weak", false)
	var bcs := CollisionShape3D.new()
	var bsp := SphereShape3D.new()
	bsp.radius = body_r
	bcs.shape = bsp
	bcs.position = body_pos
	body_area.add_child(bcs)
	add_child(body_area)

	# Weak spot hitbox (Layer 4 = 8)
	var weak_area := Area3D.new()
	weak_area.collision_layer = 8
	weak_area.collision_mask = 0
	weak_area.set_meta("enemy", self)
	weak_area.set_meta("weak", true)
	var wcs := CollisionShape3D.new()
	var wsp := SphereShape3D.new()
	wsp.radius = weak_r
	wcs.shape = wsp
	wcs.position = weak_pos
	weak_area.add_child(wcs)
	add_child(weak_area)

func _physics_process(delta: float) -> void:
	if not alive or GameState.screen != "play" or GameState.paused or not is_instance_valid(player_ref):
		return

	var sc: Dictionary = GameState.run.sc
	t += delta
	flash_t = maxf(0.0, flash_t - delta * 7.0)
	cd -= delta
	cd2 -= delta
	cd3 -= delta

	if absf(global_position.x) < 35.4 and absf(global_position.z) < 35.4:
		inside = true

	var ppos := player_ref.global_position
	var to_p := Vector2(ppos.x - global_position.x, ppos.z - global_position.z)
	var dist := maxf(to_p.length(), 0.001)
	var dir2 := to_p / dist

	los_t -= delta
	if los_t <= 0.0:
		los_t = 0.2 + randf() * 0.1
		var space := get_world_3d().direct_space_state
		var eye := global_position + Vector3(0, stats.eye_y + 0.1, 0)
		var p_eye := ppos + Vector3(0, 1.35, 0)
		var q := PhysicsRayQueryParameters3D.create(eye, p_eye, 1)
		los = player_ref.alive and space.intersect_ray(q).is_empty()

	if type == "drone":
		_update_drone(delta, ppos, dist, sc)
	elif type == "crawler" or type == "bomber":
		_update_rusher(delta, ppos, dir2, dist, sc)
	else:
		_update_ranged(delta, ppos, dir2, dist, sc)

	rotation.y = heading

func _move_ground(wish: Vector2, speed: float, acc: float, delta: float) -> void:
	vel.x = move_toward(vel.x, wish.x * speed, acc * delta)
	vel.z = move_toward(vel.z, wish.y * speed, acc * delta)
	var step := Vector3(vel.x, 0, vel.z) * delta
	var next := global_position + step

	# Simple world wall/crate pushout via raycast
	var space := get_world_3d().direct_space_state
	if step.length_squared() > 0.00001:
		var probe := global_position + Vector3(0, 0.8, 0)
		var q := PhysicsRayQueryParameters3D.create(probe, probe + step.normalized() * (stats.r + 0.35), 1)
		var hit := space.intersect_ray(q)
		if hit:
			var n := Vector2(hit.normal.x, hit.normal.z).normalized()
			var slide := Vector2(step.x, step.z) - n * Vector2(step.x, step.z).dot(n)
			next.x = global_position.x + slide.x
			next.z = global_position.z + slide.y
			strafe = -strafe

	if inside:
		next.x = clampf(next.x, -35.2, 35.2)
		next.z = clampf(next.z, -35.2, 35.2)
	global_position.x = next.x
	global_position.z = next.z
	global_position.y = 0.0

func _face_to(target_x: float, target_z: float, delta: float, rate: float) -> void:
	var target_ang := atan2(target_x - global_position.x, target_z - global_position.z)
	var diff := wrapf(target_ang - heading, -PI, PI)
	heading += clampf(diff, -rate * delta, rate * delta)

func _update_rusher(delta: float, ppos: Vector3, dir2: Vector2, dist: float, sc: Dictionary) -> void:
	var spd: float = stats.speed * sc.spd * (0.25 if arm_t > 0.0 else 1.0)
	var wish := dir2
	if dist > 5.0 and type == "crawler":
		var w := sin(t * 3.1) * 0.4
		wish = (wish + Vector2(-dir2.y, dir2.x) * w).normalized()
	_move_ground(wish, spd, 16.0, delta)
	_face_to(ppos.x, ppos.z, delta, 9.0)

	var d3 := global_position.distance_to(ppos)
	if type == "crawler":
		if bite_t > 0.0:
			bite_t -= delta
			if bite_t <= 0.0:
				cd = 0.7
				if d3 < 2.6 and player_ref.alive:
					player_ref.take_damage(11.0 * sc.dmg, global_position)
		elif d3 < 2.3 and cd <= 0.0 and player_ref.alive:
			bite_t = 0.45
	else:
		if arm_t > 0.0:
			arm_t -= delta
			if arm_t <= 0.0:
				_die(false, "self")
		elif d3 < 2.5 and player_ref.alive:
			arm_t = 0.6

func _update_ranged(delta: float, ppos: Vector3, dir2: Vector2, dist: float, sc: Dictionary) -> void:
	var is_brute := (type == "brute")
	var is_scout := (type == "scout")
	var hold := 17.0 if is_brute else (14.0 if is_scout else 21.0)
	var spd: float = stats.speed * sc.spd
	var wish := Vector2.ZERO

	if not los or dist > hold:
		wish = dir2
	elif not is_brute and dist < (6.0 if is_scout else 8.0):
		wish = (-dir2 + Vector2(-dir2.y, dir2.x) * strafe * 0.5).normalized()
	elif not is_brute:
		wish = Vector2(-dir2.y * strafe, dir2.x * strafe)
		spd *= 0.6
		str_t -= delta
		if str_t <= 0.0:
			strafe = -strafe
			str_t = randf_range(1.4, 3.0)
	else:
		spd = 0.0

	if wind > 0.0 or burst > 0:
		spd *= 0.15

	_move_ground(wish, spd, 5.0 if is_brute else 10.0, delta)
	_face_to(ppos.x, ppos.z, delta, 1.8 if is_brute else 5.0)

	if not is_brute:
		if los and cd <= 0.0 and dist < 30.0 and wind <= 0.0 and burst <= 0 and inside:
			wind = 0.55
			AudioManager.play("charge", dist)
		if wind > 0.0:
			wind -= delta
			if wind <= 0.0:
				burst = 2 if is_scout else 3
				burst_t = 0.0
		if burst > 0:
			burst_t -= delta
			if burst_t <= 0.0:
				var dmg: float = (4.5 if is_scout else 6.0) * float(sc.dmg)
				_shoot_bolt(Vector3(0.35, 1.4, 0.6), dmg, 24.0, 0.04)
				burst -= 1
				burst_t = 0.14
				if burst <= 0:
					cd = (randf_range(2.0, 2.9) if is_scout else randf_range(2.0, 3.0)) * sc.cd
	else:
		if cd <= 0.0 and dist < 40.0 and inside:
			mort_n = 2
			mort_t = 0.0
			cd = randf_range(4.2, 5.4) * sc.cd
			AudioManager.play("mortar", dist)
		if mort_n > 0:
			mort_t -= delta
			if mort_t <= 0.0:
				_shoot_mortar(ppos, sc)
				mort_n -= 1
				mort_t = 0.45
		if los and cd2 <= 0.0 and dist < 24.0 and burst <= 0:
			burst = 5
			burst_t = 0.2
			cd2 = randf_range(2.4, 3.2) * sc.cd
			AudioManager.play("charge", dist)
		if burst > 0:
			burst_t -= delta
			if burst_t <= 0.0:
				_shoot_bolt(Vector3(1.15 if (burst % 2) else -1.15, 2.4, 1.1), 6.0 * sc.dmg, 22.0, 0.05)
				burst -= 1
				burst_t = 0.11
		if dist < 3.4 and cd3 <= 0.0 and absf(ppos.y - global_position.y) < 2.0 and player_ref.alive:
			cd3 = 2.3
			player_ref.take_damage(16.0 * sc.dmg, global_position)
			AudioManager.play("stomp", dist)

func _update_drone(delta: float, ppos: Vector3, dist: float, sc: Dictionary) -> void:
	orbit += delta * 0.45 * orb_dir
	var rad := (11.0 if los else 6.5) + sin(t * 0.37) * 2.5
	var tx := clampf(ppos.x + cos(orbit) * rad, -34.0, 34.0)
	var tz := clampf(ppos.z + sin(orbit) * rad, -34.0, 34.0)
	var ty := ppos.y + alt + sin(t * 1.3) * 0.4
	if not inside:
		ty = maxf(ty, 8.5)
	var diff := Vector3(tx - global_position.x, ty - global_position.y, tz - global_position.z)
	var hdiff := Vector2(diff.x, diff.z)
	var hlen := maxf(hdiff.length(), 0.001)
	var want: float = minf(float(stats.speed) * float(sc.spd), hlen * 1.2)
	vel.x = move_toward(vel.x, (hdiff.x / hlen) * want, 9.0 * delta)
	vel.z = move_toward(vel.z, (hdiff.y / hlen) * want, 9.0 * delta)
	vel.y = lerpf(vel.y, clampf(diff.y * 2.0, -4.0, 4.0), minf(1.0, delta * 3.0))
	global_position += vel * delta
	global_position.y = maxf(global_position.y, 1.8)
	_face_to(ppos.x, ppos.z, delta, 4.0)

	if los and cd <= 0.0 and inside and dist < 28.0:
		burst = 2
		burst_t = 0.0
		cd = randf_range(1.7, 2.7) * sc.cd
	if burst > 0:
		burst_t -= delta
		if burst_t <= 0.0:
			_shoot_bolt(Vector3(0, -0.15, 0.5), 4.5 * sc.dmg, 28.0, 0.03)
			burst -= 1
			burst_t = 0.16

func _shoot_bolt(local_off: Vector3, dmg: float, speed: float, spread: float) -> void:
	if not is_instance_valid(player_ref):
		return
	var muzzle := global_position + local_off.rotated(Vector3.UP, heading)
	var target := player_ref.global_position + Vector3(0, randf_range(1.1, 1.5), 0)
	var dir := (target - muzzle).normalized()
	dir += Vector3(randf_range(-spread, spread), randf_range(-spread, spread), randf_range(-spread, spread))
	dir = dir.normalized()
	AudioManager.play("zap", muzzle.distance_to(player_ref.global_position))
	fire_bolt_req.emit(muzzle, dir * speed, dmg)

func _shoot_mortar(ppos: Vector3, sc: Dictionary) -> void:
	var muzzle := global_position + Vector3(0.45 if (mort_n % 2) else -0.45, 3.6, -0.5).rotated(Vector3.UP, heading)
	var dur := 1.5 + muzzle.distance_to(ppos) * 0.025
	var tx := clampf(ppos.x + randf_range(-3.0, 3.0), -34.0, 34.0)
	var tz := clampf(ppos.z + randf_range(-3.0, 3.0), -34.0, 34.0)
	fire_mortar_req.emit(muzzle, Vector3(tx, 0.0, tz), dur, 26.0 * sc.dmg)

func take_damage(amount: float, weak: bool, _dir2: Vector2) -> void:
	if not alive:
		return
	hp -= amount
	flash_t = 1.0
	if type == "bomber" and weak and hp > 0.0:
		hp = 0.0
	if hp <= 0.0:
		_die(weak, "gun")

func _die(weak: bool, how: String) -> void:
	if not alive:
		return
	alive = false
	if type == "bomber":
		bomber_exploded.emit(global_position + Vector3(0, 0.6, 0), 4.4, 90.0, (34.0 if how == "self" else 24.0) * GameState.run.sc.dmg, "bomber")
	killed.emit(self, weak, how)
	queue_free()
