extends Node

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_idx := 0
const POOL_SIZE := 24

const SOUND_NAMES := [
	"shot", "dry", "beltout", "beltin", "rack",
	"hit", "weak", "kill", "boom", "boom_big", "boom_small",
	"throw", "clink", "jump", "land", "step",
	"hurt", "pickup", "over", "siren", "clear",
	"zap", "charge", "mortar", "stomp"
]

func _ready() -> void:
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for s in SOUND_NAMES:
		var path := "res://assets/audio/%s.wav" % s
		if ResourceLoader.exists(path):
			_streams[s] = load(path)

func play(sound_name: String, dist: float = 0.0, pitch_jitter: float = 0.06) -> void:
	if GameState.save.settings.muted:
		return
	var stream: AudioStream = _streams.get(sound_name, null)
	if stream == null:
		return
	var vol_lin: float = clampf(GameState.save.settings.volume, 0.0, 1.0)
	if vol_lin <= 0.001:
		return
	var atten := 1.0
	if dist > 2.0:
		atten = clampf(1.0 / (1.0 + (dist - 2.0) * 0.045), 0.08, 1.0)
	var final_lin := vol_lin * atten
	var p := _players[_next_idx]
	_next_idx = (_next_idx + 1) % POOL_SIZE
	p.stream = stream
	p.volume_db = linear_to_db(final_lin)
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()
