class_name Player
extends CharacterBody3D

signal fired(hit_enemy: bool, weak: bool)
signal shot_world(from_pos: Vector3, to_pos: Vector3)
signal remote_hit(target_id: String, dmg: float)
signal grenade_thrown(pos: Vector3, vel: Vector3)
signal died

const EYE_HEIGHT := 1.62
const WALK_SPEED := 5.4
const SPRINT_SPEED := 8.4
const JUMP_VEL := 6.3
const GRAVITY := 18.0
const ARENA_LIMIT := 35.6

var yaw := 0.0
var pitch := -0.05
var hp := 100.0
var armor := 25.0
var alive := true

var hurt_t := 99.0
var hurt_flash := 0.0
var shake := 0.0
var bob := 0.0
var bob_amt := 0.0
var land_dip := 0.0
var rec_p := 0.0
var rec_y := 0.0
var dmg_dirs: Array[Dictionary] = []

# Gun state
var ammo := 100
var reload_t := 0.0
var fire_t := 0.0
var bloom := 0.0
var kick := 0.0
var flash_t := 0.0
var ads := 0.0
var sprint_amt := 0.0
var nades := 2
var nade_t := 0.0
var mid_snd := false
var dry_t := 0.0
var shot_n := 0
var _was_on_floor := true

var head: Node3D
var camera: Camera3D
var vm_root: Node3D
var muzzle_point: Node3D
var muzzle_flash: MeshInstance3D
var muzzle_light: OmniLight3D
var fx_parent: Node3D

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1

	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.75
	cs.shape = cap
	cs.position = Vector3(0, 0.875, 0)
	add_child(cs)

	head = Node3D.new()
	head.position = Vector3(0, EYE_HEIGHT, 0)
	add_child(head)

	camera = Camera3D.new()
	camera.current = true
	camera.fov = GameState.save.settings.fov
	camera.near = 0.05
	camera.far = 250.0
	head.add_child(camera)

	_build_viewmodel()

func _build_viewmodel() -> void:
	vm_root = Node3D.new()
	camera.add_child(vm_root)

	var gun_model := ModelUtils.fit_glb("res://assets/models/belt-fed-machine-gun.glb", Vector3(0.22, 0.26, 0.95), true)
	# GLB faces +Z; rotate 180 deg around Y so barrel points -Z (forward)
	gun_model.rotation_degrees.y = 180.0
	vm_root.add_child(gun_model)

	muzzle_point = Node3D.new()
	muzzle_point.position = Vector3(0.0, 0.08, -0.62)
	vm_root.add_child(muzzle_point)

	muzzle_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	muzzle_flash.mesh = sm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.85, 0.3)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.65, 0.15)
	fmat.emission_energy_multiplier = 6.0
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	muzzle_flash.material_override = fmat
	muzzle_flash.visible = false
	muzzle_point.add_child(muzzle_flash)

	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.68, 0.25)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 8.0
	muzzle_point.add_child(muzzle_light)

func reset_for_run(spawn_pos: Vector3 = Vector3(0, 0.05, 26.0), start_yaw: float = 0.0) -> void:
	position = spawn_pos
	velocity = Vector3.ZERO
	yaw = start_yaw
	pitch = -0.05
	hp = 100.0
	armor = 25.0
	alive = true
	hurt_t = 99.0
	hurt_flash = 0.0
	shake = 0.0
	rec_p = 0.0
	rec_y = 0.0
	dmg_dirs.clear()
	var st := GameState.gun_stats()
	ammo = st.mag
	reload_t = 0.0
	fire_t = 0.0
	bloom = 0.0
	kick = 0.0
	flash_t = 0.0
	ads = 0.0
	nades = st.nades
	nade_t = 0.0
	_was_on_floor = true

