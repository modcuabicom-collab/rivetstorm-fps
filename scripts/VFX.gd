class_name VFX
extends Node

static func spawn_tracer(parent: Node, from_pos: Vector3, to_pos: Vector3) -> void:
	var diff := to_pos - from_pos
	var dist := diff.length()
	if dist < 0.2:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 0.025, dist)
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.35)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.65, 0.15)
	mat.emission_energy_multiplier = 4.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	parent.add_child(mi)
	mi.look_at_from_position((from_pos + to_pos) * 0.5, to_pos, Vector3.UP)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale:x", 0.0, 0.07)
	tw.parallel().tween_property(mi, "scale:y", 0.0, 0.07)
	tw.tween_callback(mi.queue_free)

static func spawn_sparks(parent: Node, pos: Vector3, normal: Vector3, color: Color, count: int = 6) -> void:
	for i in count:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.05, 0.05)
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 3.5
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = mat
		mi.position = pos
		parent.add_child(mi)
		var dir := (normal + Vector3(randf_range(-0.9, 0.9), randf_range(0.1, 1.1), randf_range(-0.9, 0.9))).normalized()
		var target := pos + dir * randf_range(0.4, 1.4)
		var tw := mi.create_tween()
		tw.tween_property(mi, "position", target, randf_range(0.14, 0.28))
		tw.parallel().tween_property(mi, "scale", Vector3.ZERO, 0.25)
		tw.tween_callback(mi.queue_free)

static func spawn_explosion(parent: Node, pos: Vector3, radius: float) -> void:
	var sphere := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sphere.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.55, 0.15, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.45, 0.08)
	mat.emission_energy_multiplier = 5.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere.material_override = mat
	sphere.position = pos
	parent.add_child(sphere)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.15)
	light.light_energy = 8.0
	light.omni_range = radius * 2.2
	light.position = pos
	parent.add_child(light)

	var tw := sphere.create_tween()
	tw.tween_property(sphere, "scale", Vector3.ONE * (radius * 1.4), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.35)
	tw.parallel().tween_property(light, "light_energy", 0.0, 0.35)
	tw.tween_callback(sphere.queue_free)
	tw.tween_callback(light.queue_free)

	spawn_sparks(parent, pos, Vector3.UP, Color(1.0, 0.65, 0.2), 14)
