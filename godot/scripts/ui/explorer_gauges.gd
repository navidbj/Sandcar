class_name ExplorerGauges
extends RefCounted


class ParchmentBanner extends Control:
	var target_label_fa: String = "مقصد"
	var target_dist_meters: int = 1580
	var cardinal_label: String = "ش"
	var heading_deg: float = 0.0
	var target_bearing_deg: float = 0.0
	var sun_azimuth_deg: float = 120.0
	var biome_name_fa: String = "دشت کویر"
	var stage_index: int = 1
	var has_pin: bool = false
	var pin_bearing_deg: float = 0.0
	var pin_dist_meters: int = 0
	var bearing_pct: float = 50.0

	func _init() -> void:
		custom_minimum_size = Vector2(440, 76)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func update_data(label_fa: String, dist_m: int, cardinal: String, b_pct: float) -> void:
		target_label_fa = label_fa
		target_dist_meters = dist_m
		cardinal_label = cardinal
		bearing_pct = b_pct
		target_bearing_deg = -((b_pct - 50.0) / 44.0) * 90.0
		queue_redraw()

	func update_compass(
		p_heading_rad: float,
		p_target_label_fa: String,
		p_target_dist_m: int,
		p_target_bearing_deg: float,
		p_sun_azimuth_deg: float,
		p_biome_name_fa: String,
		p_stage_index: int,
		p_cardinal: String,
		p_has_pin: bool = false,
		p_pin_bearing_deg: float = 0.0,
		p_pin_dist_m: int = 0
	) -> void:
		heading_deg = fposmod(-rad_to_deg(p_heading_rad) + 360.0, 360.0)
		target_label_fa = p_target_label_fa
		target_dist_meters = p_target_dist_m
		target_bearing_deg = p_target_bearing_deg
		sun_azimuth_deg = fposmod(p_sun_azimuth_deg, 360.0)
		biome_name_fa = p_biome_name_fa
		stage_index = maxi(1, p_stage_index)
		cardinal_label = p_cardinal
		has_pin = p_has_pin
		pin_bearing_deg = p_pin_bearing_deg
		pin_dist_meters = p_pin_dist_m
		queue_redraw()

	func _wrap_angle_180(deg: float) -> float:
		var d := fposmod(deg + 180.0, 360.0) - 180.0
		return d

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var sx := w / 460.0
		var sy := h / 82.0

		# Worn parchment polygon
		var pts := PackedVector2Array([
			Vector2(14 * sx, 6 * sy),
			Vector2(115 * sx, 8 * sy),
			Vector2(230 * sx, 5 * sy),
			Vector2(345 * sx, 8 * sy),
			Vector2(446 * sx, 6 * sy),
			Vector2(453 * sx, 40 * sy),
			Vector2(444 * sx, 74 * sy),
			Vector2(230 * sx, 77 * sy),
			Vector2(14 * sx, 74 * sy),
			Vector2(6 * sx, 41 * sy),
		])
		draw_colored_polygon(pts, Color.hex(0xb3884fff))
		var inner_pts := PackedVector2Array([
			Vector2(18 * sx, 11 * sy),
			Vector2(442 * sx, 11 * sy),
			Vector2(445 * sx, 41 * sy),
			Vector2(440 * sx, 69 * sy),
			Vector2(18 * sx, 69 * sy),
			Vector2(12 * sx, 41 * sy),
		])
		draw_colored_polygon(inner_pts, Color.hex(0xc49c60ff))
		var border := pts.duplicate()
		border.append(pts[0])
		draw_polyline(border, Color.hex(0x4a3214ff), 2.4, true)

		var font := UiTheme.get_ui_font()
		var mono := UiTheme.get_mono_font()

		# Top info bar: Stage + Biome on right, Heading badge + Target dist on left
		var dist_text := ("%.2f km" % (float(target_dist_meters) / 1000.0)) if target_dist_meters >= 1000 else ("%d m" % target_dist_meters)

		# Degree + cardinal badge (left)
		var badge_rect := Rect2(22 * sx, 14 * sy, 68 * sx, 18 * sy)
		draw_rect(badge_rect, Color.hex(0x3b2a12ff), true)
		draw_rect(badge_rect, Color.hex(0xc5a059aa), false, 1.0)
		draw_string(mono, Vector2(24 * sx, 27 * sy), "%03d° %s" % [int(round(heading_deg)) % 360, cardinal_label], HORIZONTAL_ALIGNMENT_CENTER, 64 * sx, 10, Color.hex(0xf5e6ccff))

		# Target distance pill
		var dist_rect := Rect2(95 * sx, 14 * sy, 74 * sx, 18 * sy)
		draw_rect(dist_rect, Color.hex(0xf5e6cccc), true)
		draw_string(mono, Vector2(95 * sx, 27 * sy), dist_text, HORIZONTAL_ALIGNMENT_CENTER, 74 * sx, 10, Color.hex(0x211408ff))

		# Target & Biome label (right)
		var right_title := "م%d · %s ← %s" % [stage_index, biome_name_fa, target_label_fa]
		draw_string(font, Vector2(174 * sx, 27 * sy), right_title, HORIZONTAL_ALIGNMENT_RIGHT, 260 * sx, 11, Color.hex(0x211408ff))

		# Compass Ribbon Track
		var track_l := 32.0 * sx
		var track_r := 428.0 * sx
		var track_w := track_r - track_l
		var track_y := 54.0 * sy
		var fov_half := 75.0 # +-75 deg visible on ribbon

		draw_rect(Rect2(track_l, track_y - 11.0 * sy, track_w, 22.0 * sy), Color.hex(0xab8248aa), true)
		draw_line(Vector2(track_l, track_y), Vector2(track_r, track_y), Color.hex(0x4a321499), 1.6, true)

		# Degree ticks every 15 deg, cardinals every 45 deg
		var cardinals := {
			0: "ش",
			45: "ش‌شر",
			90: "شر",
			135: "ج‌شر",
			180: "ج",
			225: "ج‌غ",
			270: "غ",
			315: "ش‌غ",
		}
		for deg_tick in range(0, 360, 15):
			var rel := _wrap_angle_180(float(deg_tick) - heading_deg)
			if absf(rel) > fov_half:
				continue
			var tx := track_l + (0.5 + rel / (2.0 * fov_half)) * track_w
			var is_cardinal := (deg_tick % 45) == 0
			var tick_h := 6.5 * sy if is_cardinal else 3.5 * sy
			draw_line(Vector2(tx, track_y - tick_h), Vector2(tx, track_y + tick_h * 0.5), Color.hex(0x3b260eff), 1.6 if is_cardinal else 1.0, true)
			if is_cardinal:
				var c_lbl: String = str(cardinals.get(deg_tick, ""))
				draw_string(font, Vector2(tx - 16 * sx, track_y + 13 * sy), c_lbl, HORIZONTAL_ALIGNMENT_CENTER, 32 * sx, 10, Color.hex(0x211408ff))

		# Sun Azimuth marker on compass
		var sun_rel := _wrap_angle_180(sun_azimuth_deg - heading_deg)
		if absf(sun_rel) <= fov_half:
			var sun_x := track_l + (0.5 + sun_rel / (2.0 * fov_half)) * track_w
			draw_circle(Vector2(sun_x, track_y - 6.0 * sy), 4.2 * sy, Color.hex(0xffe082ff))
			draw_arc(Vector2(sun_x, track_y - 6.0 * sy), 4.2 * sy, 0.0, TAU, 12, Color.hex(0x8c5a14ff), 1.2, true)

		# Manual Pin marker (teal triangle) if set
		if has_pin:
			var pin_rel := clampf(_wrap_angle_180(pin_bearing_deg), -fov_half, fov_half)
			var px := track_l + (0.5 + pin_rel / (2.0 * fov_half)) * track_w
			var py := track_y - 2.0 * sy
			var p_pts := PackedVector2Array([
				Vector2(px, py + 6 * sy),
				Vector2(px - 5 * sx, py - 5 * sy),
				Vector2(px + 5 * sx, py - 5 * sy),
			])
			draw_colored_polygon(p_pts, Color.hex(0x1f8e88ff))
			var p_b := p_pts.duplicate()
			p_b.append(p_pts[0])
			draw_polyline(p_b, Color.hex(0xfff8f5ff), 1.2, true)

		# Stage Target diamond (terracotta)
		var tgt_rel := clampf(_wrap_angle_180(-target_bearing_deg), -fov_half, fov_half)
		var mx := track_l + (0.5 + tgt_rel / (2.0 * fov_half)) * track_w
		var my := track_y
		var d_pts := PackedVector2Array([
			Vector2(mx, my - 7.5 * sy),
			Vector2(mx + 7.5 * sx, my),
			Vector2(mx, my + 7.5 * sy),
			Vector2(mx - 7.5 * sx, my),
		])
		draw_colored_polygon(d_pts, Color.hex(0xe85d2aff))
		var d_border := d_pts.duplicate()
		d_border.append(d_pts[0])
		draw_polyline(d_border, Color.hex(0xfff8f5ff), 1.5, true)

		# Center lubber needle
		var cx := (track_l + track_r) * 0.5
		draw_line(Vector2(cx, track_y - 12.0 * sy), Vector2(cx, track_y + 11.0 * sy), Color.hex(0x973305ff), 2.2, true)