func _unhandled_input(event: InputEvent) -> void:
	if not alive or GameState.screen != "play" or GameState.paused:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var sens: float = GameState.save.settings.sens * 0.0022
		if ads > 0.5:
			sens *= 0.65
		var inv := -1.0 if GameState.save.settings.invert else 1.0
		yaw -= event.relative.x * sens
		pitch = clampf(pitch - event.relative.y * sens * inv, -1.45, 1.45)

func _physics_process(delta: float) -> void:
	if GameState.screen != "play" or GameState.paused:
		vm_root.visible = false
		return
	vm_root.visible = alive
	camera.fov = lerpf(GameState.save.settings.fov, GameState.save.settings.fov * 0.74, ads)

	hurt_flash = maxf(0.0, hurt_flash - delta * 1.6)
	shake *= exp(-delta * 7.0)
	land_dip *= exp(-delta * 8.0)
	rec_p *= exp(-delta * 9.0)
	rec_y *= exp(-delta * 9.0)

	for i in range(dmg_dirs.size() - 1, -1, -1):
		dmg_dirs[i].t -= delta
		if dmg_dirs[i].t <= 0.0:
			dmg_dirs.remove_at(i)

	if not alive:
		velocity.x *= 0.9
		velocity.z *= 0.9
		velocity.y -= GRAVITY * delta
		move_and_slide()
		return

	var input_dir := Vector2(
		Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
		Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
	)
	if input_dir.length() > 1.0:
		input_dir = input_dir.normalized()

	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var wish := forward * (-input_dir.y) + right * input_dir.x

	var is_sprinting := Input.is_action_pressed("sprint") and input_dir.y < -0.25 and not Input.is_action_pressed("ads") and not Input.is_action_pressed("fire") and is_on_floor()
	sprint_amt = clampf(sprint_amt + (delta * 6.0 if is_sprinting else -delta * 7.0), 0.0, 1.0)
	var speed := (SPRINT_SPEED if is_sprinting else WALK_SPEED) * (0.62 if ads > 0.5 else 1.0)

	var acc := 48.0 if is_on_floor() else 9.0
	var target_vx := wish.x * speed
	var target_vz := wish.z * speed
	velocity.x = move_toward(velocity.x, target_vx, acc * delta)
	velocity.z = move_toward(velocity.z, target_vz, acc * delta)

	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VEL
		AudioManager.play("jump")

	velocity.y -= GRAVITY * delta
	move_and_slide()

	global_position.x = clampf(global_position.x, -ARENA_LIMIT, ARENA_LIMIT)
	global_position.z = clampf(global_position.z, -ARENA_LIMIT, ARENA_LIMIT)

	if is_on_floor() and not _was_on_floor and velocity.y <= 0.0:
		land_dip = 0.6
		AudioManager.play("land")
	_was_on_floor = is_on_floor()

	var hs := Vector2(velocity.x, velocity.z).length()
	var target_bob := clampf(hs / WALK_SPEED, 0.0, 1.4) * (1.0 - ads * 0.7) if is_on_floor() else 0.0
	bob_amt = lerpf(bob_amt, target_bob, clampf(delta * 8.0, 0.0, 1.0))
	if is_on_floor() and hs > 0.6:
		var prev_step := floori(bob / PI)
		bob += delta * hs * 1.25
		if floori(bob / PI) != prev_step:
			AudioManager.play("step")

	# Passive health regen below 50 after 5s out of combat
	hurt_t += delta
	if hurt_t > 5.0 and hp < 50.0:
		hp = minf(50.0, hp + 7.0 * delta)

	# Camera transform
	var shake_off := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * shake * 0.04
	head.position = Vector3(0, EYE_HEIGHT + sin(bob * 2.0) * 0.035 * bob_amt - land_dip * 0.18, 0) + shake_off
	rotation.y = yaw + rec_y
	head.rotation.x = clampf(pitch + rec_p, -1.45, 1.45)

	_update_gun(delta)

