class_name FoundryWorld
extends Node3D

const ARENA := 36.0
const WALL_H := 7.0
const G2 := 3.0

const BARREL_POSITIONS := [
	Vector2(-6.0, -19.0), Vector2(8.0, 14.5), Vector2(19.5, -7.0), Vector2(-20.5, 6.5),
	Vector2(-29.0, -29.0), Vector2(29.5, 29.0), Vector2(28.0, -31.0), Vector2(-27.0, 30.0),
	Vector2(3.5, -26.0), Vector2(-4.0, 26.0)
]

var gates: Array[Dictionary] = []
var barrels_node: Node3D
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var dynamic_lights: Array[OmniLight3D] = []

signal barrel_exploded(pos: Vector3, radius: float, dmg_enemy: float, dmg_player: float, source: String)

func _ready() -> void:
	_setup_environment()
	_build_ground_and_markings()
	_build_walls_and_gates()
	_build_furnace_and_pipes()
	_build_gantry_and_lamps()
	_build_containers()
	_build_crates()
	_build_barriers()
	_build_skyline()
	barrels_node = Node3D.new()
	barrels_node.name = "Barrels"
	add_child(barrels_node)
	spawn_barrels()
	apply_quality_settings()

func _setup_environment() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.light_color = Color(1.0, 0.78, 0.56)
	sun_light.light_energy = 1.65
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 95.0
	# SUN = [-0.56, 0.3, -0.77] -> light shines from that direction
	sun_light.look_at_from_position(Vector3(-5.6, 3.0, -7.7), Vector3.ZERO, Vector3.UP)
	add_child(sun_light)

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.14, 0.09, 0.22)
	sky_mat.sky_horizon_color = Color(0.76, 0.42, 0.22)
	sky_mat.ground_bottom_color = Color(0.10, 0.08, 0.10)
	sky_mat.ground_horizon_color = Color(0.42, 0.24, 0.18)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.09
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.25
	env.fog_enabled = true
	env.fog_light_color = Color(0.45, 0.28, 0.26)
	env.fog_density = 0.0045

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

func apply_quality_settings() -> void:
	var q: int = GameState.save.settings.quality
	if sun_light:
		sun_light.shadow_enabled = (q >= 1)
	if world_env and world_env.environment:
		world_env.environment.glow_enabled = (q >= 1)
		world_env.environment.ssao_enabled = (q >= 2)
	for l in dynamic_lights:
		if is_instance_valid(l):
			l.visible = (q >= 1)

func _mat(col: Color, metallic: float = 0.0, roughness: float = 0.75, emission: Color = Color.BLACK, emit_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = roughness
	if emit_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emit_energy
	return m

func _hazard_mat() -> StandardMaterial3D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var stripe := ((x + y) / 16) % 2 == 0
			img.set_pixel(x, y, Color("#e0a418") if stripe else Color("#18181a"))
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = 0.65
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.5, 0.5, 0.5)
	return m

func _add_box_mesh(p0: Vector3, p1: Vector3, mat: Material, with_collision: bool = true, parent: Node3D = self) -> MeshInstance3D:
	var mn := Vector3(minf(p0.x, p1.x), minf(p0.y, p1.y), minf(p0.z, p1.z))
	var mx := Vector3(maxf(p0.x, p1.x), maxf(p0.y, p1.y), maxf(p0.z, p1.z))
	var size := mx - mn
	var center := (mn + mx) * 0.5

	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	parent.add_child(mi)

	if with_collision:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.position = center
		sb.add_child(cs)
		parent.add_child(sb)
	return mi

func _add_cyl_mesh(pos: Vector3, radius_bottom: float, radius_top: float, height: float, mat: Material, axis: String = "y") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = radius_bottom
	cm.top_radius = radius_top
	cm.height = height
	cm.radial_segments = 16
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	if axis == "x":
		mi.rotation_degrees.z = 90.0
	elif axis == "z":
		mi.rotation_degrees.x = 90.0
	add_child(mi)
	return mi

