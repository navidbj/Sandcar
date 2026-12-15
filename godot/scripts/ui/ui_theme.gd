class_name UiTheme
extends RefCounted

static var _ui_font: SystemFont
static var _mono_font: SystemFont
static var _theme: Theme


static func get_ui_font() -> Font:
	if _ui_font == null:
		_ui_font = SystemFont.new()
		_ui_font.font_names = PackedStringArray(["Vazirmatn", "Tahoma", "Segoe UI", "Arial"])
	return _ui_font


static func get_mono_font() -> Font:
	if _mono_font == null:
		_mono_font = SystemFont.new()
		_mono_font.font_names = PackedStringArray(["JetBrains Mono", "Consolas", "Tahoma", "Arial"])
	return _mono_font


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font = get_ui_font()
	_theme.default_font_size = 14
	return _theme


static func make_panel_style(
	bg_color: Color,
	border_color: Color,
	radius: int = 12,
	border_w: int = 1,
	pad_h: int = 12,
	pad_v: int = 8
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func style_button(
	btn: Button,
	normal_bg: Color,
	hover_bg: Color,
	border_col: Color,
	text_col: Color,
	radius: int = 10,
	border_w: int = 1,
	font_size: int = 13,
	pad_h: int = 12,
	pad_v: int = 7
) -> void:
	var n := make_panel_style(normal_bg, border_col, radius, border_w, pad_h, pad_v)
	var h := make_panel_style(hover_bg, border_col.lightened(0.2), radius, border_w, pad_h, pad_v)
	var p := make_panel_style(hover_bg.darkened(0.1), border_col.lightened(0.3), radius, border_w, pad_h, pad_v)
	var d := make_panel_style(Color.hex(0x1a130cff), Color.hex(0x3b2a12ff), radius, border_w, pad_h, pad_v)
	btn.add_theme_stylebox_override("normal", n)
	btn.add_theme_stylebox_override("hover", h)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_stylebox_override("disabled", d)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_color_override("font_disabled_color", Color.hex(0x8c6d3f99))
	btn.add_theme_font_override("font", get_ui_font())
	btn.add_theme_font_size_override("font_size", font_size)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func format_clock(sec: float) -> String:
	var total := maxi(0, int(floor(sec)))
	var m := total / 60
	var s := total % 60
	return "%d:%02d" % [m, s]
