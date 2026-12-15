class_name TitleOverlay
extends Control

signal start_requested
signal region_selected(region_id: String)
signal paint_selected(paint_id: String)
signal suspension_updated(cfg: GameTypes.SuspensionConfig)
signal difficulty_selected(diff_mode: int)
signal quality_selected(preset: int)

var _main_card: VBoxContainer
var _routes_sheet: PanelContainer
var _susp_sheet: PanelContainer

var _summary_title: Label
var _summary_dist: Label
var _summary_diff: Label
var _routes_start_btn: Button

var _region_cards: Dictionary = {}
var _paint_buttons: Dictionary = {}
var _preset_buttons: Dictionary = {}
var _stiff_slider: HSlider
var _stiff_val: Label
var _damp_slider: HSlider
var _damp_val: Label
var _height_slider: HSlider
var _height_val: Label
var _surv_btn: Button
var _relax_btn: Button
var _qual_high_btn: Button
var _qual_bal_btn: Button

var _progress: GameTypes.SavedProgress
var _updating_sliders: bool = false


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	_build_ui()


func has_open_sheet() -> bool:
	return _routes_sheet.visible or _susp_sheet.visible


func close_sheets() -> void:
	_routes_sheet.visible = false
	_susp_sheet.visible = false
	_main_card.visible = true


func sync_progress(prog: GameTypes.SavedProgress) -> void:
	_progress = prog
	var region := Regions.get_region(prog.selected_region)
	_summary_title.text = "%s — %s" % [region.name_fa, region.subtitle_fa]
	if prog.best_stage_count > 0:
		_summary_dist.text = "رکورد: %d مرحله · %.1f km" % [prog.best_stage_count, prog.best_total_km]
	else:
		_summary_dist.text = "جهان بی‌نهایت"
	_summary_diff.text = region.difficulty_fa
	_routes_start_btn.text = "شروع اکسپدیشن از %s" % region.name_fa

	for rid in _region_cards.keys():
		var card: Button = _region_cards[rid]
		var sel: bool = (rid == prog.selected_region)
		var bg := Color.hex(0x302822ff) if sel else Color.hex(0x211a14ff)
		var border := Color.hex(0xb84a1eff) if sel else Color.hex(0x57423bff)
		UiTheme.style_button(card, bg, Color.hex(0x3c332dff), border, Color.hex(0xfff8f5ff), 12, 2 if sel else 1, 12, 12, 10)
		var badge: Label = card.get_meta("done_badge")
		badge.visible = prog.completed_regions.has(rid)
		var best_lbl: Label = card.get_meta("best_lbl")
		if prog.best_times_sec.has(rid):
			best_lbl.text = "بهترین: %s" % UiTheme.format_clock(float(prog.best_times_sec[rid]))
			best_lbl.visible = true
		else:
			best_lbl.visible = false

	for pid in _paint_buttons.keys():
		var pbtn: Button = _paint_buttons[pid]
		var active: bool = (pid == prog.paint_finish)
		UiTheme.style_button(
			pbtn,
			Color.hex(0x302822ff) if active else Color.hex(0x211a14ff),
			Color.hex(0x3c332dff),
			Color.hex(0xffb59bff) if active else Color.hex(0x57423bff),
			Color.hex(0xfff8f5ff) if active else Color.hex(0xdfc0b6ff),
			14, 2 if active else 1, 12, 10, 5
		)

	for pr_id in _preset_buttons.keys():
		var pr_btn: Button = _preset_buttons[pr_id]
		var active: bool = (pr_id == prog.suspension.preset)
		UiTheme.style_button(
			pr_btn,
			Color.hex(0x302822ff) if active else Color.hex(0x211a14ff),
			Color.hex(0x3c332dff),
			Color.hex(0xb84a1eff) if active else Color.hex(0x57423bff),
			Color.hex(0xfff8f5ff) if active else Color.hex(0xdfc0b6ff),
			10, 2 if active else 1, 12, 10, 8
		)

	_updating_sliders = true
	_stiff_slider.value = prog.suspension.stiffness
	_damp_slider.value = prog.suspension.damping
	_height_slider.value = prog.suspension.ride_height
	_updating_sliders = false
	_stiff_val.text = "%d%%" % int(round(prog.suspension.stiffness * 100.0))
	_damp_val.text = "%d%%" % int(round(prog.suspension.damping * 100.0))
	_height_val.text = "%d%%" % int(round(prog.suspension.ride_height * 100.0))

	var is_surv := prog.difficulty == GameTypes.DifficultyMode.SURVIVAL
	UiTheme.style_button(
		_surv_btn,
		Color.hex(0x973305ff) if is_surv else Color.hex(0x261e18ff),
		Color.hex(0xb84a1eff),
		Color.hex(0xffb59bff) if is_surv else Color.hex(0x57423bff),
		Color.WHITE if is_surv else Color.hex(0xdfc0b6ff),
		8, 1, 12, 12, 6
	)
	UiTheme.style_button(
		_relax_btn,
		Color.hex(0x005f5cff) if not is_surv else Color.hex(0x261e18ff),
		Color.hex(0x1f7975ff),
		Color.hex(0x83d4cfff) if not is_surv else Color.hex(0x57423bff),
		Color.hex(0xadfff9ff) if not is_surv else Color.hex(0xdfc0b6ff),
		8, 1, 12, 12, 6
	)

	var is_high_q := prog.quality_preset == GameTypes.QualityPreset.HIGH
	UiTheme.style_button(
		_qual_high_btn,
		Color.hex(0x8c6d3fff) if is_high_q else Color.hex(0x261e18ff),
		Color.hex(0xa8844aff),
		Color.hex(0xf5e6ccff) if is_high_q else Color.hex(0x57423bff),
		Color.WHITE if is_high_q else Color.hex(0xdfc0b6ff),
		8, 1, 12, 12, 6
	)
	UiTheme.style_button(
		_qual_bal_btn,
		Color.hex(0x005f5cff) if not is_high_q else Color.hex(0x261e18ff),
		Color.hex(0x1f7975ff),
		Color.hex(0x83d4cfff) if not is_high_q else Color.hex(0x57423bff),
		Color.hex(0xadfff9ff) if not is_high_q else Color.hex(0xdfc0b6ff),
		8, 1, 12, 12, 6
	)


