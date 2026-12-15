class_name GameHud
extends Control

signal toggle_4l_pressed
signal toggle_diff_lock_pressed
signal cycle_tire_pressure_pressed
signal trigger_recovery_pressed
signal cycle_camera_pressed
signal cycle_time_pressed
signal toggle_mute_pressed
signal open_full_map_pressed
signal toggle_binoculars_pressed
signal pause_pressed
signal touch_state_changed(key: String, pressed: bool)

const CAMERA_LABELS := {
	GameTypes.CameraMode.CHASE: "عقب",
	GameTypes.CameraMode.HOOD: "کاپوت",
	GameTypes.CameraMode.OVERHEAD: "بالا",
	GameTypes.CameraMode.CABIN: "جانبی",
}

var _vignette: _VignetteRect
var _binoculars_overlay: ExplorerGauges.BinocularsOverlay
var _gauge: ExplorerGauges.DualBronzeGauge
var _surface_lbl: Label
var _range_lbl: Label
var _trip_lbl: Label
var _slope_lbl: Label
var _coords_lbl: Label
var _susp_lbl: Label

var _banner: ExplorerGauges.ParchmentBanner
var _storm_pill: PanelContainer
var _storm_lbl: Label
var _heat_pill: PanelContainer
var _toast_pill: PanelContainer
var _toast_lbl: Label

var _cam_btn: Button
var _time_btn: Button
var _mute_btn: Button
var _binoc_btn: Button
var _stage_lbl: Label

var _btn_4l: Button
var _btn_diff: Button
var _btn_tire: Button
var _btn_recovery: Button

var _handbrake_btn: ExplorerGauges.HandbrakeButton
var _brake_btn: ExplorerGauges.PedalButton
var _gas_btn: ExplorerGauges.PedalButton
var _left_btn: ExplorerGauges.SteeringPadButton
var _right_btn: ExplorerGauges.SteeringPadButton

