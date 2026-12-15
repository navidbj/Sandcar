extends Node3D

const CAMERA_ORDER := [
	GameTypes.CameraMode.CHASE,
	GameTypes.CameraMode.HOOD,
	GameTypes.CameraMode.OVERHEAD,
	GameTypes.CameraMode.CABIN,
]
const TIRE_ORDER := [
	GameTypes.TirePressureMode.NORMAL,
	GameTypes.TirePressureMode.LOW,
	GameTypes.TirePressureMode.HIGH,
]
const TIME_STOPS := [0.34, 0.5, 0.72, 0.94]

var _world: DesertWorld
var _audio: DesertAudio
var _ui_layer: CanvasLayer
var _title_overlay: TitleOverlay
var _game_hud: GameHud
var _full_map: FullMapModal
var _modals: StatusModals

var _progress: GameTypes.SavedProgress
var _phase: int = GameTypes.GamePhase.TITLE
var _camera_mode: int = GameTypes.CameraMode.CHASE
var _full_map_open: bool = false
var _has_waypoint: bool = false
var _custom_waypoint: Vector2 = Vector2.ZERO

var _sim: GameTypes.VehicleSimState
var _input_ctrl := InputController.new()
var _reveal_zones: Array[GameTypes.FogRevealZone] = []
var _breadcrumbs: Array[GameTypes.BreadcrumbPoint] = []
var _pins: Array[GameTypes.MapPin] = []
var _hud_accum: float = 0.0
var _fog_accum: float = 0.0

var _touch_state := {
	"left": false,
	"right": false,
	"gas": false,
	"brake": false,
	"handbrake": false,
}