func _build_ui() -> void:
	var outer := MarginContainer.new()
	outer.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("margin_left", 24)
	outer.add_theme_constant_override("margin_right", 24)
	outer.add_theme_constant_override("margin_top", 16)
	outer.add_theme_constant_override("margin_bottom", 12)
	add_child(outer)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(root_vbox)

	var mid_hbox := HBoxContainer.new()
	mid_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(mid_hbox)

	# Main Title Flank (RTL start = right side)
	var center_v := VBoxContainer.new()
	center_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid_hbox.add_child(center_v)

	_main_card = VBoxContainer.new()
	_main_card.custom_minimum_size = Vector2(360, 0)
	_main_card.add_theme_constant_override("separation", 12)
	center_v.add_child(_main_card)

	# Logo Lockup
	var logo_row := HBoxContainer.new()
	logo_row.add_theme_constant_override("separation", 12)
	_main_card.add_child(logo_row)

	var badge := _KavirBadge.new()
	logo_row.add_child(badge)

	var title_col := VBoxContainer.new()
	title_col.add_theme_constant_override("separation", 2)
	logo_row.add_child(title_col)

	var title_line := HBoxContainer.new()
	title_line.add_theme_constant_override("separation", 8)
	title_col.add_child(title_line)

	var h1 := Label.new()
	h1.text = "کویرنورد"
	h1.add_theme_font_override("font", UiTheme.get_ui_font())
	h1.add_theme_font_size_override("font_size", 34)
	h1.add_theme_color_override("font_color", Color.hex(0xfff8f5ff))
	h1.add_theme_color_override("font_shadow_color", Color.hex(0x130d08e6))
	h1.add_theme_constant_override("shadow_offset_y", 2)
	title_line.add_child(h1)

	var tag_4x4 := Label.new()
	tag_4x4.text = "4×4"
	tag_4x4.layout_direction = Control.LAYOUT_DIRECTION_LTR
	tag_4x4.add_theme_font_override("font", UiTheme.get_mono_font())
	tag_4x4.add_theme_font_size_override("font_size", 12)
	tag_4x4.add_theme_color_override("font_color", Color.hex(0x83d4cfff))
	title_line.add_child(tag_4x4)

	var sub_lbl := Label.new()
	sub_lbl.text = "بقا و ماجراجویی ۴×۴ در کویرهای ایران"
	sub_lbl.add_theme_font_override("font", UiTheme.get_ui_font())
	sub_lbl.add_theme_font_size_override("font_size", 13)
	sub_lbl.add_theme_color_override("font_color", Color.hex(0xefe0d6ff))
	title_col.add_child(sub_lbl)

	# Selected Route Summary
	var sum_panel := PanelContainer.new()
	sum_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x19120cdb), Color.hex(0xdfc0b638), 12, 1, 14, 10))
	_main_card.add_child(sum_panel)

	var sum_hbox := HBoxContainer.new()
	sum_hbox.add_theme_constant_override("separation", 10)
	sum_panel.add_child(sum_hbox)

	var sum_right := VBoxContainer.new()
	sum_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sum_hbox.add_child(sum_right)

	var sum_kicker := Label.new()
	sum_kicker.text = "مسیر انتخاب‌شده"
	sum_kicker.add_theme_font_override("font", UiTheme.get_ui_font())
	sum_kicker.add_theme_font_size_override("font_size", 11)
	sum_kicker.add_theme_color_override("font_color", Color.hex(0xe5c187ff))
	sum_right.add_child(sum_kicker)

	_summary_title = Label.new()
	_summary_title.add_theme_font_override("font", UiTheme.get_ui_font())
	_summary_title.add_theme_font_size_override("font_size", 14)
	_summary_title.add_theme_color_override("font_color", Color.hex(0xfff8f5ff))
	sum_right.add_child(_summary_title)

	var sum_left := VBoxContainer.new()
	sum_hbox.add_child(sum_left)

	_summary_dist = Label.new()
	_summary_dist.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_summary_dist.add_theme_font_override("font", UiTheme.get_mono_font())
	_summary_dist.add_theme_font_size_override("font_size", 12)
	_summary_dist.add_theme_color_override("font_color", Color.hex(0x83d4cfff))
	sum_left.add_child(_summary_dist)

	_summary_diff = Label.new()
	_summary_diff.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_summary_diff.add_theme_font_override("font", UiTheme.get_ui_font())
	_summary_diff.add_theme_font_size_override("font_size", 10)
	_summary_diff.add_theme_color_override("font_color", Color.hex(0xdfc0b6ff))
	sum_left.add_child(_summary_diff)

	# Action Buttons
	var start_btn := Button.new()
	start_btn.text = "شروع سفر  [Enter]"
	UiTheme.style_button(start_btn, Color.hex(0x973305ff), Color.hex(0xb84a1eff), Color.hex(0xffb59b55), Color.WHITE, 12, 1, 16, 18, 12)
	start_btn.pressed.connect(func() -> void: emit_signal("start_requested"))
	_main_card.add_child(start_btn)

	var sec_grid := HBoxContainer.new()
	sec_grid.add_theme_constant_override("separation", 8)
	_main_card.add_child(sec_grid)

	var routes_btn := Button.new()
	routes_btn.text = "انتخاب مسیر"
	routes_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button(routes_btn, Color.hex(0x19120cdb), Color.hex(0x302822ee), Color.hex(0xdfc0b638), Color.hex(0xfff8f5ff), 12, 1, 13, 12, 10)
	routes_btn.pressed.connect(func() -> void:
		_main_card.visible = false
		_routes_sheet.visible = true
	)
	sec_grid.add_child(routes_btn)

	var susp_btn := Button.new()
	susp_btn.text = "تنظیم کمک‌فنر"
	susp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.style_button(susp_btn, Color.hex(0x19120cdb), Color.hex(0x302822ee), Color.hex(0xdfc0b638), Color.hex(0xfff8f5ff), 12, 1, 13, 12, 10)
	susp_btn.pressed.connect(func() -> void:
		_main_card.visible = false
		_susp_sheet.visible = true
	)
	sec_grid.add_child(susp_btn)

	# Fuel Instruction
	var tip_panel := PanelContainer.new()
	tip_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x19120cc8), Color.hex(0x57423bcc), 12, 1, 12, 8))
	var tip_lbl := Label.new()
	tip_lbl.text = "قوطی‌های فیروزه‌ای سوخت‌اند؛ به سمتشان برو و پیش از تمام‌شدن بنزین به مقصد برس."
	tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_lbl.add_theme_font_override("font", UiTheme.get_ui_font())
	tip_lbl.add_theme_font_size_override("font_size", 11)
	tip_lbl.add_theme_color_override("font_color", Color.hex(0xefe0d6ff))
	tip_panel.add_child(tip_lbl)
	_main_card.add_child(tip_panel)

	# Routes & Paint Sheet + Suspension Sheet
	_build_routes_sheet(center_v)
	_build_suspension_sheet(center_v)

	# Bottom control hint bar
	var hint_center := CenterContainer.new()
	root_vbox.add_child(hint_center)
	var hint_pill := PanelContainer.new()
	hint_pill.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x19120cc8), Color.TRANSPARENT, 16, 0, 14, 4))
	var hint_text := Label.new()
	hint_text.text = "WASD / جهت‌ها رانندگی · Space ترمز دستی · L دنده ۴L · M نقشه کاغذی · Z دوربین شکاری · C زاویه دید · Esc توقف"
	hint_text.add_theme_font_override("font", UiTheme.get_ui_font())
	hint_text.add_theme_font_size_override("font_size", 11)
	hint_text.add_theme_color_override("font_color", Color.hex(0xefe0d6ff))
	hint_pill.add_child(hint_text)
	hint_center.add_child(hint_pill)


