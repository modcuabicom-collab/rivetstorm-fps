class_name HUD
extends CanvasLayer

signal deploy_pressed
signal next_wave_pressed
signal resume_pressed
signal restart_pressed
signal quit_menu_pressed
signal settings_updated

# References
var root_ctrl: Control
var hud_panel: Control
var menu_panel: Control
var armory_panel: Control
var pause_panel: Control
var gameover_panel: Control
var modal_panel: Control

# HUD labels/bars
var wave_lbl: Label
var left_lbl: Label
var score_lbl: Label
var scrap_lbl: Label
var hp_bar: ProgressBar
var hp_lbl: Label
var ar_bar: ProgressBar
var ar_lbl: Label
var ammo_lbl: Label
var ammo_bar: ProgressBar
var reload_lbl: Label
var nade_lbl: Label
var banner_box: PanelContainer
var banner_title: Label
var banner_sub: Label
var kill_feed_box: VBoxContainer
var menu_best_lbl: Label

# Custom draw overlay (crosshair, radar, damage arcs, hurt flash)
var draw_layer: Control
var radar_ctrl: Control

var _hit_mark := 0.0
var _hit_weak := false
var _banner_t := 0.0

var player_ref: Player
var enemies_ref: Array = []
var remote_players_ref: Dictionary = {}
var online_scores := {"red": 0, "blue": 0}
var remaining_count := 0
var _lobby_rooms_box: VBoxContainer
var _lobby_status_lbl: Label

func _ready() -> void:
	layer = 10
	root_ctrl = Control.new()
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_ctrl)

	_build_hud()
	_build_main_menu()
	_build_armory()
	_build_pause()
	_build_gameover()
	_build_info_modal()

	NetManager.rooms_updated.connect(_on_rooms_updated)
	NetManager.connected_to_server.connect(func():
		if is_instance_valid(_lobby_status_lbl):
			_lobby_status_lbl.text = "Connected! Select a 4v4 room or create one."
	)
	NetManager.connection_error.connect(func(msg: String):
		if is_instance_valid(_lobby_status_lbl):
			_lobby_status_lbl.text = "Error: " + msg
	)
	NetManager.disconnected_from_server.connect(func():
		if is_instance_valid(_lobby_status_lbl):
			_lobby_status_lbl.text = "Disconnected."
	)
	show_menu()

