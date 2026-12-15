class_name VehicleSim
extends RefCounted

const WHEEL_OFFSETS: Array[Dictionary] = [
	{"lx": -0.95, "lz": -1.42, "is_front": true},  # FL
	{"lx": 0.95, "lz": -1.42, "is_front": true},   # FR
	{"lx": -0.95, "lz": 1.38, "is_front": false},  # RL
	{"lx": 0.95, "lz": 1.38, "is_front": false},   # RR
]

const WHEEL_RADIUS := 0.464
const REST_CLEARANCE := 0.64
const WHEEL_DROOP_Y := -0.48
const WHEEL_BUMP_Y := 0.08
const MAX_FUEL_LITERS := 45.0
const CHASSIS_MASS_KG := 2350.0

static var _toast_counter: int = 1


class StepResult extends RefCounted:
	var outcome: String = "playing" # "playing", "victory", "gameover"
	var has_revealed_poi: bool = false
	var revealed_x: float = 0.0
	var revealed_z: float = 0.0
	var revealed_radius: float = 0.0
	var stage_completed: bool = false
	var completed_stage_index: int = 0


static func wrap_angle(a: float) -> float:
	var r := a
	while r > PI:
		r -= TAU
	while r < -PI:
		r += TAU
	return r


static func create_initial_state(region_id: String, world_seed: int = -1) -> GameTypes.VehicleSimState:
	var region := Regions.get_region(region_id)
	var effective_seed := region.seed_val if world_seed < 0 else world_seed
	var sx := region.start_pos.x
	var sz := region.start_pos.y
	var ground_y := TerrainGen.get_terrain_height(sx, sz, region_id)
	var stage := DesertNetwork.generate_next_stage(1, Vector2(sx, sz), effective_seed, region.primary_biome)
	var dist_to_dest := hypot(stage.target_pos.x - sx, stage.target_pos.y - sz)
	var start_biome := DesertBiomes.sample_biome(sx, sz, effective_seed, region.primary_biome)

	var st := GameTypes.VehicleSimState.new()
	st.x = sx
	st.y = ground_y + REST_CLEARANCE
	st.z = sz
	st.heading = region.start_heading
	st.fuel = MAX_FUEL_LITERS
	st.max_fuel = MAX_FUEL_LITERS
	st.distance_to_dest = dist_to_dest
	st.world_seed = effective_seed
	st.stage_index = 1
	st.stages_completed = 0
	st.active_stage = stage
	st.current_biome = start_biome.dominant_biome
	st.discovered_biomes = [start_biome.dominant_biome]
	st.sun_azimuth_deg = fposmod(st.time_of_day * 360.0 + 25.0, 360.0)
	st.discovered_poi_ids = ["sec_0_0_camp"]
	st.wheels = [
		GameTypes.WheelSimState.new(),
		GameTypes.WheelSimState.new(),
		GameTypes.WheelSimState.new(),
		GameTypes.WheelSimState.new(),
	]
	_sync_wheels_to_ground(st, region_id)
	return st


static func _mount_world_y(body_y: float, pitch: float, roll: float, lx: float, lz: float) -> float:
	return body_y + lx * sin(roll) * cos(pitch) - lz * sin(pitch)


static func _sync_wheels_to_ground(state: GameTypes.VehicleSimState, region_id: String) -> void:
	var sin_h := sin(state.heading)
	var cos_h := cos(state.heading)
	var fwd_x := -sin_h
	var fwd_z := -cos_h
	var right_x := cos_h
	var right_z := -sin_h

	var cos_p := cos(state.pitch)
	var sin_p := sin(state.pitch)
	var cos_r := cos(state.roll)
	var sin_r := sin(state.roll)
	var cos_pr := maxf(0.25, cos_p * cos_r)
	var sink_offset := state.sink_depth * 0.06

	# Underbody & front/rear bumper clearance probes so crests never poke through chassis
	var center_g := TerrainGen.get_terrain_height(state.x, state.z, region_id)
	var fb_g := TerrainGen.get_terrain_height(state.x + fwd_x * 2.15, state.z + fwd_z * 2.15, region_id)
	var rb_g := TerrainGen.get_terrain_height(state.x - fwd_x * 2.15, state.z - fwd_z * 2.15, region_id)
	var min_chassis_y := maxf(
		center_g + 0.36,
		maxf(fb_g + 0.32 - 2.15 * sin_p, rb_g + 0.32 + 2.15 * sin_p)
	)
	if state.y < min_chassis_y:
		state.y = min_chassis_y
		state.vy = maxf(0.0, state.vy)

	var max_bump_excess := 0.0
	var ground_heights := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var mount_heights := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])

	for i in range(4):
		var off := WHEEL_OFFSETS[i]
		var lx: float = off["lx"]
		var lz: float = off["lz"]
		var wx := state.x + right_x * lx - fwd_x * lz
		var wz := state.z + right_z * lx - fwd_z * lz
		var g_y := TerrainGen.get_terrain_height(wx, wz, region_id)
		var mount_y := state.y + lx * sin_r * cos_p - lz * sin_p
		ground_heights[i] = g_y
		mount_heights[i] = mount_y
		var needed_y := (g_y + WHEEL_RADIUS - sink_offset - mount_y) / cos_pr
		if needed_y > WHEEL_BUMP_Y:
			var excess := (needed_y - WHEEL_BUMP_Y) * cos_pr
			if excess > max_bump_excess:
				max_bump_excess = excess

	if max_bump_excess > 0.0:
		state.y += max_bump_excess
		state.vy = maxf(0.0, state.vy)
		for i in range(4):
			mount_heights[i] += max_bump_excess

	for i in range(4):
		var w := state.wheels[i]
		w.ground_y = ground_heights[i]
		var needed_y := (ground_heights[i] + WHEEL_RADIUS - sink_offset - mount_heights[i]) / cos_pr
		if needed_y >= WHEEL_DROOP_Y:
			w.grounded = true
			w.local_y = clampf(needed_y, WHEEL_DROOP_Y, WHEEL_BUMP_Y)
		else:
			w.grounded = false
			w.local_y = WHEEL_DROOP_Y
		w.compression = clampf((w.local_y - WHEEL_DROOP_Y) / (WHEEL_BUMP_Y - WHEEL_DROOP_Y), 0.0, 1.0)