func _build_routes_sheet(parent: Control) -> void:
	_routes_sheet = PanelContainer.new()
	_routes_sheet.visible = false
	_routes_sheet.custom_minimum_size = Vector2(680, 0)
	_routes_sheet.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x261e18f5), Color.hex(0x57423bff), 16, 2, 0, 0))
	parent.add_child(_routes_sheet)

	var vbox := VBoxContainer.new()
	_routes_sheet.add_child(vbox)

	var hdr := PanelContainer.new()
	hdr.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 0, 1, 16, 10))
	vbox.add_child(hdr)
	var hbox := HBoxContainer.new()
	hdr.add_child(hbox)
	var htitle := Label.new()
	htitle.text = "انتخاب مسیر کویری و رنگ بدنه"
	htitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	htitle.add_theme_font_override("font", UiTheme.get_ui_font())
	htitle.add_theme_font_size_override("font_size", 15)
	htitle.add_theme_color_override("font_color", Color.hex(0xfff8f5ff))
	hbox.add_child(htitle)
	var back := Button.new()
	back.text = "بازگشت"
	UiTheme.style_button(back, Color.hex(0x302822ff), Color.hex(0x3c332dff), Color.hex(0x57423bff), Color.hex(0xefe0d6ff), 8, 1, 12, 12, 5)
	back.pressed.connect(close_sheets)
	hbox.add_child(back)

	var body_pad := MarginContainer.new()
	body_pad.add_theme_constant_override("margin_left", 14)
	body_pad.add_theme_constant_override("margin_right", 14)
	body_pad.add_theme_constant_override("margin_top", 12)
	body_pad.add_theme_constant_override("margin_bottom", 12)
	vbox.add_child(body_pad)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body_pad.add_child(body)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	body.add_child(grid)

	for reg in Regions.get_all_regions():
		var card := Button.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(305, 118)
		card.pressed.connect(func() -> void: emit_signal("region_selected", reg.id))
		grid.add_child(card)
		_region_cards[reg.id] = card

		var cmargin := MarginContainer.new()
		cmargin.set_anchors_preset(Control.PRESET_FULL_RECT)
		cmargin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cmargin.add_theme_constant_override("margin_left", 10)
		cmargin.add_theme_constant_override("margin_right", 10)
		cmargin.add_theme_constant_override("margin_top", 8)
		cmargin.add_theme_constant_override("margin_bottom", 8)
		card.add_child(cmargin)

		var cv := VBoxContainer.new()
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_theme_constant_override("separation", 4)
		cmargin.add_child(cv)

		var top_r := HBoxContainer.new()
		top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(top_r)

		var rname := Label.new()
		rname.text = reg.name_fa
		rname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rname.add_theme_font_override("font", UiTheme.get_ui_font())
		rname.add_theme_font_size_override("font_size", 14)
		rname.add_theme_color_override("font_color", Color.hex(0xfff8f5ff))
		top_r.add_child(rname)

		var done_b := Label.new()
		done_b.text = "تکمیل‌شده"
		done_b.visible = false
		done_b.add_theme_font_override("font", UiTheme.get_ui_font())
		done_b.add_theme_font_size_override("font_size", 10)
		done_b.add_theme_color_override("font_color", Color.hex(0x83d4cfff))
		top_r.add_child(done_b)
		card.set_meta("done_badge", done_b)

		var diff_b := Label.new()
		diff_b.text = "  %s" % reg.difficulty_fa
		diff_b.add_theme_font_override("font", UiTheme.get_ui_font())
		diff_b.add_theme_font_size_override("font_size", 10)
		diff_b.add_theme_color_override("font_color", Color.hex(0xe5c187ff))
		top_r.add_child(diff_b)

		var rsub := Label.new()
		rsub.text = reg.subtitle_fa
		rsub.add_theme_font_override("font", UiTheme.get_ui_font())
		rsub.add_theme_font_size_override("font_size", 11)
		rsub.add_theme_color_override("font_color", Color.hex(0xffb59bff))
		cv.add_child(rsub)

		var rdesc := Label.new()
		rdesc.text = reg.description_fa
		rdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rdesc.max_lines_visible = 2
		rdesc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		rdesc.add_theme_font_override("font", UiTheme.get_ui_font())
		rdesc.add_theme_font_size_override("font_size", 10)
		rdesc.add_theme_color_override("font_color", Color.hex(0xdfc0b6ff))
		cv.add_child(rdesc)

		var bot_r := HBoxContainer.new()
		bot_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(bot_r)
		var rmeta := Label.new()
		rmeta.text = "%.1f km · %d نقطه" % [reg.distance_km, reg.pois.size()]
		rmeta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rmeta.add_theme_font_override("font", UiTheme.get_mono_font())
		rmeta.add_theme_font_size_override("font_size", 11)
		rmeta.add_theme_color_override("font_color", Color.hex(0x83d4cfff))
		bot_r.add_child(rmeta)

		var best_l := Label.new()
		best_l.add_theme_font_override("font", UiTheme.get_mono_font())
		best_l.add_theme_font_size_override("font_size", 11)
		best_l.add_theme_color_override("font_color", Color.hex(0xe5c187ff))
		bot_r.add_child(best_l)
		card.set_meta("best_lbl", best_l)

	# Paint selector
	var paint_row := HBoxContainer.new()
	paint_row.add_theme_constant_override("separation", 8)
	body.add_child(paint_row)

	var paint_lbl := Label.new()
	paint_lbl.text = "رنگ بدنه لندکروزر:"
	paint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paint_lbl.add_theme_font_override("font", UiTheme.get_ui_font())
	paint_lbl.add_theme_font_size_override("font_size", 12)
	paint_lbl.add_theme_color_override("font_color", Color.hex(0xefe0d6ff))
	paint_row.add_child(paint_lbl)

	for p in Regions.get_paint_finishes():
		var pb := Button.new()
		pb.text = "● %s" % p.name_fa
		pb.pressed.connect(func() -> void: emit_signal("paint_selected", p.id))
		paint_row.add_child(pb)
		_paint_buttons[p.id] = pb

	# Footer
	var ftr := PanelContainer.new()
	ftr.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 0, 1, 16, 10))
	vbox.add_child(ftr)
	var fbox := HBoxContainer.new()
	fbox.alignment = BoxContainer.ALIGNMENT_END
	ftr.add_child(fbox)

	_routes_start_btn = Button.new()
	UiTheme.style_button(_routes_start_btn, Color.hex(0x973305ff), Color.hex(0xb84a1eff), Color.hex(0xffb59b55), Color.WHITE, 10, 1, 13, 18, 8)
	_routes_start_btn.pressed.connect(func() -> void: emit_signal("start_requested"))
	fbox.add_child(_routes_start_btn)