func _style_panel(bg: Color, border: Color = Color(1, 0.55, 0.18, 0.5)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb

func _mk_btn(text: String, accent: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(180, 40)
	b.add_theme_font_size_override("font_size", 16)
	var normal := _style_panel(Color("#d96518") if accent else Color(0.14, 0.13, 0.15, 0.92), Color("#ff9838") if accent else Color(0.4, 0.36, 0.34, 0.8))
	var hover := _style_panel(Color("#f07824") if accent else Color(0.22, 0.2, 0.24, 0.96), Color("#ffc050"))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_color_override("font_color", Color.WHITE)
	return b

func _build_hud() -> void:
	hud_panel = Control.new()
	hud_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(hud_panel)

	draw_layer = Control.new()
	draw_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	draw_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw_layer.draw.connect(_on_draw_overlay)
	hud_panel.add_child(draw_layer)

	# Top-left: Wave & remaining
	var tl := VBoxContainer.new()
	tl.position = Vector2(22, 18)
	hud_panel.add_child(tl)
	wave_lbl = Label.new()
	wave_lbl.text = "WAVE 01"
	wave_lbl.add_theme_font_size_override("font_size", 24)
	wave_lbl.add_theme_color_override("font_color", Color("#ffb84d"))
	tl.add_child(wave_lbl)
	left_lbl = Label.new()
	left_lbl.text = "6 machines left"
	left_lbl.add_theme_font_size_override("font_size", 14)
	left_lbl.add_theme_color_override("font_color", Color(0.88, 0.86, 0.84))
	tl.add_child(left_lbl)

	# Top-center: Radar
	radar_ctrl = Control.new()
	radar_ctrl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	radar_ctrl.position = Vector2(-60, 14)
	radar_ctrl.custom_minimum_size = Vector2(120, 120)
	radar_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	radar_ctrl.draw.connect(_on_draw_radar)
	hud_panel.add_child(radar_ctrl)

	# Top-right: Score & Scrap
	var tr := VBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.position = Vector2(-220, 18)
	tr.custom_minimum_size = Vector2(198, 60)
	hud_panel.add_child(tr)
	score_lbl = Label.new()
	score_lbl.text = "0"
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_lbl.add_theme_font_size_override("font_size", 28)
	tr.add_child(score_lbl)
	scrap_lbl = Label.new()
	scrap_lbl.text = "SCRAP 0"
	scrap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scrap_lbl.add_theme_font_size_override("font_size", 15)
	scrap_lbl.add_theme_color_override("font_color", Color("#ff9f38"))
	tr.add_child(scrap_lbl)

	kill_feed_box = VBoxContainer.new()
	kill_feed_box.add_theme_constant_override("separation", 4)
	tr.add_child(kill_feed_box)

	# Bottom-left: Health & Armor
	var bl := VBoxContainer.new()
	bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl.position = Vector2(22, -96)
	bl.custom_minimum_size = Vector2(240, 76)
	hud_panel.add_child(bl)

	var hp_row := HBoxContainer.new()
	bl.add_child(hp_row)
	hp_lbl = Label.new()
	hp_lbl.text = "+ 100"
	hp_lbl.custom_minimum_size = Vector2(70, 0)
	hp_lbl.add_theme_font_size_override("font_size", 18)
	hp_lbl.add_theme_color_override("font_color", Color("#ff5b4d"))
	hp_row.add_child(hp_lbl)
	hp_bar = ProgressBar.new()
	hp_bar.max_value = 100
	hp_bar.value = 100
	hp_bar.show_percentage = false
	hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_bar.custom_minimum_size = Vector2(150, 16)
	hp_row.add_child(hp_bar)

	var ar_row := HBoxContainer.new()
	bl.add_child(ar_row)
	ar_lbl = Label.new()
	ar_lbl.text = "SHD 25"
	ar_lbl.custom_minimum_size = Vector2(70, 0)
	ar_lbl.add_theme_font_size_override("font_size", 15)
	ar_lbl.add_theme_color_override("font_color", Color("#55d6ff"))
	ar_row.add_child(ar_lbl)
	ar_bar = ProgressBar.new()
	ar_bar.max_value = 100
	ar_bar.value = 25
	ar_bar.show_percentage = false
	ar_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ar_bar.custom_minimum_size = Vector2(150, 12)
	ar_row.add_child(ar_bar)

	# Bottom-right: Weapon & Ammo
	var br := VBoxContainer.new()
	br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	br.position = Vector2(-260, -110)
	br.custom_minimum_size = Vector2(238, 90)
	hud_panel.add_child(br)

	var wname := Label.new()
	wname.text = "HAIL-9 LMG"
	wname.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wname.add_theme_font_size_override("font_size", 13)
	wname.add_theme_color_override("font_color", Color(0.8, 0.78, 0.75))
	br.add_child(wname)

	ammo_lbl = Label.new()
	ammo_lbl.text = "100 / 100"
	ammo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_lbl.add_theme_font_size_override("font_size", 28)
	ammo_lbl.add_theme_color_override("font_color", Color("#ffd15c"))
	br.add_child(ammo_lbl)

	ammo_bar = ProgressBar.new()
	ammo_bar.max_value = 100
	ammo_bar.value = 100
	ammo_bar.show_percentage = false
	ammo_bar.custom_minimum_size = Vector2(220, 8)
	br.add_child(ammo_bar)

	var n_row := HBoxContainer.new()
	n_row.alignment = BoxContainer.ALIGNMENT_END
	br.add_child(n_row)
	reload_lbl = Label.new()
	reload_lbl.text = ""
	reload_lbl.add_theme_color_override("font_color", Color("#ff8a3d"))
	n_row.add_child(reload_lbl)
	nade_lbl = Label.new()
	nade_lbl.text = "  GRENADES: 2"
	nade_lbl.add_theme_font_size_override("font_size", 14)
	nade_lbl.add_theme_color_override("font_color", Color("#7be07b"))
	n_row.add_child(nade_lbl)

	# Center Wave Banner
	banner_box = PanelContainer.new()
	banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner_box.position = Vector2(-210, 150)
	banner_box.custom_minimum_size = Vector2(420, 74)
	banner_box.add_theme_stylebox_override("panel", _style_panel(Color(0.08, 0.07, 0.09, 0.85)))
	banner_box.visible = false
	hud_panel.add_child(banner_box)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	banner_box.add_child(bv)
	banner_title = Label.new()
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_title.add_theme_font_size_override("font_size", 24)
	banner_title.add_theme_color_override("font_color", Color("#ffb84d"))
	bv.add_child(banner_title)
	banner_sub = Label.new()
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.add_theme_font_size_override("font_size", 14)
	bv.add_child(banner_sub)

func _build_main_menu() -> void:
	menu_panel = CenterContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.add_child(menu_panel)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.08, 0.07, 0.09, 0.88)))
	menu_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var loc := Label.new()
	loc.text = "FOUNDRY YARD 7 · DUSK"
	loc.add_theme_font_size_override("font_size", 12)
	loc.add_theme_color_override("font_color", Color("#ff9f38"))
	vb.add_child(loc)

	var title := Label.new()
	title.text = "RIVET STORM"
	title.add_theme_font_size_override("font_size", 42)
	vb.add_child(title)

	var tag := Label.new()
	tag.text = "Hold the foundry. Melt the machines.\nGrab the HAIL-9 machine gun and survive wave after wave."
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD
	tag.add_theme_color_override("font_color", Color(0.82, 0.8, 0.78))
	vb.add_child(tag)

	var deploy_btn := _mk_btn("Deploy (Solo Waves)  ↗", true)
	deploy_btn.pressed.connect(func(): deploy_pressed.emit())
	vb.add_child(deploy_btn)

	var online_btn := _mk_btn("Online 4v4 (5 Rooms / Create)  🌐", false)
	online_btn.pressed.connect(_open_online_lobby)
	vb.add_child(online_btn)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	var b_how := _mk_btn("How to play")
	b_how.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_how.pressed.connect(func(): _open_info("HOW TO PLAY", _how_to_play_text()))
	row.add_child(b_how)
	var b_rec := _mk_btn("Records")
	b_rec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_rec.pressed.connect(func(): _open_info("SERVICE RECORD", _records_text()))
	row.add_child(b_rec)
	var b_set := _mk_btn("Settings")
	b_set.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_set.pressed.connect(_open_settings)
	row.add_child(b_set)

	menu_best_lbl = Label.new()
	menu_best_lbl.add_theme_font_size_override("font_size", 13)
	menu_best_lbl.add_theme_color_override("font_color", Color(0.75, 0.72, 0.7))
	vb.add_child(menu_best_lbl)

	var credit_lbl := Label.new()
	credit_lbl.text = "3D models by vinish.dev (https://vinish.dev/free-3d-models/), CC BY 4.0"
	credit_lbl.add_theme_font_size_override("font_size", 11)
	credit_lbl.add_theme_color_override("font_color", Color(0.6, 0.58, 0.56))
	vb.add_child(credit_lbl)