class BinocularsOverlay extends Control:
	var azimuth_deg: float = 0.0
	var cardinal_label: String = "ش"
	var biome_name_fa: String = ""

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func update_state(active: bool, p_heading_rad: float, p_cardinal: String, p_biome_fa: String) -> void:
		visible = active
		if active:
			azimuth_deg = fposmod(-rad_to_deg(p_heading_rad) + 360.0, 360.0)
			cardinal_label = p_cardinal
			biome_name_fa = p_biome_fa
			queue_redraw()

	func _draw() -> void:
		if not visible:
			return
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var cy := h * 0.5
		var r := minf(w * 0.27, h * 0.42)
		var sep := r * 0.68

		# Outer dark mask (top/bottom/sides)
		var mask_col := Color(0.03, 0.02, 0.015, 0.88)
		var left_c := Vector2(cx - sep, cy)
		var right_c := Vector2(cx + sep, cy)

		# Draw heavy dark vignette bars around the binocular circles
		var top_h := maxf(0.0, cy - r)
		var bot_y := minf(h, cy + r)
		if top_h > 0.0:
			draw_rect(Rect2(0, 0, w, top_h), mask_col)
		if bot_y < h:
			draw_rect(Rect2(0, bot_y, w, h - bot_y), mask_col)
		var left_w := maxf(0.0, left_c.x - r)
		var right_x := minf(w, right_c.x + r)
		if left_w > 0.0:
			draw_rect(Rect2(0, top_h, left_w, bot_y - top_h), mask_col)
		if right_x < w:
			draw_rect(Rect2(right_x, top_h, w - right_x, bot_y - top_h), mask_col)

		# Binocular lens rings
		draw_arc(left_c, r, 0.0, TAU, 64, Color(0.04, 0.03, 0.02, 0.96), 22.0, true)
		draw_arc(right_c, r, 0.0, TAU, 64, Color(0.04, 0.03, 0.02, 0.96), 22.0, true)
		draw_arc(left_c, r - 11.0, 0.0, TAU, 64, Color.hex(0x8c6d3f88), 2.0, true)
		draw_arc(right_c, r - 11.0, 0.0, TAU, 64, Color.hex(0x8c6d3f88), 2.0, true)

		# Center rangefinder reticle
		var ret_col := Color(0.96, 0.90, 0.80, 0.72)
		draw_line(Vector2(cx - 28, cy), Vector2(cx - 8, cy), ret_col, 1.5, true)
		draw_line(Vector2(cx + 8, cy), Vector2(cx + 28, cy), ret_col, 1.5, true)
		draw_line(Vector2(cx, cy - 22), Vector2(cx, cy - 7), ret_col, 1.5, true)
		draw_line(Vector2(cx, cy + 7), Vector2(cx, cy + 22), ret_col, 1.5, true)
		draw_circle(Vector2(cx, cy), 2.0, Color.hex(0xe85d2aff))

		# Mil-dot ticks
		for i in [-2, -1, 1, 2]:
			var ox := float(i) * 26.0
			draw_line(Vector2(cx + ox, cy - 4), Vector2(cx + ox, cy + 4), ret_col, 1.2, true)

		# Azimuth & zoom readout
		var mono := UiTheme.get_mono_font()
		var font := UiTheme.get_ui_font()
		var pill := Rect2(cx - 110, cy - r + 26, 220, 26)
		draw_rect(pill, Color(0.10, 0.07, 0.05, 0.78), true)
		draw_rect(pill, Color.hex(0xc5a059aa), false, 1.0)
		draw_string(mono, Vector2(cx - 105, cy - r + 44), "8x  %03d° %s" % [int(round(azimuth_deg)) % 360, cardinal_label], HORIZONTAL_ALIGNMENT_CENTER, 210, 12, Color.hex(0xf5e6ccff))

		var hint_pill := Rect2(cx - 125, cy + r - 48, 250, 24)
		draw_rect(hint_pill, Color(0.10, 0.07, 0.05, 0.78), true)
		draw_string(font, Vector2(cx - 120, cy + r - 31), "دوربین دیدبانی (Z) — %s" % biome_name_fa, HORIZONTAL_ALIGNMENT_CENTER, 240, 11, Color.hex(0xe5c187ff))