func _build_suspension_sheet(parent: Control) -> void:
	_susp_sheet = PanelContainer.new()
	_susp_sheet.visible = false
	_susp_sheet.custom_minimum_size = Vector2(580, 0)
	_susp_sheet.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x261e18f5), Color.hex(0x57423bff), 16, 2, 0, 0))
	parent.add_child(_susp_sheet)

	var vbox := VBoxContainer.new()
	_susp_sheet.add_child(vbox)

	var hdr := PanelContainer.new()
	hdr.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 0, 1, 16, 10))
	vbox.add_child(hdr)
	var hbox := HBoxContainer.new()
	hdr.add_child(hbox)
	var htitle := Label.new()
	htitle.text = "تنظیم کمک‌فنر و حالت بقا"
	htitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	htitle.add_theme_font_override("font", UiTheme.get_ui_font())
	htitle.add_theme_font_size_override("font_size", 15)
	htitle.add_theme_color_override("font_color", Color.hex(0xfff8f5ff))
	hbox.add_child(htitle)
	var ok_btn := Button.new()
	ok_btn.text = "تأیید و بازگشت"
	UiTheme.style_button(ok_btn, Color.hex(0x302822ff), Color.hex(0x3c332dff), Color.hex(0x57423bff), Color.hex(0xefe0d6ff), 8, 1, 12, 12, 5)
	ok_btn.pressed.connect(close_sheets)
	hbox.add_child(ok_btn)

	var body_pad := MarginContainer.new()
	body_pad.add_theme_constant_override("margin_left", 14)
	body_pad.add_theme_constant_override("margin_right", 14)
	body_pad.add_theme_constant_override("margin_top", 12)
	body_pad.add_theme_constant_override("margin_bottom", 14)
	vbox.add_child(body_pad)

	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body_pad.add_child(body)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	body.add_child(preset_row)

	for pid in ["soft", "balanced", "firm"]:
		var item: Dictionary = Regions.get_suspension_preset(pid)
		var pb := Button.new()
		pb.text = str(item["name_fa"])
		pb.tooltip_text = str(item["hint_fa"])
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(func() -> void:
			var cfg := (Regions.get_suspension_preset(pid)["config"] as GameTypes.SuspensionConfig).duplicate_cfg()
			emit_signal("suspension_updated", cfg)
		)
		preset_row.add_child(pb)
		_preset_buttons[pid] = pb

	var sliders_panel := PanelContainer.new()
	sliders_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 12, 1, 12, 12))
	body.add_child(sliders_panel)

	var s_grid := HBoxContainer.new()
	s_grid.add_theme_constant_override("separation", 14)
	sliders_panel.add_child(s_grid)

	var s1 := _make_slider_col("سختی فنر", 0.6, 1.5, 0.05)
	_stiff_slider = s1["slider"]
	_stiff_val = s1["val"]
	s_grid.add_child(s1["box"])
	_stiff_slider.value_changed.connect(_on_slider_changed)

	var s2 := _make_slider_col("دمپینگ (میرایی)", 0.6, 1.5, 0.05)
	_damp_slider = s2["slider"]
	_damp_val = s2["val"]
	s_grid.add_child(s2["box"])
	_damp_slider.value_changed.connect(_on_slider_changed)

	var s3 := _make_slider_col("ارتفاع شاسی", 0.85, 1.25, 0.05)
	_height_slider = s3["slider"]
	_height_val = s3["val"]
	s_grid.add_child(s3["box"])
	_height_slider.value_changed.connect(_on_slider_changed)

	var diff_panel := PanelContainer.new()
	diff_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 12, 1, 12, 10))
	body.add_child(diff_panel)

	var d_row := HBoxContainer.new()
	d_row.add_theme_constant_override("separation", 12)
	diff_panel.add_child(d_row)

	var d_info := VBoxContainer.new()
	d_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_row.add_child(d_info)

	var d_t := Label.new()
	d_t.text = "حالت سختی بقا"
	d_t.add_theme_font_override("font", UiTheme.get_ui_font())
	d_t.add_theme_font_size_override("font_size", 12)
	d_t.add_theme_color_override("font_color", Color.hex(0xfff8f5ff))
	d_info.add_child(d_t)

	var d_s := Label.new()
	d_s.text = "در حالت آسان مصرف سوخت، غرق‌شدن ماسه و توفان شن ملایم‌تر است."
	d_s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d_s.add_theme_font_override("font", UiTheme.get_ui_font())
	d_s.add_theme_font_size_override("font_size", 11)
	d_s.add_theme_color_override("font_color", Color.hex(0xdfc0b6ff))
	d_info.add_child(d_s)

	_surv_btn = Button.new()
	_surv_btn.text = "بقا (واقع‌گرایانه)"
	_surv_btn.pressed.connect(func() -> void: emit_signal("difficulty_selected", GameTypes.DifficultyMode.SURVIVAL))
	d_row.add_child(_surv_btn)

	_relax_btn = Button.new()
	_relax_btn.text = "حالت آسان"
	_relax_btn.pressed.connect(func() -> void: emit_signal("difficulty_selected", GameTypes.DifficultyMode.RELAXED))
	d_row.add_child(_relax_btn)

	var qual_panel := PanelContainer.new()
	qual_panel.add_theme_stylebox_override("panel", UiTheme.make_panel_style(Color.hex(0x211a14ff), Color.hex(0x57423bff), 12, 1, 12, 10))
	body.add_child(qual_panel)

	var q_row := HBoxContainer.new()
	q_row.add_theme_constant_override("separation", 12)
	qual_panel.add_child(q_row)

	var q_info := VBoxContainer.new()
	q_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q_row.add_child(q_info)

	var q_t := Label.new()
	q_t.text = "کیفیت بصری و برد افق دسکتاپ"
	q_t.add_theme_font_override("font", UiTheme.get_ui_font())
	q_t.add_theme_font_size_override("font_size", 12)
	q_t.add_theme_color_override("font_color", Color.hex(0xfff8f5ff))
	q_info.add_child(q_t)

	var q_s := Label.new()
	q_s.text = "بالا: افق ۳٫۸ کیلومتر و پراپ کامل · متعادل: افق ۲٫۵ کیلومتر با نرخ فریم پایدار"
	q_s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	q_s.add_theme_font_override("font", UiTheme.get_ui_font())
	q_s.add_theme_font_size_override("font_size", 11)
	q_s.add_theme_color_override("font_color", Color.hex(0xdfc0b6ff))
	q_info.add_child(q_s)

	_qual_high_btn = Button.new()
	_qual_high_btn.text = "بالا (۳٫۸ km)"
	_qual_high_btn.pressed.connect(func() -> void: emit_signal("quality_selected", GameTypes.QualityPreset.HIGH))
	q_row.add_child(_qual_high_btn)

	_qual_bal_btn = Button.new()
	_qual_bal_btn.text = "متعادل (۲٫۵ km)"
	_qual_bal_btn.pressed.connect(func() -> void: emit_signal("quality_selected", GameTypes.QualityPreset.BALANCED))
	q_row.add_child(_qual_bal_btn)


