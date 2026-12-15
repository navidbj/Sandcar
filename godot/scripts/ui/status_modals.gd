class_name StatusModals
extends Control

signal resume_pressed
signal restart_pressed
signal return_title_pressed
signal next_region_pressed(next_id: String)

var _pause_backdrop: Control
var _pause_region_lbl: Label

var _outcome_backdrop: Control
var _outcome_kicker: Label
var _outcome_title: Label
var _stat1_title: Label
var _stat1_val: Label
var _stat2_title: Label
var _stat2_val: Label
var _stat3_title: Label
var _stat3_val: Label
var _outcome_primary_btn: Button

var _current_is_win: bool = false
var _next_region_id: String = "lut"


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	visible = false
	_build_ui()


func show_pause(region_name_fa: String) -> void:
	_pause_region_lbl.text = region_name_fa
	_pause_backdrop.visible = true
	_outcome_backdrop.visible = false
	visible = true


func show_outcome(
	summary: GameTypes.RunSummary,
	stages_completed: int = 0,
	discovered_biomes_count: int = 1
) -> void:
	_current_is_win = (summary.outcome == "victory")
	var regions := Regions.get_all_regions()
	var idx := 0
	for i in range(regions.size()):
		if regions[i].id == summary.region_id:
			idx = i
			break
	var next_reg := regions[(idx + 1) % regions.size()]
	_next_region_id = next_reg.id

	if _current_is_win:
		_outcome_kicker.text = "اکسپدیشن موفق · رکورد جدید!" if summary.is_new_best else "اکسپدیشن با موفقیت به پایان رسید"
		_outcome_kicker.add_theme_color_override("font_color", Color.hex(0x83d4cfff))
		_outcome_title.text = "فتح %s" % summary.region_name_fa
		_stat2_title.text = "سوخت باقی‌مانده"
		_stat2_val.text = "%d L" % int(round(summary.fuel_remaining))
		_stat3_title.text = "سلامت بدنه"
		_stat3_val.text = "%d%%" % int(round(summary.hull_remaining))
		_outcome_primary_btn.text = "مسیر بعدی: %s" % next_reg.name_fa
	else:
		var reason_txt := "خسارت شدید به شاسی خودرو" if summary.fail_reason == "damage" else "سوخت خودرو در میانه کویر تمام شد"
		if summary.is_new_best:
			reason_txt += " · رکورد جدید!"
		_outcome_kicker.text = reason_txt
		_outcome_kicker.add_theme_color_override("font_color", Color.hex(0xffb4abff))
		_outcome_title.text = "پایان اکسپدیشن در کویر"
		_stat2_title.text = "مراحل / زیست‌بوم"
		_stat2_val.text = "%d / %d" % [stages_completed, discovered_biomes_count]
		_stat3_title.text = "مسافت کل طی‌شده"
		_stat3_val.text = "%.2f km" % summary.distance_traveled_km
		_outcome_primary_btn.text = "تلاش مجدد"

	_stat1_title.text = "زمان سفر"
	_stat1_val.text = UiTheme.format_clock(summary.elapsed_sec)

	_pause_backdrop.visible = false
	_outcome_backdrop.visible = true
	visible = true


func hide_all() -> void:
	_pause_backdrop.visible = false
	_outcome_backdrop.visible = false
	visible = false


