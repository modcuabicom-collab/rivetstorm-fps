class_name Grenade
extends Node3D

signal exploded(pos: Vector3, radius: float, dmg_enemy: float, dmg_player: float, source: String)

var velocity := Vector3.ZERO
var fuse := 1.7
var _spin := 0.0
var _world_rid: RID

func setup(start_pos: Vector3, vel: Vector3) -> void:
	position = start_pos
	velocity = vel
	var model := ModelUtils.fit_glb("res://assets/models/hand-grenade.glb", Vector3(0.16, 0.2, 0.16), true)
	add_child(model)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.45, 0.1)
	glow.light_energy = 1.2
	glow.omni_range = 2.5
	add_child(glow)

func _physics_process(delta: float) -> void:
	fuse -= delta
	if fuse <= 0.0:
		exploded.emit(global_position + Vector3(0, 0.2, 0), 5.6, 210.0, 45.0, "nade")
		queue_free()
		return

	velocity.y -= 17.0 * delta
	rotate_x(delta * 10.0)
	rotate_z(delta * 6.0)

	var space := get_world_3d().direct_space_state
	var next_pos := global_position + velocity * delta
	var query := PhysicsRayQueryParameters3D.create(global_position, next_pos, 1)
	var hit := space.intersect_ray(query)
	if hit:
		var n: Vector3 = hit.normal
		global_position = hit.position + n * 0.09
		if velocity.length() > 2.5:
			AudioManager.play("clink", global_position.distance_to(Vector3.ZERO))
		velocity = velocity.bounce(n) * 0.42
		velocity.x *= 0.72
		velocity.z *= 0.72
	else:
		global_position = next_pos
		if global_position.y < 0.08:
			global_position.y = 0.08
			if velocity.y < -1.5:
				AudioManager.play("clink", 0.0)
			velocity.y = absf(velocity.y) * 0.38
			velocity.x *= 0.62
			velocity.z *= 0.62