func _ready() -> void:
	_progress = SaveData.load_progress()
	_sim = VehicleSim.create_initial_state(_progress.selected_region, _progress.world_seed)
	PaperMapCache.ensure_fog_seed(_sim.world_seed)
	PaperMapCache.reveal_circle(_sim.x, _sim.z, 320.0, _sim.world_seed)
	_breadcrumbs = [GameTypes.BreadcrumbPoint.new(_sim.x, _sim.z, _sim.surface)]
	_reveal_zones = [GameTypes.FogRevealZone.new(_sim.x, _sim.z, 320.0)]

	_world = DesertWorld.new()
	add_child(_world)
	_world.build(_progress.selected_region, _progress.paint_finish)
	if _world.has_method("set_quality_preset"):
		_world.call("set_quality_preset", _progress.quality_preset)

	_audio = DesertAudio.new()
	add_child(_audio)
	_audio.set_muted(_progress.muted)

	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 10
	add_child(_ui_layer)

	_title_overlay = TitleOverlay.new()
	_title_overlay.sync_progress(_progress)
	_title_overlay.start_requested.connect(_start_expedition)
	_title_overlay.region_selected.connect(_on_select_region)
	_title_overlay.paint_selected.connect(_on_select_paint)
	_title_overlay.suspension_updated.connect(_on_update_suspension)
	_title_overlay.difficulty_selected.connect(_on_select_difficulty)
	_title_overlay.quality_selected.connect(_on_select_quality)
	_ui_layer.add_child(_title_overlay)

	_game_hud = GameHud.new()
	_game_hud.visible = false
	_game_hud.toggle_4l_pressed.connect(_toggle_4l)
	_game_hud.toggle_diff_lock_pressed.connect(_toggle_diff_lock)
	_game_hud.cycle_tire_pressure_pressed.connect(_cycle_tire_pressure)
	_game_hud.trigger_recovery_pressed.connect(_trigger_recovery)
	_game_hud.cycle_camera_pressed.connect(_cycle_camera)
	_game_hud.cycle_time_pressed.connect(_cycle_time_of_day)
	_game_hud.toggle_mute_pressed.connect(_toggle_mute)
	_game_hud.open_full_map_pressed.connect(_open_full_map)
	_game_hud.toggle_binoculars_pressed.connect(_toggle_binoculars)
	_game_hud.pause_pressed.connect(_pause_game)
	_game_hud.touch_state_changed.connect(_on_touch_changed)
	_ui_layer.add_child(_game_hud)

	_full_map = FullMapModal.new()
	_full_map.waypoint_selected.connect(_on_waypoint_selected)
	_full_map.pins_changed.connect(_on_pins_changed)
	_full_map.closed.connect(_close_full_map)
	_ui_layer.add_child(_full_map)

	_modals = StatusModals.new()
	_modals.resume_pressed.connect(_resume_game)
	_modals.restart_pressed.connect(func() -> void: _reset_expedition(_progress.selected_region, GameTypes.GamePhase.PLAYING))
	_modals.return_title_pressed.connect(func() -> void: _reset_expedition(_progress.selected_region, GameTypes.GamePhase.TITLE))
	_modals.next_region_pressed.connect(func(next_id: String) -> void:
		_on_select_region(next_id)
		_reset_expedition(next_id, GameTypes.GamePhase.PLAYING)
	)
	_ui_layer.add_child(_modals)

	_sync_ui_visibility()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return

		if _phase == GameTypes.GamePhase.TITLE:
			if k.keycode == KEY_ESCAPE and _title_overlay.has_open_sheet():
				_title_overlay.close_sheets()
				get_viewport().set_input_as_handled()
				return
			if (k.keycode == KEY_ENTER or k.keycode == KEY_KP_ENTER or k.keycode == KEY_SPACE) and not _title_overlay.has_open_sheet():
				_start_expedition()
				get_viewport().set_input_as_handled()
				return

		if k.keycode == KEY_ESCAPE or k.keycode == KEY_P:
			if _phase == GameTypes.GamePhase.TITLE:
				return
			if _full_map_open:
				_close_full_map()
			elif _phase == GameTypes.GamePhase.PLAYING:
				_pause_game()
			elif _phase == GameTypes.GamePhase.PAUSED:
				_resume_game()
			get_viewport().set_input_as_handled()
			return

		if _phase == GameTypes.GamePhase.PLAYING:
			if k.keycode == KEY_M:
				if _full_map_open:
					_close_full_map()
				else:
					_open_full_map()
				get_viewport().set_input_as_handled()
				return

			if _full_map_open:
				return

			match k.keycode:
				KEY_C:
					_cycle_camera()
				KEY_Z:
					_toggle_binoculars()
				KEY_L:
					_toggle_4l()
				KEY_K:
					_toggle_diff_lock()
				KEY_T:
					_cycle_tire_pressure()
				KEY_F:
					_trigger_recovery()
				KEY_H:
					_toggle_mute()
				KEY_R:
					_reset_expedition(_progress.selected_region, GameTypes.GamePhase.PLAYING)
				_:
					return
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.004, 0.05)

	var raw_throttle := Input.is_action_pressed("move_forward") or bool(_touch_state["gas"])
	var raw_brake := Input.is_action_pressed("move_backward") or bool(_touch_state["brake"])
	var raw_left := Input.is_action_pressed("steer_left") or bool(_touch_state["left"])
	var raw_right := Input.is_action_pressed("steer_right") or bool(_touch_state["right"])
	var raw_hb := Input.is_action_pressed("handbrake") or bool(_touch_state["handbrake"])

	var touch_vis := {
		"gas": raw_throttle,
		"brake": raw_brake,
		"handbrake": raw_hb,
		"left": raw_left,
		"right": raw_right,
	}

	var braking_lights := raw_brake or raw_hb

	if _phase == GameTypes.GamePhase.PLAYING and not _full_map_open:
		var max_speed := 11.2 if _sim.low_range_4l else 25.5
		var surface_grip := Regions.get_surface(_sim.surface).grip
		var assists_enabled := not (_sim.low_range_4l or _sim.diff_lock or raw_hb)
		var input := _input_ctrl.update(
			dt,
			raw_throttle,
			raw_brake,
			raw_left,
			raw_right,
			raw_hb,
			_sim.forward_speed,
			max_speed,
			surface_grip,
			_sim.lateral_speed,
			assists_enabled
		)
		braking_lights = (input.brake > 0.05) or raw_hb

		var step_res := VehicleSim.step_simulation(
			_sim, input, _progress.selected_region, _progress.suspension, _progress.difficulty, dt
		)

		_audio.update_continuous(true, _sim.rpm, float(_sim.speed_kmh), input.throttle, _sim.sandstorm_intensity)
		if _sim.last_impact_strength > 0.12:
			_audio.play_impact(_sim.last_impact_strength)
		if _sim.last_pickup_kind != "":
			_audio.play_pickup(_sim.last_pickup_kind)

		_fog_accum += dt
		if step_res.has_revealed_poi:
			PaperMapCache.reveal_circle(step_res.revealed_x, step_res.revealed_z, step_res.revealed_radius, _sim.world_seed)
			_reveal_zones.append(GameTypes.FogRevealZone.new(step_res.revealed_x, step_res.revealed_z, step_res.revealed_radius))
		elif _fog_accum >= 0.85:
			_fog_accum = 0.0
			PaperMapCache.reveal_circle(_sim.x, _sim.z, 180.0, _sim.world_seed)
			var add_zone := _reveal_zones.is_empty()
			if not add_zone:
				var last := _reveal_zones[_reveal_zones.size() - 1]
				if Vector2(_sim.x - last.x, _sim.z - last.z).length() > 85.0:
					add_zone = true
			if add_zone:
				_reveal_zones.append(GameTypes.FogRevealZone.new(_sim.x, _sim.z, 180.0))
				if _reveal_zones.size() > 80:
					_reveal_zones.remove_at(0)

		if _breadcrumbs.is_empty():
			_breadcrumbs.append(GameTypes.BreadcrumbPoint.new(_sim.x, _sim.z, _sim.surface))
		else:
			var last_bp := _breadcrumbs[_breadcrumbs.size() - 1]
			if Vector2(_sim.x - last_bp.x, _sim.z - last_bp.z).length() >= 28.0:
				_breadcrumbs.append(GameTypes.BreadcrumbPoint.new(_sim.x, _sim.z, _sim.surface))
				if _breadcrumbs.size() > 2400:
					_breadcrumbs.remove_at(0)

		if step_res.stage_completed:
			_audio.play_victory()
			SaveData.record_infinite_expedition_stats(_progress, _sim.stages_completed, _sim.distance_traveled / 1000.0)
			_title_overlay.sync_progress(_progress)

		if step_res.outcome == "victory" or step_res.outcome == "gameover":
			_clear_touch_inputs()
			_audio.update_continuous(false, 800.0, 0.0, 0.0, 0.0)
			var reg := Regions.get_region(_progress.selected_region)
			var is_new_best := SaveData.record_infinite_expedition_stats(_progress, _sim.stages_completed, _sim.distance_traveled / 1000.0)
			if step_res.outcome == "victory":
				_audio.play_victory()
				is_new_best = SaveData.record_expedition_win(_progress, _progress.selected_region, _sim.elapsed_sec) or is_new_best
			_title_overlay.sync_progress(_progress)

			var summary := GameTypes.RunSummary.new()
			summary.outcome = step_res.outcome
			summary.fail_reason = _sim.fail_reason
			summary.region_id = _progress.selected_region
			summary.region_name_fa = reg.name_fa
			summary.elapsed_sec = _sim.elapsed_sec
			summary.distance_traveled_km = roundf((_sim.distance_traveled / 1000.0) * 100.0) / 100.0
			summary.distance_remaining_km = roundf((_sim.distance_to_dest / 1000.0) * 100.0) / 100.0
			summary.fuel_remaining = _sim.fuel
			summary.hull_remaining = _sim.hull_health
			summary.pois_found = _sim.collected_poi_ids.size()
			summary.total_pois = reg.pois.size()
			summary.is_new_best = is_new_best

			_phase = GameTypes.GamePhase.VICTORY if step_res.outcome == "victory" else GameTypes.GamePhase.GAMEOVER
			_sync_ui_visibility()
			_modals.show_outcome(summary, _sim.stages_completed, _sim.discovered_biomes.size())
		else:
			_hud_accum += dt
			if _hud_accum >= 0.08 or _sim.last_pickup_kind != "":
				_hud_accum = 0.0
				_refresh_hud(touch_vis)
	else:
		_audio.update_continuous(false, 800.0, 0.0, 0.0, 0.0)

	_world.render_frame(_sim, _phase, _camera_mode, braking_lights, dt)