static func hypot(a: float, b: float) -> float:
	return sqrt(a * a + b * b)


static func get_tire_pressure_modifiers(mode: int) -> Dictionary:
	if mode == GameTypes.TirePressureMode.LOW:
		return {
			"sink_mult": 0.28,
			"grip_sand_bonus": 0.24,
			"drag_mult": 1.12,
			"fuel_mult": 1.12,
			"label_fa": "کم (ماسه)",
		}
	if mode == GameTypes.TirePressureMode.HIGH:
		return {
			"sink_mult": 1.55,
			"grip_sand_bonus": -0.1,
			"drag_mult": 0.9,
			"fuel_mult": 0.94,
			"label_fa": "زیاد (جاده)",
		}
	return {
		"sink_mult": 1.0,
		"grip_sand_bonus": 0.0,
		"drag_mult": 1.0,
		"fuel_mult": 1.0,
		"label_fa": "عادی",
	}


static func emit_toast(state: GameTypes.VehicleSimState, text_fa: String, tone: String) -> void:
	_toast_counter += 1
	state.toast = GameTypes.SimToastEvent.new(_toast_counter, text_fa, tone)
	state.toast_timer = 3.5


static func trigger_recovery_board(state: GameTypes.VehicleSimState, region_id: String) -> bool:
	if state.recovery_cooldown > 0.0:
		return false
	var g_y := TerrainGen.get_terrain_height(state.x, state.z, region_id)
	state.sink_depth = 0.0
	state.y = maxf(state.y, g_y + REST_CLEARANCE + 0.35)
	state.vy = 1.6
	state.roll *= 0.2
	state.pitch *= 0.2
	state.forward_speed = maxf(state.forward_speed, 4.5)
	state.lateral_speed = 0.0
	state.recovery_cooldown = 6.0
	emit_toast(state, "تخته ماسه زیر چرخ‌ها قرار گرفت — رها شدی!", "teal")
	return true


