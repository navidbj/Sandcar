class_name FullMapModal
extends Control

signal waypoint_selected(has_wp: bool, wp: Vector2)
signal pins_changed(pins: Array)
signal closed

var _title_label: Label
var _zoom_label: Label
var _clear_wp_btn: Button
var _map_canvas: _MapCanvas

var _stage_lbl: Label
var _dist_lbl: Label
var _biomes_lbl: Label
var _biomes_list: VBoxContainer
var _pins_lbl: Label

var _region_id: String = "lut"
var _world_seed: int = 104729
var _car_x: float = 0.0
var _car_z: float = 0.0
var _heading: float = 0.0
var _collected: Array[String] = []
var _active_stage: GameTypes.ExpeditionStage
var _stage_index: int = 1
var _discovered_biomes: Array[int] = []
var _breadcrumbs: Array[GameTypes.BreadcrumbPoint] = []
var _pins: Array[GameTypes.MapPin] = []
var _total_km: float = 0.0
var _has_wp: bool = false
var _wp: Vector2 = Vector2.ZERO
var _next_pin_id: int = 1


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	visible = false
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color.hex(0x130d08d8)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(920, 560)
	panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x261e18ff), Color.hex(0x57423bff), 16, 2, 0, 0))
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	panel.add_child(vbox)

	# Header
	var header_panel := PanelContainer.new()
	header_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 0, 1, 16, 10))
	vbox.add_child(header_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	header_panel.add_child(hbox)

	_title_label = Label.new()
	_title_label.add_theme_font_override("font", UiTheme.get_ui_font())
	_title_label.add_theme_font_size_override("font_size", 16)
	_title_label.add_theme_color_override("font_color", Color.hex(0xfff8f5ff))
	hbox.add_child(_title_label)

	var hint_lbl := Label.new()
	hint_lbl.text = "درگ: جابجایی · اسکرول: زوم · کلیک چپ: پین · کلیک راست: حذف پین"
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_lbl.add_theme_font_override("font", UiTheme.get_ui_font())
	hint_lbl.add_theme_font_size_override("font_size", 11)
	hint_lbl.add_theme_color_override("font_color", Color.hex(0xdfc0b6ff))
	hbox.add_child(hint_lbl)

	var center_btn := Button.new()
	center_btn.text = "مرکز روی خودرو"
	UiTheme.style_button(center_btn, Color.hex(0x302822ff), Color.hex(0x4a3214ff), Color.hex(0x8c6d3fff), Color.hex(0xf5e6ccff), 8, 1, 11, 10, 5)
	center_btn.pressed.connect(func() -> void: _map_canvas.center_on_vehicle())
	hbox.add_child(center_btn)

	var zoom_out_btn := Button.new()
	zoom_out_btn.text = "−"
	UiTheme.style_button(zoom_out_btn, Color.hex(0x302822ff), Color.hex(0x4a3214ff), Color.hex(0x8c6d3fff), Color.hex(0xf5e6ccff), 8, 1, 13, 10, 4)
	zoom_out_btn.pressed.connect(func() -> void:
		_map_canvas.adjust_zoom(1.35)
		_update_zoom_lbl()
	)
	hbox.add_child(zoom_out_btn)

	_zoom_label = Label.new()
	_zoom_label.custom_minimum_size = Vector2(56, 0)
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_label.add_theme_font_override("font", UiTheme.get_mono_font())
	_zoom_label.add_theme_font_size_override("font_size", 11)
	_zoom_label.add_theme_color_override("font_color", Color.hex(0xe5c187ff))
	hbox.add_child(_zoom_label)

	var zoom_in_btn := Button.new()
	zoom_in_btn.text = "+"
	UiTheme.style_button(zoom_in_btn, Color.hex(0x302822ff), Color.hex(0x4a3214ff), Color.hex(0x8c6d3fff), Color.hex(0xf5e6ccff), 8, 1, 13, 10, 4)
	zoom_in_btn.pressed.connect(func() -> void:
		_map_canvas.adjust_zoom(0.74)
		_update_zoom_lbl()
	)
	hbox.add_child(zoom_in_btn)

	_clear_wp_btn = Button.new()
	_clear_wp_btn.text = "پاک‌کردن پین‌ها"
	UiTheme.style_button(_clear_wp_btn, Color.hex(0x302822ff), Color.hex(0x4a3214ff), Color.hex(0x57423bff), Color.hex(0xffb59bff), 8, 1, 11, 10, 5)
	_clear_wp_btn.pressed.connect(_clear_all_pins)
	hbox.add_child(_clear_wp_btn)

	var close_btn := Button.new()
	close_btn.text = "بستن (M)"
	UiTheme.style_button(close_btn, Color.hex(0x973305ff), Color.hex(0xb84a1eff), Color.hex(0xffb59b55), Color.WHITE, 8, 1, 12, 12, 5)
	close_btn.pressed.connect(func() -> void: emit_signal("closed"))
	hbox.add_child(close_btn)

	# Body
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	var body_pad := MarginContainer.new()
	body_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_pad.add_theme_constant_override("margin_left", 14)
	body_pad.add_theme_constant_override("margin_right", 14)
	body_pad.add_theme_constant_override("margin_top", 12)
	body_pad.add_theme_constant_override("margin_bottom", 12)
	body_pad.add_child(body)
	vbox.add_child(body_pad)

	var map_frame := PanelContainer.new()
	map_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x2a1d11ff), Color.hex(0x8c6d3fff), 12, 2, 6, 6))
	body.add_child(map_frame)

	_map_canvas = _MapCanvas.new()
	_map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_map_canvas.pin_placed.connect(_on_canvas_pin_placed)
	_map_canvas.pin_remove_requested.connect(_on_canvas_pin_remove)
	_map_canvas.zoom_changed.connect(func() -> void: _update_zoom_lbl())
	map_frame.add_child(_map_canvas)

	# Field Log & Legend Sidebar
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size = Vector2(248, 0)
	sidebar.add_theme_constant_override("separation", 8)
	body.add_child(sidebar)

	# Expedition Field Log Box
	var log_panel := PanelContainer.new()
	log_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 10, 1, 10, 8))
	sidebar.add_child(log_panel)

	var log_v := VBoxContainer.new()
	log_v.add_theme_constant_override("separation", 4)
	log_panel.add_child(log_v)

	var log_hdr := Label.new()
	log_hdr.text = "دفترچه گزارش اکسپدیشن"
	log_hdr.add_theme_font_override("font", UiTheme.get_ui_font())
	log_hdr.add_theme_font_size_override("font_size", 13)
	log_hdr.add_theme_color_override("font_color", Color.hex(0xe5c187ff))
	log_v.add_child(log_hdr)

	_stage_lbl = _make_sidebar_lbl("", 11, Color.hex(0xfff8f5ff))
	log_v.add_child(_stage_lbl)

	_dist_lbl = _make_sidebar_lbl("", 11, Color.hex(0x83d4cfff))
	log_v.add_child(_dist_lbl)

	_pins_lbl = _make_sidebar_lbl("", 10, Color.hex(0xffb59bff))
	log_v.add_child(_pins_lbl)

	# Discovered Biomes Box
	var bio_panel := PanelContainer.new()
	bio_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 10, 1, 10, 8))
	sidebar.add_child(bio_panel)

	var bio_v := VBoxContainer.new()
	bio_v.add_theme_constant_override("separation", 4)
	bio_panel.add_child(bio_v)

	_biomes_lbl = _make_sidebar_lbl("زیست‌بوم‌های کشف‌شده", 12, Color.hex(0xe5c187ff))
	bio_v.add_child(_biomes_lbl)

	_biomes_list = VBoxContainer.new()
	_biomes_list.add_theme_constant_override("separation", 3)
	bio_v.add_child(_biomes_list)

	# Legend
	var leg_title := _make_sidebar_lbl("راهنمای علائم توپوگرافی", 12, Color.hex(0xe5c187ff))
	sidebar.add_child(leg_title)

	var items := [
		[Color.hex(0x45d4cbff), "انبار سوخت صحرایی"],
		[Color.hex(0x83d4cfff), "چاه آب / واحه نخل‌دار"],
		[Color.hex(0xe5c187ff), "قله دیدبانی (کشف ۹۵۰m)"],
		[Color.hex(0xff6b3dff), "کمپ مقصد مرحله"],
		[Color.hex(0x1f8e88ff), "پین دستی شما روی نقشه"],
		[Color.hex(0xd9534fff), "موقعیت خودروی ۴×۴"],
	]
	for item in items:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = item[0]
		row.add_child(dot)
		var lbl := _make_sidebar_lbl(item[1], 11, Color.hex(0xefe0d6ff))
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		sidebar.add_child(row)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(spacer)

	var note_panel := PanelContainer.new()
	note_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 10, 1, 10, 8))
	var note_lbl := _make_sidebar_lbl("نشانه‌های طبیعی: ستون دود کمپ‌ها از افق پیداست. خطوط تراز هر ۴متر و ۱۶متر رسم شده‌اند.", 10, Color.hex(0xdfc0b6ff))
	note_panel.add_child(note_lbl)
	sidebar.add_child(note_panel)


