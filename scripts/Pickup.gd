class_name Pickup
extends Node3D

var kind := "hp" # "hp" or "ar"
var life := 24.0
var player_ref: Player
var _t := 0.0

signal collected(kind: String)

func setup(k: String, pos: Vector3, p: Player) -> void:
	kind = k
	position = pos + Vector3(0, 0.45, 0)
	player_ref = p

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.42, 0.42, 0.42)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	var col := Color(0.95, 0.25, 0.25) if k == "hp" else Color(0.25, 0.78, 1.0)
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.6
	mi.material_override = mat
	add_child(mi)

func _process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	_t += delta
	rotation.y += delta * 2.4
	position.y += sin(_t * 3.5) * 0.002

	if is_instance_valid(player_ref) and player_ref.alive:
		var d := Vector2(global_position.x - player_ref.global_position.x, global_position.z - player_ref.global_position.z).length()
		if d < 1.55 and absf(global_position.y - player_ref.global_position.y) < 2.2:
			var st := GameState.gun_stats()
			if kind == "hp" and player_ref.hp < 100.0:
				player_ref.hp = minf(100.0, player_ref.hp + 25.0)
				AudioManager.play("pickup")
				collected.emit("hp")
				queue_free()
			elif kind == "ar" and player_ref.armor < st.armor:
				player_ref.armor = minf(st.armor, player_ref.armor + 25.0)
				AudioManager.play("pickup")
				collected.emit("ar")
				queue_free()
