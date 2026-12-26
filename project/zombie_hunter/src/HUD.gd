extends CanvasLayer
## All 2D interface, built in code: title/loading screen, crosshair + hitmarker,
## health/stamina/ammo, compass with zombie ticks, wave banners, kill popups,
## damage vignette, pause and death screens. The main scene calls bind()
## with the player + wave manager and set_ready() when the world is built.

signal game_started

const CREAM := Color(0.92, 0.88, 0.78)
const RED := Color(0.85, 0.25, 0.18)
const GREEN := Color(0.55, 0.85, 0.55)

var player: Node3D = null
var wave_mgr: Node = null
var world: Node = null

var _started := false
var _dead := false
var _ready_to_start := false
var _play_t := 0.0

var _health_bar: ProgressBar
var _health_label: Label
var _stamina_bar: ProgressBar
var _weapon_label: Label
var _ammo_label: Label
var _wave_label: Label
var _left_label: Label
var _score_label: Label
var _kill_label: Label
var _compass_strip: Control
var _safe_marker: Label
var _zombie_ticks: Array[ColorRect] = []
var _cross_lines: Array[ColorRect] = []
var _cross_dot: ColorRect
var _hitmarker: Control
var _hitmarker_t := 0.0
var _banner: Label
var _banner_t := 0.0
var _banner_dur := 1.0
var _popup: Label
var _popup_t := 0.0
var _dmg_flash := 0.0
var _vignette: TextureRect
var _intermission_label: Label
var _intermission_t := 0.0
var _hint_label: Label
var _title_panel: ColorRect
var _loading_label: Label
var _loading_bar: ProgressBar
var _begin_button: Button
var _death_panel: ColorRect
var _death_stats: Label
var _pause_panel: ColorRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build_vignette()
	_build_crosshair()
	_build_panels()
	_build_compass()
	_build_title()
	_build_death_and_pause()


func bind(p_player: Node3D, p_wave: Node, p_world: Node) -> void:
	player = p_player
	wave_mgr = p_wave
	world = p_world
	if player != null:
		player.health_changed.connect(func(_c: float, _m: float) -> void: pass)
		player.ammo_changed.connect(_on_ammo)
		player.damaged.connect(_on_damaged)
		player.hit_marker.connect(_on_hitmarker)
		player.died.connect(_on_player_died)
	if wave_mgr != null:
		wave_mgr.wave_started.connect(_on_wave_started)
		wave_mgr.zombies_left_changed.connect(_on_left_changed)
		wave_mgr.score_changed.connect(func(s: int) -> void: _score_label.text = "SCORE  %d" % s)
		wave_mgr.zombie_killed.connect(_on_zombie_killed)
		wave_mgr.wave_cleared.connect(func(w: int) -> void:
			_show_banner("WAVE %d CLEARED  +%d" % [w, 200 + w * 50], GREEN, 2.4))
		wave_mgr.intermission_started.connect(func(sec: float) -> void:
			_intermission_t = sec)


# ------------------------------------------------------------------ helpers

func _panel_style(alpha := 0.62) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.02, 0.03, alpha)
	sb.border_color = Color(1, 1, 1, 0.16)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 9
	sb.content_margin_bottom = 9
	return sb