func _make_slider_col(label_fa: String, min_v: float, max_v: float, step_v: float) -> Dictionary:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)

	var row := HBoxContainer.new()
	box.add_child(row)
	var lbl := Label.new()
	lbl.text = label_fa
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_override("font", UiTheme.get_ui_font())
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color.hex(0xefe0d6ff))
	row.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.add_theme_font_override("font", UiTheme.get_mono_font())
	val_lbl.add_theme_font_size_override("font_size", 11)
	val_lbl.add_theme_color_override("font_color", Color.hex(0xe5c187ff))
	row.add_child(val_lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.layout_direction = Control.LAYOUT_DIRECTION_LTR
	box.add_child(slider)
	return {"box": box, "slider": slider, "val": val_lbl}


func _on_slider_changed(_val: float) -> void:
	if _updating_sliders or _progress == null:
		return
	var cfg := _progress.suspension.duplicate_cfg()
	cfg.stiffness = _stiff_slider.value
	cfg.damping = _damp_slider.value
	cfg.ride_height = _height_slider.value
	emit_signal("suspension_updated", cfg)


class _KavirBadge extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(56, 56)

	func _draw() -> void:
		var c := Vector2(28, 28)
		draw_circle(c, 26, Color.hex(0x211a14ff))
		draw_arc(c, 26, 0.0, TAU, 36, Color.hex(0xe5c187ff), 2.0, true)
		draw_arc(c, 20, 0.0, TAU, 28, Color.hex(0xb84a1eff), 1.4, true)
		draw_circle(Vector2(36, 18), 5.5, Color.hex(0xffb59bff))
		var dune1 := PackedVector2Array([Vector2(8, 36), Vector2(20, 26), Vector2(32, 34), Vector2(48, 32), Vector2(46, 44), Vector2(28, 50), Vector2(12, 45)])
		draw_colored_polygon(dune1, Color.hex(0xb84a1eff))
		var dune2 := PackedVector2Array([Vector2(11, 41), Vector2(24, 34), Vector2(38, 39), Vector2(48, 38), Vector2(43, 47), Vector2(28, 51), Vector2(15, 47)])
		draw_colored_polygon(dune2, Color.hex(0x755a2aff))
		var needle := PackedVector2Array([Vector2(28, 6), Vector2(31, 14), Vector2(28, 12), Vector2(25, 14)])
		draw_colored_polygon(needle, Color.hex(0x83d4cfff))