func _update_gun(delta: float) -> void:
	var st := GameState.gun_stats()
	var want_ads := Input.is_action_pressed("ads") and reload_t <= 0.0 and sprint_amt < 0.5 and nade_t <= 0.0
	ads = clampf(ads + (delta * 7.0 if want_ads else -delta * 8.0), 0.0, 1.0)
	kick *= exp(-delta * 16.0)
	flash_t = maxf(0.0, flash_t - delta)
	dry_t = maxf(0.0, dry_t - delta)
	nade_t = maxf(0.0, nade_t - delta)
	bloom = maxf(0.0, bloom - delta * (1.2 if Input.is_action_pressed("fire") else 5.5))

	muzzle_flash.visible = flash_t > 0.0
	muzzle_flash.rotation.z += delta * 45.0
	muzzle_light.light_energy = (flash_t / 0.055) * 4.5 if flash_t > 0.0 else 0.0

	if reload_t > 0.0:
		reload_t -= delta
		if not mid_snd and reload_t < st.reload * 0.55:
			mid_snd = true
			AudioManager.play("beltin")
		if reload_t <= 0.0:
			reload_t = 0.0
			ammo = st.mag
			AudioManager.play("rack")
	elif Input.is_action_just_pressed("reload") and ammo < st.mag:
		_start_reload(st.reload)

	if Input.is_action_just_pressed("grenade") and nades > 0 and nade_t <= 0.0 and reload_t <= 0.0:
		_throw_nade()

	fire_t -= delta
	var can_fire := reload_t <= 0.0 and sprint_amt < 0.35 and nade_t <= 0.25
	if Input.is_action_pressed("fire") and can_fire:
		if ammo <= 0:
			if dry_t <= 0.0:
				AudioManager.play("dry")
				dry_t = 0.35
			_start_reload(st.reload)
		else:
			var count := 0
			while fire_t <= 0.0 and ammo > 0 and count < 4:
				_shoot(st)
				fire_t += 1.0 / st.rate
				count += 1
	elif not Input.is_action_pressed("fire") and fire_t < 0.0:
		fire_t = 0.0

	# Viewmodel pose
	var hip_pos := Vector3(0.24, -0.24, -0.44)
	var ads_pos := Vector3(0.0, -0.18, -0.34)
	var base_pos := hip_pos.lerp(ads_pos, ads)
	base_pos.z += kick * 0.055
	base_pos.y -= (sin(bob * 2.0) * 0.008 * bob_amt)
	base_pos.x += cos(bob) * 0.01 * bob_amt
	if reload_t > 0.0:
		base_pos.y -= 0.14
		vm_root.rotation_degrees = Vector3(-18.0, 0.0, 22.0)
	elif sprint_amt > 0.05:
		vm_root.rotation_degrees = Vector3(-10.0 * sprint_amt, 25.0 * sprint_amt, 0.0)
	else:
		vm_root.rotation_degrees = Vector3(kick * 3.5, 0.0, 0.0)
	vm_root.position = base_pos

func _start_reload(dur: float) -> void:
	if reload_t > 0.0:
		return
	reload_t = dur
	mid_snd = false
	AudioManager.play("beltout")

func _throw_nade() -> void:
	nades -= 1
	nade_t = 0.6
	var fwd := -camera.global_transform.basis.z
	var start_pos := camera.global_position + fwd * 0.6 - Vector3(0, 0.1, 0)
	var vel := fwd * 17.0 + Vector3(velocity.x * 0.6, 2.6, velocity.z * 0.6)
	AudioManager.play("throw")
	grenade_thrown.emit(start_pos, vel)