func _build_armory() -> void:
	armory_panel = CenterContainer.new()
	armory_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	armory_panel.visible = false
	root_ctrl.add_child(armory_panel)

func open_armory() -> void:
	for c in armory_panel.get_children():
		c.queue_free()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(620, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.08, 0.07, 0.09, 0.94)))
	armory_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var hdr := Label.new()
	hdr.text = "ARMORY · WAVE %d CLEARED   |   SCRAP: %d" % [GameState.run.wave, GameState.run.scrap]
	hdr.add_theme_font_size_override("font_size", 20)
	hdr.add_theme_color_override("font_color", Color("#ffb84d"))
	vb.add_child(hdr)

	for u in GameState.UPGRADES:
		var id: String = u.id
		var lvl: int = GameState.run.up[id]
		var max_l: int = u.max
		var cost := GameState.up_cost(id, lvl) if lvl < max_l else 0

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vb.add_child(row)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_v)
		var nm := Label.new()
		nm.text = "%s (Lv %d/%d) — %s" % [u.name, lvl, max_l, GameState.up_info(id, lvl)]
		nm.add_theme_font_size_override("font_size", 15)
		info_v.add_child(nm)
		var ds := Label.new()
		ds.text = u.desc
		ds.add_theme_font_size_override("font_size", 12)
		ds.add_theme_color_override("font_color", Color(0.75, 0.73, 0.7))
		info_v.add_child(ds)

		var btn := _mk_btn("MAX" if lvl >= max_l else "%d SCRAP" % cost, lvl < max_l and GameState.run.scrap >= cost)
		btn.custom_minimum_size = Vector2(130, 38)
		btn.disabled = (lvl >= max_l or GameState.run.scrap < cost)
		btn.pressed.connect(func():
			if GameState.run.scrap >= cost and GameState.run.up[id] < max_l:
				GameState.run.scrap -= cost
				GameState.run.up[id] += 1
				AudioManager.play("pickup")
				open_armory()
		)
		row.add_child(btn)

	var next_btn := _mk_btn("Deploy Wave %d  ↗" % (GameState.run.wave + 1), true)
	next_btn.pressed.connect(func():
		armory_panel.visible = false
		next_wave_pressed.emit()
	)
	vb.add_child(next_btn)
	armory_panel.visible = true