func _refresh_hud(touch_vis: Dictionary) -> void:
	var snap := VehicleSim.build_hud_snapshot(_sim, _progress.selected_region, _has_waypoint, _custom_waypoint)
	_game_hud.update_hud(
		snap,
		_progress.selected_region,
		_camera_mode,
		_progress.muted,
		_sim.collected_poi_ids,
		_reveal_zones,
		_has_waypoint,
		_custom_waypoint,
		touch_vis
	)


func _clear_touch_inputs() -> void:
	for k in _touch_state.keys():
		_touch_state[k] = false


func _reset_expedition(region_id: String, next_phase: int) -> void:
	_clear_touch_inputs()
	_input_ctrl.reset()
	_sim = VehicleSim.create_initial_state(region_id, _progress.world_seed)
	PaperMapCache.clear_fog()
	PaperMapCache.reveal_circle(_sim.x, _sim.z, 320.0, _sim.world_seed)
	_breadcrumbs = [GameTypes.BreadcrumbPoint.new(_sim.x, _sim.z, _sim.surface)]
	_pins.clear()
	_reveal_zones = [GameTypes.FogRevealZone.new(_sim.x, _sim.z, 320.0)]
	_has_waypoint = false
	_custom_waypoint = Vector2.ZERO
	_full_map_open = false
	_full_map.visible = false
	_modals.hide_all()
	_world.set_region(region_id)
	if _world.has_method("set_quality_preset"):
		_world.call("set_quality_preset", _progress.quality_preset)
	_phase = next_phase
	_sync_ui_visibility()
	_refresh_hud(_touch_state)