static func step_simulation(
	state: GameTypes.VehicleSimState,
	input: GameTypes.ControlInput,
	region_id: String,
	suspension: GameTypes.SuspensionConfig,
	difficulty: int,
	raw_dt: float
) -> StepResult:
	var dt := clampf(raw_dt, 0.001, 0.05)
	state.last_impact_strength = 0.0
	state.last_pickup_kind = ""
	var res := StepResult.new()

	state.trauma = maxf(0.0, state.trauma - dt * 1.65)
	if state.toast_timer > 0.0:
		state.toast_timer = maxf(0.0, state.toast_timer - dt)
		if state.toast_timer == 0.0:
			state.toast = null

	if state.recovery_cooldown > 0.0:
		state.recovery_cooldown = maxf(0.0, state.recovery_cooldown - dt)

	if state.hitstop_timer > 0.0:
		state.hitstop_timer = maxf(0.0, state.hitstop_timer - dt)
		return res

	var region := Regions.get_region(region_id)
	if state.world_seed <= 0:
		state.world_seed = region.seed_val
	if state.active_stage == null:
		state.active_stage = DesertNetwork.generate_next_stage(maxi(1, state.stage_index), Vector2(state.x, state.z), state.world_seed, region.primary_biome)

	state.elapsed_sec += dt
	state.time_of_day = fmod(state.time_of_day + dt / 360.0, 1.0)
	state.sun_azimuth_deg = fposmod(state.time_of_day * 360.0 + 25.0, 360.0)

	# Sandstorm state machine
	state.sandstorm_timer -= dt
	if state.sandstorm_phase == GameTypes.SandstormPhase.CLEAR and state.sandstorm_timer <= 0.0:
		if difficulty == GameTypes.DifficultyMode.SURVIVAL and region.sandstorm_chance > 0.0:
			state.sandstorm_phase = GameTypes.SandstormPhase.WARNING
			state.sandstorm_timer = 10.0
			emit_toast(state, "هشدار: توفان شن تا ۱۰ ثانیه دیگر می‌رسد!", "ochre")
		else:
			state.sandstorm_timer = 60.0
	elif state.sandstorm_phase == GameTypes.SandstormPhase.WARNING and state.sandstorm_timer <= 0.0:
		state.sandstorm_phase = GameTypes.SandstormPhase.ACTIVE
		state.sandstorm_timer = 22.0
		emit_toast(state, "توفان شن آغاز شد — دید محدود است", "ochre")
	elif state.sandstorm_phase == GameTypes.SandstormPhase.ACTIVE and state.sandstorm_timer <= 0.0:
		state.sandstorm_phase = GameTypes.SandstormPhase.CLEAR
		state.sandstorm_timer = 65.0
		emit_toast(state, "توفان شن فروکش کرد", "teal")

	var target_storm := 0.0
	if state.sandstorm_phase == GameTypes.SandstormPhase.ACTIVE:
		target_storm = 1.0
	elif state.sandstorm_phase == GameTypes.SandstormPhase.WARNING:
		target_storm = 0.22
	state.sandstorm_intensity += (target_storm - state.sandstorm_intensity) * minf(1.0, dt * 1.4)

	# Basis (heading 0 = -Z)
	var sin_h := sin(state.heading)
	var cos_h := cos(state.heading)
	var fwd_x := -sin_h
	var fwd_z := -cos_h
	var right_x := cos_h
	var right_z := -sin_h

	# 1. Sample 4 wheels
	var rest_height := REST_CLEARANCE * suspension.ride_height
	var cos_p := cos(state.pitch)
	var cos_r := cos(state.roll)
	var cos_pr := maxf(0.25, cos_p * cos_r)
	var sink_offset := state.sink_depth * 0.06
	var avg_ground_y := 0.0
	var grounded_count := 0
	var total_comp := 0.0
	var front_ground_y := 0.0
	var rear_ground_y := 0.0
	var left_ground_y := 0.0
	var right_ground_y := 0.0

	for i in range(4):
		var off := WHEEL_OFFSETS[i]
		var lx: float = off["lx"]
		var lz: float = off["lz"]
		var wx := state.x + right_x * lx - fwd_x * lz
		var wz := state.z + right_z * lx - fwd_z * lz
		var info := TerrainGen.get_terrain_slope_and_normal(wx, wz, region_id, 1.5)
		var surf := TerrainGen.get_surface_type(wx, wz, info.height, info.slope, region_id)

		var mount_y := _mount_world_y(state.y, state.pitch, state.roll, lx, lz)
		var needed_local_y := (info.height + WHEEL_RADIUS - sink_offset - mount_y) / cos_pr
		var grounded := needed_local_y >= WHEEL_DROOP_Y - 0.04
		var target_local_y := clampf(needed_local_y, WHEEL_DROOP_Y, WHEEL_BUMP_Y) if grounded else WHEEL_DROOP_Y
		var raw_comp := clampf((target_local_y - WHEEL_DROOP_Y) / (WHEEL_BUMP_Y - WHEEL_DROOP_Y), 0.0, 1.0)

		var w := state.wheels[i]
		w.ground_y = info.height
		w.surface = surf
		w.grounded = grounded
		w.local_y = target_local_y
		w.compression = raw_comp

		avg_ground_y += info.height
		if grounded:
			grounded_count += 1
		total_comp += w.compression
		if i < 2:
			front_ground_y += info.height * 0.5
		else:
			rear_ground_y += info.height * 0.5
		if i == 0 or i == 2:
			left_ground_y += info.height * 0.5
		else:
			right_ground_y += info.height * 0.5

	avg_ground_y *= 0.25
	var center_info := TerrainGen.get_terrain_slope_and_normal(state.x, state.z, region_id, 1.8)
	var center_surf := TerrainGen.get_surface_type(state.x, state.z, center_info.height, center_info.slope, region_id)
	state.surface = center_surf
	var surf_def := Regions.get_surface(center_surf)
	var tire_mod := get_tire_pressure_modifiers(state.tire_pressure)

	# 2. Weighty 2350 kg long-travel suspension with progressive bump-stop & underbody crest guard
	var effective_ground_y := maxf(avg_ground_y, center_info.height - 0.10)
	var target_y := effective_ground_y + rest_height - sink_offset
	var spring_k := 24.5 * suspension.stiffness
	var base_damper := 7.4 * suspension.damping

	if grounded_count > 0 or state.y <= target_y + 0.36:
		var disp := target_y - state.y
		var comp_excess := maxf(0.0, disp - 0.14)
		var bump_stop_mult := 1.0 + comp_excess * 4.5
		var damper_c := base_damper * (1.28 if state.vy > 0.0 else 0.92)
		var accel_y := disp * spring_k * bump_stop_mult - state.vy * damper_c
		state.vy += accel_y * dt
		state.y += state.vy * dt
		var floor_min := maxf(
			avg_ground_y + (WHEEL_RADIUS - WHEEL_BUMP_Y) - sink_offset,
			center_info.height + 0.36
		)
		if state.y < floor_min:
			if state.vy < -3.2:
				state.trauma = minf(1.0, state.trauma + minf(0.45, absf(state.vy) * 0.06))
				state.last_impact_strength = maxf(state.last_impact_strength, minf(0.7, absf(state.vy) * 0.1))
			state.y = floor_min
			state.vy = maxf(0.0, state.vy * -0.06)
	else:
		state.vy -= 18.5 * dt
		state.y += state.vy * dt

	var wheelbase := 2.8
	var track_width := 1.9
	var forward_slope := (front_ground_y - rear_ground_y) / wheelbase
	state.slope_deg = int(round(rad_to_deg(atan(forward_slope))))
	state.suspension_pct = int(round(clampf((total_comp / 4.0) * 100.0, 0.0, 100.0)))

	# 3. Sand sinking mechanics
	var abs_speed := absf(state.forward_speed)
	if surf_def.sink_rate > 0.0 and grounded_count >= 2:
		var low_speed_penalty := (1.0 - abs_speed / 4.5) if abs_speed < 4.5 else 0.0
		var lock_mitigation := (0.55 if state.low_range_4l else 1.0) * (0.65 if state.diff_lock else 1.0)
		var diff_mult := 0.35 if difficulty == GameTypes.DifficultyMode.RELAXED else 1.0
		var sink_gain: float = surf_def.sink_rate * float(tire_mod["sink_mult"]) * lock_mitigation * diff_mult * low_speed_penalty * (0.14 + input.throttle * 0.25)
		var sink_recover := 0.28 if abs_speed > 5.5 else 0.06
		state.sink_depth = clampf(state.sink_depth + (sink_gain - sink_recover) * dt, 0.0, 0.85)
	else:
		state.sink_depth = maxf(0.0, state.sink_depth - 0.55 * dt)

	# 4. Engine power, torque curve, reverse safety gate, 4L & longitudinal drive
	var has_reverse_gate := input is InputController.ProcessedControlInput
	var reverse_input := 0.0
	var reverse_engaged := false
	if has_reverse_gate:
		var pci := input as InputController.ProcessedControlInput
		reverse_input = pci.reverse
		reverse_engaged = pci.reverse_intent

	var has_fuel := state.fuel > 0.01
	var top_speed_ms := 11.2 if state.low_range_4l else 25.5
	var speed_ratio := minf(1.0, abs_speed / top_speed_ms)

	if state.forward_speed < -0.4 or reverse_engaged:
		state.gear = -1
	else:
		state.gear = clampi(int(floor(speed_ratio * 4.8)) + 1, 1, 5)

	var gear_norm := minf(1.0, abs_speed / 8.0) if state.gear == -1 else fposmod(speed_ratio * 5.0, 1.0)
	var target_rpm := 850.0 + ((input.throttle * 1200.0 + reverse_input * 900.0) if has_fuel else 0.0) + gear_norm * 3200.0 + (700.0 if state.low_range_4l else 0.0)
	state.rpm += (minf(5600.0, target_rpm) - state.rpm) * minf(1.0, dt * 8.0)

	var rpm_factor := 0.72 + 0.36 * sin(minf(1.0, (state.rpm - 800.0) / 4600.0) * PI)
	var low_range_boost := 1.72 if state.low_range_4l else 1.0
	var diff_lock_boost := 1.18 if state.diff_lock else 1.0
	var overheat_factor := 0.45 if state.is_overheated else 1.0
	var sink_penalty := 1.0 - state.sink_depth * (0.35 if state.diff_lock else 0.65)

	var sand_bonus := float(tire_mod["grip_sand_bonus"]) if (center_surf == GameTypes.SurfaceId.SOFT_SAND or center_surf == GameTypes.SurfaceId.FIRM_SAND) else 0.0
	var effective_grip := clampf(
		surf_def.grip + sand_bonus + (0.14 if state.diff_lock else 0.0),
		0.22,
		1.0
	)

	var slope_gravity := -forward_slope * 14.5

	var drive_accel := 0.0
	var braking_only := false
	if grounded_count > 0:
		if has_fuel and input.throttle > 0.01:
			var base_accel := 12.8 * input.throttle * rpm_factor * low_range_boost * diff_lock_boost * overheat_factor * sink_penalty
			var traction_cap := effective_grip * (22.0 if state.low_range_4l else 16.5)
			drive_accel += minf(base_accel, traction_cap)
		if input.brake > 0.01:
			if has_reverse_gate:
				# Reverse safety gate active: brake strictly stops motion toward 0.0
				braking_only = not reverse_engaged
				if state.forward_speed > 0.05:
					drive_accel -= 22.0 * input.brake * effective_grip
				elif state.forward_speed < -0.05:
					drive_accel += 22.0 * input.brake * effective_grip
				else:
					slope_gravity *= (1.0 - minf(1.0, input.brake * 0.95))
			else:
				# Legacy plain ControlInput compatibility
				if state.forward_speed > 0.35:
					braking_only = true
					drive_accel -= 22.0 * input.brake * effective_grip
				elif has_fuel:
					drive_accel -= 8.8 * input.brake * low_range_boost * effective_grip * sink_penalty
		if has_reverse_gate and reverse_engaged and reverse_input > 0.01 and has_fuel:
			drive_accel -= 9.2 * reverse_input * low_range_boost * effective_grip * sink_penalty

	var rolling_drag := (1.15 * surf_def.drag_mult * float(tire_mod["drag_mult"]) + state.sink_depth * 3.8) * signf(state.forward_speed)
	var aero_drag := 0.018 * state.forward_speed * absf(state.forward_speed)
	var hb_drag := (13.5 * signf(state.forward_speed) * effective_grip) if input.handbrake else 0.0

	var prev_fwd := state.forward_speed
	var next_fwd := prev_fwd + (drive_accel + slope_gravity - aero_drag - hb_drag) * dt
	var active_pedal := maxf(input.throttle, maxf(input.brake, reverse_input))
	if absf(prev_fwd) > 0.05:
		var drag_step := rolling_drag * dt
		if absf(drag_step) >= absf(next_fwd) and active_pedal < 0.05:
			next_fwd = 0.0
		else:
			next_fwd -= drag_step
	elif active_pedal < 0.05 and absf(slope_gravity) < 1.2:
		next_fwd = 0.0

	if braking_only:
		if prev_fwd >= 0.0 and next_fwd < 0.0:
			next_fwd = 0.0
		elif prev_fwd <= 0.0 and next_fwd > 0.0:
			next_fwd = 0.0

	next_fwd = clampf(next_fwd, -9.5, top_speed_ms)
	var long_accel := clampf((next_fwd - prev_fwd) / dt, -22.0, 18.0)
	state.forward_speed = next_fwd

	# 5. Dynamic weight transfer, progressive lateral slip & weighty GTA IV chassis roll/pitch
	var chassis_weight_n := CHASSIS_MASS_KG * 9.81
	var cg_height_m := 0.62
	var long_transfer := clampf((CHASSIS_MASS_KG * long_accel * cg_height_m) / (chassis_weight_n * wheelbase), -0.24, 0.24)
	var front_load := clampf(0.52 - long_transfer, 0.25, 0.80)
	var rear_load := clampf(0.48 + long_transfer, 0.20, 0.75)
	var front_grip_factor := clampf(front_load / 0.52, 0.65, 1.38)
	var rear_grip_factor := clampf(rear_load / 0.48, 0.55, 1.35) * (0.28 if input.handbrake else 1.0)

	var steer_lerp := 1.0 - exp(-9.5 * dt)
	state.steer_visual += (input.steer - state.steer_visual) * steer_lerp

	var damage_pull := ((40.0 - state.hull_health) / 40.0) * 0.12 if state.hull_health < 40.0 else 0.0
	var effective_steer := clampf(state.steer_visual + damage_pull, -1.0, 1.0)

	var speed_steer_factor := minf(1.0, absf(state.forward_speed) / 3.0)
	var high_speed_tame := 1.0 / (1.0 + absf(state.forward_speed) * 0.045)
	var diff_lock_steer_penalty := 0.78 if state.diff_lock else 1.0
	var reverse_sign := 1.0 if state.forward_speed >= -0.05 else -1.0

	var total_v := maxf(1.5, hypot(state.forward_speed, state.lateral_speed))
	var slip_ratio := absf(state.lateral_speed) / total_v
	var peak_slip := 0.14 + effective_grip * 0.10
	var slip_excess := maxf(0.0, slip_ratio - peak_slip)
	var slip_grip_mult := 1.0 / (1.0 + slip_excess * 2.4)

	var steer_authority := lerpf(0.75, 1.15, effective_grip) * clampf(front_grip_factor, 0.80, 1.24)
	var base_yaw := -effective_steer * 2.20 * speed_steer_factor * high_speed_tame * diff_lock_steer_penalty * reverse_sign * steer_authority
	var rear_deficit := maxf(0.0, front_grip_factor - rear_grip_factor)
	var oversteer_yaw := base_yaw * rear_deficit * 0.42
	var align_yaw := -clampf(state.lateral_speed / total_v, -0.6, 0.6) * effective_grip * rear_grip_factor * 1.15 * (1.0 if state.forward_speed >= 0.0 else -1.0)
	var yaw_rate := base_yaw + oversteer_yaw + align_yaw

	if grounded_count > 0:
		state.heading = wrap_angle(state.heading + yaw_rate * dt)
		var side_slope := (right_ground_y - left_ground_y) / track_width
		state.lateral_speed += (yaw_rate * state.forward_speed * 0.24 - side_slope * 6.5) * dt
		var lat_grip := effective_grip * slip_grip_mult * rear_grip_factor
		var lat_damp := exp(-lat_grip * 7.2 * dt)
		state.lateral_speed *= lat_damp

	var lat_accel := -yaw_rate * state.forward_speed
	var terrain_pitch := atan2(front_ground_y - rear_ground_y, wheelbase)
	var terrain_roll := atan2(right_ground_y - left_ground_y, track_width)
	var accel_pitch_bias := clampf(long_accel * 0.0085, -0.14, 0.14) / suspension.stiffness
	var steer_roll_bias := clampf(lat_accel * 0.011 - state.lateral_speed * 0.012, -0.16, 0.16) / suspension.stiffness
	var target_pitch := clampf(terrain_pitch + accel_pitch_bias, -0.58, 0.58)
	var target_roll := clampf(terrain_roll + steer_roll_bias, -0.54, 0.54)

	var rot_spring_pitch := 15.5 * suspension.stiffness
	var rot_damp_pitch := 5.2 * suspension.damping
	var rot_spring_roll := 14.0 * suspension.stiffness
	var rot_damp_roll := 4.8 * suspension.damping
	state.pitch_vel += ((target_pitch - state.pitch) * rot_spring_pitch - state.pitch_vel * rot_damp_pitch) * dt
	state.roll_vel += ((target_roll - state.roll) * rot_spring_roll - state.roll_vel * rot_damp_roll) * dt
	state.pitch = clampf(state.pitch + state.pitch_vel * dt, -0.65, 0.65)
	state.roll = clampf(state.roll + state.roll_vel * dt, -0.65, 0.65)

	var new_sin_h := sin(state.heading)
	var new_cos_h := cos(state.heading)
	var move_fwd_x := -new_sin_h
	var move_fwd_z := -new_cos_h
	var move_right_x := new_cos_h
	var move_right_z := -new_sin_h

	var dx := (move_fwd_x * state.forward_speed + move_right_x * state.lateral_speed) * dt
	var dz := (move_fwd_z * state.forward_speed + move_right_z * state.lateral_speed) * dt
	state.x += dx
	state.z += dz

	var step_dist := hypot(dx, dz)
	state.distance_traveled += step_dist
	state.speed_kmh = int(round(hypot(state.forward_speed, state.lateral_speed) * 3.6))

	var spin_delta := (state.forward_speed * dt) / WHEEL_RADIUS
	for i in range(4):
		var wheel_spin := spin_delta
		if input.handbrake and i >= 2:
			wheel_spin = 0.0
		state.wheels[i].spin_angle += wheel_spin
		state.wheels[i].steer_angle = (-effective_steer * 0.48) if bool(WHEEL_OFFSETS[i]["is_front"]) else 0.0

	# 6. Obstacle & solid POI collisions (2D capsule-circle response + soft bush drag)
	var obstacles := TerrainGen.get_nearby_obstacles(state.x, state.z, region_id, 1)
	for obs in obstacles:
		if obs.kind != "bush" and obs.kind != "saxaul":
			continue
		var dist := hypot(state.x - obs.x, state.z - obs.z)
		if dist < 1.35 + obs.radius:
			state.forward_speed *= pow(0.55, dt * 4.0)

	var colliders := TerrainGen.get_nearby_solid_colliders(state.x, state.z, region_id, 45.0)
	var car_half_len := 1.15
	var car_half_width := 1.05
	for col in colliders:
		var rel_x := col.x - state.x
		var rel_z := col.z - state.z
		var proj := clampf(rel_x * move_fwd_x + rel_z * move_fwd_z, -car_half_len, car_half_len)
		var closest_x := state.x + move_fwd_x * proj
		var closest_z := state.z + move_fwd_z * proj

		var ox := closest_x - col.x
		var oz := closest_z - col.z
		var dist := hypot(ox, oz)
		var min_dist := car_half_width + col.radius
		if dist < min_dist:
			var nx := (ox / dist) if dist > 0.0001 else -move_fwd_x
			var nz := (oz / dist) if dist > 0.0001 else -move_fwd_z
			var overlap := min_dist - dist
			state.x += nx * (overlap + 0.03)
			state.z += nz * (overlap + 0.03)

			var vx := move_fwd_x * state.forward_speed + move_right_x * state.lateral_speed
			var vz := move_fwd_z * state.forward_speed + move_right_z * state.lateral_speed
			var vn := vx * nx + vz * nz

			if vn < 0.0:
				var restitution := 0.22
				var impulse := -(1.0 + restitution) * vn
				vx += nx * impulse
				vz += nz * impulse

				var tx := -nz
				var tz := nx
				var vt := (vx * tx + vz * tz) * 0.88
				var vn_after := vx * nx + vz * nz
				vx = vn_after * nx + vt * tx
				vz = vn_after * nz + vt * tz

				state.forward_speed = vx * move_fwd_x + vz * move_fwd_z
				state.lateral_speed = vx * move_right_x + vz * move_right_z

				var side_dot := nx * move_right_x + nz * move_right_z
				var yaw_kick := proj * side_dot * minf(1.0, absf(vn) / 10.0) * 0.28
				state.heading = wrap_angle(state.heading + yaw_kick)

				var impact_speed := absf(vn)
				if impact_speed > 2.8:
					var strength := minf(1.0, (impact_speed - 2.3) / 14.0)
					state.trauma = minf(1.0, state.trauma + 0.3 + strength * 0.55)
					state.hitstop_timer = 0.045 if strength > 0.4 else 0.0
					state.last_impact_strength = maxf(state.last_impact_strength, strength)
					var dmg_mult := 0.45 if difficulty == GameTypes.DifficultyMode.RELAXED else 1.0
					var dmg := roundf((4.0 + strength * 16.0) * dmg_mult)
					state.hull_health = maxf(0.0, state.hull_health - dmg)
					if dmg >= 10.0:
						var label := "صخره" if col.kind == "rock" else "مانع"
						emit_toast(state, "برخورد با %s! سلامت بدنه %d٪" % [label, int(round(state.hull_health))], "error")

	# Synchronize all 4 wheels cleanly to post-integration terrain contact
	_sync_wheels_to_ground(state, region_id)
	var sync_comp := 0.0
	for i in range(4):
		sync_comp += state.wheels[i].compression
	state.suspension_pct = int(round(clampf((sync_comp / 4.0) * 100.0, 0.0, 100.0)))

	# 7. Fuel consumption & range estimate
	var load := (
		0.045
		+ input.throttle * 0.36
		+ (0.08 if state.low_range_4l else 0.0)
		+ maxf(0.0, forward_slope) * 0.28
		+ state.sink_depth * 0.16
	)
	var diff_fuel_mult := 0.55 if difficulty == GameTypes.DifficultyMode.RELAXED else 1.0
	var fuel_burn_rate := load * surf_def.fuel_mult * float(tire_mod["fuel_mult"]) * diff_fuel_mult * 0.58
	state.fuel = maxf(0.0, state.fuel - fuel_burn_rate * dt)

	var est_speed_km_per_sec := maxf(0.011, absf(state.forward_speed) / 1000.0)
	var instant_range_km := (state.fuel / maxf(0.05, fuel_burn_rate)) * est_speed_km_per_sec
	state.range_estimate_km += (clampf(instant_range_km, 0.0, 12.0) - state.range_estimate_km) * minf(1.0, dt * 1.5)

	# 8. Biome tracking, engine temperature & dynamic DesertNetwork POIs
	var biome_sample := DesertBiomes.sample_biome(state.x, state.z, state.world_seed, region.primary_biome)
	state.current_biome = biome_sample.dominant_biome
	if not state.discovered_biomes.has(state.current_biome):
		state.discovered_biomes.append(state.current_biome)
		var bdef := Regions.get_biome(state.current_biome)
		emit_toast(state, "کشف زیست‌بوم جدید: %s" % bdef.name_fa, "terracotta")

	var in_heat_zone := biome_sample.heat_field > 0.80
	var in_oasis_zone := false

	var nearby_pois := TerrainGen.get_pois_in_radius(state.x, state.z, 240.0, region_id)
	for p in nearby_pois:
		var dist := hypot(state.x - p.x, state.z - p.z)
		if p.type == "hazard" and dist < p.radius:
			if biome_sample.dominant_biome != GameTypes.BiomeId.SALT_PLAYA:
				in_heat_zone = true

		if dist < p.radius + 14.0 and not state.discovered_poi_ids.has(p.id):
			state.discovered_poi_ids.append(p.id)

		if p.type == "oasis" and dist < p.radius + 6.0:
			in_oasis_zone = true
			if not state.collected_poi_ids.has(p.id):
				state.collected_poi_ids.append(p.id)
				state.last_pickup_kind = "oasis"
				emit_toast(state, "%s — موتور خنک شد" % p.name_fa, "teal")
		elif p.type == "fuel" and dist < p.radius + 3.0 and not state.collected_poi_ids.has(p.id):
			state.collected_poi_ids.append(p.id)
			var added := p.fuel_amount if p.fuel_amount > 0.0 else 24.0
			state.fuel = minf(state.max_fuel, state.fuel + added)
			state.last_pickup_kind = "fuel"
			emit_toast(state, "+%d لیتر سوخت از %s" % [int(round(added)), p.name_fa], "teal")
		elif p.type == "viewpoint" and dist < p.radius + 5.0 and not state.collected_poi_ids.has(p.id):
			state.collected_poi_ids.append(p.id)
			state.last_pickup_kind = "viewpoint"
			res.has_revealed_poi = true
			res.revealed_x = p.x
			res.revealed_z = p.z
			res.revealed_radius = p.reveal_radius if p.reveal_radius > 0.0 else 950.0
			emit_toast(state, "%s فتح شد — ۹۵۰ متر از نقشه آشکار شد" % p.name_fa, "terracotta")
		elif p.type == "landmark" and dist < p.radius + 5.0 and not state.collected_poi_ids.has(p.id):
			state.collected_poi_ids.append(p.id)
			state.hull_health = minf(100.0, state.hull_health + 25.0)
			state.last_pickup_kind = "landmark"
			emit_toast(state, "کشف %s (+۲۵٪ تعمیر بدنه)" % p.name_fa, "terracotta")
		elif p.type == "camp" and dist < p.radius and state.elapsed_sec > 12.0:
			state.engine_temp = maxf(55.0, state.engine_temp - 25.0 * dt)
			state.hull_health = minf(100.0, state.hull_health + 12.0 * dt)

	state.in_heat_zone = in_heat_zone

	var noon_heat := maxf(0.0, 1.0 - absf(state.time_of_day - 0.5) * 4.0)
	var ambient_temp := 52.0 + biome_sample.ambient_heat * 20.0 + noon_heat * 10.0 + (16.0 if in_heat_zone else 0.0)
	var heat_load := (
		(
			input.throttle * 14.0
			+ (7.0 if center_surf == GameTypes.SurfaceId.SOFT_SAND else 0.0)
			+ state.sink_depth * 12.0
			+ (4.0 if state.low_range_4l else 0.0)
			+ (6.0 if state.hull_health < 50.0 else 0.0)
		)
		* (0.55 if difficulty == GameTypes.DifficultyMode.RELAXED else 1.0)
	)
	var airflow_cool := minf(14.0, abs_speed * 0.65) + (35.0 if in_oasis_zone else 0.0)
	var target_temp := clampf(ambient_temp + heat_load - airflow_cool, 48.0, 118.0)
	state.engine_temp += (target_temp - state.engine_temp) * minf(1.0, dt * (1.8 if in_oasis_zone else 0.35))

	if not state.is_overheated and state.engine_temp >= 104.0:
		state.is_overheated = true
		emit_toast(state, "هشدار داغ‌کردن موتور! سرعت را کم کن یا به واحه برو", "ochre")
	elif state.is_overheated and state.engine_temp <= 92.0:
		state.is_overheated = false

	# Stage destination check & infinite stage progression
	var stage_target := state.active_stage.target_pos
	var stage_dist := hypot(stage_target.x - state.x, stage_target.y - state.z)
	if stage_dist < 28.0:
		res.stage_completed = true
		res.completed_stage_index = state.stage_index
		res.has_revealed_poi = true
		res.revealed_x = stage_target.x
		res.revealed_z = stage_target.y
		res.revealed_radius = 420.0

		state.stages_completed += 1
		state.stage_index += 1
		var fuel_topup := 28.0 if difficulty == GameTypes.DifficultyMode.SURVIVAL else state.max_fuel
		var hull_topup := 55.0 if difficulty == GameTypes.DifficultyMode.SURVIVAL else 100.0
		state.fuel = minf(state.max_fuel, state.fuel + fuel_topup)
		state.hull_health = minf(100.0, state.hull_health + hull_topup)
		state.engine_temp = maxf(55.0, state.engine_temp - 20.0)
		state.last_pickup_kind = "stage_complete"

		state.active_stage = DesertNetwork.generate_next_stage(
			state.stage_index,
			Vector2(state.x, state.z),
			state.world_seed,
			region.primary_biome
		)
		stage_dist = hypot(state.active_stage.target_pos.x - state.x, state.active_stage.target_pos.y - state.z)
		emit_toast(state, "مرحله %d فتح شد! سوخت و تعمیر در کمپ — مقصد بعدی: %s" % [res.completed_stage_index, state.active_stage.target_name_fa], "terracotta")

	state.distance_to_dest = stage_dist

	if state.hull_health <= 0.0:
		state.fail_reason = "damage"
		res.outcome = "gameover"
		return res

	if state.fuel <= 0.01 and absf(state.forward_speed) < 0.35:
		state.fail_reason = "fuel"
		res.outcome = "gameover"
		return res

	return res