var _prev_4l: int = -1
var _prev_diff: int = -1
var _prev_tire_low: int = -1
var _prev_sink_alert: int = -1
var _prev_toast_id: int = -1
var _prev_sink_text: int = -1
var _prev_binoc: int = -1


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func _build_ui() -> void:
	_vignette = _VignetteRect.new()
	add_child(_vignette)

	_binoculars_overlay = ExplorerGauges.BinocularsOverlay.new()
	add_child(_binoculars_overlay)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(main_vbox)

	# TOP BAR
	var top_bar := HBoxContainer.new()
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_theme_constant_override("separation", 10)
	main_vbox.add_child(top_bar)

	# TOP-RIGHT (RTL start): Dual Bronze Gauge + Data Strip
	var right_col := VBoxContainer.new()
	right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_col.add_theme_constant_override("separation", 4)
	top_bar.add_child(right_col)

	_gauge = ExplorerGauges.DualBronzeGauge.new()
	right_col.add_child(_gauge)

	var data_strip := PanelContainer.new()
	data_strip.custom_minimum_size = Vector2(230, 0)
	data_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	data_strip.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x231910eb), Color.hex(0x8c6d3fff), 8, 1, 8, 5))
	right_col.add_child(data_strip)

	var dv := VBoxContainer.new()
	dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dv.add_theme_constant_override("separation", 2)
	data_strip.add_child(dv)

	var dr1 := HBoxContainer.new()
	dr1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dv.add_child(dr1)
	_surface_lbl = _make_lbl("", 10, Color.hex(0xe5c187ff))
	_surface_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dr1.add_child(_surface_lbl)
	_range_lbl = _make_lbl("", 10, Color.hex(0x83d4cfff), true)
	dr1.add_child(_range_lbl)

	var dr2 := HBoxContainer.new()
	dr2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dv.add_child(dr2)
	_trip_lbl = _make_lbl("", 10, Color.hex(0xf5e6ccff), true)
	_trip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dr2.add_child(_trip_lbl)
	_slope_lbl = _make_lbl("", 10, Color.hex(0xe5c187ff))
	dr2.add_child(_slope_lbl)

	var dr3 := HBoxContainer.new()
	dr3.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dv.add_child(dr3)
	_coords_lbl = _make_lbl("", 9, Color.hex(0xc5a059ff), true)
	_coords_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dr3.add_child(_coords_lbl)
	_susp_lbl = _make_lbl("", 9, Color.hex(0xc5a059ff))
	dr3.add_child(_susp_lbl)

	# TOP-CENTER: Parchment Banner + Alerts
	var center_col := VBoxContainer.new()
	center_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_col.add_theme_constant_override("separation", 6)
	top_bar.add_child(center_col)

	var banner_center := CenterContainer.new()
	banner_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_col.add_child(banner_center)
	_banner = ExplorerGauges.ParchmentBanner.new()
	banner_center.add_child(_banner)

	var storm_wrap := CenterContainer.new()
	storm_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_col.add_child(storm_wrap)
	_storm_pill = PanelContainer.new()
	_storm_pill.visible = false
	_storm_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x4a3214f0), Color.hex(0xc5a059ff), 14, 1, 12, 3))
	_storm_lbl = _make_lbl("", 11, Color.hex(0xf5e6ccff))
	_storm_pill.add_child(_storm_lbl)
	storm_wrap.add_child(_storm_pill)

	var heat_wrap := CenterContainer.new()
	heat_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_col.add_child(heat_wrap)
	_heat_pill = PanelContainer.new()
	_heat_pill.visible = false
	_heat_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x7a1e14f0), Color.hex(0xffb4abff), 14, 1, 12, 3))
	var heat_lbl := _make_lbl("منطقه داغ گندم بریان", 10, Color.hex(0xffdad6ff))
	_heat_pill.add_child(heat_lbl)
	heat_wrap.add_child(_heat_pill)

	var toast_wrap := CenterContainer.new()
	toast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_col.add_child(toast_wrap)
	_toast_pill = PanelContainer.new()
	_toast_pill.visible = false
	_toast_lbl = _make_lbl("", 11, Color.hex(0xadfff9ff))
	_toast_pill.add_child(_toast_lbl)
	toast_wrap.add_child(_toast_pill)

	# TOP-LEFT (RTL end): Utility Icons + Minimap
	var left_col := VBoxContainer.new()
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_theme_constant_override("separation", 6)
	top_bar.add_child(left_col)

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 5)
	left_col.add_child(util_row)

	var map_btn := _make_util_btn("نقشه (M)")
	map_btn.pressed.connect(func() -> void: emit_signal("open_full_map_pressed"))
	util_row.add_child(map_btn)

	_binoc_btn = _make_util_btn("دوربین (Z)")
	_binoc_btn.pressed.connect(func() -> void: emit_signal("toggle_binoculars_pressed"))
	util_row.add_child(_binoc_btn)

	_cam_btn = _make_util_btn("عقب")
	_cam_btn.pressed.connect(func() -> void: emit_signal("cycle_camera_pressed"))
	util_row.add_child(_cam_btn)

	_time_btn = _make_util_btn("روز")
	_time_btn.pressed.connect(func() -> void: emit_signal("cycle_time_pressed"))
	util_row.add_child(_time_btn)

	_mute_btn = _make_util_btn("صدا")
	_mute_btn.pressed.connect(func() -> void: emit_signal("toggle_mute_pressed"))
	util_row.add_child(_mute_btn)

	var pause_btn := _make_util_btn("توقف")
	pause_btn.pressed.connect(func() -> void: emit_signal("pause_pressed"))
	util_row.add_child(pause_btn)

	var stage_wrap := HBoxContainer.new()
	stage_wrap.alignment = BoxContainer.ALIGNMENT_END
	stage_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_child(stage_wrap)

	var stage_pill := PanelContainer.new()
	stage_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x231910eb), Color.hex(0x8c6d3fff), 8, 1, 10, 4))
	stage_wrap.add_child(stage_pill)

	_stage_lbl = _make_lbl("مرحله ۱", 11, Color.hex(0xe5c187ff))
	stage_pill.add_child(_stage_lbl)

	# Middle Spacer
	var mid_spacer := Control.new()
	mid_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_vbox.add_child(mid_spacer)

	# BOTTOM BAR
	var bot_bar := HBoxContainer.new()
	bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_bar.add_theme_constant_override("separation", 10)
	main_vbox.add_child(bot_bar)

	# BOTTOM-RIGHT (RTL start): Pedals & Handbrake (LTR internal order)
	var pedal_col := VBoxContainer.new()
	pedal_col.layout_direction = Control.LAYOUT_DIRECTION_LTR
	pedal_col.alignment = BoxContainer.ALIGNMENT_END
	pedal_col.add_theme_constant_override("separation", 4)
	bot_bar.add_child(pedal_col)

	var hb_row := HBoxContainer.new()
	hb_row.alignment = BoxContainer.ALIGNMENT_END
	pedal_col.add_child(hb_row)
	_handbrake_btn = ExplorerGauges.HandbrakeButton.new()
	_handbrake_btn.hold_changed.connect(func(p: bool) -> void: emit_signal("touch_state_changed", "handbrake", p))
	hb_row.add_child(_handbrake_btn)

	var p_row := HBoxContainer.new()
	p_row.alignment = BoxContainer.ALIGNMENT_END
	p_row.add_theme_constant_override("separation", 8)
	pedal_col.add_child(p_row)
	_brake_btn = ExplorerGauges.PedalButton.new(false)
	_brake_btn.hold_changed.connect(func(p: bool) -> void: emit_signal("touch_state_changed", "brake", p))
	p_row.add_child(_brake_btn)

	_gas_btn = ExplorerGauges.PedalButton.new(true)
	_gas_btn.hold_changed.connect(func(p: bool) -> void: emit_signal("touch_state_changed", "gas", p))
	p_row.add_child(_gas_btn)

	# BOTTOM-CENTER: Bronze 4x4 Strip
	var strip_wrap := CenterContainer.new()
	strip_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip_wrap.size_flags_vertical = Control.SIZE_SHRINK_END
	strip_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_bar.add_child(strip_wrap)

	var strip_panel := PanelContainer.new()
	strip_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x231910eb), Color.hex(0x8c6d3fff), 22, 2, 10, 5))
	strip_wrap.add_child(strip_panel)

	var strip_row := HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", 6)
	strip_panel.add_child(strip_row)

	_btn_4l = Button.new()
	_btn_4l.text = "4L سنگین"
	_btn_4l.pressed.connect(func() -> void: emit_signal("toggle_4l_pressed"))
	strip_row.add_child(_btn_4l)

	_btn_diff = Button.new()
	_btn_diff.text = "قفل دیف"
	_btn_diff.pressed.connect(func() -> void: emit_signal("toggle_diff_lock_pressed"))
	strip_row.add_child(_btn_diff)

	_btn_tire = Button.new()
	_btn_tire.text = "باد: عادی"
	_btn_tire.pressed.connect(func() -> void: emit_signal("cycle_tire_pressure_pressed"))
	strip_row.add_child(_btn_tire)

	_btn_recovery = Button.new()
	_btn_recovery.text = "تخته ماسه"
	_btn_recovery.pressed.connect(func() -> void: emit_signal("trigger_recovery_pressed"))
	strip_row.add_child(_btn_recovery)

	# BOTTOM-LEFT (RTL end): Wooden Steering Pads
	var steer_row := HBoxContainer.new()
	steer_row.layout_direction = Control.LAYOUT_DIRECTION_LTR
	steer_row.size_flags_vertical = Control.SIZE_SHRINK_END
	steer_row.add_theme_constant_override("separation", 8)
	bot_bar.add_child(steer_row)

	_left_btn = ExplorerGauges.SteeringPadButton.new(-1)
	_left_btn.hold_changed.connect(func(p: bool) -> void: emit_signal("touch_state_changed", "left", p))
	steer_row.add_child(_left_btn)

	_right_btn = ExplorerGauges.SteeringPadButton.new(1)
	_right_btn.hold_changed.connect(func(p: bool) -> void: emit_signal("touch_state_changed", "right", p))
	steer_row.add_child(_right_btn)