func _start_expedition() -> void:
	_title_overlay.close_sheets()
	_audio.set_muted(_progress.muted)
	_reset_expedition(_progress.selected_region, GameTypes.GamePhase.PLAYING)


func _sync_ui_visibility() -> void:
	_title_overlay.visible = (_phase == GameTypes.GamePhase.TITLE)
	_game_hud.visible = (_phase == GameTypes.GamePhase.PLAYING)
	if _phase == GameTypes.GamePhase.PLAYING:
		_modals.hide_all()


func _on_select_region(region_id: String) -> void:
	_progress.selected_region = region_id
	SaveData.save_progress(_progress)
	_title_overlay.sync_progress(_progress)
	_sim = VehicleSim.create_initial_state(region_id, _progress.world_seed)
	_world.set_region(region_id)


func _on_select_paint(paint_id: String) -> void:
	_progress.paint_finish = paint_id
	SaveData.save_progress(_progress)
	_title_overlay.sync_progress(_progress)
	_world.set_paint_finish(paint_id)


func _on_update_suspension(cfg: GameTypes.SuspensionConfig) -> void:
	_progress.suspension = cfg
	SaveData.save_progress(_progress)
	_title_overlay.sync_progress(_progress)


func _on_select_difficulty(diff_mode: int) -> void:
	_progress.difficulty = diff_mode
	SaveData.save_progress(_progress)
	_title_overlay.sync_progress(_progress)


func _on_select_quality(preset: int) -> void:
	_progress.quality_preset = preset
	SaveData.save_progress(_progress)
	_title_overlay.sync_progress(_progress)
	if _world.has_method("set_quality_preset"):
		_world.call("set_quality_preset", preset)


func _toggle_mute() -> void:
	_progress.muted = not _progress.muted
	SaveData.save_progress(_progress)
	_audio.set_muted(_progress.muted)
	_refresh_hud(_touch_state)