class DualBronzeGauge extends Control:
	var hud: GameTypes.HudSnapshot

	func _init() -> void:
		custom_minimum_size = Vector2(230, 168)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func update_hud(snap: GameTypes.HudSnapshot) -> void:
		hud = snap
		queue_redraw()

	func _draw() -> void:
		if hud == null:
			return
		var sx := size.x / 250.0
		var sy := size.y / 184.0
		var s := minf(sx, sy)

		# Secondary left dial (cx=58, cy=96, r=48)
		var c2 := Vector2(58 * sx, 96 * sy)
		draw_circle(c2, 48 * s, Color.hex(0x1a140eff))
		draw_arc(c2, 48 * s, 0.0, TAU, 48, Color.hex(0x8c6d3fff), 5.0 * s, true)
		draw_arc(c2, 40 * s, 0.0, TAU, 36, Color.hex(0xc5a05966), 1.2, true)

		# Temp arc (-215 deg to +35 deg)
		var temp_start := deg_to_rad(145.0)
		var temp_span := deg_to_rad(250.0)
		draw_arc(c2, 34 * s, temp_start, temp_start + temp_span, 32, Color.hex(0x3b2a12ff), 5.0 * s, true)
		var temp_pct := clampf((float(hud.engine_temp) - 45.0) / 75.0, 0.0, 1.0)
		var temp_col := Color.hex(0x83d4cfff)
		if hud.is_overheated:
			temp_col = Color.hex(0xe85d2aff)
		elif hud.engine_temp > 92:
			temp_col = Color.hex(0xe88d2aff)
		if temp_pct > 0.01:
			draw_arc(c2, 34 * s, temp_start, temp_start + temp_span * temp_pct, 32, temp_col, 5.0 * s, true)

		# Secondary dial text
		var font := UiTheme.get_ui_font()
		var mono := UiTheme.get_mono_font()
		var temp_text_col := Color.hex(0xffb4abff) if hud.is_overheated else Color.hex(0xf5e6ccff)
		draw_string(mono, Vector2(c2.x - 24 * s, c2.y - 6 * s), "%d°" % hud.engine_temp, HORIZONTAL_ALIGNMENT_CENTER, 48 * s, 13, temp_text_col)
		draw_string(font, Vector2(c2.x - 24 * s, c2.y + 7 * s), "دما", HORIZONTAL_ALIGNMENT_CENTER, 48 * s, 9, Color.hex(0xc5a059ff))
		draw_string(mono, Vector2(c2.x - 24 * s, c2.y + 21 * s), "%d%%" % hud.hull_health, HORIZONTAL_ALIGNMENT_CENTER, 48 * s, 10, Color.hex(0xe5c187ff))
		draw_string(font, Vector2(c2.x - 24 * s, c2.y + 32 * s), "بدنه", HORIZONTAL_ALIGNMENT_CENTER, 48 * s, 8, Color.hex(0xdfc0b6ff))

		# Main right speedometer (cx=160, cy=94, r=78)
		var c1 := Vector2(160 * sx, 94 * sy)
		draw_circle(c1, 78 * s, Color.hex(0x1a140eff))
		draw_arc(c1, 78 * s, 0.0, TAU, 64, Color.hex(0xa8844aff), 7.0 * s, true)
		draw_arc(c1, 67 * s, 0.0, TAU, 48, Color.hex(0xc5a059aa), 1.5, true)

		# Fuel arc at bottom of main dial (from 45 deg to 135 deg)
		var fuel_start := deg_to_rad(135.0)
		var fuel_end := deg_to_rad(45.0)
		draw_arc(c1, 52 * s, fuel_end, fuel_start, 28, Color.hex(0x4a3418ff), 7.0 * s, true)
		var fuel_pct := clampf(hud.fuel / maxf(1.0, hud.max_fuel), 0.0, 1.0)
		var fuel_col := Color.hex(0xba1a1aff) if fuel_pct < 0.24 else Color.hex(0xe88d2aff)
		if fuel_pct > 0.01:
			draw_arc(c1, 52 * s, fuel_start - deg_to_rad(90.0) * fuel_pct, fuel_start, 28, fuel_col, 7.0 * s, true)

		# Speed needle (-170 deg to -10 deg)
		var speed_norm := clampf(float(hud.speed_kmh) / 100.0, 0.0, 1.0)
		var needle_rad := deg_to_rad(-170.0 + speed_norm * 160.0)
		var tip := c1 + Vector2(cos(needle_rad), sin(needle_rad)) * (50.0 * s)
		draw_line(c1, tip, Color.hex(0xe85d2aff), 3.4 * s, true)
		draw_circle(c1, 6.0 * s, Color.hex(0xc5a059ff))
		draw_arc(c1, 6.0 * s, 0.0, TAU, 16, Color.hex(0x2a1d0bff), 1.5, true)

		# Gear pill at top of dial
		var gear_str := "R" if hud.gear == -1 else ("G%d" % hud.gear)
		var gear_rect := Rect2(c1.x - 18 * s, 6 * sy, 36 * s, 18 * sy)
		draw_rect(gear_rect, Color.hex(0x3b2a12ff), true)
		draw_rect(gear_rect, Color.hex(0xc5a059ff), false, 1.5)
		draw_string(mono, Vector2(c1.x - 18 * s, 19 * sy), gear_str, HORIZONTAL_ALIGNMENT_CENTER, 36 * s, 11, Color.hex(0xf5e6ccff))

		# Digital speed + fuel readout below hub
		draw_string(mono, Vector2(c1.x - 36 * s, c1.y + 30 * s), str(hud.speed_kmh), HORIZONTAL_ALIGNMENT_CENTER, 56 * s, 21, Color.hex(0xf5e6ccff))
		draw_string(font, Vector2(c1.x + 12 * s, c1.y + 28 * s), "کم/س", HORIZONTAL_ALIGNMENT_LEFT, 32 * s, 9, Color.hex(0xc5a059ff))
		draw_string(mono, Vector2(c1.x - 30 * s, c1.y + 44 * s), "%dL" % int(round(hud.fuel)), HORIZONTAL_ALIGNMENT_CENTER, 60 * s, 11, Color.hex(0xe88d2aff))