func _build_pause() -> void:
	pause_panel = CenterContainer.new()
	pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_panel.visible = false
	root_ctrl.add_child(pause_panel)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(360, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.08, 0.07, 0.09, 0.94)))
	pause_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var t := Label.new()
	t.text = "PAUSED"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 26)
	vb.add_child(t)

	var b_res := _mk_btn("Resume", true)
	b_res.pressed.connect(func(): resume_pressed.emit())
	vb.add_child(b_res)

	var b_set := _mk_btn("Settings")
	b_set.pressed.connect(_open_settings)
	vb.add_child(b_set)

	var b_rst := _mk_btn("Restart")
	b_rst.pressed.connect(func(): restart_pressed.emit())
	vb.add_child(b_rst)

	var b_quit := _mk_btn("Quit to menu")
	b_quit.pressed.connect(func(): quit_menu_pressed.emit())
	vb.add_child(b_quit)

func _build_gameover() -> void:
	gameover_panel = CenterContainer.new()
	gameover_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	gameover_panel.visible = false
	root_ctrl.add_child(gameover_panel)

func show_gameover() -> void:
	for c in gameover_panel.get_children():
		c.queue_free()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(440, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.1, 0.06, 0.07, 0.95), Color("#ff4030")))
	gameover_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var t := Label.new()
	t.text = "THE YARD HAS FALLEN"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 26)
	t.add_theme_color_override("font_color", Color("#ff5b4d"))
	vb.add_child(t)

	var r := GameState.run
	var acc := roundi(float(r.hits) / maxf(1.0, float(r.shots)) * 100.0)
	var stats := Label.new()
	stats.text = "Overrun on Wave %d\n\nSCORE: %d\nMACHINES: %d\nWEAK SPOT KILLS: %d\nACCURACY: %d%%\n\nBEST WAVE: %d · BEST SCORE: %d" % [
		r.wave, r.score, r.kills, r.heads, acc, GameState.save.best.wave, GameState.save.best.score
	]
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(stats)

	var b_try := _mk_btn("Try again  ↗", true)
	b_try.pressed.connect(func():
		gameover_panel.visible = false
		restart_pressed.emit()
	)
	vb.add_child(b_try)

	var b_menu := _mk_btn("Main menu")
	b_menu.pressed.connect(func():
		gameover_panel.visible = false
		quit_menu_pressed.emit()
	)
	vb.add_child(b_menu)
	gameover_panel.visible = true

func _build_info_modal() -> void:
	modal_panel = CenterContainer.new()
	modal_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_panel.visible = false
	root_ctrl.add_child(modal_panel)

func toggle_inventory() -> bool:
	if modal_panel.visible:
		modal_panel.visible = false
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		return false
	open_inventory()
	return true

func open_inventory() -> void:
	for c in modal_panel.get_children():
		c.queue_free()
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(540, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.08, 0.07, 0.09, 0.95)))
	modal_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var st := GameState.gun_stats()
	var hdr := Label.new()
	hdr.text = "ENVANTER (B)   |   SCRAP: %d" % int(GameState.run.get("scrap", 0))
	hdr.add_theme_font_size_override("font_size", 20)
	hdr.add_theme_color_override("font_color", Color("#ffb84d"))
	vb.add_child(hdr)

	var p_info := Label.new()
	var hp_v := ceili(player_ref.hp) if is_instance_valid(player_ref) else 100
	var ar_v := ceili(player_ref.armor) if is_instance_valid(player_ref) else 25
	var am_v := player_ref.ammo if is_instance_valid(player_ref) else int(st.mag)
	var nd_v := player_ref.nades if is_instance_valid(player_ref) else int(st.nades)
	p_info.text = "Silah: HAIL-9 LMG (%d / %d)  |  Hasar: %.1f  |  Hız: %.1f/s\nCan: %d/100  |  Zırh: %d/%d  |  El Bombası: %d" % [
		am_v, int(st.mag), float(st.dmg), float(st.rate), hp_v, ar_v, int(st.armor), nd_v
	]
	p_info.add_theme_color_override("font_color", Color(0.88, 0.86, 0.82))
	vb.add_child(p_info)

	for u in GameState.UPGRADES:
		var id: String = u.id
		var lvl: int = GameState.run.up[id]
		var max_l: int = u.max
		var cost := GameState.up_cost(id, lvl) if lvl < max_l else 0

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		vb.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s (Lv %d/%d) — %s" % [u.name, lvl, max_l, GameState.up_info(id, lvl)]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		if NetManager.current_room.is_empty():
			var btn := _mk_btn("MAX" if lvl >= max_l else "%d SCRAP" % cost, lvl < max_l and int(GameState.run.scrap) >= cost)
			btn.custom_minimum_size = Vector2(120, 32)
			btn.disabled = (lvl >= max_l or int(GameState.run.scrap) < cost)
			btn.pressed.connect(func():
				if int(GameState.run.scrap) >= cost and GameState.run.up[id] < max_l:
					GameState.run.scrap -= cost
					GameState.run.up[id] += 1
					AudioManager.play("pickup")
					open_inventory()
			)
			row.add_child(btn)

	var close := _mk_btn("Kapat (B)", true)
	close.pressed.connect(func(): toggle_inventory())
	vb.add_child(close)
	modal_panel.visible = true

