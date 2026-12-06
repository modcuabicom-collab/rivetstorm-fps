extends Node

signal connected_to_server
signal disconnected_from_server
signal connection_error(msg: String)
signal rooms_updated(rooms: Array)
signal room_joined(room_id: String, room_name: String, team: int, my_id: String, scores: Dictionary, others: Array)
signal player_joined(info: Dictionary)
signal player_left(id: String)
signal player_state(data: Dictionary)
signal remote_shoot(data: Dictionary)
signal damage_received(from_id: String, dmg: float, src_pos: Vector3)
signal score_updated(red: int, blue: int, killer: String, victim: String, killer_nick: String, victim_nick: String)
signal team_changed(id: String, team: int)

var ws := WebSocketPeer.new()
var connected := false
var connecting := false
var my_id := ""
var my_team := 0
var current_room := ""
const DEFAULT_SERVER_URL := "wss://rivetstorm-fps.onrender.com"
var server_url := DEFAULT_SERVER_URL
var my_nick := "Soldier"

var _state_timer := 0.0

func connect_server(url: String = DEFAULT_SERVER_URL, nick: String = "") -> void:
	ws = WebSocketPeer.new()
	var clean_url := url.strip_edges().trim_suffix("/")
	if clean_url.begins_with("https://"):
		clean_url = "wss://" + clean_url.substr(8)
	elif clean_url.begins_with("http://"):
		clean_url = "ws://" + clean_url.substr(7)
	elif not clean_url.begins_with("ws://") and not clean_url.begins_with("wss://"):
		clean_url = "wss://" + clean_url
	server_url = clean_url
	if not nick.strip_edges().is_empty():
		my_nick = nick.strip_edges()
	var err := ws.connect_to_url(server_url)
	if err != OK:
		connecting = false
		connected = false
		connection_error.emit("Could not connect to " + server_url)
		return
	connecting = true
	connected = false

func disconnect_server() -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.close()
	connected = false
	connecting = false
	current_room = ""

func _process(delta: float) -> void:
	if not connecting and not connected:
		return
	ws.poll()
	var state := ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		if connecting:
			connecting = false
			connected = true
			connected_to_server.emit()
		while ws.get_available_packet_count() > 0:
			var raw := ws.get_packet().get_string_from_utf8()
			var parsed = JSON.parse_string(raw)
			if typeof(parsed) == TYPE_DICTIONARY:
				_handle_msg(parsed)
	elif state == WebSocketPeer.STATE_CLOSED:
		if connected or connecting:
			connected = false
			connecting = false
			current_room = ""
			disconnected_from_server.emit()

func _send(obj: Dictionary) -> void:
	if ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(obj))

func request_rooms() -> void:
	_send({"t": "list"})

func create_room(room_name: String) -> void:
	_send({"t": "create", "name": room_name, "nick": my_nick})

func join_room(room_id: String) -> void:
	_send({"t": "join", "room": room_id, "nick": my_nick})

func quick_join() -> void:
	_send({"t": "quickjoin", "nick": my_nick})

func leave_room() -> void:
	current_room = ""
	_send({"t": "leave"})

func send_state(delta: float, pos: Vector3, yaw: float, hp: float) -> void:
	if not connected or current_room.is_empty():
		return
	_state_timer += delta
	if _state_timer < 0.05: # 20 Hz
		return
	_state_timer = 0.0
	_send({"t": "state", "x": pos.x, "y": pos.y, "z": pos.z, "yaw": yaw, "hp": hp})

func send_shoot(from_pos: Vector3, to_pos: Vector3) -> void:
	if not connected or current_room.is_empty():
		return
	_send({
		"t": "shoot",
		"fx": from_pos.x, "fy": from_pos.y, "fz": from_pos.z,
		"tx": to_pos.x, "ty": to_pos.y, "tz": to_pos.z,
	})

func send_hit(target_id: String, dmg: float) -> void:
	if not connected or current_room.is_empty():
		return
	_send({"t": "hit", "target": target_id, "dmg": dmg})

func send_kill(killer_id: String) -> void:
	if not connected or current_room.is_empty():
		return
	_send({"t": "kill", "killer": killer_id})

func switch_team(target_team: int = -1) -> void:
	if not connected or current_room.is_empty():
		return
	var obj := {"t": "team"}
	if target_team == 0 or target_team == 1:
		obj["team"] = target_team
	_send(obj)

func _handle_msg(m: Dictionary) -> void:
	var t: String = str(m.get("t", ""))
	match t:
		"welcome":
			my_id = str(m.get("id", ""))
			rooms_updated.emit(m.get("rooms", []))
		"rooms":
			rooms_updated.emit(m.get("list", []))
		"joined":
			current_room = str(m.get("room", ""))
			my_team = int(m.get("team", 0))
			my_id = str(m.get("myId", my_id))
			room_joined.emit(
				current_room,
				str(m.get("roomName", "")),
				my_team,
				my_id,
				m.get("scores", {"red": 0, "blue": 0}),
				m.get("others", [])
			)
		"join":
			player_joined.emit(m)
		"left":
			player_left.emit(str(m.get("id", "")))
		"state":
			player_state.emit(m)
		"shoot":
			remote_shoot.emit(m)
		"dmg":
			damage_received.emit(
				str(m.get("from", "")),
				float(m.get("dmg", 17.0)),
				Vector3(float(m.get("x", 0.0)), 0.0, float(m.get("z", 0.0)))
			)
		"score":
			var red := int(m.get("red", 0))
			var blue := int(m.get("blue", 0))
			score_updated.emit(
				red,
				blue,
				str(m.get("killer", "")),
				str(m.get("victim", "")),
				str(m.get("killerNick", "")),
				str(m.get("victimNick", ""))
			)
		"team":
			team_changed.emit(str(m.get("id", "")), int(m.get("team", 0)))
		"err":
			connection_error.emit(str(m.get("msg", "Server error")))