func _toggle_4l() -> void:
	_sim.low_range_4l = not _sim.low_range_4l
	VehicleSim.emit_toast(
		_sim,
		"دنده سنگین ۴L فعال شد (گشتاور بالا)" if _sim.low_range_4l else "دنده عادی ۴H فعال شد",
		"terracotta"
	)
	_refresh_hud(_touch_state)


func _toggle_diff_lock() -> void:
	_sim.diff_lock = not _sim.diff_lock
	VehicleSim.emit_toast(
		_sim,
		"قفل دیفرانسیل فعال شد" if _sim.diff_lock else "قفل دیفرانسیل غیرفعال شد",
		"ochre"
	)
	_refresh_hud(_touch_state)


func _cycle_tire_pressure() -> void:
	var idx := TIRE_ORDER.find(_sim.tire_pressure)
	var next: int = TIRE_ORDER[(idx + 1) % TIRE_ORDER.size()]
	_sim.tire_pressure = next
	var msg := "باد لاستیک در حالت عادی"
	if next == GameTypes.TirePressureMode.LOW:
		msg = "باد لاستیک کم شد — مناسب ماسه نرم"
	elif next == GameTypes.TirePressureMode.HIGH:
		msg = "باد لاستیک زیاد شد — مناسب دشت سفت"
	VehicleSim.emit_toast(_sim, msg, "teal")
	_refresh_hud(_touch_state)


func _trigger_recovery() -> void:
	VehicleSim.trigger_recovery_board(_sim, _progress.selected_region)
	_refresh_hud(_touch_state)


func _cycle_camera() -> void:
	var idx := CAMERA_ORDER.find(_camera_mode)
	_camera_mode = CAMERA_ORDER[(idx + 1) % CAMERA_ORDER.size()]
	_refresh_hud(_touch_state)


func _toggle_binoculars() -> void:
	_sim.binoculars_active = not _sim.binoculars_active
	_refresh_hud(_touch_state)


func _cycle_time_of_day() -> void:
	var next_stop := float(TIME_STOPS[0])
	for t in TIME_STOPS:
		if float(t) > _sim.time_of_day + 0.05:
			next_stop = float(t)
			break
	_sim.time_of_day = next_stop
	var label := "شب کویر (چراغ‌ها روشن)"
	if next_stop < 0.4:
		label = "صبح کویر"
	elif next_stop < 0.6:
		label = "ظهر داغ"
	elif next_stop < 0.85:
		label = "غروب طلایی"
	VehicleSim.emit_toast(_sim, "زمان به «%s» تغییر کرد" % label, "ochre")
	_refresh_hud(_touch_state)


func _open_full_map() -> void:
	_clear_touch_inputs()
	_full_map_open = true
	_full_map.open_map(
		_progress.selected_region,
		_sim.world_seed,
		_sim.x,
		_sim.z,
		_sim.heading,
		_sim.collected_poi_ids,
		_sim.active_stage,
		_sim.stage_index,
		_sim.discovered_biomes,
		_breadcrumbs,
		_pins,
		_sim.distance_traveled / 1000.0,
		_has_waypoint,
		_custom_waypoint
	)


func _close_full_map() -> void:
	_full_map_open = false
	_full_map.visible = false


func _on_pins_changed(new_pins: Array) -> void:
	_pins.clear()
	for p in new_pins:
		if p is GameTypes.MapPin:
			_pins.append(p)


func _on_waypoint_selected(has_wp: bool, wp: Vector2) -> void:
	_has_waypoint = has_wp
	_custom_waypoint = wp
	_full_map.update_waypoint_state(has_wp, wp)
	_refresh_hud(_touch_state)


func _pause_game() -> void:
	_clear_touch_inputs()
	_input_ctrl.reset()
	_phase = GameTypes.GamePhase.PAUSED
	_modals.show_pause(Regions.get_region(_progress.selected_region).name_fa)


func _resume_game() -> void:
	_phase = GameTypes.GamePhase.PLAYING
	_modals.hide_all()


func _on_touch_changed(key: String, pressed: bool) -> void:
	_touch_state[key] = pressed