func _shoot(st: Dictionary) -> void:
	ammo -= 1
	shot_n += 1
	GameState.run.shots += 1

	var moving := Vector2(velocity.x, velocity.z).length() > 1.2
	var stab_k: float = 0.55 + 0.45 * st.stab
	var cone_deg := lerpf(1.05, 0.2, ads) + bloom * lerpf(1.0, 0.32, ads) + (lerpf(1.1, 0.3, ads) if moving else 0.0) + (0.0 if is_on_floor() else 2.2)
	var cone := deg_to_rad(cone_deg) * stab_k

	var origin := camera.global_position
	var basis := camera.global_transform.basis
	var ang := randf() * TAU
	var r := sqrt(randf()) * cone
	var dir := (-basis.z + basis.x * (cos(ang) * r) + basis.y * (sin(ang) * r)).normalized()

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 160.0, 1 | 4 | 8 | 16)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var hit := space.intersect_ray(query)

	var end_pos := origin + dir * 160.0
	var hit_enemy := false
	var hit_weak := false

	if hit:
		end_pos = hit.position
		var col: Object = hit.collider
		var n: Vector3 = hit.normal
		if col is Barrel:
			col.take_damage(st.dmg)
			if fx_parent:
				VFX.spawn_sparks(fx_parent, end_pos, n, Color(1.0, 0.7, 0.3), 6)
		elif col is Area3D and col.has_meta("remote_player"):
			var rp: RemotePlayer = col.get_meta("remote_player")
			var is_weak: bool = col.get_meta("weak", false)
			if is_instance_valid(rp) and rp.team != NetManager.my_team and rp.hp > 0.0:
				var dmg: float = st.dmg * (2.0 if is_weak else 1.0)
				remote_hit.emit(rp.peer_id, dmg)
				hit_enemy = true
				hit_weak = is_weak
				if fx_parent:
					VFX.spawn_sparks(fx_parent, end_pos, -dir, Color(1.0, 0.55, 0.2) if is_weak else Color(1.0, 0.8, 0.4), 10 if is_weak else 6)
		elif col is Area3D and col.has_meta("enemy"):
			var enemy: Node = col.get_meta("enemy")
			var is_weak: bool = col.get_meta("weak", false)
			if is_instance_valid(enemy) and enemy.has_method("take_damage"):
				var dmg: float = st.dmg * (2.0 if is_weak else 1.0)
				enemy.take_damage(dmg, is_weak, Vector2(dir.x, dir.z))
				hit_enemy = true
				hit_weak = is_weak
				GameState.run.hits += 1
				if fx_parent:
					VFX.spawn_sparks(fx_parent, end_pos, -dir, Color(1.0, 0.55, 0.2) if is_weak else Color(1.0, 0.8, 0.4), 10 if is_weak else 6)
		else:
			if fx_parent:
				VFX.spawn_sparks(fx_parent, end_pos, n, Color(0.95, 0.78, 0.45), 4)

	if fx_parent and (shot_n % 2 == 0):
		VFX.spawn_tracer(fx_parent, muzzle_point.global_position, end_pos)
	shot_world.emit(muzzle_point.global_position, end_pos)

	flash_t = 0.055
	kick = minf(1.4, kick + 0.65)
	bloom = minf(3.3, bloom + 0.3)
	var rec: float = deg_to_rad(lerpf(0.36, 0.21, ads)) * randf_range(0.8, 1.2) * float(st.stab)
	pitch = minf(1.45, pitch + rec * 0.42)
	rec_p += rec * 0.62
	rec_y += randf_range(-0.5, 0.5) * rec * 0.9
	AudioManager.play("shot")
	fired.emit(hit_enemy, hit_weak)

func take_damage(amount: float, src_pos: Vector3) -> void:
	if not alive or GameState.run.state == "dead":
		return
	var absorbed := minf(armor, amount * 0.6)
	armor -= absorbed
	hp -= (amount - absorbed)
	hurt_t = 0.0
	hurt_flash = minf(1.0, hurt_flash + amount / 30.0 + 0.15)
	shake = maxf(shake, minf(0.6, amount / 25.0))

	var ang := atan2(src_pos.x - global_position.x, -(src_pos.z - global_position.z))
	dmg_dirs.append({"a": ang, "t": 1.1})
	if dmg_dirs.size() > 6:
		dmg_dirs.pop_front()

	AudioManager.play("hurt")
	if hp <= 0.0:
		hp = 0.0
		alive = false
		AudioManager.play("over")
		died.emit()