func _lbl(text: String, size: int, color := CREAM, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _bar(min_size: Vector2, fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = min_size
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 100.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.05, 0.06, 0.85)
	bg.set_corner_radius_all(3)
	bg.border_color = Color(1, 1, 1, 0.22)
	bg.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _finish_panel(panel: Control, preset: int) -> void:
	add_child(panel)
	panel.reset_size()
	var s := panel.size
	panel.set_anchors_preset(preset)
	match preset:
		Control.PRESET_TOP_LEFT:
			panel.offset_left = 14
			panel.offset_top = 14
			panel.offset_right = 14 + s.x
			panel.offset_bottom = 14 + s.y
		Control.PRESET_TOP_RIGHT:
			panel.offset_left = -14 - s.x
			panel.offset_top = 14
			panel.offset_right = -14
			panel.offset_bottom = 14 + s.y
		Control.PRESET_BOTTOM_LEFT:
			panel.offset_left = 14
			panel.offset_top = -14 - s.y
			panel.offset_right = 14 + s.x
			panel.offset_bottom = -14
		Control.PRESET_BOTTOM_RIGHT:
			panel.offset_left = -14 - s.x
			panel.offset_top = -14 - s.y
			panel.offset_right = -14
			panel.offset_bottom = -14
		Control.PRESET_CENTER_TOP:
			panel.offset_left = -s.x * 0.5
			panel.offset_top = 10
			panel.offset_right = s.x * 0.5
			panel.offset_bottom = 10 + s.y


func _styled_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(290, 54)
	btn.add_theme_font_size_override("font_size", 24)
	btn.add_theme_color_override("font_color", CREAM)
	btn.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.85))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.45, 0.10, 0.07, 0.92)
	normal.set_corner_radius_all(8)
	normal.border_color = Color(1, 0.45, 0.35, 0.8)
	normal.set_border_width_all(1)
	var hover := normal.duplicate()
	hover.bg_color = Color(0.62, 0.14, 0.09, 0.95)
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.32, 0.07, 0.05, 0.95)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", normal.duplicate())
	btn.disabled = true
	return btn


# ------------------------------------------------------------------ build

func _build_vignette() -> void:
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var c := float(size) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var a := clampf((d - 0.45) / 0.55, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.45, 0.02, 0.02, a * a * 0.9))
	var tex := ImageTexture.create_from_image(img)
	_vignette = TextureRect.new()
	_vignette.texture = tex
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.modulate.a = 0.0
	add_child(_vignette)