func _open_info(title_txt: String, body_txt: String) -> void:
	for c in modal_panel.get_children():
		c.queue_free()
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(480, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.08, 0.07, 0.09, 0.96)))
	modal_panel.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)
	var t := Label.new()
	t.text = title_txt
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color("#ffb84d"))
	vb.add_child(t)
	var b := Label.new()
	b.text = body_txt
	b.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(b)
	var close := _mk_btn("Close", true)
	close.pressed.connect(func(): modal_panel.visible = false)
	vb.add_child(close)
	modal_panel.visible = true

func _open_settings() -> void:
	for c in modal_panel.get_children():
		c.queue_free()
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.08, 0.07, 0.09, 0.96)))
	modal_panel.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var t := Label.new()
	t.text = "SETTINGS"
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", Color("#ffb84d"))
	vb.add_child(t)

	var s: Dictionary = GameState.save.settings
	# Sensitivity
	var sens_l := Label.new()
	sens_l.text = "Mouse Sensitivity: %.2f" % s.sens
	vb.add_child(sens_l)
	var sens_sl := HSlider.new()
	sens_sl.min_value = 0.3
	sens_sl.max_value = 2.5
	sens_sl.step = 0.05
	sens_sl.value = s.sens
	sens_sl.value_changed.connect(func(v: float):
		s.sens = v
		sens_l.text = "Mouse Sensitivity: %.2f" % v
		GameState.store_save()
	)
	vb.add_child(sens_sl)

	# FOV
	var fov_l := Label.new()
	fov_l.text = "Field of View: %d" % int(s.fov)
	vb.add_child(fov_l)
	var fov_sl := HSlider.new()
	fov_sl.min_value = 65
	fov_sl.max_value = 95
	fov_sl.step = 1
	fov_sl.value = s.fov
	fov_sl.value_changed.connect(func(v: float):
		s.fov = v
		fov_l.text = "Field of View: %d" % int(v)
		GameState.store_save()
	)
	vb.add_child(fov_sl)

	# Volume
	var vol_l := Label.new()
	vol_l.text = "Volume: %d%%" % int(s.volume * 100)
	vb.add_child(vol_l)
	var vol_sl := HSlider.new()
	vol_sl.min_value = 0.0
	vol_sl.max_value = 1.0
	vol_sl.step = 0.05
	vol_sl.value = s.volume
	vol_sl.value_changed.connect(func(v: float):
		s.volume = v
		vol_l.text = "Volume: %d%%" % int(v * 100)
		GameState.store_save()
	)
	vb.add_child(vol_sl)

	var inv_cb := CheckBox.new()
	inv_cb.text = "Invert Mouse Y"
	inv_cb.button_pressed = s.invert
	inv_cb.toggled.connect(func(p: bool):
		s.invert = p
		GameState.store_save()
	)
	vb.add_child(inv_cb)

	var close := _mk_btn("Done", true)
	close.pressed.connect(func():
		modal_panel.visible = false
		settings_updated.emit()
	)
	vb.add_child(close)
	modal_panel.visible = true