class TouchHoldButton extends Control:
	signal hold_changed(pressed: bool)
	var is_active: bool = false
	var _pointer_down: bool = false

	func set_active_visual(active: bool) -> void:
		if is_active != active:
			is_active = active
			queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_pointer_down = true
					emit_signal("hold_changed", true)
				elif _pointer_down:
					_pointer_down = false
					emit_signal("hold_changed", false)
				accept_event()
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if st.pressed:
				_pointer_down = true
				emit_signal("hold_changed", true)
			elif _pointer_down:
				_pointer_down = false
				emit_signal("hold_changed", false)
			accept_event()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT and _pointer_down:
			_pointer_down = false
			emit_signal("hold_changed", false)


class SteeringPadButton extends TouchHoldButton:
	var direction: int = -1 # -1 left, +1 right

	func _init(dir: int = -1) -> void:
		direction = dir
		custom_minimum_size = Vector2(72, 72)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _draw() -> void:
		var r := Rect2(Vector2(3, 3), size - Vector2(6, 6))
		var bg := Color.hex(0x634321ff) if is_active else Color.hex(0x4a3219ee)
		var border := Color.hex(0xe85d2aff) if is_active else Color.hex(0x24170bff)
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(14)
		draw_style_box(sb, r)

		var inner_sb := StyleBoxFlat.new()
		inner_sb.draw_center = false
		inner_sb.border_color = Color.hex(0x75522eff)
		inner_sb.set_border_width_all(2)
		inner_sb.set_corner_radius_all(10)
		draw_style_box(inner_sb, Rect2(Vector2(8, 8), size - Vector2(16, 16)))

		var cx := size.x * 0.5
		var cy := size.y * 0.5
		var arrow_pts := PackedVector2Array()
		if direction < 0:
			arrow_pts = PackedVector2Array([
				Vector2(cx + 12, cy - 16),
				Vector2(cx - 14, cy),
				Vector2(cx + 12, cy + 16),
			])
		else:
			arrow_pts = PackedVector2Array([
				Vector2(cx - 12, cy - 16),
				Vector2(cx + 14, cy),
				Vector2(cx - 12, cy + 16),
			])
		draw_colored_polygon(arrow_pts, Color.hex(0xe85d2aff) if is_active else Color.hex(0x24170bff))
		var border_pts := arrow_pts.duplicate()
		border_pts.append(arrow_pts[0])
		draw_polyline(border_pts, Color.hex(0xc5a059ff), 2.2, true)


