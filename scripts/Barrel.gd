class_name Barrel
extends StaticBody3D

signal exploded(pos: Vector3, radius: float, dmg_enemy: float, dmg_player: float, source: String)

var hp: float = 24.0
var alive: bool = true

func _ready() -> void:
	collision_layer = 1 | 16 # Layer 1 (World) + Layer 5 (Barrel)
	collision_mask = 0

func take_damage(amount: float) -> void:
	if not alive:
		return
	hp -= amount
	if hp <= 0.0:
		alive = false
		# Defer slightly for chain reaction feel
		var timer := get_tree().create_timer(0.05)
		timer.timeout.connect(_do_explode)

func _do_explode() -> void:
	var pos := global_position + Vector3(0, 0.6, 0)
	exploded.emit(pos, 5.4, 170.0, 40.0, "barrel")
	queue_free()