func _open_online_lobby() -> void:
	for c in modal_panel.get_children():
		c.queue_free()
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(580, 0)
	card.add_theme_stylebox_override("panel", _style_panel(Color(0.08, 0.07, 0.09, 0.96)))
	modal_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var t := Label.new()
	t.text = "ONLINE 4v4 LOBBY (RENDER / WEBSOCKET)"
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color("#ffb84d"))
	vb.add_child(t)

	var nick_row := HBoxContainer.new()
	nick_row.add_theme_constant_override("separation", 8)
	vb.add_child(nick_row)

	var nick_lbl := Label.new()
	nick_lbl.text = "Kullanıcı Adı:"
	nick_lbl.custom_minimum_size = Vector2(115, 0)
	nick_row.add_child(nick_lbl)

	var nick_in := LineEdit.new()
	nick_in.text = NetManager.my_nick
	nick_in.placeholder_text = "Kullanıcı adınızı yazın..."
	nick_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nick_in.custom_minimum_size = Vector2(200, 36)
	nick_in.text_changed.connect(func(new_text: String):
		var clean := new_text.strip_edges()
		NetManager.my_nick = clean if not clean.is_empty() else "Soldier"
	)
	nick_row.add_child(nick_in)

	_lobby_status_lbl = Label.new()
	_lobby_status_lbl.text = "Sunucuya bağlandı. Oda seçin veya kurun." if NetManager.connected else "Sunucuya bağlanılıyor..."
	_lobby_status_lbl.add_theme_font_size_override("font_size", 13)
	_lobby_status_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	vb.add_child(_lobby_status_lbl)

	if not NetManager.connected and not NetManager.connecting:
		NetManager.connect_server(NetManager.DEFAULT_SERVER_URL, NetManager.my_nick)

	var create_row := HBoxContainer.new()
	create_row.add_theme_constant_override("separation", 8)
	vb.add_child(create_row)

	var rname_in := LineEdit.new()
	rname_in.placeholder_text = "Custom 4v4 Room Name..."
	rname_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_row.add_child(rname_in)

	var create_btn := _mk_btn("Create 4v4 Room")
	create_btn.custom_minimum_size = Vector2(160, 36)
	create_btn.pressed.connect(func():
		if NetManager.connected:
			NetManager.my_nick = nick_in.text.strip_edges() if not nick_in.text.strip_edges().is_empty() else "Soldier"
			NetManager.create_room(rname_in.text if not rname_in.text.strip_edges().is_empty() else "Custom Foundry")
			modal_panel.visible = false
	)
	create_row.add_child(create_btn)

	var rooms_hdr := HBoxContainer.new()
	vb.add_child(rooms_hdr)
	var rooms_title := Label.new()
	rooms_title.text = "Açık Odalar (5 Hazır 4v4 + Özel Odalar)"
	rooms_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rooms_title.add_theme_color_override("font_color", Color("#ffb84d"))
	rooms_hdr.add_child(rooms_title)
	var ref_btn := _mk_btn("Yenile", false)
	ref_btn.custom_minimum_size = Vector2(90, 30)
	ref_btn.pressed.connect(func():
		if NetManager.connected:
			NetManager.request_rooms()
		else:
			_lobby_status_lbl.text = "Önce bir sunucuya bağlanın."
	)
	rooms_hdr.add_child(ref_btn)

	var qj_btn := _mk_btn("Hızlı Katıl (Eksik Odaya)", true)
	qj_btn.custom_minimum_size = Vector2(210, 30)
	qj_btn.pressed.connect(func():
		if NetManager.connected:
			NetManager.quick_join()
			modal_panel.visible = false
		else:
			_lobby_status_lbl.text = "Önce bir sunucuya bağlanın."
	)
	rooms_hdr.add_child(qj_btn)

	_lobby_rooms_box = VBoxContainer.new()
	_lobby_rooms_box.add_theme_constant_override("separation", 6)
	vb.add_child(_lobby_rooms_box)

	var close := _mk_btn("Back")
	close.pressed.connect(func(): modal_panel.visible = false)
	vb.add_child(close)

	modal_panel.visible = true
	if NetManager.connected:
		NetManager.request_rooms()

func _on_rooms_updated(rooms: Array) -> void:
	if not is_instance_valid(_lobby_rooms_box):
		return
	for c in _lobby_rooms_box.get_children():
		c.queue_free()
	for r in rooms:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_lobby_rooms_box.add_child(row)

		var lbl := Label.new()
		var full: bool = int(r.players) >= int(r.max)
		var state_txt := "DOLU" if full else "AÇIK"
		lbl.text = "[%s] %s  —  %d/%d (Red %d | Blue %d)" % [state_txt, str(r.name), int(r.players), int(r.max), int(r.red), int(r.blue)]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var rid: String = str(r.id)
		var jbtn := _mk_btn("Join", int(r.players) < int(r.max))
		jbtn.custom_minimum_size = Vector2(90, 34)
		jbtn.disabled = int(r.players) >= int(r.max)
		jbtn.pressed.connect(func():
			NetManager.join_room(rid)
			modal_panel.visible = false
		)
		row.add_child(jbtn)