func _make_sidebar_lbl(txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", UiTheme.get_ui_font())
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func open_map(
	p_region_id: String,
	p_world_seed: int,
	p_car_x: float,
	p_car_z: float,
	p_heading: float,
	p_collected: Array[String],
	p_active_stage: GameTypes.ExpeditionStage,
	p_stage_index: int,
	p_discovered_biomes: Array[int],
	p_breadcrumbs: Array[GameTypes.BreadcrumbPoint],
	p_pins: Array[GameTypes.MapPin],
	p_total_km: float,
	p_has_wp: bool,
	p_wp: Vector2
) -> void:
	_region_id = p_region_id
	_world_seed = p_world_seed
	_car_x = p_car_x
	_car_z = p_car_z
	_heading = p_heading
	_collected = p_collected
	_active_stage = p_active_stage
	_stage_index = p_stage_index
	_discovered_biomes = p_discovered_biomes
	_breadcrumbs = p_breadcrumbs
	_pins = p_pins
	_total_km = p_total_km
	_has_wp = p_has_wp
	_wp = p_wp

	var region := Regions.get_region(_region_id)
	_title_label.text = "اطلس توپوگرافی اکسپدیشن — %s" % region.name_fa
	_refresh_sidebar()
	_map_canvas.set_state(
		_region_id, _world_seed, _car_x, _car_z, _heading,
		_collected, _active_stage, _breadcrumbs, _pins, _has_wp, _wp, true
	)
	_update_zoom_lbl()
	visible = true


func update_waypoint_state(p_has_wp: bool, p_wp: Vector2) -> void:
	_has_wp = p_has_wp
	_wp = p_wp
	_refresh_sidebar()
	if visible:
		_map_canvas.set_state(
			_region_id, _world_seed, _car_x, _car_z, _heading,
			_collected, _active_stage, _breadcrumbs, _pins, _has_wp, _wp, false
		)


func _refresh_sidebar() -> void:
	_clear_wp_btn.visible = _has_wp or not _pins.is_empty()
	if _active_stage != null:
		var d_km := Vector2(_active_stage.target_pos.x - _car_x, _active_stage.target_pos.y - _car_z).length() / 1000.0
		_stage_lbl.text = "مرحله %d: %s (%.2f km)" % [_stage_index, _active_stage.target_name_fa, d_km]
	else:
		_stage_lbl.text = "مرحله %d" % _stage_index
	_dist_lbl.text = "مسافت پیموده‌شده: %.2f km" % _total_km
	_pins_lbl.text = "پین‌های دستی: %d" % _pins.size()

	_biomes_lbl.text = "زیست‌بوم‌های کشف‌شده (%d / ۶)" % _discovered_biomes.size()
	for ch in _biomes_list.get_children():
		ch.queue_free()
	for b_id in _discovered_biomes:
		var b_def := Regions.get_biome(b_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(9, 9)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sw.color = b_def.map_color
		row.add_child(sw)
		var bl := _make_sidebar_lbl(b_def.name_fa, 10, Color.hex(0xf5e6ccff))
		row.add_child(bl)
		_biomes_list.add_child(row)


func _update_zoom_lbl() -> void:
	_zoom_label.text = "%.1fm/px" % _map_canvas.get_m_per_px()


func _on_canvas_pin_placed(wx: float, wz: float) -> void:
	var pin := GameTypes.MapPin.new(_next_pin_id, wx, wz, "پین %d" % _next_pin_id, "custom")
	_next_pin_id += 1
	_pins.append(pin)
	if _pins.size() > 16:
		_pins.remove_at(0)
	emit_signal("pins_changed", _pins)
	emit_signal("waypoint_selected", true, Vector2(wx, wz))


func _on_canvas_pin_remove(wx: float, wz: float) -> void:
	var best_idx := -1
	var best_dist := 90.0 * _map_canvas.get_m_per_px() / 3.0
	for i in range(_pins.size()):
		var p := _pins[i]
		var d := Vector2(p.x - wx, p.z - wz).length()
		if d < best_dist:
			best_dist = d
			best_idx = i
	if best_idx >= 0:
		_pins.remove_at(best_idx)
		emit_signal("pins_changed", _pins)
		if _pins.is_empty():
			emit_signal("waypoint_selected", false, Vector2.ZERO)
		else:
			var last := _pins[_pins.size() - 1]
			emit_signal("waypoint_selected", true, Vector2(last.x, last.z))
	elif _has_wp:
		emit_signal("waypoint_selected", false, Vector2.ZERO)


func _clear_all_pins() -> void:
	_pins.clear()
	emit_signal("pins_changed", _pins)
	emit_signal("waypoint_selected", false, Vector2.ZERO)


class _MapCanvas extends Control:
	signal pin_placed(wx: float, wz: float)
	signal pin_remove_requested(wx: float, wz: float)
	signal zoom_changed

	const FOG_IMG_W := 160
	const FOG_IMG_H := 104

	var _region_id: String = "lut"
	var _world_seed: int = 104729
	var _car_x: float = 0.0
	var _car_z: float = 0.0
	var _heading: float = 0.0
	var _collected: Array[String] = []
	var _active_stage: GameTypes.ExpeditionStage
	var _breadcrumbs: Array[GameTypes.BreadcrumbPoint] = []
	var _pins: Array[GameTypes.MapPin] = []
	var _has_wp: bool = false
	var _wp: Vector2 = Vector2.ZERO

	var _cam_x: float = 0.0
	var _cam_z: float = 0.0
	var _m_per_px: float = 3.2
	var _dragging: bool = false
	var _drag_moved: float = 0.0
	var _drag_last: Vector2 = Vector2.ZERO

	var _fog_img: Image
	var _fog_tex: ImageTexture
	var _fog_dirty: bool = true

	func _init() -> void:
		mouse_default_cursor_shape = Control.CURSOR_CROSS
		clip_contents = true
		_fog_img = Image.create(FOG_IMG_W, FOG_IMG_H, false, Image.FORMAT_RGBA8)
		_fog_tex = ImageTexture.create_from_image(_fog_img)

	func get_m_per_px() -> float:
		return _m_per_px

	func center_on_vehicle() -> void:
		_cam_x = _car_x
		_cam_z = _car_z
		_fog_dirty = true
		queue_redraw()

	func adjust_zoom(factor: float) -> void:
		_m_per_px = clampf(_m_per_px * factor, 0.5, 12.0)
		_fog_dirty = true
		emit_signal("zoom_changed")
		queue_redraw()

	func set_state(
		p_region_id: String, p_world_seed: int, p_car_x: float, p_car_z: float, p_heading: float,
		p_collected: Array[String], p_active_stage: GameTypes.ExpeditionStage,
		p_breadcrumbs: Array[GameTypes.BreadcrumbPoint], p_pins: Array[GameTypes.MapPin],
		p_has_wp: bool, p_wp: Vector2, recenter: bool
	) -> void:
		_region_id = p_region_id
		_world_seed = p_world_seed
		_car_x = p_car_x
		_car_z = p_car_z
		_heading = p_heading
		_collected = p_collected
		_active_stage = p_active_stage
		_breadcrumbs = p_breadcrumbs
		_pins = p_pins
		_has_wp = p_has_wp
		_wp = p_wp
		if recenter:
			_cam_x = _car_x
			_cam_z = _car_z
		_fog_dirty = true
		queue_redraw()

	func _screen_to_world(pos: Vector2) -> Vector2:
		var dx := (pos.x - size.x * 0.5) * _m_per_px
		var dz := (pos.y - size.y * 0.5) * _m_per_px
		return Vector2(_cam_x + dx, _cam_z + dz)

	func _world_to_screen(wx: float, wz: float) -> Vector2:
		return Vector2(
			size.x * 0.5 + (wx - _cam_x) / _m_per_px,
			size.y * 0.5 + (wz - _cam_z) / _m_per_px
		)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				adjust_zoom(0.84)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				adjust_zoom(1.18)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_dragging = true
					_drag_moved = 0.0
					_drag_last = mb.position
				else:
					if _dragging and _drag_moved < 6.0:
						var wpos := _screen_to_world(mb.position)
						emit_signal("pin_placed", wpos.x, wpos.y)
					_dragging = false
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				var wpos := _screen_to_world(mb.position)
				emit_signal("pin_remove_requested", wpos.x, wpos.y)
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			var mm := event as InputEventMouseMotion
			var delta := mm.position - _drag_last
			_drag_last = mm.position
			_drag_moved += delta.length()
			_cam_x -= delta.x * _m_per_px
			_cam_z -= delta.y * _m_per_px
			_fog_dirty = true
			queue_redraw()
			accept_event()

	func _rebuild_fog_overlay() -> void:
		_fog_dirty = false
		var w := maxf(1.0, size.x)
		var h := maxf(1.0, size.y)
		var half_w := w * 0.5 * _m_per_px
		var half_h := h * 0.5 * _m_per_px
		var min_wx := _cam_x - half_w
		var min_wz := _cam_z - half_h
		var step_x := (half_w * 2.0) / float(FOG_IMG_W)
		var step_z := (half_h * 2.0) / float(FOG_IMG_H)

		for py in range(FOG_IMG_H):
			var wz := min_wz + (float(py) + 0.5) * step_z
			for px in range(FOG_IMG_W):
				var wx := min_wx + (float(px) + 0.5) * step_x
				if PaperMapCache.is_revealed(wx, wz):
					_fog_img.set_pixel(px, py, Color(0.0, 0.0, 0.0, 0.0))
				else:
					var hatch := ((px + py) & 3) == 0
					var c := Color(0.81, 0.72, 0.57, 0.94) if hatch else Color(0.85, 0.76, 0.62, 0.94)
					_fog_img.set_pixel(px, py, c)
		_fog_tex.update(_fog_img)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), PaperMapCache.PARCHMENT_UNEXPLORED)

		var half_w := size.x * 0.5 * _m_per_px
		var half_h := size.y * 0.5 * _m_per_px
		var min_wx := _cam_x - half_w
		var max_wx := _cam_x + half_w
		var min_wz := _cam_z - half_h
		var max_wz := _cam_z + half_h

		# Render visible 256m x 256m parchment topographic tiles
		var t_min := PaperMapCache.world_to_tile(min_wx, min_wz)
		var t_max := PaperMapCache.world_to_tile(max_wx, max_wz)
		var baked_this_frame := 0
		var pending_tiles := false

		for tz in range(t_min.y, t_max.y + 1):
			for tx in range(t_min.x, t_max.x + 1):
				var origin := PaperMapCache.tile_to_world_origin(tx, tz)
				var s0 := _world_to_screen(origin.x, origin.y)
				var s1 := _world_to_screen(origin.x + PaperMapCache.TILE_SIZE, origin.y + PaperMapCache.TILE_SIZE)
				var rect := Rect2(s0, s1 - s0)

				var tile := PaperMapCache.get_tile_if_cached(tx, tz, _world_seed)
				if tile.is_empty():
					if baked_this_frame < 4:
						tile = PaperMapCache.get_or_bake_tile(tx, tz, _region_id, _world_seed)
						baked_this_frame += 1
					else:
						pending_tiles = true
				if not tile.is_empty():
					draw_texture_rect(tile["texture"], rect, false)

		if pending_tiles:
			call_deferred("queue_redraw")

		# Fog-of-war overlay
		if _fog_dirty:
			_rebuild_fog_overlay()
		draw_texture_rect(_fog_tex, Rect2(Vector2.ZERO, size), false)

		# Cartographic grid
		var grid_step := 500.0 if _m_per_px < 5.5 else 1000.0
		var gx_start := floorf(min_wx / grid_step) * grid_step
		var gz_start := floorf(min_wz / grid_step) * grid_step
		var font := UiTheme.get_ui_font()
		var mono := UiTheme.get_mono_font()
		var gx := gx_start
		while gx <= max_wx:
			var sx := _world_to_screen(gx, _cam_z).x
			draw_line(Vector2(sx, 0), Vector2(sx, size.y), Color(0.29, 0.19, 0.08, 0.16), 1.0)
			draw_string(mono, Vector2(sx + 3, 14), "%.1fk" % (gx / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, 48, 9, Color(0.29, 0.19, 0.08, 0.55))
			gx += grid_step
		var gz := gz_start
		while gz <= max_wz:
			var sy := _world_to_screen(_cam_x, gz).y
			draw_line(Vector2(0, sy), Vector2(size.x, sy), Color(0.29, 0.19, 0.08, 0.16), 1.0)
			draw_string(mono, Vector2(4, sy - 3), "%.1fk" % (gz / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, 48, 9, Color(0.29, 0.19, 0.08, 0.55))
			gz += grid_step

		# Pencil Breadcrumb Trail
		if _breadcrumbs.size() >= 2:
			var pts := PackedVector2Array()
			for bp in _breadcrumbs:
				pts.append(_world_to_screen(bp.x, bp.z))
			draw_polyline(pts, Color.hex(0x6e351bff), 2.2, true)

		# Nearby POIs from TerrainGen (authored + endless macro-cell POIs, only revealed ones)
		var view_r := maxf(half_w, half_h) + 400.0
		var pois := TerrainGen.get_pois_in_radius(_cam_x, _cam_z, view_r, _region_id)
		for poi in pois:
			if not PaperMapCache.is_revealed(poi.x, poi.z):
				continue
			var p := _world_to_screen(poi.x, poi.z)
			if p.x < -30 or p.x > size.x + 30 or p.y < -30 or p.y > size.y + 30:
				continue
			var collected := _collected.has(poi.id)
			if poi.type == "hazard":
				var rad_px := poi.radius / _m_per_px
				draw_circle(p, rad_px, Color(0.85, 0.55, 0.25, 0.16))
				draw_arc(p, rad_px, 0.0, TAU, 24, Color(0.65, 0.35, 0.15, 0.55), 1.2, true)
				continue

			var col := Color.hex(0x9b6e2eff)
			var r := 4.5
			if poi.type == "fuel":
				col = Color.hex(0x6e6258ff) if collected else Color.hex(0x1f8e88ff)
				r = 5.0
			elif poi.type == "oasis":
				col = Color.hex(0x28918cff)
				r = 5.5
			elif poi.type == "viewpoint":
				col = Color.hex(0xb87f24ff)
				r = 5.5
			elif poi.type == "camp":
				col = Color.hex(0x4a3214ff)
				r = 5.5
			elif poi.type == "landmark":
				col = Color.hex(0x8c4220ff)
				r = 5.0

			draw_circle(p, r, col)
			draw_arc(p, r, 0.0, TAU, 16, Color.hex(0xfff8f5ff), 1.3, true)
			if _m_per_px < 6.0:
				var lbl_col := Color(0.25, 0.16, 0.08, 0.55) if (collected and poi.type == "fuel") else Color.hex(0x261709ff)
				draw_string(font, Vector2(p.x - 65, p.y - 9), poi.name_fa, HORIZONTAL_ALIGNMENT_CENTER, 130, 10, lbl_col)

		# Active Stage Target (always shown on atlas!)
		if _active_stage != null:
			var tp := _world_to_screen(_active_stage.target_pos.x, _active_stage.target_pos.y)
			var clamped_tp := Vector2(clampf(tp.x, 18.0, size.x - 18.0), clampf(tp.y, 18.0, size.y - 18.0))
			draw_arc(clamped_tp, 10.0, 0.0, TAU, 24, Color.hex(0xb84a1eff), 2.2, true)
			draw_circle(clamped_tp, 5.5, Color.hex(0xe85d2aff))
			draw_string(font, Vector2(clamped_tp.x - 75, clamped_tp.y - 14), _active_stage.target_name_fa, HORIZONTAL_ALIGNMENT_CENTER, 150, 11, Color.hex(0x7a2407ff))

		# Manual Pins
		for pin in _pins:
			var pp := _world_to_screen(pin.x, pin.z)
			if pp.x < -20 or pp.x > size.x + 20 or pp.y < -20 or pp.y > size.y + 20:
				continue
			draw_arc(pp, 7.5, 0.0, TAU, 16, Color.hex(0x1f8e88ff), 2.0, true)
			draw_circle(pp, 4.0, Color.hex(0x1f8e88ff))
			draw_string(font, Vector2(pp.x - 45, pp.y - 10), pin.label_fa, HORIZONTAL_ALIGNMENT_CENTER, 90, 9, Color.hex(0x0b4b48ff))

		if _has_wp:
			var wp := _world_to_screen(_wp.x, _wp.y)
			draw_arc(wp, 10.0, 0.0, TAU, 20, Color.hex(0x1f8e88cc), 1.6, true)

		# Vehicle marker
		var vp := _world_to_screen(_car_x, _car_z)
		var rot := -_heading
		var pts := [Vector2(0, -9), Vector2(6.5, 6.5), Vector2(0, 3), Vector2(-6.5, 6.5)]
		var poly := PackedVector2Array()
		for pt in pts:
			poly.append(vp + pt.rotated(rot))
		draw_colored_polygon(poly, Color.hex(0xd9534fff))
		var border := poly.duplicate()
		border.append(poly[0])
		draw_polyline(border, Color.WHITE, 1.8, true)