func _build_ui() -> void:
	# PAUSE MODAL
	_pause_backdrop = ColorRect.new()
	_pause_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop.color = Color.hex(0x130d08cc)
	_pause_backdrop.visible = false
	add_child(_pause_backdrop)

	var p_center := CenterContainer.new()
	p_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_backdrop.add_child(p_center)

	var p_panel := PanelContainer.new()
	p_panel.custom_minimum_size = Vector2(360, 0)
	p_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x261e18ff), Color.hex(0x57423bff), 16, 2, 20, 20))
	p_center.add_child(p_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 12)
	p_panel.add_child(pv)

	var p_kicker := Label.new()
	p_kicker.text = "توقف موقت"
	p_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_kicker.add_theme_font_override("font", UiTheme.get_ui_font())
	p_kicker.add_theme_font_size_override("font_size", 12)
	p_kicker.add_theme_color_override("font_color", Color.hex(0xe5c187ff))
	pv.add_child(p_kicker)

	_pause_region_lbl = Label.new()
	_pause_region_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_region_lbl.add_theme_font_override("font", UiTheme.get_ui_font())
	_pause_region_lbl.add_theme_font_size_override("font_size", 20)
	_pause_region_lbl.add_theme_color_override("font_color", Color.hex(0xfff8f5ff))
	pv.add_child(_pause_region_lbl)

	var resume_btn := Button.new()
	resume_btn.text = "ادامه رانندگی"
	UiTheme.style_button(resume_btn, Color.hex(0x973305ff), Color.hex(0xb84a1eff), Color.hex(0xffb59b55), Color.WHITE, 12, 1, 14, 14, 10)
	resume_btn.pressed.connect(func() -> void: emit_signal("resume_pressed"))
	pv.add_child(resume_btn)

	var restart_btn := Button.new()
	restart_btn.text = "شروع مجدد مسیر"
	UiTheme.style_button(restart_btn, Color.hex(0x302822ff), Color.hex(0x3c332dff), Color.hex(0x57423bff), Color.hex(0xefe0d6ff), 12, 1, 13, 14, 10)
	restart_btn.pressed.connect(func() -> void: emit_signal("restart_pressed"))
	pv.add_child(restart_btn)

	var title_btn := Button.new()
	title_btn.text = "بازگشت به منوی اصلی"
	UiTheme.style_button(title_btn, Color.hex(0x211a14ff), Color.hex(0x302822ff), Color.hex(0x57423bff), Color.hex(0xdfc0b6ff), 12, 1, 13, 14, 10)
	title_btn.pressed.connect(func() -> void: emit_signal("return_title_pressed"))
	pv.add_child(title_btn)

	# OUTCOME MODAL
	_outcome_backdrop = ColorRect.new()
	_outcome_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_outcome_backdrop.color = Color.hex(0x130d08d6)
	_outcome_backdrop.visible = false
	add_child(_outcome_backdrop)

	var o_center := CenterContainer.new()
	o_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_outcome_backdrop.add_child(o_center)

	var o_panel := PanelContainer.new()
	o_panel.custom_minimum_size = Vector2(440, 0)
	o_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x261e18ff), Color.hex(0x57423bff), 16, 2, 20, 20))
	o_center.add_child(o_panel)

	var ov := VBoxContainer.new()
	ov.add_theme_constant_override("separation", 14)
	o_panel.add_child(ov)

	_outcome_kicker = Label.new()
	_outcome_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_kicker.add_theme_font_override("font", UiTheme.get_ui_font())
	_outcome_kicker.add_theme_font_size_override("font_size", 12)
	ov.add_child(_outcome_kicker)

	_outcome_title = Label.new()
	_outcome_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_title.add_theme_font_override("font", UiTheme.get_ui_font())
	_outcome_title.add_theme_font_size_override("font_size", 22)
	_outcome_title.add_theme_color_override("font_color", Color.hex(0xfff8f5ff))
	ov.add_child(_outcome_title)

	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 8)
	ov.add_child(stats_row)

	var t1 := _make_stat_tile(Color.hex(0xfff8f5ff))
	_stat1_title = t1["title"]
	_stat1_val = t1["val"]
	stats_row.add_child(t1["panel"])

	var t2 := _make_stat_tile(Color.hex(0x83d4cfff))
	_stat2_title = t2["title"]
	_stat2_val = t2["val"]
	stats_row.add_child(t2["panel"])

	var t3 := _make_stat_tile(Color.hex(0xe5c187ff))
	_stat3_title = t3["title"]
	_stat3_val = t3["val"]
	stats_row.add_child(t3["panel"])

	_outcome_primary_btn = Button.new()
	UiTheme.style_button(_outcome_primary_btn, Color.hex(0x973305ff), Color.hex(0xb84a1eff), Color.hex(0xffb59b55), Color.WHITE, 12, 1, 14, 16, 10)
	_outcome_primary_btn.pressed.connect(func() -> void:
		if _current_is_win:
			emit_signal("next_region_pressed", _next_region_id)
		else:
			emit_signal("restart_pressed")
	)
	ov.add_child(_outcome_primary_btn)

	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 8)
	ov.add_child(bot_row)

	var retry_btn := Button.new()
	retry_btn.text = "تکرار همین مسیر"
	retry_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button(retry_btn, Color.hex(0x302822ff), Color.hex(0x3c332dff), Color.hex(0x57423bff), Color.hex(0xefe0d6ff), 10, 1, 12, 12, 8)
	retry_btn.pressed.connect(func() -> void: emit_signal("restart_pressed"))
	bot_row.add_child(retry_btn)

	var menu_btn := Button.new()
	menu_btn.text = "منوی اصلی"
	menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button(menu_btn, Color.hex(0x211a14ff), Color.hex(0x302822ff), Color.hex(0x57423bff), Color.hex(0xdfc0b6ff), 10, 1, 12, 12, 8)
	menu_btn.pressed.connect(func() -> void: emit_signal("return_title_pressed"))
	bot_row.add_child(menu_btn)


func _make_stat_tile(val_col: Color) -> Dictionary:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 12, 1, 8, 10))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var tl := Label.new()
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_override("font", UiTheme.get_ui_font())
	tl.add_theme_font_size_override("font_size", 10)
	tl.add_theme_color_override("font_color", Color.hex(0xdfc0b6ff))
	v.add_child(tl)
	var vl := Label.new()
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vl.add_theme_font_override("font", UiTheme.get_mono_font())
	vl.add_theme_font_size_override("font_size", 16)
	vl.add_theme_color_override("font_color", val_col)
	v.add_child(vl)
	return {"panel": p, "title": tl, "val": vl}
