class_name RemotePlayer
extends Node3D

var peer_id := ""
var nick := "Player"
var team := 0 # 0 = Red, 1 = Blue
var hp := 100.0

var target_pos := Vector3.ZERO
var target_yaw := 0.0
var name_label: Label3D

func setup(info: Dictionary) -> void:
	peer_id = str(info.get("id", ""))
	nick = str(info.get("nick", "Player"))
	team = int(info.get("team", 0))
	hp = float(info.get("hp", 100.0))
	target_pos = Vector3(float(info.get("x", 0.0)), float(info.get("y", 0.0)), float(info.get("z", 0.0)))
	target_yaw = float(info.get("yaw", 0.0))
	position = target_pos
	rotation.y = target_yaw

	var model := ModelUtils.fit_glb("res://assets/models/humanoid-robot.glb", Vector3(1.0, 1.9, 0.8), true)
	model.rotation_degrees.y = 180.0
	var team_col := Color("#e03c2c") if team == 0 else Color("#2c82e0")
	ModelUtils.tint_meshes(model, team_col, 0.45, 0.5)
	add_child(model)

	# HAIL-9 LMG in the remote player's hands
	var gun := ModelUtils.fit_glb("res://assets/models/belt-fed-machine-gun.glb", Vector3(0.24, 0.28, 0.95), true)
	gun.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	gun.position = Vector3(0.28, 1.24, -0.32)
	add_child(gun)

	name_label = Label3D.new()
	name_label.text = "[RED] %s" % nick if team == 0 else "[BLUE] %s" % nick
	name_label.modulate = Color("#ff7060") if team == 0 else Color("#60b8ff")
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.position = Vector3(0, 2.25, 0)
	name_label.font_size = 36
	add_child(name_label)

	# Body hitbox (Layer 3 = 4)
	var body_area := Area3D.new()
	body_area.collision_layer = 4
	body_area.collision_mask = 0
	body_area.set_meta("remote_player", self)
	body_area.set_meta("weak", false)
	var bcs := CollisionShape3D.new()
	var bsp := CapsuleShape3D.new()
	bsp.radius = 0.45
	bsp.height = 1.4
	bcs.shape = bsp
	bcs.position = Vector3(0, 0.85, 0)
	body_area.add_child(bcs)
	add_child(body_area)

	# Head hitbox (Layer 4 = 8)
	var head_area := Area3D.new()
	head_area.collision_layer = 8
	head_area.collision_mask = 0
	head_area.set_meta("remote_player", self)
	head_area.set_meta("weak", true)
	var wcs := CollisionShape3D.new()
	var wsp := SphereShape3D.new()
	wsp.radius = 0.28
	wcs.shape = wsp
	wcs.position = Vector3(0, 1.72, 0)
	head_area.add_child(wcs)
	add_child(head_area)

func apply_state(data: Dictionary) -> void:
	target_pos = Vector3(float(data.get("x", position.x)), float(data.get("y", position.y)), float(data.get("z", position.z)))
	target_yaw = float(data.get("yaw", rotation.y))
	hp = float(data.get("hp", hp))
	visible = (hp > 0.0)

func _process(delta: float) -> void:
	position = position.lerp(target_pos, minf(1.0, delta * 14.0))
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 14.0))