class PedalButton extends TouchHoldButton:
	var is_gas: bool = true

	func _init(gas_mode: bool = true) -> void:
		is_gas = gas_mode
		custom_minimum_size = Vector2(72, 96) if gas_mode else Vector2(64, 76)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _draw() -> void:
		var r := Rect2(Vector2(3, 3), size - Vector2(6, 6))
		var bg: Color
		var border: Color
		if is_gas:
			bg = Color.hex(0xb84a1eff) if is_active else Color.hex(0x8f8a82ee)
			border = Color.hex(0xffb59bff) if is_active else Color.hex(0x2e241bff)
		else:
			bg = Color.hex(0x5e5852ff) if is_active else Color.hex(0x7a746dee)
			border = Color.hex(0xe85d2aff) if is_active else Color.hex(0x2e241bff)

		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = border
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(10)
		draw_style_box(sb, r)

		if is_gas:
			for p in [Vector2(14, 14), Vector2(size.x - 14, 14), Vector2(14, size.y - 14), Vector2(size.x - 14, size.y - 14)]:
				draw_circle(p, 3.0, Color.hex(0x2b231aff))
			for p in [Vector2(size.x * 0.36, size.y * 0.32), Vector2(size.x * 0.64, size.y * 0.32), Vector2(size.x * 0.36, size.y * 0.48), Vector2(size.x * 0.64, size.y * 0.48)]:
				draw_circle(p, 2.6, Color.hex(0x2b231aa8))
			draw_string(UiTheme.get_ui_font(), Vector2(0, size.y * 0.78), "گاز", HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Color.hex(0xfff8f5ff))
		else:
			for ry in [0.26, 0.42, 0.58]:
				draw_line(Vector2(14, size.y * ry), Vector2(size.x - 14, size.y * ry), Color.hex(0x2b231aff), 4.0, true)
			draw_string(UiTheme.get_ui_font(), Vector2(0, size.y * 0.85), "ترمز", HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color.hex(0xf5e6ccff))