func _build_ground_and_markings() -> void:
	var ground_mat := _mat(Color("#433f3a"), 0.05, 0.9)
	_add_box_mesh(Vector3(-220, -0.5, -220), Vector3(220, 0.0, 220), ground_mat, true)

	var paint_mat := _mat(Color("#c49628"), 0.0, 0.7)
	for s in [-1.0, 1.0]:
		_add_box_mesh(Vector3(-9.5, 0.005, s * 9.5 - 0.09), Vector3(9.5, 0.015, s * 9.5 + 0.09), paint_mat, false)
		_add_box_mesh(Vector3(s * 9.5 - 0.09, 0.005, -9.5), Vector3(s * 9.5 + 0.09, 0.015, 9.5), paint_mat, false)
	for i in 7:
		var a := 11.0 + i * 3.4
		for s in [-1.0, 1.0]:
			_add_box_mesh(Vector3(-2.6, 0.005, s * a), Vector3(-2.45, 0.015, s * (a + 1.8)), paint_mat, false)
			_add_box_mesh(Vector3(2.45, 0.005, s * a), Vector3(2.6, 0.015, s * (a + 1.8)), paint_mat, false)
			_add_box_mesh(Vector3(s * a, 0.005, -2.6), Vector3(s * (a + 1.8), 0.015, -2.45), paint_mat, false)
			_add_box_mesh(Vector3(s * a, 0.005, 2.45), Vector3(s * (a + 1.8), 0.015, 2.6), paint_mat, false)

	var haz := _hazard_mat()
	for s in [-1.0, 1.0]:
		_add_box_mesh(Vector3(-6.2, 0.006, s * 4.6), Vector3(6.2, 0.018, s * 6.2), haz, false)
		_add_box_mesh(Vector3(s * 4.6, 0.006, -4.6), Vector3(s * 6.2, 0.018, 4.6), haz, false)