func _how_to_play_text() -> String:
	return "W A S D / Arrows: Move   |   SHIFT: Sprint   |   SPACE: Jump\nLEFT CLICK / Z: Fire HAIL-9 LMG\nRIGHT CLICK / X: Aim Down Sights (tighter spread)\nR: Reload   |   G / Q: Throw Grenade   |   P / ESC: Pause\n\nShoot glowing orange weak spots for 2x damage.\nShoot red fuel barrels for chain explosions.\nSpend Scrap in the Armory between waves!"

func _records_text() -> String:
	var st: Dictionary = GameState.save.stats
	var b: Dictionary = GameState.save.best
	var acc := roundi(float(st.hits) / maxf(1.0, float(st.shots)) * 100.0)
	return "BEST WAVE: %d\nBEST SCORE: %d\nRUNS: %d\nMACHINES DESTROYED: %d\nWEAK SPOT KILLS: %d\nBRUTES SLAIN: %d\nOVERALL ACCURACY: %d%%" % [
		b.wave, b.score, st.runs, st.kills, st.heads, st.brutes, acc
	]

func show_menu() -> void:
	menu_best_lbl.text = "BEST WAVE %d · BEST SCORE %d" % [GameState.save.best.wave, GameState.save.best.score]
	menu_panel.visible = true
	hud_panel.visible = false
	armory_panel.visible = false
	pause_panel.visible = false
	gameover_panel.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func show_play() -> void:
	menu_panel.visible = false
	hud_panel.visible = true
	armory_panel.visible = false
	pause_panel.visible = false
	gameover_panel.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func set_paused(p: bool) -> void:
	pause_panel.visible = p
	if p:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func show_banner(title: String, sub: String, dur: float = 2.4) -> void:
	banner_title.text = title
	banner_sub.text = sub
	banner_box.visible = true
	_banner_t = dur

func add_kill_feed(killer_nick: String, victim_nick: String) -> void:
	if not is_instance_valid(kill_feed_box):
		return
	var lbl := Label.new()
	lbl.text = "%s  ✖  %s" % [killer_nick, victim_nick]
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color("#ffd15c"))
	kill_feed_box.add_child(lbl)
	if kill_feed_box.get_child_count() > 5:
		kill_feed_box.get_child(0).queue_free()
	var tw := lbl.create_tween()
	tw.tween_interval(4.5)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.5)
	tw.tween_callback(lbl.queue_free)

func trigger_hit(weak: bool) -> void:
	_hit_mark = 0.14
	_hit_weak = weak

func _process(delta: float) -> void:
	if _banner_t > 0.0:
		_banner_t -= delta
		if _banner_t <= 0.0:
			banner_box.visible = false
	if _hit_mark > 0.0:
		_hit_mark = maxf(0.0, _hit_mark - delta)

	if not hud_panel.visible or not is_instance_valid(player_ref):
		return

	var r := GameState.run
	var st := GameState.gun_stats()
	if not NetManager.current_room.is_empty():
		wave_lbl.text = "TEAM RED" if NetManager.my_team == 0 else "TEAM BLUE"
		wave_lbl.add_theme_color_override("font_color", Color("#ff5b4d") if NetManager.my_team == 0 else Color("#55b8ff"))
		left_lbl.text = "[T] Takım Değiştir · %s" % NetManager.current_room
	else:
		wave_lbl.text = "WAVE %02d" % maxi(1, r.wave)
		wave_lbl.add_theme_color_override("font_color", Color("#ffb84d"))
		left_lbl.text = "%d machines left" % remaining_count
	if not NetManager.current_room.is_empty():
		score_lbl.text = "RED %d : %d BLUE" % [int(online_scores.get("red", 0)), int(online_scores.get("blue", 0))]
	else:
		score_lbl.text = str(r.score)
	scrap_lbl.text = "SCRAP %d" % r.scrap

	hp_bar.value = player_ref.hp
	hp_lbl.text = "+ %d" % ceili(player_ref.hp)
	ar_bar.max_value = st.armor
	ar_bar.value = player_ref.armor
	ar_lbl.text = "SHD %d" % ceili(player_ref.armor)

	ammo_lbl.text = "%d / %d" % [player_ref.ammo, st.mag]
	ammo_bar.max_value = st.mag
	ammo_bar.value = player_ref.ammo
	reload_lbl.text = "RELOADING..." if player_ref.reload_t > 0.0 else ""
	nade_lbl.text = "  GRENADES: %d" % player_ref.nades

	draw_layer.queue_redraw()
	radar_ctrl.queue_redraw()

