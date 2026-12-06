class_name ModelUtils
extends RefCounted

static var _cache: Dictionary = {}

static func load_glb(path: String) -> Node3D:
	if not _cache.has(path):
		if ResourceLoader.exists(path):
			_cache[path] = load(path)
		else:
			return null
	var scene: PackedScene = _cache[path]
	if scene == null:
		return null
	return scene.instantiate() as Node3D

static func compute_aabb(root: Node) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and n.mesh != null:
			var aabb: AABB = n.mesh.get_aabb()
			var xf: Transform3D = _relative_xform(root, n)
			var corners := [
				Vector3(aabb.position.x, aabb.position.y, aabb.position.z),
				Vector3(aabb.end.x, aabb.position.y, aabb.position.z),
				Vector3(aabb.position.x, aabb.end.y, aabb.position.z),
				Vector3(aabb.end.x, aabb.end.y, aabb.position.z),
				Vector3(aabb.position.x, aabb.position.y, aabb.end.z),
				Vector3(aabb.end.x, aabb.position.y, aabb.end.z),
				Vector3(aabb.position.x, aabb.end.y, aabb.end.z),
				Vector3(aabb.end.x, aabb.end.y, aabb.end.z),
			]
			for pt in corners:
				var wp: Vector3 = xf * pt
				if first:
					result = AABB(wp, Vector3.ZERO)
					first = false
				else:
					result = result.expand(wp)
	return result

static func _relative_xform(ancestor: Node, node: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

## Instantiates a GLB, scales it uniformly or non-uniformly to fit target_size (if > 0 on an axis),
## and shifts its bottom-center to (0, 0, 0).
static func fit_glb(path: String, target_size: Vector3, uniform_by_height: bool = false) -> Node3D:
	var wrapper := Node3D.new()
	var inst := load_glb(path)
	if inst == null:
		return wrapper
	wrapper.add_child(inst)
	var aabb := compute_aabb(inst)
	if aabb.size.length_squared() < 0.0001:
		return wrapper
	var sx := target_size.x / maxf(aabb.size.x, 0.001)
	var sy := target_size.y / maxf(aabb.size.y, 0.001)
	var sz := target_size.z / maxf(aabb.size.z, 0.001)
	var sc := Vector3(sx, sy, sz)
	if uniform_by_height:
		sc = Vector3(sy, sy, sy)
	inst.scale = sc
	var center_x := (aabb.position.x + aabb.end.x) * 0.5 * sc.x
	var center_z := (aabb.position.z + aabb.end.z) * 0.5 * sc.z
	var min_y := aabb.position.y * sc.y
	inst.position = Vector3(-center_x, -min_y, -center_z)
	return wrapper

static func tint_meshes(root: Node, color: Color, metallic: float = -1.0, roughness: float = -1.0, emission: Color = Color(0, 0, 0, 0), emission_energy: float = 0.0) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			if metallic >= 0.0:
				mat.metallic = metallic
			if roughness >= 0.0:
				mat.roughness = roughness
			if emission_energy > 0.0:
				mat.emission_enabled = true
				mat.emission = emission
				mat.emission_energy_multiplier = emission_energy
			mi.material_override = mat