func _build_walls_and_gates() -> void:
	var concrete := _mat(Color("#8e877f"), 0.05, 0.88)
	var cap := _mat(Color("#3b3d42"), 0.5, 0.55)
	var dark := _mat(Color("#26282c"), 0.6, 0.5)
	var buttress := _mat(Color("#55524d"), 0.4, 0.6)
	var haz := _hazard_mat()
	var red_glow := _mat(Color("#ff2a1a"), 0.0, 0.3, Color("#ff2a1a"), 3.2)

	for s: float in [-1.0, 1.0]:
		_add_box_mesh(Vector3(-ARENA - 1, 0, s * ARENA), Vector3(-G2, WALL_H, s * (ARENA + 1)), concrete)
		_add_box_mesh(Vector3(G2, 0, s * ARENA), Vector3(ARENA + 1, WALL_H, s * (ARENA + 1)), concrete)
		_add_box_mesh(Vector3(s * ARENA, 0, -ARENA), Vector3(s * (ARENA + 1), WALL_H, -G2), concrete)
		_add_box_mesh(Vector3(s * ARENA, 0, G2), Vector3(s * (ARENA + 1), WALL_H, ARENA), concrete)

		# Top coping & buttresses
		var inner: float = s * ARENA
		var o: float = s * -0.25
		_add_box_mesh(Vector3(-ARENA, WALL_H - 0.55, inner + minf(0, o)), Vector3(-G2, WALL_H + 0.15, inner + maxf(0, o)), cap, false)
		_add_box_mesh(Vector3(G2, WALL_H - 0.55, inner + minf(0, o)), Vector3(ARENA, WALL_H + 0.15, inner + maxf(0, o)), cap, false)
		_add_box_mesh(Vector3(inner + minf(0, o), WALL_H - 0.55, -ARENA), Vector3(inner + maxf(0, o), WALL_H + 0.15, -G2), cap, false)
		_add_box_mesh(Vector3(inner + minf(0, o), WALL_H - 0.55, G2), Vector3(inner + maxf(0, o), WALL_H + 0.15, ARENA), cap, false)

		var a := -31.5
		while a <= 31.5:
			if absf(a) >= 6.0:
				var t: float = s * 0.55
				_add_box_mesh(Vector3(a - 0.35, 0, inner), Vector3(a + 0.35, WALL_H - 0.5, inner - t), buttress)
				_add_box_mesh(Vector3(a - 0.36, 0, inner), Vector3(a + 0.36, 0.7, inner - t * 1.02), haz, false)
				_add_box_mesh(Vector3(inner, 0, a - 0.35), Vector3(inner - t, WALL_H - 0.5, a + 0.35), buttress)
				_add_box_mesh(Vector3(inner, 0, a - 0.36), Vector3(inner - t * 1.02, 0.7, a + 0.36), haz, false)
			a += 9.0

	var gdefs := [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
	for g: Vector2 in gdefs:
		var along_x: bool = (g.x == 0.0)
		var s: float = g.x if g.x != 0 else g.y
		var P := func(u: float, v: float) -> Vector2:
			return Vector2(u, v) if along_x else Vector2(v, u)
		var mk := func(u0: float, v0: float, u1: float, v1: float, y0: float, y1: float, mat: Material, col: bool) -> void:
			var p0: Vector2 = P.call(u0, v0)
			var p1: Vector2 = P.call(u1, v1)
			_add_box_mesh(Vector3(p0.x, y0, p0.y), Vector3(p1.x, y1, p1.y), mat, col)

		var d0 := s * ARENA
		var d1 := s * (ARENA + 1)
		var d2 := s * (ARENA + 8)
		var d3 := s * (ARENA + 9)
		mk.call(-G2, d0, G2, d1, 5.0, WALL_H, concrete, true)
		mk.call(-G2 - 1, d1, -G2, d2, 0.0, WALL_H, concrete, true)
		mk.call(G2, d1, G2 + 1, d2, 0.0, WALL_H, concrete, true)
		mk.call(-G2 - 1, d2, G2 + 1, d3, 0.0, WALL_H, concrete, true)
		mk.call(-G2 - 1, d1, G2 + 1, d3, WALL_H, WALL_H + 0.5, dark, true)

		# Hazard gate frame
		mk.call(-G2 - 0.45, d0 - s * 0.25, -G2, d0 + s * 0.05, 0.0, 5.0, haz, false)
		mk.call(G2, d0 - s * 0.25, G2 + 0.45, d0 + s * 0.05, 0.0, 5.0, haz, false)
		mk.call(-G2 - 0.45, d0 - s * 0.25, G2 + 0.45, d0 + s * 0.05, 5.0, 5.45, haz, false)
		# Red indicator light
		mk.call(-0.5, d0 - s * 0.35 - 0.2, 0.5, d0 - s * 0.35 + 0.2, 5.55, 5.9, red_glow, false)
		# Back door
		mk.call(-G2, d2 - s * 0.02, G2, d2, 0.0, WALL_H, _mat(Color("#120d0e"), 0.2, 0.9), false)

		var sp: Vector2 = P.call(0.0, s * (ARENA + 4.5))
		var ip: Vector2 = P.call(0.0, s * (ARENA - 2.5))
		gates.append({
			"spawn": Vector3(sp.x, 0.0, sp.y),
			"inside": Vector3(ip.x, 0.0, ip.y),
		})

func _build_furnace_and_pipes() -> void:
	var rust := _mat(Color("#4a3a33"), 0.55, 0.65)
	var steel := _mat(Color("#3a3c40"), 0.7, 0.45)
	var haz := _hazard_mat()
	var glow := _mat(Color("#ff7a1a"), 0.0, 0.2, Color("#ff6a10"), 3.8)
	var dark := _mat(Color("#1b1715"), 0.5, 0.7)

	_add_box_mesh(Vector3(-4.5, 0, -4.5), Vector3(4.5, 6, 4.5), rust)
	_add_box_mesh(Vector3(-4.52, 0, -4.52), Vector3(4.52, 0.55, 4.52), haz, false)
	_add_box_mesh(Vector3(-3.4, 6, -3.4), Vector3(3.4, 9, 3.4), steel)
	_add_cyl_mesh(Vector3(0, 16.5, 0), 2.3, 1.9, 15.0, _mat(Color("#3e3633"), 0.5, 0.65))
	_add_cyl_mesh(Vector3(0, 23.9, 0), 2.05, 2.05, 0.6, _mat(Color("#25221f"), 0.6, 0.6))

	for s in [-1.0, 1.0]:
		_add_box_mesh(Vector3(-2, 0.35, s * 4.5 - 0.12), Vector3(2, 2.7, s * 4.5 + 0.12), dark, false)
		_add_box_mesh(Vector3(-1.6, 0.6, s * 4.62), Vector3(1.6, 2.4, s * 4.66), glow, false)
		_add_box_mesh(Vector3(-1.2, 0, s * 4.6), Vector3(1.2, 0.25, s * 7.2), _mat(Color("#2a2420"), 0.5, 0.7))
		_add_box_mesh(Vector3(-0.9, 0.25, s * 4.7), Vector3(0.9, 0.28, s * 7.0), glow, false)

		var fl := OmniLight3D.new()
		fl.light_color = Color(1.0, 0.48, 0.14)
		fl.light_energy = 4.2
		fl.omni_range = 14.0
		fl.position = Vector3(0, 1.9, s * 6.0)
		add_child(fl)
		dynamic_lights.append(fl)

	# Overhead pipes
	var pipe_mat := _mat(Color("#6b5a48"), 0.6, 0.5)
	_add_cyl_mesh(Vector3((4.5 + ARENA) * 0.5, 8.3, 1.2), 0.45, 0.45, ARENA - 4.5, pipe_mat, "x")
	_add_cyl_mesh(Vector3(-1.2, 7.7, -(4.5 + ARENA) * 0.5), 0.4, 0.4, ARENA - 4.5, pipe_mat, "z")
	for x in [14.0, 26.0]:
		_add_box_mesh(Vector3(x - 0.2, 0, 1), Vector3(x + 0.2, 8.0, 1.4), steel)
	for z in [-14.0, -26.0]:
		_add_box_mesh(Vector3(-1.4, 0, z - 0.2), Vector3(-1.0, 7.3, z + 0.2), steel)

func _build_gantry_and_lamps() -> void:
	var yel := _mat(Color("#c98a1a"), 0.5, 0.5)
	var steel := _mat(Color("#3a3c40"), 0.7, 0.45)
	for x in [-22.0, 22.0]:
		for z in [-27.0, 27.0]:
			_add_box_mesh(Vector3(x - 0.5, 0, z - 0.5), Vector3(x + 0.5, 11.0, z + 0.5), yel)
			_add_box_mesh(Vector3(x - 0.7, 0, z - 0.7), Vector3(x + 0.7, 0.4, z + 0.7), steel)
		_add_box_mesh(Vector3(x - 0.45, 10.4, -27.5), Vector3(x + 0.45, 11.3, 27.5), yel, false)
	_add_box_mesh(Vector3(-22.5, 11.3, 6.4), Vector3(22.5, 12.1, 7.6), yel, false)
	_add_box_mesh(Vector3(-1.2, 10.4, 6.2), Vector3(1.2, 11.3, 7.8), steel, false)

	var lamp_pos := [
		Vector2(-12, -31), Vector2(12, -31), Vector2(-12, 31), Vector2(12, 31),
		Vector2(-31, -12), Vector2(-31, 12), Vector2(31, -12), Vector2(31, 12)
	]
	var lamp_glow := _mat(Color("#ffc070"), 0.0, 0.2, Color("#ffc070"), 2.5)
	for lp in lamp_pos:
		var x: float = lp.x
		var z: float = lp.y
		var dx: float = -signf(x) if absf(x) > 20.0 else 0.0
		var dz: float = -signf(z) if absf(z) > 20.0 else 0.0
		_add_box_mesh(Vector3(x - 0.16, 0, z - 0.16), Vector3(x + 0.16, 7.1, z + 0.16), steel)
		var hx: float = x + dx * 1.3
		var hz: float = z + dz * 1.3
		_add_box_mesh(Vector3(minf(x, hx) - 0.07, 6.9, minf(z, hz) - 0.07), Vector3(maxf(x, hx) + 0.07, 7.05, maxf(z, hz) + 0.07), steel, false)
		_add_box_mesh(Vector3(hx - 0.3, 6.72, hz - 0.2), Vector3(hx + 0.3, 6.76, hz + 0.2), lamp_glow, false)

		var ol := OmniLight3D.new()
		ol.light_color = Color(1.0, 0.76, 0.46)
		ol.light_energy = 2.6
		ol.omni_range = 18.0
		ol.position = Vector3(hx, 6.4, hz)
		add_child(ol)
		dynamic_lights.append(ol)

func _place_prop_glb(glb_path: String, mn: Vector3, mx: Vector3, tint: Color = Color(-1, 0, 0), rot_y: float = 0.0) -> void:
	var size := mx - mn
	var center := (mn + mx) * 0.5
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = Vector3(center.x, mn.y, center.z)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = Vector3(0, size.y * 0.5, 0)
	sb.add_child(cs)

	var model := ModelUtils.fit_glb(glb_path, size, false)
	model.rotation_degrees.y = rot_y
	if tint.r >= 0.0:
		ModelUtils.tint_meshes(model, tint, 0.45, 0.55)
	sb.add_child(model)
	add_child(sb)

func _build_containers() -> void:
	var defs := [
		[10, -15.2, 16, -12.8, 0.0, "#2e6f73", 0.0],
		[10, -15.2, 16, -12.8, 2.6, "#b07a22", 0.0],
		[16.8, -22, 19.2, -16, 0.0, "#8a3a22", 90.0],
		[-16, 12.8, -10, 15.2, 0.0, "#2a3f66", 0.0],
		[-19.2, 16, -16.8, 22, 0.0, "#3f6a3a", 90.0],
		[-18.4, -24, -16, -18, 0.0, "#9a2e24", 90.0],
		[-18.4, -24, -16, -18, 2.6, "#2e6f73", 90.0],
		[-16, -24, -13.6, -18, 0.0, "#8f969c", 90.0],
		[12, 18, 18, 20.4, 0.0, "#c0621e", 0.0],
		[13, 22.4, 19, 24.8, 0.0, "#2d5a8a", 0.0],
		[13, 22.4, 19, 24.8, 2.6, "#8a3a22", 0.0],
	]
	for d in defs:
		var x0: float = d[0]
		var z0: float = d[1]
		var x1: float = d[2]
		var z1: float = d[3]
		var y0: float = d[4]
		var hex: String = d[5]
		var ry: float = d[6]
		_place_prop_glb("res://assets/models/shipping-container.glb", Vector3(x0, y0, z0), Vector3(x1, y0 + 2.6, z1), Color(hex), ry)

func _build_crates() -> void:
	var crates := [
		[14.4, -19.0, 0.9, 0.9, 0.9], [15.3, -19.3, 1.5, 1.5, 1.8],
		[-8.5, 13.3, 0.9, 0.9, 0.9], [-10.0, 13.0, 1.5, 1.5, 1.8],
		[-12.1, -22.2, 0.9, 0.9, 0.9], [-13.6, -22.5, 1.5, 1.5, 1.8],
		[6.0, -9.0, 0.9, 0.9, 0.9], [6.9, -9.0, 0.9, 0.9, 0.9], [6.45, -9.9, 0.9, 0.9, 1.8],
		[-7.4, 8.2, 0.9, 0.9, 0.9], [-7.4, 9.1, 0.9, 0.9, 1.8], [-8.3, 8.6, 0.9, 0.9, 0.9],
		[24.0, 3.0, 0.9, 0.9, 0.9], [24.0, 3.9, 0.9, 0.9, 0.9], [24.9, 3.45, 0.9, 0.9, 1.8],
		[-25.5, -5.5, 0.9, 0.9, 0.9], [-25.5, -4.6, 0.9, 0.9, 1.8],
		[8.0, 27.0, 0.9, 0.9, 0.9], [8.9, 27.0, 0.9, 0.9, 0.9],
		[-9.5, -28.0, 0.9, 0.9, 0.9], [-9.5, -28.9, 0.9, 0.9, 0.9], [-10.4, -28.45, 0.9, 0.9, 1.8],
		[28.0, -24.0, 0.9, 0.9, 0.9], [28.9, -24.0, 0.9, 0.9, 1.8],
		[-29.0, 25.0, 0.9, 0.9, 0.9], [-29.0, 25.9, 0.9, 0.9, 0.9],
		[30.0, 14.5, 0.9, 0.9, 0.9], [-31.0, -15.0, 0.9, 0.9, 0.9],
	]
	for c in crates:
		var x: float = c[0]
		var z: float = c[1]
		var w: float = c[2]
		var d: float = c[3]
		var h: float = c[4]
		var path := "res://assets/models/supply-crate.glb" if w > 1.0 else "res://assets/models/wooden-crate.glb"
		_place_prop_glb(path, Vector3(x, 0, z), Vector3(x + w, h, z + d))

func _build_barriers() -> void:
	var jers := [
		[-2, 16.6, 2, 17.4, 0.0], [-2, -17.4, 2, -16.6, 0.0],
		[16.6, -2, 17.4, 2, 90.0], [-17.4, -2, -16.6, 2, 90.0],
		[25, -9.4, 29, -8.6, 0.0], [-29, 8.6, -25, 9.4, 0.0],
		[-26, 20, -22, 20.8, 0.0], [22, -20.8, 26, -20, 0.0],
		[4, 30, 8, 30.8, 0.0], [-8, -30.8, -4, -30, 0.0]
	]
	for j in jers:
		_place_prop_glb("res://assets/models/concrete-barrier.glb", Vector3(j[0], 0, j[1]), Vector3(j[2], 0.85, j[3]), Color(-1, 0, 0), j[4])

func _build_skyline() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var b_mat := _mat(Color("#20161a"), 0.1, 0.95)
	var stack_mat := _mat(Color("#1a1316"), 0.2, 0.9)
	var beacon_mat := _mat(Color("#ff2010"), 0.0, 0.2, Color("#ff2010"), 3.0)
	for i in 55:
		var a := float(i) / 55.0 * TAU + rng.randf() * 0.05
		var d := 72.0 + rng.randf() * 65.0
		var w := 6.0 + rng.randf() * 14.0
		var h := 10.0 + rng.randf() * 24.0
		var x := cos(a) * d
		var z := sin(a) * d
		_add_box_mesh(Vector3(x - w * 0.5, 0, z - w * 0.5), Vector3(x + w * 0.5, h, z + w * 0.5), b_mat, false)
		if rng.randf() < 0.32:
			var ch := h + 10.0 + rng.randf() * 20.0
			_add_cyl_mesh(Vector3(x, (h + ch) * 0.5, z), 1.2, 0.9, ch - h, stack_mat)
			_add_box_mesh(Vector3(x - 0.5, ch, z - 0.5), Vector3(x + 0.5, ch + 0.4, z + 0.5), beacon_mat, false)

func spawn_barrels() -> void:
	for c in barrels_node.get_children():
		c.queue_free()
	var barrel_mat := _mat(Color("#b8241c"), 0.55, 0.42)
	var band_mat := _mat(Color("#e8b01a"), 0.3, 0.5)
	for bp in BARREL_POSITIONS:
		var b := Barrel.new()
		b.position = Vector3(bp.x, 0.0, bp.y)
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.4
		cy.height = 0.95
		cs.shape = cy
		cs.position = Vector3(0, 0.475, 0)
		b.add_child(cs)

		var model := ModelUtils.fit_glb("res://assets/models/oil-drum.glb", Vector3(0.8, 0.95, 0.8), false)
		ModelUtils.tint_meshes(model, Color("#b8241c"), 0.55, 0.42)
		b.add_child(model)

		# Yellow warning band around barrel
		var band := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.415
		bm.bottom_radius = 0.415
		bm.height = 0.16
		band.mesh = bm
		band.material_override = band_mat
		band.position = Vector3(0, 0.48, 0)
		b.add_child(band)

		b.exploded.connect(func(p: Vector3, r: float, de: float, dp: float, src: String) -> void:
			barrel_exploded.emit(p, r, de, dp, src)
		)
		barrels_node.add_child(b)