class HandbrakeButton extends TouchHoldButton:
	func _init() -> void:
		custom_minimum_size = Vector2(134, 42)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _draw() -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color.hex(0x2e241bee)
		sb.border_color = Color.hex(0xe85d2aff) if is_active else Color.hex(0x8c6d3fff)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		draw_style_box(sb, Rect2(size.x - 48, 3, 45, size.y - 6))

		var shaft_x := 46.0 if is_active else 60.0
		draw_line(Vector2(size.x - 24, size.y * 0.5), Vector2(shaft_x, size.y * 0.5), Color.hex(0xa0a0a0ff), 8.0, true)

		var grip_x := 6.0 if is_active else 18.0
		var gsb := StyleBoxFlat.new()
		gsb.bg_color = Color.hex(0x7a3516ff) if is_active else Color.hex(0x5c3a21ff)
		gsb.border_color = Color.hex(0xffb59bff) if is_active else Color.hex(0x2e1b0eff)
		gsb.set_border_width_all(2)
		gsb.set_corner_radius_all(7)
		draw_style_box(gsb, Rect2(grip_x, 10, 62, 22))
		draw_string(UiTheme.get_ui_font(), Vector2(grip_x, 26), "دستی", HORIZONTAL_ALIGNMENT_CENTER, 62, 11, Color.hex(0xf5e6ccff))
