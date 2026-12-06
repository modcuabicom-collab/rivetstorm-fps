class_name Projectile
extends Node3D

signal hit_barrel(barrel: Barrel, dmg: float)
signal mortar_exploded(pos: Vector3, radius: float, dmg_enemy: float, dmg_player: float, source: String)

var is_mortar := false
var velocity := Vector3.ZERO
var dmg := 5.0
var life := 3.0
var player_ref: Player

# Mortar fields
var target_pos := Vector3.ZERO
var flight_t := 0.0
var total_t := 1.5
var grav := 14.0
var ring_mesh: MeshInstance3D

func setup_bolt(pos: Vector3, vel: Vector3, damage: float, p: Player) -> void:
	is_mortar = false
	position = pos
	velocity = vel
	dmg = damage
	player_ref = p

	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.14
	sm.height = 0.28
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.72, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.5, 0.12)
	mat.emission_energy_multiplier = 4.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	add_child(mi)

func setup_mortar(pos: Vector3, target: Vector3, dur: float, damage: float, p: Player) -> void:
	is_mortar = true
	position = pos
	target_pos = target
	total_t = dur
	dmg = damage
	player_ref = p
	velocity = Vector3(
		(target.x - pos.x) / dur,
		(target.y - pos.y) / dur + 0.5 * grav * dur,
		(target.z - pos.z) / dur
	)

	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.26
	sm.height = 0.52
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.35, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.3, 0.1)
	mat.emission_energy_multiplier = 4.0
	mi.material_override = mat
	add_child(mi)

	# Red telegraph ring on the ground
	ring_mesh = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 3.4
	tm.outer_radius = 3.8
	ring_mesh.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(1.0, 0.2, 0.12, 0.75)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.emission_enabled = true
	rmat.emission = Color(1.0, 0.2, 0.1)
	rmat.emission_energy_multiplier = 3.0
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mesh.material_override = rmat
	ring_mesh.top_level = true
	ring_mesh.global_position = Vector3(target.x, 0.05, target.z)
	add_child(ring_mesh)

func _physics_process(delta: float) -> void:
	if is_mortar:
		flight_t += delta
		velocity.y -= grav * delta
		global_position += velocity * delta
		if is_instance_valid(ring_mesh):
			var s := 0.7 + 0.3 * sin(flight_t * 14.0)
			ring_mesh.scale = Vector3(s, 1.0, s)
		if flight_t >= total_t or global_position.y <= target_pos.y:
			mortar_exploded.emit(target_pos + Vector3(0, 0.15, 0), 3.8, 60.0, dmg, "mortar")
			queue_free()
		return

	life -= delta
	if life <= 0.0:
		queue_free()
		return

	var prev := global_position
	var next := prev + velocity * delta

	if is_instance_valid(player_ref) and player_ref.alive:
		var ppos := player_ref.global_position
		var cy := clampf(next.y, ppos.y + 0.25, ppos.y + 1.65)
		var dist := next.distance_to(Vector3(ppos.x, cy, ppos.z))
		if dist < 0.55:
			player_ref.take_damage(dmg, prev)
			queue_free()
			return

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(prev, next, 1 | 16)
	var hit := space.intersect_ray(query)
	if hit:
		if hit.collider is Barrel:
			hit_barrel.emit(hit.collider, 20.0)
		queue_free()
		return

	global_position = next