func _on_draw_overlay() -> void:
	if not is_instance_valid(player_ref):
		return
	var sz := draw_layer.size
	var c := sz * 0.5

	# Hurt flash vignette
	if player_ref.hurt_flash > 0.01:
		draw_layer.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.85, 0.1, 0.05, player_ref.hurt_flash * 0.35))

	# Crosshair
	var spread := lerpf(10.0, 4.0, player_ref.ads) + player_ref.bloom * 4.5
	var col := Color(1.0, 0.35, 0.2) if (_hit_mark > 0.0 and _hit_weak) else (Color(1.0, 0.85, 0.4) if _hit_mark > 0.0 else Color(0.95, 0.94, 0.9, 0.88))
	var tick := 8.0
	draw_layer.draw_line(c + Vector2(-spread - tick, 0), c + Vector2(-spread, 0), col, 2.0)
	draw_layer.draw_line(c + Vector2(spread, 0), c + Vector2(spread + tick, 0), col, 2.0)
	draw_layer.draw_line(c + Vector2(0, -spread - tick), c + Vector2(0, -spread), col, 2.0)
	draw_layer.draw_line(c + Vector2(0, spread), c + Vector2(0, spread + tick), col, 2.0)
	draw_layer.draw_circle(c, 2.0, col)

	# Directional damage indicators
	for d in player_ref.dmg_dirs:
		var rel_ang: float = d.a + player_ref.yaw
		var dir := Vector2(sin(rel_ang), -cos(rel_ang))
		var p1 := c + dir * 72.0
		var p2 := c + dir * 92.0
		draw_layer.draw_line(p1, p2, Color(1.0, 0.22, 0.12, clampf(d.t, 0.0, 1.0)), 6.0)

func _on_draw_radar() -> void:
	if not is_instance_valid(player_ref):
		return
	var r := 54.0
	var c := Vector2(60, 60)
	radar_ctrl.draw_circle(c, r, Color(0.06, 0.06, 0.08, 0.72))
	radar_ctrl.draw_arc(c, r, 0, TAU, 36, Color(1.0, 0.7, 0.3, 0.45), 1.5)
	radar_ctrl.draw_arc(c, r * 0.5, 0, TAU, 24, Color(1.0, 1.0, 1.0, 0.15), 1.0)
	radar_ctrl.draw_circle(c, 3.5, Color.WHITE)

	var ppos := player_ref.global_position
	var pyaw := player_ref.yaw
	var cos_y := cos(pyaw)
	var sin_y := sin(pyaw)
	for e in enemies_ref:
		if not is_instance_valid(e) or not e.alive:
			continue
		var dx: float = e.global_position.x - ppos.x
		var dz: float = e.global_position.z - ppos.z
		var rx := (dx * cos_y - dz * sin_y) * (r / 42.0)
		var rz := (dx * sin_y + dz * cos_y) * (r / 42.0)
		var pt := Vector2(rx, rz)
		if pt.length() > r - 4.0:
			pt = pt.normalized() * (r - 4.0)
		var dot_col := Color("#ff3b2f") if e.type == "brute" else Color("#ff9838")
		radar_ctrl.draw_circle(c + pt, 4.0 if e.type == "brute" else 2.8, dot_col)
	for rp_id in remote_players_ref:
		var rp: RemotePlayer = remote_players_ref[rp_id]
		if not is_instance_valid(rp) or rp.hp <= 0.0:
			continue
		var dx: float = rp.global_position.x - ppos.x
		var dz: float = rp.global_position.z - ppos.z
		var rx := (dx * cos_y - dz * sin_y) * (r / 42.0)
		var rz := (dx * sin_y + dz * cos_y) * (r / 42.0)
		var pt := Vector2(rx, rz)
		if pt.length() > r - 4.0:
			pt = pt.normalized() * (r - 4.0)
		var rp_col := Color("#ff5040") if rp.team == 0 else Color("#40a8ff")
		radar_ctrl.draw_circle(c + pt, 3.2, rp_col)