static func build_hud_snapshot(
	state: GameTypes.VehicleSimState,
	region_id: String,
	has_waypoint: bool,
	custom_waypoint: Vector2
) -> GameTypes.HudSnapshot:
	var region := Regions.get_region(region_id)
	var stage := state.active_stage
	if stage == null:
		stage = DesertNetwork.generate_next_stage(maxi(1, state.stage_index), Vector2(state.x, state.z), state.world_seed if state.world_seed > 0 else region.seed_val, region.primary_biome)

	var target_x := custom_waypoint.x if has_waypoint else stage.target_pos.x
	var target_z := custom_waypoint.y if has_waypoint else stage.target_pos.y
	var target_label_fa := "نقطه نشانه‌گذاری‌شده" if has_waypoint else stage.target_name_fa

	var dx := target_x - state.x
	var dz := target_z - state.z
	var target_dist_meters := hypot(dx, dz)
	var target_heading := atan2(-dx, -dz)
	var rel_bearing_rad := wrap_angle(target_heading - state.heading)
	var target_bearing_deg := int(round(rad_to_deg(rel_bearing_rad)))

	var snap := GameTypes.HudSnapshot.new()
	snap.speed_kmh = int(round(state.speed_kmh))
	snap.gear = state.gear
	snap.rpm = int(round(state.rpm))
	snap.fuel = roundf(state.fuel * 10.0) / 10.0
	snap.max_fuel = state.max_fuel
	snap.range_estimate_km = roundf(state.range_estimate_km * 10.0) / 10.0
	snap.distance_traveled_km = roundf((state.distance_traveled / 1000.0) * 100.0) / 100.0
	snap.distance_to_dest_km = roundf((state.distance_to_dest / 1000.0) * 100.0) / 100.0
	snap.total_trip_km = stage.stage_distance_km
	snap.slope_deg = state.slope_deg
	snap.suspension_pct = state.suspension_pct
	snap.engine_temp = int(round(state.engine_temp))
	snap.hull_health = int(round(state.hull_health))
	snap.sink_depth = int(round(state.sink_depth * 100.0))
	snap.x = int(round(state.x))
	snap.z = int(round(-state.z))
	snap.heading = state.heading
	snap.target_bearing_deg = target_bearing_deg
	snap.target_dist_meters = int(round(target_dist_meters))
	snap.target_label_fa = target_label_fa
	snap.surface_name_fa = Regions.get_surface(state.surface).name_fa
	snap.surface_id = state.surface
	snap.low_range_4l = state.low_range_4l
	snap.diff_lock = state.diff_lock
	snap.tire_pressure = state.tire_pressure
	snap.in_heat_zone = state.in_heat_zone
	snap.is_overheated = state.is_overheated
	snap.sandstorm_phase = state.sandstorm_phase
	snap.sandstorm_timer = int(ceil(state.sandstorm_timer))
	snap.time_of_day = state.time_of_day
	snap.elapsed_sec = int(floor(state.elapsed_sec))
	snap.collected_count = state.collected_poi_ids.size()
	snap.discovered_count = state.discovered_poi_ids.size()
	snap.total_pois = maxi(state.discovered_poi_ids.size(), 6)
	snap.recovery_cooldown = int(ceil(state.recovery_cooldown))
	snap.toast = state.toast
	snap.current_biome = state.current_biome
	snap.current_biome_name_fa = Regions.get_biome(state.current_biome).name_fa
	snap.stage_index = state.stage_index
	snap.stages_completed = state.stages_completed
	snap.active_stage = stage
	snap.discovered_biomes = state.discovered_biomes.duplicate()
	snap.binoculars_active = state.binoculars_active
	snap.sun_azimuth_deg = state.sun_azimuth_deg
	return snap