func update_hud(
	hud: GameTypes.HudSnapshot,
	_region_id: String,
	camera_mode: int,
	muted: bool,
	_collected_ids: Array[String],
	_reveal_zones: Array[GameTypes.FogRevealZone],
	has_wp: bool,
	wp: Vector2,
	touch_active: Dictionary
) -> void:
	_gauge.update_hud(hud)

	_surface_lbl.text = hud.surface_name_fa
	_range_lbl.text = "برد ~%.1f km" % hud.range_estimate_km
	_trip_lbl.text = "%.2f / %.1f km" % [hud.distance_traveled_km, hud.total_trip_km]
	_slope_lbl.text = "شیب %d°" % hud.slope_deg
	_coords_lbl.text = "%d, %d" % [hud.x, hud.z]
	var sink_high := 1 if hud.sink_depth > 25 else 0
	if sink_high == 1:
		_susp_lbl.text = "گیرکردن %d٪" % hud.sink_depth
	else:
		_susp_lbl.text = "کمک‌فنر %d٪" % hud.suspension_pct
	if sink_high != _prev_sink_text:
		_prev_sink_text = sink_high
		_susp_lbl.add_theme_color_override("font_color", Color.hex(0xffb59bff) if sink_high == 1 else Color.hex(0xc5a059ff))

	var cardinal := _get_cardinal_label(hud.heading)
	var pin_bearing_deg := 0.0
	var pin_dist_m := 0
	if has_wp:
		var dx := wp.x - float(hud.x)
		var dz := wp.y - float(-hud.z)
		pin_dist_m = int(round(Vector2(dx, dz).length()))
		var abs_az := fposmod(rad_to_deg(atan2(dx, -dz)) + 360.0, 360.0)
		var head_deg := fposmod(-rad_to_deg(hud.heading) + 360.0, 360.0)
		pin_bearing_deg = abs_az - head_deg

	_banner.update_compass(
		hud.heading,
		hud.target_label_fa,
		hud.target_dist_meters,
		float(hud.target_bearing_deg),
		hud.sun_azimuth_deg,
		hud.current_biome_name_fa,
		hud.stage_index,
		cardinal,
		has_wp,
		pin_bearing_deg,
		pin_dist_m
	)
	_stage_lbl.text = "مرحله %d · %s" % [hud.stage_index, hud.current_biome_name_fa]
	_binoculars_overlay.update_state(hud.binoculars_active, hud.heading, cardinal, hud.current_biome_name_fa)
	var st_binoc := 1 if hud.binoculars_active else 0
	if st_binoc != _prev_binoc:
		_prev_binoc = st_binoc
		UiTheme.style_button(
			_binoc_btn,
			Color.hex(0x1f7975ff) if hud.binoculars_active else Color.hex(0x36281cff),
			Color.hex(0x28918cff) if hud.binoculars_active else Color.hex(0x4a3828ff),
			Color.hex(0x83d4cfff) if hud.binoculars_active else Color.hex(0x8c6d3fff),
			Color.WHITE if hud.binoculars_active else Color.hex(0xf5e6ccff),
			8, 1, 11, 10, 5
		)

	if hud.sandstorm_phase == GameTypes.SandstormPhase.WARNING:
		_storm_pill.visible = true
		_storm_lbl.text = "هشدار توفان شن — %d ثانیه" % hud.sandstorm_timer
	elif hud.sandstorm_phase == GameTypes.SandstormPhase.ACTIVE:
		_storm_pill.visible = true
		_storm_lbl.text = "توفان شن فعال (%dث)" % hud.sandstorm_timer
	else:
		_storm_pill.visible = false

	_heat_pill.visible = hud.in_heat_zone

	if hud.toast != null:
		_toast_pill.visible = true
		if hud.toast.id != _prev_toast_id:
			_prev_toast_id = hud.toast.id
			_toast_lbl.text = hud.toast.text_fa
			var bg := Color.hex(0x3b2a12f0)
			var bdr := Color.hex(0xc5a059ff)
			var txt := Color.hex(0xf5e6ccff)
			if hud.toast.tone == "teal":
				bg = Color.hex(0x003735f0)
				bdr = Color.hex(0x83d4cfff)
				txt = Color.hex(0xadfff9ff)
			elif hud.toast.tone == "error":
				bg = Color.hex(0x690005f0)
				bdr = Color.hex(0xffb4abff)
				txt = Color.hex(0xffdad6ff)
			elif hud.toast.tone == "terracotta":
				bg = Color.hex(0x5c1a00f0)
				bdr = Color.hex(0xe85d2aff)
				txt = Color.hex(0xffece6ff)
			_toast_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(bg, bdr, 14, 1, 14, 4))
			_toast_lbl.add_theme_color_override("font_color", txt)
	else:
		_toast_pill.visible = false
		_prev_toast_id = -1

	_cam_btn.text = str(CAMERA_LABELS.get(camera_mode, "عقب"))
	var is_night := hud.time_of_day > 0.78 or hud.time_of_day < 0.2
	_time_btn.text = "شب" if is_night else "روز"
	_mute_btn.text = "بی‌صدا" if muted else "صدا"

	var fuel_pct := (hud.fuel / maxf(1.0, hud.max_fuel)) * 100.0
	var low_fuel := fuel_pct < 24.0
	if hud.sandstorm_phase == GameTypes.SandstormPhase.ACTIVE:
		_vignette.set_state(true, Color(0.72, 0.52, 0.30, 0.35))
	elif low_fuel or hud.is_overheated:
		_vignette.set_state(true, Color(0.73, 0.10, 0.10, 0.32))
	else:
		_vignette.set_state(false, Color.TRANSPARENT)

	var st_4l := 1 if hud.low_range_4l else 0
	if st_4l != _prev_4l:
		_prev_4l = st_4l
		UiTheme.style_button(
			_btn_4l,
			Color.hex(0xb84a1eff) if hud.low_range_4l else Color.hex(0x36281cff),
			Color.hex(0xd45b28ff) if hud.low_range_4l else Color.hex(0x4a3828ff),
			Color.hex(0xf5e6ccff) if hud.low_range_4l else Color.hex(0x5c4422ff),
			Color.WHITE if hud.low_range_4l else Color.hex(0xe0c89fff),
			16, 1, 11, 11, 5
		)
	var st_diff := 1 if hud.diff_lock else 0
	if st_diff != _prev_diff:
		_prev_diff = st_diff
		UiTheme.style_button(
			_btn_diff,
			Color.hex(0x8c6d3fff) if hud.diff_lock else Color.hex(0x36281cff),
			Color.hex(0xa8844aff) if hud.diff_lock else Color.hex(0x4a3828ff),
			Color.hex(0xf5e6ccff) if hud.diff_lock else Color.hex(0x5c4422ff),
			Color.WHITE if hud.diff_lock else Color.hex(0xe0c89fff),
			16, 1, 11, 11, 5
		)
	var tire_lbl: String = str(VehicleSim.get_tire_pressure_modifiers(hud.tire_pressure)["label_fa"])
	_btn_tire.text = "باد: %s" % tire_lbl
	var tire_low := hud.tire_pressure == GameTypes.TirePressureMode.LOW
	var st_tire := 1 if tire_low else 0
	if st_tire != _prev_tire_low:
		_prev_tire_low = st_tire
		UiTheme.style_button(
			_btn_tire,
			Color.hex(0x1f7975ff) if tire_low else Color.hex(0x36281cff),
			Color.hex(0x28918cff) if tire_low else Color.hex(0x4a3828ff),
			Color.hex(0x83d4cfff) if tire_low else Color.hex(0x5c4422ff),
			Color.WHITE if tire_low else Color.hex(0xf5e6ccff),
			16, 1, 11, 11, 5
		)

	_btn_recovery.disabled = hud.recovery_cooldown > 0
	_btn_recovery.text = ("تخته (%dث)" % hud.recovery_cooldown) if hud.recovery_cooldown > 0 else "تخته ماسه"
	var sink_alert := hud.sink_depth > 25 and hud.recovery_cooldown == 0
	var st_sink := 1 if sink_alert else 0
	if st_sink != _prev_sink_alert:
		_prev_sink_alert = st_sink
		UiTheme.style_button(
			_btn_recovery,
			Color.hex(0xe85d2aff) if sink_alert else Color.hex(0x36281cff),
			Color.hex(0xf57342ff) if sink_alert else Color.hex(0x4a3828ff),
			Color.hex(0xfff8f5ff) if sink_alert else Color.hex(0x8c6d3fff),
			Color.WHITE if sink_alert else Color.hex(0xf5e6ccff),
			16, 1, 11, 11, 5
		)

	_gas_btn.set_active_visual(bool(touch_active.get("gas", false)))
	_brake_btn.set_active_visual(bool(touch_active.get("brake", false)))
	_handbrake_btn.set_active_visual(bool(touch_active.get("handbrake", false)))
	_left_btn.set_active_visual(bool(touch_active.get("left", false)))
	_right_btn.set_active_visual(bool(touch_active.get("right", false)))