func _build_crosshair() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	for i in 4:
		var line := ColorRect.new()
		line.color = Color(0.92, 0.90, 0.82, 0.9)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(line)
		_cross_lines.append(line)
	_cross_dot = ColorRect.new()
	_cross_dot.color = Color(0.92, 0.90, 0.82, 0.9)
	_cross_dot.size = Vector2(3, 3)
	_cross_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_cross_dot)
	# Hitmarker X (two crossed bars).
	_hitmarker = Control.new()
	_hitmarker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hitmarker)
	for i in 2:
		var bar := ColorRect.new()
		bar.color = CREAM
		bar.size = Vector2(20, 3)
		bar.pivot_offset = Vector2(10, 1.5)
		bar.rotation = PI * 0.25 if i == 0 else -PI * 0.25
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hitmarker.add_child(bar)
	_hitmarker.visible = false
	# Banner + popup labels.
	_banner = _lbl("", 46, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.offset_left = -420
	_banner.offset_right = 420
	_banner.offset_top = -150
	_banner.offset_bottom = -96
	_banner.modulate.a = 0.0
	root.add_child(_banner)
	_popup = _lbl("", 22, Color(1.0, 0.85, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
	_popup.set_anchors_preset(Control.PRESET_CENTER)
	_popup.offset_left = -200
	_popup.offset_right = 200
	_popup.offset_top = 34
	_popup.offset_bottom = 62
	_popup.modulate.a = 0.0
	root.add_child(_popup)


func _build_panels() -> void:
	# Top-left: wave info.
	var tl := PanelContainer.new()
	tl.add_theme_stylebox_override("panel", _panel_style())
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 1)
	tl.add_child(tv)
	_wave_label = _lbl("WAVE 1", 24, Color(1.0, 0.45, 0.35))
	_left_label = _lbl("Zombies: 0", 17)
	_score_label = _lbl("SCORE  0", 17, Color(1.0, 0.85, 0.45))
	_kill_label = _lbl("", 13, Color(0.75, 0.75, 0.72))
	tv.add_child(_wave_label)
	tv.add_child(_left_label)
	tv.add_child(_score_label)
	tv.add_child(_kill_label)
	_finish_panel(tl, Control.PRESET_TOP_LEFT)

	# Bottom-left: health + stamina.
	var bl := PanelContainer.new()
	bl.add_theme_stylebox_override("panel", _panel_style())
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 4)
	bl.add_child(bv)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	_health_label = _lbl("100", 20, CREAM)
	_health_label.custom_minimum_size = Vector2(48, 22)
	_health_bar = _bar(Vector2(230, 18), Color(0.72, 0.16, 0.12))
	hrow.add_child(_health_bar)
	hrow.add_child(_health_label)
	bv.add_child(hrow)
	_stamina_bar = _bar(Vector2(278, 8), Color(0.85, 0.78, 0.45))
	bv.add_child(_stamina_bar)
	_finish_panel(bl, Control.PRESET_BOTTOM_LEFT)

	# Bottom-right: weapon.
	var br := PanelContainer.new()
	br.add_theme_stylebox_override("panel", _panel_style())
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 0)
	br.add_child(rv)
	_weapon_label = _lbl("PUMP SHOTGUN", 16, CREAM, HORIZONTAL_ALIGNMENT_RIGHT)
	_ammo_label = _lbl("6  /  18", 40, CREAM, HORIZONTAL_ALIGNMENT_RIGHT)
	var fire_hint := _lbl("[R] reload    [1/2] weapon    [F] flashlight", 12, Color(0.72, 0.72, 0.68), HORIZONTAL_ALIGNMENT_RIGHT)
	rv.add_child(_weapon_label)
	rv.add_child(_ammo_label)
	rv.add_child(fire_hint)
	_finish_panel(br, Control.PRESET_BOTTOM_RIGHT)

	# Intermission line under the compass + controls hint at the bottom.
	_intermission_label = _lbl("", 17, Color(1.0, 0.85, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
	_intermission_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_intermission_label.offset_left = -320
	_intermission_label.offset_right = 320
	_intermission_label.offset_top = 52
	_intermission_label.offset_bottom = 78
	_intermission_label.modulate.a = 0.0
	add_child(_intermission_label)
	_hint_label = _lbl("WASD move · SHIFT sprint · CTRL crouch · SPACE jump · Mouse aim · Click shoot · ESC pause", 14, Color(0.78, 0.78, 0.74), HORIZONTAL_ALIGNMENT_CENTER)
	_hint_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.offset_left = -460
	_hint_label.offset_right = 460
	_hint_label.offset_top = -96
	_hint_label.offset_bottom = -70
	add_child(_hint_label)


func _build_compass() -> void:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _panel_style(0.45))
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.offset_left = -215
	panel.offset_right = 215
	panel.offset_top = 10
	panel.offset_bottom = 46
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var clip := Control.new()
	clip.clip_contents = true
	clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(clip)
	_compass_strip = Control.new()
	_compass_strip.size = Vector2(3240, 30)
	_compass_strip.position = Vector2(0, 3)
	_compass_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(_compass_strip)
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	for cycle in 3:
		for i in 8:
			var l := _lbl(names[i], 17, CREAM if i % 2 == 0 else Color(0.72, 0.72, 0.68), HORIZONTAL_ALIGNMENT_CENTER)
			l.position = Vector2(float(cycle * 8 + i) * 135.0, 1)
			l.size = Vector2(135, 22)
			_compass_strip.add_child(l)
	# Centre notch.
	var notch := ColorRect.new()
	notch.color = RED
	notch.size = Vector2(2, 10)
	notch.position = Vector2(214, 0)
	notch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(notch)
	_safe_marker = _lbl("SAFE", 11, GREEN, HORIZONTAL_ALIGNMENT_CENTER)
	_safe_marker.size = Vector2(36, 14)
	_safe_marker.position = Vector2(0, 20)
	clip.add_child(_safe_marker)
	for i in 10:
		var tick := ColorRect.new()
		tick.color = Color(0.9, 0.25, 0.18, 0.9)
		tick.size = Vector2(5, 12)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.visible = false
		clip.add_child(tick)
		_zombie_ticks.append(tick)


func _build_title() -> void:
	_title_panel = ColorRect.new()
	_title_panel.color = Color(0.008, 0.008, 0.012, 0.74)
	_title_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_title_panel)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_panel.add_child(center)
	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	center.add_child(vbox)
	var title := _lbl("RAVENWOOD", 72, Color(0.92, 0.80, 0.62), HORIZONTAL_ALIGNMENT_CENTER)
	var sub := _lbl("—  Z O M B I E   H U N T E R  —", 22, RED, HORIZONTAL_ALIGNMENT_CENTER)
	var flavor := _lbl("The town fell on the first night. Survive the waves until dawn resets — it never does.", 16, Color(0.78, 0.78, 0.74), HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(title)
	vbox.add_child(sub)
	vbox.add_child(flavor)
	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size = Vector2(360, 10)
	_loading_bar.min_value = 0.0
	_loading_bar.max_value = 100.0
	_loading_bar.value = 0.0
	_loading_bar.show_percentage = false
	_loading_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.09, 0.9)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = RED
	fill.set_corner_radius_all(4)
	_loading_bar.add_theme_stylebox_override("background", bg)
	_loading_bar.add_theme_stylebox_override("fill", fill)
	vbox.add_child(_loading_bar)
	_loading_label = _lbl("Raising Ravenwood…", 15, Color(0.8, 0.8, 0.76), HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(_loading_label)
	_begin_button = _styled_button("BEGIN THE HUNT")
	_begin_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_begin_button.pressed.connect(_on_begin_pressed)
	vbox.add_child(_begin_button)
	var controls := _lbl("WASD move · Mouse look · Click shoot · R reload · 1/2 weapons · F flashlight\nSHIFT sprint · CTRL crouch · SPACE jump · ESC pause   —   Headphones recommended.", 14, Color(0.68, 0.68, 0.64), HORIZONTAL_ALIGNMENT_CENTER)
	vbox.add_child(controls)


func _build_death_and_pause() -> void:
	_death_panel = ColorRect.new()
	_death_panel.color = Color(0.10, 0.005, 0.005, 0.78)
	_death_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_death_panel.visible = false
	add_child(_death_panel)
	var dc := CenterContainer.new()
	dc.set_anchors_preset(Control.PRESET_FULL_RECT)
	dc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_panel.add_child(dc)
	var dv := VBoxContainer.new()
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	dv.add_theme_constant_override("separation", 14)
	dc.add_child(dv)
	dv.add_child(_lbl("YOU DIED", 68, RED, HORIZONTAL_ALIGNMENT_CENTER))
	_death_stats = _lbl("", 20, CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	dv.add_child(_death_stats)
	var again := _styled_button("HUNT AGAIN")
	again.disabled = false
	again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	again.pressed.connect(func() -> void: get_tree().reload_current_scene())
	dv.add_child(again)

	_pause_panel = ColorRect.new()
	_pause_panel.color = Color(0.005, 0.005, 0.01, 0.70)
	_pause_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_panel.visible = false
	add_child(_pause_panel)
	var pc := CenterContainer.new()
	pc.set_anchors_preset(Control.PRESET_FULL_RECT)
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_panel.add_child(pc)
	var pv := VBoxContainer.new()
	pv.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_theme_constant_override("separation", 14)
	pc.add_child(pv)
	pv.add_child(_lbl("PAUSED", 44, CREAM, HORIZONTAL_ALIGNMENT_CENTER))
	var resume := _styled_button("RESUME")
	resume.disabled = false
	resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume.pressed.connect(_toggle_pause.bind(false))
	pv.add_child(resume)


# ------------------------------------------------------------------ public API

func set_loading(text: String, frac: float) -> void:
	if _loading_label != null:
		_loading_label.text = text
	if _loading_bar != null:
		_loading_bar.value = frac * 100.0


func set_ready() -> void:
	_ready_to_start = true
	if _loading_label != null:
		_loading_label.text = "Ravenwood is built. The dead are waiting."
	if _loading_bar != null:
		_loading_bar.value = 100.0
	if _begin_button != null:
		_begin_button.disabled = false


func hide_title() -> void:
	_title_panel.visible = false


func _on_begin_pressed() -> void:
	if not _ready_to_start or _started:
		return
	_started = true
	hide_title()
	game_started.emit()


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		if _title_panel.visible and _ready_to_start and (k.physical_keycode == KEY_ENTER or k.physical_keycode == KEY_KP_ENTER):
			_on_begin_pressed()
		elif k.physical_keycode == KEY_ESCAPE and _started and not _dead:
			_toggle_pause(not get_tree().paused)


func _toggle_pause(on: bool) -> void:
	if _dead or not _started:
		return
	get_tree().paused = on
	_pause_panel.visible = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


# ------------------------------------------------------------------ signal handlers

func _on_ammo(mag: int, reserve: int, wname: String) -> void:
	_weapon_label.text = wname.to_upper()
	_ammo_label.text = "%d  /  %d" % [mag, reserve]
	_ammo_label.add_theme_color_override("font_color", RED if mag == 0 else CREAM)


func _on_damaged(amount: float, _from_pos: Vector3) -> void:
	_dmg_flash = clampf(0.35 + amount / 30.0, 0.35, 1.0)


func _on_hitmarker(killed: bool, _headshot: bool) -> void:
	_hitmarker_t = 0.22
	_hitmarker.visible = true
	var col := RED if killed else CREAM
	for child in _hitmarker.get_children():
		(child as ColorRect).color = col
	_hitmarker.modulate.a = 1.0


func _on_player_died() -> void:
	_dead = true
	_death_stats.text = "Wave %d      Score %d" % [int(wave_mgr.get("wave")) if wave_mgr != null else 0, int(wave_mgr.get("score")) if wave_mgr != null else 0]
	_death_panel.visible = true


func _on_wave_started(w: int, total: int) -> void:
	_wave_label.text = "WAVE %d" % w
	_on_left_changed(total, total)
	_show_banner("WAVE %d" % w, RED, 2.2)
	_intermission_t = 0.0


func _on_left_changed(left: int, total: int) -> void:
	_left_label.text = "Zombies: %d / %d" % [left, total]


func _on_zombie_killed(points: int, headshot: bool, _variant: String) -> void:
	_popup.text = ("HEADSHOT  +%d" % points) if headshot else ("+%d" % points)
	_popup_t = 0.9
	_popup.modulate.a = 1.0


func _show_banner(text: String, color: Color, dur: float) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner.modulate.a = 1.0
	_banner_t = dur
	_banner_dur = dur


# ------------------------------------------------------------------ per-frame

func _process(delta: float) -> void:
	if _started and not _dead:
		_play_t += delta
		if _play_t > 11.0 and _hint_label != null:
			_hint_label.modulate.a = maxf(0.0, _hint_label.modulate.a - delta * 0.5)
	# Bars follow the player.
	if player != null:
		var hp := float(player.get("health"))
		var mx := float(player.get("max_health"))
		_health_bar.value = clampf(hp / maxf(mx, 1.0) * 100.0, 0.0, 100.0)
		_health_label.text = str(int(ceil(hp)))
		var st := float(player.get("stamina"))
		_stamina_bar.value = clampf(st, 0.0, 100.0)
	# Crosshair gap follows spread; hidden on title/death/pause.
	var show_cross := _started and not _dead and not get_tree().paused
	for line in _cross_lines:
		line.visible = show_cross
	_cross_dot.visible = show_cross
	if show_cross:
		var vp := get_viewport().get_visible_rect().size
		var centre := vp * 0.5
		var spread := 6.0
		if player != null:
			spread += float(player.get("current_spread_deg")) * 1.6
		_cross_lines[0].size = Vector2(11, 2)
		_cross_lines[0].position = centre + Vector2(-spread - 11, -1)
		_cross_lines[1].size = Vector2(11, 2)
		_cross_lines[1].position = centre + Vector2(spread, -1)
		_cross_lines[2].size = Vector2(2, 11)
		_cross_lines[2].position = centre + Vector2(-1, -spread - 11)
		_cross_lines[3].size = Vector2(2, 11)
		_cross_lines[3].position = centre + Vector2(-1, spread)
		_cross_dot.position = centre - Vector2(1.5, 1.5)
		_hitmarker.position = centre - Vector2(10, 1.5)
		for child in _hitmarker.get_children():
			(child as ColorRect).position = Vector2(10, 1.5) - (child as ColorRect).pivot_offset
	if _hitmarker_t > 0.0:
		_hitmarker_t -= delta
		_hitmarker.modulate.a = clampf(_hitmarker_t / 0.22, 0.0, 1.0)
		if _hitmarker_t <= 0.0:
			_hitmarker.visible = false
	# Damage vignette: flash on hit, pulse at low HP.
	_dmg_flash = move_toward(_dmg_flash, 0.0, delta * 1.4)
	var low_hp := 0.0
	if player != null and _started and not _dead:
		var hp2 := float(player.get("health"))
		if hp2 < 35.0 and hp2 > 0.0:
			low_hp = 0.28 + sin(Time.get_ticks_msec() * 0.004) * 0.10
	_vignette.modulate.a = clampf(_dmg_flash * 0.85 + low_hp, 0.0, 1.0) if _started else 0.25
	# Banner / popup fades.
	if _banner_t > 0.0:
		_banner_t -= delta
		_banner.modulate.a = clampf(_banner_t / (0.4 * _banner_dur), 0.0, 1.0) if _banner_t < _banner_dur * 0.4 else 1.0
	else:
		_banner.modulate.a = 0.0
	if _popup_t > 0.0:
		_popup_t -= delta
		_popup.modulate.a = clampf(_popup_t / 0.9, 0.0, 1.0)
		_popup.position.y = 0.0
	else:
		_popup.modulate.a = 0.0
	# Intermission countdown.
	if _intermission_t > 0.0:
		_intermission_t = maxf(0.0, _intermission_t - delta)
		_intermission_label.text = "Next wave in %ds — reload, resupply at the safehouse" % int(ceil(_intermission_t))
		_intermission_label.modulate.a = 1.0
	else:
		_intermission_label.modulate.a = 0.0
	_update_compass()


func _update_compass() -> void:
	if player == null or _compass_strip == null:
		return
	var yaw_deg := rad_to_deg(player.rotation.y)
	var heading := fposmod(-yaw_deg, 360.0)
	var px_per_deg := 3.0
	_compass_strip.position.x = 215.0 - (1080.0 + heading * px_per_deg)
	# Safehouse marker.
	if world != null:
		var sp: Vector3 = world.get("safehouse_pos")
		if sp != Vector3.ZERO:
			var to_safe := sp - player.global_position
			if to_safe.length() > 12.0:
				# Bearing from north, clockwise: atan2(east, north) = atan2(x, -z).
				var safe_heading := fposmod(rad_to_deg(atan2(to_safe.x, -to_safe.z)), 360.0)
				var rel := wrapf(safe_heading - heading, -180.0, 180.0)
				var mx := 215.0 + rel * px_per_deg - 18.0
				_safe_marker.visible = absf(rel) < 70.0
				_safe_marker.position = Vector2(mx, 20)
			else:
				_safe_marker.visible = false
	# Zombie ticks.
	var ticks_used := 0
	for node_v in get_tree().get_nodes_in_group("zombies"):
		if ticks_used >= _zombie_ticks.size():
			break
		var z := node_v as Node3D
		if z == null or bool(z.get("is_dead")):
			continue
		var to_z := z.global_position - player.global_position
		var dist := to_z.length()
		if dist > 75.0 or dist < 2.0:
			continue
		var z_heading := fposmod(rad_to_deg(atan2(to_z.x, -to_z.z)), 360.0)
		var rel2 := wrapf(z_heading - heading, -180.0, 180.0)
		if absf(rel2) > 68.0:
			continue
		var tick := _zombie_ticks[ticks_used]
		tick.visible = true
		tick.position = Vector2(215.0 + rel2 * px_per_deg - 2.5, 2)
		ticks_used += 1
	for i in range(ticks_used, _zombie_ticks.size()):
		_zombie_ticks[i].visible = false
