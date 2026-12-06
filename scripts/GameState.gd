extends Node

const SAVE_PATH := "user://rivetstorm_save.json"

const UPGRADES := [
	{"id": "dmg", "name": "Hardened rounds", "desc": "Every bullet hits harder.", "max": 5},
	{"id": "rof", "name": "Rotary bolt", "desc": "A faster cycling action fires more rounds a second.", "max": 4},
	{"id": "belt", "name": "Long belt", "desc": "A bigger ammo box means fewer reloads.", "max": 4},
	{"id": "reload", "name": "Quick feed", "desc": "Swap belts faster.", "max": 4},
	{"id": "armor", "name": "Armour plates", "desc": "More armour. Armour soaks up 60% of damage.", "max": 4},
	{"id": "stab", "name": "Muzzle brake", "desc": "Less recoil and a tighter spread.", "max": 4},
	{"id": "nade", "name": "Grenade pouch", "desc": "Carry one more grenade.", "max": 3},
]

const COST_TABLE := [90, 160, 260, 400, 580]

var save := {
	"v": 1,
	"best": {"wave": 0, "score": 0},
	"stats": {"runs": 0, "kills": 0, "shots": 0, "hits": 0, "heads": 0, "time": 0.0, "brutes": 0},
	"settings": {"quality": 2, "volume": 0.7, "muted": false, "sens": 1.0, "invert": false, "fov": 78.0},
	"servers": ["wss://rivetstorm-fps.onrender.com", "ws://localhost:8080"]
}

var run := {}
var screen := "menu" # menu, play, pause
var paused := false

signal settings_changed
signal run_updated

func _ready() -> void:
	load_save()
	new_run()
	run.state = "menu"

func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY and parsed.get("v", 0) == 1:
		for k in ["best", "stats", "settings"]:
			if parsed.has(k) and typeof(parsed[k]) == TYPE_DICTIONARY:
				for sub_k in parsed[k]:
					save[k][sub_k] = parsed[k][sub_k]
		if parsed.has("servers") and typeof(parsed["servers"]) == TYPE_ARRAY:
			save["servers"] = parsed["servers"]

func add_server_url(url: String) -> void:
	var list: Array = save.get("servers", ["ws://localhost:8080"])
	if not list.has(url):
		list.append(url)
		save["servers"] = list
		store_save()

func store_save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save))

func reset_records() -> void:
	save.best = {"wave": 0, "score": 0}
	save.stats = {"runs": 0, "kills": 0, "shots": 0, "hits": 0, "heads": 0, "time": 0.0, "brutes": 0}
	store_save()

func up_cost(id: String, lvl: int) -> int:
	var idx := clampi(lvl, 0, COST_TABLE.size() - 1)
	var base := float(COST_TABLE[idx])
	if id == "nade":
		base *= 1.2
	return roundi(base)

func up_info(id: String, lvl: int) -> String:
	match id:
		"dmg": return "Damage +%d%%" % (lvl * 12)
		"rof": return "%d rounds/min" % roundi(750.0 * (1.0 + lvl * 0.09))
		"belt": return "%d round belt" % (100 + lvl * 25)
		"reload": return "Reload %.1f s" % (3.0 * (1.0 - lvl * 0.13))
		"armor": return "Armour %d" % (50 + lvl * 25)
		"stab": return "Recoil -%d%%" % (lvl * 15)
		"nade": return "%d grenades" % (2 + lvl)
	return ""

func wave_scale(w: int) -> Dictionary:
	return {
		"hp": 1.0 + 0.075 * (w - 1),
		"dmg": 1.0 + 0.035 * (w - 1),
		"spd": 1.0 + minf(0.22, 0.013 * (w - 1)),
		"cd": maxf(0.62, 1.0 - 0.026 * (w - 1)),
	}

func new_run() -> void:
	run = {
		"state": "intro",
		"wave": 0,
		"score": 0,
		"scrap": 0,
		"kills": 0,
		"shots": 0,
		"hits": 0,
		"heads": 0,
		"brutes": 0,
		"combo": 0,
		"combo_t": 0.0,
		"time": 0.0,
		"up": {"dmg": 0, "rof": 0, "belt": 0, "reload": 0, "armor": 0, "stab": 0, "nade": 0},
		"sc": wave_scale(1),
		"recorded": false,
		"new_best": false,
	}

func gun_stats() -> Dictionary:
	var u: Dictionary = run.get("up", {"dmg": 0, "rof": 0, "belt": 0, "reload": 0, "armor": 0, "stab": 0, "nade": 0})
	return {
		"dmg": 17.0 * (1.0 + u.dmg * 0.12),
		"rate": 12.5 * (1.0 + u.rof * 0.09),
		"mag": 100 + u.belt * 25,
		"reload": 3.0 * (1.0 - u.reload * 0.13),
		"stab": 1.0 - u.stab * 0.15,
		"nades": 2 + u.nade,
		"armor": 50 + u.armor * 25,
	}

func record_run() -> void:
	if run.get("recorded", false):
		return
	run.recorded = true
	save.stats.kills += run.kills
	save.stats.shots += run.shots
	save.stats.hits += run.hits
	save.stats.heads += run.heads
	save.stats.brutes += run.brutes
	save.stats.time += run.time
	run.new_best = run.wave > save.best.wave or run.score > save.best.score
	save.best.wave = maxi(save.best.wave, run.wave)
	save.best.score = maxi(save.best.score, run.score)
	store_save()