func _get_cardinal_label(heading_rad: float) -> String:
	var deg := fposmod(-rad_to_deg(heading_rad) + 360.0, 360.0)
	if deg >= 337.5 or deg < 22.5:
		return "ش"
	if deg < 67.5:
		return "ش‌شر"
	if deg < 112.5:
		return "شر"
	if deg < 157.5:
		return "ج‌شر"
	if deg < 202.5:
		return "ج"
	if deg < 247.5:
		return "ج‌غ"
	if deg < 292.5:
		return "غ"
	return "ش‌غ"


func _make_lbl(txt: String, sz: int, col: Color, ltr: bool = false) -> Label:
	var l := Label.new()
	l.text = txt
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ltr:
		l.layout_direction = Control.LAYOUT_DIRECTION_LTR
		l.add_theme_font_override("font", UiTheme.get_mono_font())
	else:
		l.add_theme_font_override("font", UiTheme.get_ui_font())
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	return l


func _make_util_btn(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	UiTheme.style_button(b, Color.hex(0x36281cff), Color.hex(0x4a3828ff), Color.hex(0x8c6d3fff), Color.hex(0xf5e6ccff), 8, 1, 11, 10, 5)
	return b


class _VignetteRect extends Control:
	var _active: bool = false
	var _col: Color = Color.TRANSPARENT

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_state(active: bool, col: Color) -> void:
		if _active != active or _col != col:
			_active = active
			_col = col
			queue_redraw()

	func _draw() -> void:
		if not _active:
			return
		var t := 36.0
		var c := _col
		draw_rect(Rect2(0, 0, size.x, t), c)
		draw_rect(Rect2(0, size.y - t, size.x, t), c)
		draw_rect(Rect2(0, t, t, size.y - 2 * t), c)
		draw_rect(Rect2(size.x - t, t, t, size.y - 2 * t), c)
