extends SceneTree

var _failures: int = 0
var _passes: int = 0


func _assert_true(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
	else:
		_failures += 1
		printerr("FAIL: " + msg)


func _init() -> void:
	print("=== KavirNavard Godot Port Automated Test Suite ===")
	_test_terrain()
	_test_desert_biomes_and_network()
	_test_physics()
	_test_paper_map_and_full_map_ui()
	_test_glb_assets_and_vehicle_rig()
	_test_input_controller()
	_test_gta4_physics_and_chase_cam()
	_test_lod_and_tire_tracks()
	_test_save_data()
	_test_main_scene_boot()

	print("Passed: %d | Failed: %d" % [_passes, _failures])
	quit(1 if _failures > 0 else 0)


func _test_terrain() -> void:
	# 1. barchan_profile
	var start := TerrainGen.barchan_profile(0.0)
	var peak := TerrainGen.barchan_profile(0.7)
	var slip := TerrainGen.barchan_profile(0.85)
	_assert_true(start >= 0.0 and start <= 0.01, "barchan start in [0, 0.01]")
	_assert_true(peak > 0.99, "barchan peak > 0.99")
	_assert_true(slip > 0.4 and slip < 0.6, "barchan slip in (0.4, 0.6)")

	# 2. Deterministic & flattened spawn across all 4 regions
	for reg in Regions.get_all_regions():
		var h1 := TerrainGen.get_terrain_height(0.0, 0.0, reg.id)
		var h2 := TerrainGen.get_terrain_height(0.0, 0.0, reg.id)
		_assert_true(is_equal_approx(h1, h2), "deterministic height in " + reg.id)
		_assert_true(is_finite(h1) and absf(h1 - 0.6) < 0.05, "spawn pad flat in " + reg.id)

		var slope_info := TerrainGen.get_terrain_slope_and_normal(0.0, 0.0, reg.id)
		_assert_true(slope_info.slope < 0.08, "spawn slope gentle in " + reg.id)
		_assert_true(
			TerrainGen.get_surface_type(0.0, 0.0, slope_info.height, slope_info.slope, reg.id) == GameTypes.SurfaceId.TRAIL,
			"spawn on expedition trail in " + reg.id
		)

		# 3. No obstacles inside safety radius
		for cx in range(-1, 2):
			for cz in range(-1, 2):
				var obs := TerrainGen.get_cell_obstacle(cx, cz, reg.id)
				if obs != null:
					var d := Vector2(obs.x, obs.z).length()
					_assert_true(d >= 36.0, "obstacle outside spawn safety radius in " + reg.id)

	# 4. Distinct region signatures
	var lut_h := TerrainGen.get_terrain_height(220.0, -450.0, "lut")
	var kal_h := TerrainGen.get_terrain_height(220.0, -450.0, "kaluts")
	var mar_h := TerrainGen.get_terrain_height(220.0, -450.0, "maranjab")
	var rig_h := TerrainGen.get_terrain_height(220.0, -450.0, "rig_jenn")
	_assert_true(not is_equal_approx(lut_h, kal_h), "lut != kaluts elevation")
	_assert_true(not is_equal_approx(mar_h, rig_h), "maranjab != rig_jenn elevation")

	# 5. +-50km determinism & sample_terrain_vertex + 6 prop kinds
	var far_coords := [Vector2(50000.0, -50000.0), Vector2(-50000.0, 50000.0)]
	for fc in far_coords:
		var fh1 := TerrainGen.get_terrain_height(fc.x, fc.y, "lut")
		var fh2 := TerrainGen.get_terrain_height(fc.x, fc.y, "lut")
		_assert_true(is_finite(fh1) and is_equal_approx(fh1, fh2), "TerrainGen deterministic at (%.0f, %.0f)" % [fc.x, fc.y])
		var vs1 := TerrainGen.sample_terrain_vertex(fc.x, fc.y, "lut")
		var vs2 := TerrainGen.sample_terrain_vertex(fc.x, fc.y, "lut")
		_assert_true(is_finite(vs1.height) and is_equal_approx(vs1.height, vs2.height), "sample_terrain_vertex deterministic at (%.0f, %.0f)" % [fc.x, fc.y])
		_assert_true(vs1.ny > 0.0 and vs1.salt_wetness >= 0.0 and vs1.salt_wetness <= 1.0, "sample_terrain_vertex valid attributes at +-50km")

	var valid_prop_kinds := ["rock", "kalut_pillar", "bush", "saxaul", "route_post", "salt_outcrop"]
	var found_props := 0
	for cx in range(-12, 13):
		for cz in range(-12, 13):
			var props := TerrainGen.get_cell_props(cx, cz, "kaluts")
			for pr in props:
				found_props += 1
				_assert_true(valid_prop_kinds.has(pr.kind), "get_cell_props valid kind: " + pr.kind)
	_assert_true(found_props > 0, "get_cell_props spawns desert props")

	# 6. Endless macro-cell POIs, biome weights, and solid colliders
	var bw := TerrainGen.get_biome_weights(12000.0, -15000.0, "lut")
	var bw_sum := 0.0
	for w in bw:
		bw_sum += w
	_assert_true(absf(bw_sum - 1.0) < 0.02, "get_biome_weights sums to 1.0")
	var dom_b := TerrainGen.get_dominant_biome(12000.0, -15000.0, "lut")
	_assert_true(dom_b >= 0 and dom_b <= 5, "get_dominant_biome in 0..5")

	var far_pois := TerrainGen.get_pois_in_radius(12000.0, -15000.0, 1000.0, "lut")
	_assert_true(far_pois.size() >= 2, "get_pois_in_radius returns procedural POIs far from origin")
	for p in far_pois:
		if p.is_procedural and p.type != "hazard":
			var p_elev := TerrainGen.get_poi_elevation(p, "lut")
			var p_slope := TerrainGen.get_terrain_slope_and_normal(p.x, p.z, "lut")
			_assert_true(is_finite(p_elev) and p_slope.slope < 0.08, "procedural POI sits on flat pad: " + p.id)

	var spawn_cols := TerrainGen.get_nearby_solid_colliders(0.0, 0.0, "lut", 30.0)
	for c in spawn_cols:
		_assert_true(Vector2(c.x, c.z).length() > c.radius + 2.0, "solid collider not overlapping spawn (0,0)")


func _test_desert_biomes_and_network() -> void:
	var seed_val := 104729
	var coords := [Vector2(0.0, 0.0), Vector2(50000.0, -50000.0), Vector2(-50000.0, 50000.0)]
	for c in coords:
		var b1 := DesertBiomes.sample_biome(c.x, c.y, seed_val, GameTypes.BiomeId.ERG_DUNES)
		var b2 := DesertBiomes.sample_biome(c.x, c.y, seed_val, GameTypes.BiomeId.ERG_DUNES)
		_assert_true(b1.dominant_biome == b2.dominant_biome, "DesertBiomes deterministic dominant_biome at (%.0f, %.0f)" % [c.x, c.y])
		_assert_true(b1.dominant_biome >= 0 and b1.dominant_biome <= 5, "DesertBiomes dominant_biome in 0..5")
		var w_sum := 0.0
		for w in b1.weights:
			w_sum += w
		_assert_true(absf(w_sum - 1.0) < 0.02, "DesertBiomes weights sum ~ 1.0 (%.4f)" % w_sum)
		_assert_true(absf(b1.wind_dir.length() - 1.0) < 0.02, "DesertBiomes wind_dir normalized")

	# DesertNetwork sectors at origin and +-50km
	var sec0 := DesertNetwork.get_sector_data(0, 0, seed_val, GameTypes.BiomeId.ERG_DUNES)
	var sec_far1 := DesertNetwork.get_sector_data(31, -31, seed_val, GameTypes.BiomeId.ERG_DUNES)
	var sec_far2 := DesertNetwork.get_sector_data(31, -31, seed_val, GameTypes.BiomeId.ERG_DUNES)
	_assert_true(sec0.pois.size() > 0 and sec0.segments.size() >= 2, "sector (0,0) has POIs and trail/wadi segments")
	_assert_true(sec_far1.hub.is_equal_approx(sec_far2.hub), "sector (31,-31) deterministic hub")
	_assert_true(sec_far1.pois.size() == sec_far2.pois.size(), "sector (31,-31) deterministic POIs")

	var has_trail := false
	var has_wadi := false
	for sx in range(-1, 2):
		for sz in range(-1, 2):
			var s := DesertNetwork.get_sector_data(sx, sz, seed_val, GameTypes.BiomeId.ERG_DUNES)
			for seg in s.segments:
				if str(seg["kind"]) == "trail":
					has_trail = true
				elif str(seg["kind"]) == "wadi":
					has_wadi = true
	_assert_true(has_trail and has_wadi, "nearby sectors have both trail and wadi segments")

	var pinf := DesertNetwork.get_path_influence(sec0.hub.x, sec0.hub.y, seed_val, GameTypes.BiomeId.ERG_DUNES)
	_assert_true(pinf.poi_flatten < 0.5, "DesertNetwork flattens terrain at sector hub")

	var near_pois := DesertNetwork.query_nearby_pois(0.0, 0.0, 2400.0, seed_val, GameTypes.BiomeId.ERG_DUNES)
	_assert_true(near_pois.size() >= 3, "query_nearby_pois returns POIs within 2400m")

	# Infinite stage progression
	var st1 := DesertNetwork.generate_next_stage(1, Vector2.ZERO, seed_val, GameTypes.BiomeId.ERG_DUNES)
	var st2 := DesertNetwork.generate_next_stage(2, st1.target_pos, seed_val, GameTypes.BiomeId.ERG_DUNES)
	var st3 := DesertNetwork.generate_next_stage(3, st2.target_pos, seed_val, GameTypes.BiomeId.ERG_DUNES)
	_assert_true(st1.stage_index == 1 and st2.stage_index == 2 and st3.stage_index == 3, "stage indices increment 1->2->3")
	_assert_true(st1.stage_distance_km > 0.5 and st2.stage_distance_km > 0.5, "stages have positive distance_km")
	_assert_true(not st1.target_pos.is_equal_approx(st2.target_pos), "stage 2 advances to a new target")


func _test_physics() -> void:
	var neutral := GameTypes.ControlInput.new()
	var full_throttle := GameTypes.ControlInput.new()
	full_throttle.throttle = 1.0
	var bal_susp: GameTypes.SuspensionConfig = Regions.get_suspension_preset("balanced")["config"]

	# 1. Idle start
	var st := VehicleSim.create_initial_state("lut")
	for _i in range(60):
		var res := VehicleSim.step_simulation(st, neutral, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
		_assert_true(res.outcome == "playing", "idle stays playing")
	_assert_true(st.fuel > 40.0, "idle fuel > 40")
	_assert_true(st.hull_health == 100.0, "idle hull == 100")
	_assert_true(absf(float(st.speed_kmh)) < 3.0, "idle speed < 3")

	# 2. Throttle accelerates north (-Z) and consumes fuel
	var st2 := VehicleSim.create_initial_state("lut")
	var start_z := st2.z
	var start_fuel := st2.fuel
	for _i in range(120):
		VehicleSim.step_simulation(st2, full_throttle, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
	_assert_true(st2.z < start_z - 10.0, "vehicle moved north (-Z)")
	_assert_true(st2.speed_kmh > 25, "vehicle speed > 25 km/h")
	_assert_true(st2.fuel < start_fuel, "fuel consumed when accelerating")
	_assert_true(st2.distance_traveled > 10.0, "distance traveled > 10m")

	# 3. 4L low-range cap
	var s4h := VehicleSim.create_initial_state("rig_jenn")
	var s4l := VehicleSim.create_initial_state("rig_jenn")
	s4l.low_range_4l = true
	for _i in range(300):
		VehicleSim.step_simulation(s4h, full_throttle, "rig_jenn", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
		VehicleSim.step_simulation(s4l, full_throttle, "rig_jenn", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
	_assert_true(s4l.speed_kmh <= 42, "4L caps around 40 km/h")
	_assert_true(s4h.speed_kmh > s4l.speed_kmh, "4H faster than 4L")

	# 4. Fuel cache pickup via DesertNetwork
	var fuel_poi: GameTypes.PoiDef = null
	for sx in range(-1, 2):
		for sz in range(-1, 2):
			var sec := DesertNetwork.get_sector_data(sx, sz, st2.world_seed, Regions.get_region("lut").primary_biome)
			for p in sec.pois:
				if p.type == "fuel":
					fuel_poi = p
					break
			if fuel_poi != null:
				break
		if fuel_poi != null:
			break
	_assert_true(fuel_poi != null, "DesertNetwork generated a fuel POI")
	if fuel_poi != null:
		var st_fuel := VehicleSim.create_initial_state("lut")
		st_fuel.fuel = 10.0
		st_fuel.x = fuel_poi.x
		st_fuel.z = fuel_poi.z
		VehicleSim.step_simulation(st_fuel, neutral, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
		_assert_true(st_fuel.fuel > 25.0, "fuel cache replenished fuel")
		_assert_true(st_fuel.last_pickup_kind == "fuel", "pickup kind is fuel")
		_assert_true(st_fuel.collected_poi_ids.has(fuel_poi.id), "fuel POI recorded as collected")

	# 5. Viewpoint 950m reveal via DesertNetwork
	var vp_poi: GameTypes.PoiDef = null
	for sx in range(-2, 3):
		for sz in range(-2, 3):
			var sec := DesertNetwork.get_sector_data(sx, sz, st2.world_seed, Regions.get_region("lut").primary_biome)
			for p in sec.pois:
				if p.type == "viewpoint":
					vp_poi = p
					break
			if vp_poi != null:
				break
		if vp_poi != null:
			break
	_assert_true(vp_poi != null, "DesertNetwork generated a viewpoint POI")
	if vp_poi != null:
		var st_vp := VehicleSim.create_initial_state("lut")
		st_vp.x = vp_poi.x
		st_vp.z = vp_poi.z
		var vp_res := VehicleSim.step_simulation(st_vp, neutral, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
		_assert_true(vp_res.has_revealed_poi and vp_res.revealed_radius >= 950.0, "viewpoint reveals >= 950m")

	# 6. Infinite driving without radius clamp & infinite stage completion
	var st_inf := VehicleSim.create_initial_state("maranjab")
	st_inf.x = 12500.0
	st_inf.z = -14200.0
	var inf_res := VehicleSim.step_simulation(st_inf, full_throttle, "maranjab", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
	_assert_true(inf_res.outcome == "playing" and Vector2(st_inf.x, st_inf.z).length() > 10000.0, "vehicle drives beyond 10km without radius clamp")

	var st_stage := VehicleSim.create_initial_state("maranjab")
	st_stage.fuel = 12.0
	st_stage.hull_health = 40.0
	st_stage.x = st_stage.active_stage.target_pos.x
	st_stage.z = st_stage.active_stage.target_pos.y
	var stage_res := VehicleSim.step_simulation(st_stage, neutral, "maranjab", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
	_assert_true(stage_res.outcome == "playing", "stage completion continues expedition")
	_assert_true(stage_res.stage_completed and stage_res.completed_stage_index == 1, "stage 1 completed")
	_assert_true(st_stage.stages_completed == 1 and st_stage.stage_index == 2, "stage index advanced to 2")
	_assert_true(st_stage.fuel > 30.0 and st_stage.hull_health > 80.0, "stage completion refuels and repairs")

	# 6. Gameover on empty fuel
	var st_empty := VehicleSim.create_initial_state("lut")
	st_empty.fuel = 0.0
	st_empty.forward_speed = 0.0
	var empty_res := VehicleSim.step_simulation(st_empty, neutral, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
	_assert_true(empty_res.outcome == "gameover" and st_empty.fail_reason == "fuel", "empty fuel triggers gameover")

	# 7. Recovery board
	var st_rec := VehicleSim.create_initial_state("rig_jenn")
	st_rec.sink_depth = 0.78
	var rec_ok := VehicleSim.trigger_recovery_board(st_rec, "rig_jenn")
	_assert_true(rec_ok, "recovery board triggered")
	_assert_true(st_rec.sink_depth == 0.0 and st_rec.recovery_cooldown > 0.0, "recovery cleared sink and set cooldown")
	_assert_true(not VehicleSim.trigger_recovery_board(st_rec, "rig_jenn"), "recovery cooldown blocks immediate reuse")

	# 8. HUD snapshot & toast auto-dismiss
	var snap := VehicleSim.build_hud_snapshot(st2, "lut", false, Vector2.ZERO)
	_assert_true(snap.target_dist_meters > 1000, "HUD snapshot distance > 1000m")

	var st_toast := VehicleSim.create_initial_state("lut")
	VehicleSim.emit_toast(st_toast, "تست اعلان", "teal")
	_assert_true(st_toast.toast != null, "toast emitted")
	for _i in range(60):
		VehicleSim.step_simulation(st_toast, neutral, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
	_assert_true(st_toast.toast != null, "toast visible after 1s")
	for _i in range(180):
		VehicleSim.step_simulation(st_toast, neutral, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
	_assert_true(st_toast.toast == null, "toast auto-cleared after 3.5s")

	# 9. All 4 regions sustained driving
	for reg in Regions.get_all_regions():
		var rs := VehicleSim.create_initial_state(reg.id)
		var inp := GameTypes.ControlInput.new()
		inp.throttle = 1.0
		for i in range(180):
			inp.steer = sin(float(i) * 0.05) * 0.4
			VehicleSim.step_simulation(rs, inp, reg.id, bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
		_assert_true(is_finite(rs.x) and is_finite(rs.y) and is_finite(rs.z), reg.id + " finite pos")
		_assert_true(is_finite(rs.pitch) and is_finite(rs.roll), reg.id + " finite rot")
		_assert_true(rs.distance_traveled > 15.0, reg.id + " forward progress > 15m")

	# 10. Solid obstacle capsule collision deflection & 4-wheel ground contact
	var cols := TerrainGen.get_nearby_solid_colliders(250.0, -350.0, "kaluts", 120.0)
	var rock_col: TerrainGen.SolidCollider = null
	for c in cols:
		if c.kind == "rock" or c.kind == "kalut_pillar":
			rock_col = c
			break
	_assert_true(rock_col != null, "found solid rock/pillar collider in kaluts")
	if rock_col != null:
		var st_col := VehicleSim.create_initial_state("kaluts")
		st_col.x = rock_col.x
		st_col.z = rock_col.z + rock_col.radius + 6.0
		st_col.y = TerrainGen.get_terrain_height(st_col.x, st_col.z, "kaluts") + VehicleSim.REST_CLEARANCE
		st_col.heading = 0.0
		st_col.forward_speed = 12.0
		for _i in range(60):
			VehicleSim.step_simulation(st_col, full_throttle, "kaluts", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
		var dist_to_rock := Vector2(st_col.x - rock_col.x, st_col.z - rock_col.z).length()
		_assert_true(dist_to_rock >= rock_col.radius + 0.9, "car physically blocked/deflected by solid collider")
		_assert_true(st_col.hull_health < 100.0, "high-speed impact damages hull")

	# 4-wheel contact alignment check
	var st_wheel := VehicleSim.create_initial_state("lut")
	st_wheel.x = 180.0
	st_wheel.z = -410.0
	st_wheel.y = TerrainGen.get_terrain_height(st_wheel.x, st_wheel.z, "lut") + VehicleSim.REST_CLEARANCE
	for _i in range(60):
		VehicleSim.step_simulation(st_wheel, full_throttle, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
	var cos_pr := maxf(0.25, cos(st_wheel.pitch) * cos(st_wheel.roll))
	for i in range(4):
		var w := st_wheel.wheels[i]
		var off := VehicleSim.WHEEL_OFFSETS[i]
		var mount_y := st_wheel.y + float(off["lx"]) * sin(st_wheel.roll) * cos(st_wheel.pitch) - float(off["lz"]) * sin(st_wheel.pitch)
		var tire_bottom_y := mount_y + (w.local_y - VehicleSim.WHEEL_RADIUS) * cos_pr
		_assert_true(absf(tire_bottom_y - w.ground_y) < 0.08, "wheel %d sits cleanly on ground_y" % i)

	# 11. Zero sinking across flat, steep dunes & crests (wheels + chassis underbody)
	for test_reg in ["lut", "rig_jenn", "kaluts"]:
		var st_crest := VehicleSim.create_initial_state(test_reg)
		for step_i in range(240):
			var inp_c := GameTypes.ControlInput.new()
			inp_c.throttle = 1.0
			inp_c.steer = sin(float(step_i) * 0.04) * 0.35
			VehicleSim.step_simulation(st_crest, inp_c, test_reg, bal_susp, GameTypes.DifficultyMode.SURVIVAL, 1.0 / 60.0)
			var ch_y := TerrainGen.get_terrain_height(st_crest.x, st_crest.z, test_reg)
			_assert_true(st_crest.y >= ch_y + 0.34, "%s chassis underbody above terrain at step %d" % [test_reg, step_i])
			var c_pr := maxf(0.25, cos(st_crest.pitch) * cos(st_crest.roll))
			for wi in range(4):
				var ww := st_crest.wheels[wi]
				var woff := VehicleSim.WHEEL_OFFSETS[wi]
				var wm_y := st_crest.y + float(woff["lx"]) * sin(st_crest.roll) * cos(st_crest.pitch) - float(woff["lz"]) * sin(st_crest.pitch)
				var tb_y := wm_y + (ww.local_y - VehicleSim.WHEEL_RADIUS) * c_pr
				_assert_true(tb_y >= ww.ground_y - 0.06, "%s wheel %d does not sink at step %d" % [test_reg, wi, step_i])


func _collect_mesh_instances_recursive(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_mesh_instances_recursive(child, out)


func _count_triangles_recursive(node: Node) -> int:
	var total := 0
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances_recursive(node, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.size() <= Mesh.ARRAY_VERTEX:
				continue
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			if indices is PackedInt32Array and (indices as PackedInt32Array).size() > 0:
				total += (indices as PackedInt32Array).size() / 3
			else:
				var verts: Variant = arrays[Mesh.ARRAY_VERTEX]
				if verts is PackedVector3Array:
					total += (verts as PackedVector3Array).size() / 3
	return total


func _compute_node_local_aabb(root: Node3D) -> AABB:
	var has_aabb := false
	var combined := AABB()
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances_recursive(root, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root:
			if cur is Node3D:
				xf = (cur as Node3D).transform * xf
			cur = cur.get_parent()
		var mesh_aabb := xf * mi.mesh.get_aabb()
		if not has_aabb:
			combined = mesh_aabb
			has_aabb = true
		else:
			combined = combined.merge(mesh_aabb)
	return combined


func _collect_node_surface_materials(node: Node) -> Array[String]:
	var mats: Array[String] = []
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances_recursive(node, meshes)
	for mi in meshes:
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			if mat != null:
				mats.append(mat.resource_name)
			else:
				mats.append("")
	return mats


func _unique_sorted(items: Array[String]) -> Array[String]:
	var seen := {}
	var out: Array[String] = []
	for item in items:
		if not seen.has(item):
			seen[item] = true
			out.append(item)
	out.sort()
	return out


func _test_glb_assets_and_vehicle_rig() -> void:
	_assert_true(
		not ResourceLoader.exists("res://assets/models/landcruiser.glb")
		and not FileAccess.file_exists("res://assets/models/landcruiser.glb"),
		"legacy root landcruiser.glb removed"
	)

	var glb_paths := [
		"res://assets/models/vehicles/landcruiser.glb",
		"res://assets/models/rock_boulder.glb",
		"res://assets/models/nebka_bush.glb",
		"res://assets/models/fuel_cache.glb",
		"res://assets/models/camp_tent.glb",
		"res://assets/models/victory_arch.glb",
		"res://assets/models/oasis_palm.glb",
		"res://assets/models/cairn_landmark.glb",
		"res://assets/models/kalut_pillar.glb",
		"res://assets/models/saxaul_tree.glb",
		"res://assets/models/route_post.glb",
		"res://assets/models/caravanserai_ruin.glb",
		"res://assets/models/salt_outcrop.glb",
	]
	for path in glb_paths:
		_assert_true(ResourceLoader.exists(path), "GLB exists: " + path)
		var packed := load(path) as PackedScene
		_assert_true(packed != null, "GLB loads as PackedScene: " + path)
		if packed != null:
			var inst := packed.instantiate()
			_assert_true(inst != null, "GLB instantiates: " + path)
			if inst != null:
				if path.ends_with("landcruiser.glb"):
					var tri_count := _count_triangles_recursive(inst)
					print("Hero Land Cruiser GLB triangle count: %d" % tri_count)
					_assert_true(tri_count >= 50000, "landcruiser.glb triangle count >= 50000 (%d)" % tri_count)
					var no_paint_nodes := [
						"Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR",
						"Caliper_FL", "Caliper_FR", "Caliper_RL", "Caliper_RR",
						"Spring_FL", "Spring_FR", "Spring_RL", "Spring_RR",
						"Driveshaft", "Antenna_Pivot",
					]
					for nname in no_paint_nodes:
						var child_node := inst.find_child(nname, true, false) as Node3D
						_assert_true(child_node != null, "landcruiser.glb has " + nname)
						if child_node != null:
							var mats := _collect_node_surface_materials(child_node)
							_assert_true(mats.size() > 0, "%s has mesh surfaces (%d)" % [nname, mats.size()])
							var paint_surfaces := 0
							for m in mats:
								if m == "Mat_Body_Paint" or m.begins_with("Mat_Body_Paint"):
									paint_surfaces += 1
							_assert_true(
								paint_surfaces == 0,
								"%s has zero Mat_Body_Paint surfaces (found %d)" % [nname, paint_surfaces]
							)
							print("  %s mats: %s" % [nname, str(_unique_sorted(mats))])

					var required_wheel_mats := [
						"Mat_Tire", "Mat_Alloy_Rim", "Mat_Chrome", "Mat_Steel", "Mat_Spring_Red"
					]
					for wname in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
						var wn := inst.find_child(wname, true, false) as Node3D
						if wn != null:
							var waabb := _compute_node_local_aabb(wn)
							var r_y := waabb.size.y * 0.5
							var r_z := waabb.size.z * 0.5
							_assert_true(
								absf(r_y - 0.464) <= 0.004 and absf(r_z - 0.464) <= 0.004,
								"%s outer radius ~ 0.464m +/- 0.004m (y=%.4f, z=%.4f)" % [wname, r_y, r_z]
							)
							var wmats := _collect_node_surface_materials(wn)
							for req_mat in required_wheel_mats:
								_assert_true(wmats.has(req_mat), "%s contains %s" % [wname, req_mat])
				elif path.ends_with("fuel_cache.glb") or path.ends_with("cairn_landmark.glb"):
					_assert_true(inst.find_child("Animated_Marker", true, false) != null, path + " has Animated_Marker")
				elif path.ends_with("rock_boulder.glb"):
					_assert_true(inst.find_child("Rock_Boulder", true, false) is MeshInstance3D, "rock_boulder has Rock_Boulder mesh")
				elif path.ends_with("nebka_bush.glb"):
					_assert_true(inst.find_child("Nebka_Bush", true, false) is MeshInstance3D, "nebka_bush has Nebka_Bush mesh")
				elif path.ends_with("kalut_pillar.glb"):
					_assert_true(inst.find_child("Kalut_Pillar", true, false) is MeshInstance3D, "kalut_pillar has Kalut_Pillar mesh")
				elif path.ends_with("saxaul_tree.glb"):
					_assert_true(inst.find_child("Saxaul_Tree", true, false) is MeshInstance3D, "saxaul_tree has Saxaul_Tree mesh")
				elif path.ends_with("route_post.glb"):
					_assert_true(inst.find_child("Route_Post", true, false) is MeshInstance3D, "route_post has Route_Post mesh")
				elif path.ends_with("caravanserai_ruin.glb"):
					_assert_true(inst.find_child("Caravanserai_Ruin", true, false) is MeshInstance3D, "caravanserai_ruin has Caravanserai_Ruin mesh")
				elif path.ends_with("salt_outcrop.glb"):
					_assert_true(inst.find_child("Salt_Outcrop", true, false) is MeshInstance3D, "salt_outcrop has Salt_Outcrop mesh")
				inst.free()

	var rig := VehicleRig.new()
	rig.build("terracotta", false)
	_assert_true(rig.paint_material != null, "VehicleRig paint_material bound")
	_assert_true(
		rig.paint_material.normal_enabled and rig.paint_material.normal_texture != null,
		"VehicleRig Mat_Body_Paint preserves packed PBR normal map"
	)
	_assert_true(rig.headlight_material != null, "VehicleRig headlight_material bound")
	_assert_true(rig.brake_light_material != null, "VehicleRig brake_light_material bound")
	_assert_true(rig.body_group.find_child("Body", true, false) != null, "VehicleRig loaded Body from landcruiser.glb")
	_assert_true(rig.driveshaft != null, "VehicleRig driveshaft bound")
	_assert_true(rig.antenna_pivot != null, "VehicleRig antenna_pivot bound")
	_assert_true(rig.wheel_steer_pivots.size() == 4, "VehicleRig 4 wheel steer pivots bound")
	_assert_true(rig.wheel_spin_meshes.size() == 4, "VehicleRig 4 wheel spin meshes bound")
	_assert_true(rig.coil_springs.size() == 4, "VehicleRig 4 coil springs bound")
	_assert_true(rig.headlight_spots.size() == 2, "VehicleRig 2 headlight spotlights bound")

	var caliper_names := ["Caliper_FL", "Caliper_FR", "Caliper_RL", "Caliper_RR"]
	var attached_calipers: Array[Node3D] = []
	for i in range(4):
		var cal := rig.wheel_steer_pivots[i].find_child(caliper_names[i], false, false) as Node3D
		_assert_true(cal != null, caliper_names[i] + " attached directly under wheel_steer_pivots[%d]" % i)
		if cal != null:
			_assert_true(not rig.wheel_spin_meshes[i].is_ancestor_of(cal), caliper_names[i] + " is sibling of wheel_spin_meshes")
			_assert_true(cal.position.is_equal_approx(Vector3.ZERO), caliper_names[i] + " local position is ZERO")
		attached_calipers.append(cal)

	var finishes := Regions.get_paint_finishes()
	_assert_true(finishes.size() == 4, "Regions defines 4 paint finishes")
	for finish in finishes:
		rig.set_paint_finish(finish.id)
		_assert_true(
			rig.paint_material.albedo_color.is_equal_approx(finish.color),
			"VehicleRig set_paint_finish updates paint_material for " + finish.id
		)
		_assert_true(
			rig.paint_material.normal_enabled and rig.paint_material.normal_texture != null,
			"Mat_Body_Paint normal map preserved for " + finish.id
		)

	var st := VehicleSim.create_initial_state("lut")
	st.forward_speed = 12.0
	st.wheels[0].steer_angle = -0.25
	st.wheels[0].spin_angle = 1.4
	st.wheels[0].compression = 0.65
	rig.sync_from_state(st, true, 0.8, 1.0 / 60.0)
	_assert_true(is_equal_approx(rig.wheel_steer_pivots[0].rotation.y, -0.25), "VehicleRig front wheel steer synced")
	_assert_true(is_equal_approx(rig.wheel_spin_meshes[0].rotation.x, -1.4), "VehicleRig wheel spin synced")
	if attached_calipers[0] != null:
		_assert_true(
			attached_calipers[0].rotation.is_equal_approx(Vector3.ZERO),
			"Caliper_FL steers with wheel_steer_pivots[0] without spinning with wheel_spin_meshes[0]"
		)
	_assert_true(not is_equal_approx(rig.coil_springs[0].scale.y, 1.0), "VehicleRig spring scale responds to compression")
	_assert_true(absf(rig.driveshaft.rotation.z) > 0.05, "VehicleRig driveshaft spins")
	_assert_true(rig.brake_light_material.emission_energy_multiplier > 2.0, "VehicleRig brake light glow active")
	if rig.contact_shadow != null and rig.contact_shadow.get_parent() == null:
		rig.contact_shadow.free()
	rig.free()


func _test_input_controller() -> void:
	var dt := 1.0 / 60.0

	# 1. Tap vs Hold steering curve & damped auto-centering
	var ctrl := InputController.new()
	var out: GameTypes.ControlInput = null
	for _i in range(4): # ~0.067s tap (<= 0.11s)
		out = ctrl.update(dt, false, false, false, true, false, 0.0, 25.5, 0.9, 0.0, true)
	var tap_steer := out.steer
	_assert_true(tap_steer > 0.05 and tap_steer <= InputController.TAP_MAX_STEER + 0.01, "tap steering gentle (<= 0.24)")

	for _i in range(26): # ~0.50s total hold
		out = ctrl.update(dt, false, false, false, true, false, 0.0, 25.5, 0.9, 0.0, true)
	var hold_steer := out.steer
	_assert_true(hold_steer > 0.85, "hold steering ramps past tap threshold to full lock")

	for _i in range(20): # ~0.33s release
		out = ctrl.update(dt, false, false, false, false, false, 0.0, 25.5, 0.9, 0.0, true)
	_assert_true(absf(ctrl.get_steer()) < 0.02, "steering auto-centers smoothly on release")

	# 2. Speed-sensitive steering limiter
	var ctrl_fast := InputController.new()
	var fast_out: GameTypes.ControlInput = null
	for _i in range(36):
		fast_out = ctrl_fast.update(dt, false, false, false, true, false, 25.5, 25.5, 0.9, 0.0, true)
	_assert_true(fast_out.steer > 0.25 and fast_out.steer < hold_steer * 0.55, "speed-sensitive limiter reduces steer at max speed")

	# 3. Reverse safety gate (brake stops forward motion without reversing until >0.22s standstill)
	var gate_ctrl := InputController.new()
	var bal_susp: GameTypes.SuspensionConfig = Regions.get_suspension_preset("balanced")["config"]
	var st := VehicleSim.create_initial_state("lut")
	st.forward_speed = 10.0
	var brake_frames := 0
	while st.forward_speed > 0.35 and brake_frames < 120:
		var inp := gate_ctrl.update(dt, false, true, false, false, false, st.forward_speed, 25.5, 0.9, st.lateral_speed, true)
		_assert_true(not gate_ctrl.is_reversing(), "never reverses while moving forward")
		_assert_true(inp.brake > 0.05, "brake applied while moving forward")
		VehicleSim.step_simulation(st, inp, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
		_assert_true(st.forward_speed >= 0.0, "braking does not overshoot into reverse")
		brake_frames += 1
	_assert_true(st.forward_speed <= 0.35, "braking brings vehicle to standstill")

	# Hold brake at standstill <= 0.22s (10 frames = 0.167s): still holding brake, not reversing
	var pre_gate_inp: InputController.ProcessedControlInput = null
	for _i in range(10):
		pre_gate_inp = gate_ctrl.update(dt, false, true, false, false, false, st.forward_speed, 25.5, 0.9, st.lateral_speed, true) as InputController.ProcessedControlInput
		VehicleSim.step_simulation(st, pre_gate_inp, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
	_assert_true(not gate_ctrl.is_reversing() and not pre_gate_inp.reverse_intent, "standstill <= 0.22s keeps reverse locked")
	_assert_true(absf(st.forward_speed) <= 0.35, "vehicle stays stopped during reverse gate")

	# Hold brake past 0.22s (12 more frames -> > 0.36s): engages reverse cleanly
	var rev_inp: InputController.ProcessedControlInput = null
	for _i in range(24):
		rev_inp = gate_ctrl.update(dt, false, true, false, false, false, st.forward_speed, 25.5, 0.9, st.lateral_speed, true) as InputController.ProcessedControlInput
		VehicleSim.step_simulation(st, rev_inp, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
	_assert_true(gate_ctrl.is_reversing() and rev_inp.reverse_intent, "reverse engages after >0.22s standstill hold")
	_assert_true(rev_inp.reverse > 0.3 and rev_inp.brake == 0.0, "reverse pedal ramps while brake clears")
	_assert_true(st.forward_speed < -0.5 and st.gear == -1, "vehicle reverses in gear -1")

	gate_ctrl.reset()
	_assert_true(not gate_ctrl.is_reversing() and gate_ctrl.get_steer() == 0.0 and gate_ctrl.get_throttle() == 0.0, "reset() clears InputController state")

	# 4. TCS & ABS modulation
	var tcs_on := InputController.new()
	var tcs_off := InputController.new()
	var out_tcs_on: GameTypes.ControlInput = null
	var out_tcs_off: GameTypes.ControlInput = null
	for _i in range(30):
		out_tcs_on = tcs_on.update(dt, true, false, false, true, false, 8.0, 25.5, 0.35, 2.2, true)
		out_tcs_off = tcs_off.update(dt, true, false, false, true, false, 8.0, 25.5, 0.35, 2.2, false)
	_assert_true(out_tcs_on.throttle < out_tcs_off.throttle - 0.1, "TCS limits throttle in low-grip slide")

	var abs_on := InputController.new()
	var abs_off := InputController.new()
	var out_abs_on: GameTypes.ControlInput = null
	var out_abs_off: GameTypes.ControlInput = null
	for _i in range(25):
		out_abs_on = abs_on.update(dt, false, true, false, true, false, 14.0, 25.5, 0.45, 0.0, true)
		out_abs_off = abs_off.update(dt, false, true, false, true, false, 14.0, 25.5, 0.45, 0.0, false)
	_assert_true(out_abs_on.brake < out_abs_off.brake - 0.1, "ABS modulates brake pressure under steering")


func _test_gta4_physics_and_chase_cam() -> void:
	var dt := 1.0 / 60.0
	var bal_susp: GameTypes.SuspensionConfig = Regions.get_suspension_preset("balanced")["config"]

	# 1. Dynamic pitch dive on braking
	var st := VehicleSim.create_initial_state("lut")
	var gas := GameTypes.ControlInput.new()
	gas.throttle = 1.0
	for _i in range(90):
		VehicleSim.step_simulation(st, gas, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
	var accel_pitch := st.pitch

	var brk := GameTypes.ControlInput.new()
	brk.brake = 1.0
	var min_brake_pitch := accel_pitch
	for _i in range(25):
		VehicleSim.step_simulation(st, brk, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
		min_brake_pitch = minf(min_brake_pitch, st.pitch)
	_assert_true(min_brake_pitch < accel_pitch - 0.03, "braking produces dynamic nose-dive pitch")

	# 2. Cornering body roll (opposite signs for left vs right)
	var st_r := VehicleSim.create_initial_state("lut")
	var st_l := VehicleSim.create_initial_state("lut")
	for _i in range(90):
		VehicleSim.step_simulation(st_r, gas, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
		VehicleSim.step_simulation(st_l, gas, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
	var turn_r := GameTypes.ControlInput.new()
	turn_r.throttle = 1.0
	turn_r.steer = 1.0
	var turn_l := GameTypes.ControlInput.new()
	turn_l.throttle = 1.0
	turn_l.steer = -1.0
	for _i in range(30):
		VehicleSim.step_simulation(st_r, turn_r, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
		VehicleSim.step_simulation(st_l, turn_l, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
	_assert_true(absf(st_r.roll) > 0.025 and absf(st_l.roll) > 0.025, "cornering produces noticeable body roll")
	_assert_true(st_r.roll * st_l.roll < 0.0, "left and right turns roll in opposite directions")

	# 3. Progressive drift slip & recovery
	var drift_inp := GameTypes.ControlInput.new()
	drift_inp.throttle = 0.9
	drift_inp.steer = 1.0
	drift_inp.handbrake = true
	var peak_lat := 0.0
	for _i in range(25):
		VehicleSim.step_simulation(st_r, drift_inp, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
		peak_lat = maxf(peak_lat, absf(st_r.lateral_speed))
	_assert_true(peak_lat > 0.8, "progressive drift slip develops lateral velocity")
	for _i in range(45):
		VehicleSim.step_simulation(st_r, gas, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
	_assert_true(absf(st_r.lateral_speed) < peak_lat * 0.5, "lateral slip recovers smoothly when straightening")

	# 4. GTA IV lagged chase camera response & DesertWorld 6-prop GLB pools + binoculars
	var world := DesertWorld.new()
	get_root().add_child(world)
	world.build("lut", "terracotta")
	_assert_true(world.camera.far >= 4800.0, "DesertWorld camera.far >= 4800m")
	for pkind in ["rock", "bush", "kalut_pillar", "saxaul", "route_post", "salt_outcrop"]:
		_assert_true(world._prop_pools.has(pkind) and bool(world._prop_pools[pkind]["uses_glb"]), "DesertWorld prop pool uses GLB for " + pkind)

	var cam_st := VehicleSim.create_initial_state("lut")
	world.render_frame(cam_st, GameTypes.GamePhase.PLAYING, GameTypes.CameraMode.CHASE, false, dt)
	var base_fov := world.camera.fov
	cam_st.binoculars_active = true
	for _i in range(45):
		world.render_frame(cam_st, GameTypes.GamePhase.PLAYING, GameTypes.CameraMode.CHASE, false, dt)
	_assert_true(world.camera.fov < 22.0, "binoculars mode narrows camera FOV near 18 deg (got %.2f)" % world.camera.fov)
	cam_st.binoculars_active = false
	for _i in range(45):
		world.render_frame(cam_st, GameTypes.GamePhase.PLAYING, GameTypes.CameraMode.CHASE, false, dt)
	for _i in range(90):
		VehicleSim.step_simulation(cam_st, gas, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
		world.render_frame(cam_st, GameTypes.GamePhase.PLAYING, GameTypes.CameraMode.CHASE, false, dt)
	_assert_true(world.camera.fov > base_fov + 1.5, "chase camera FOV widens with speed")

	for _i in range(25):
		VehicleSim.step_simulation(cam_st, turn_r, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
		world.render_frame(cam_st, GameTypes.GamePhase.PLAYING, GameTypes.CameraMode.CHASE, false, dt)
	var yaw_lag := absf(VehicleSim.wrap_angle(world._cam_yaw - cam_st.heading))
	_assert_true(yaw_lag > 0.015, "chase camera yaw smoothly lags behind rapid turning")
	_assert_true(absf(world._cam_roll) > 0.002, "chase camera couples subtle roll to body roll")

	# 5. Wheel-to-ground contact alignment across ride heights, dunes, and jumps
	for rh in [0.85, 1.0, 1.25]:
		var cfg := bal_susp.duplicate_cfg()
		cfg.ride_height = rh
		var wst := VehicleSim.create_initial_state("rig_jenn")
		for _i in range(45):
			VehicleSim.step_simulation(wst, gas, "rig_jenn", cfg, GameTypes.DifficultyMode.SURVIVAL, dt)
		world.vehicle_rig.sync_from_state(wst, false, 0.0, dt)
		for wi in range(4):
			var w := wst.wheels[wi]
			var wheel_world_origin := (world.vehicle_rig.transform * world.vehicle_rig.wheel_steer_pivots[wi].transform).origin
			var tire_bottom_y := wheel_world_origin.y - VehicleSim.WHEEL_RADIUS
			if w.grounded:
				var err := absf(tire_bottom_y - (w.ground_y - wst.sink_depth * 0.16))
				_assert_true(err < 0.035, "grounded wheel %d touches terrain at ride_height=%.2f (err=%.4f)" % [wi, rh, err])

	# Airborne droop clamp check
	var air_st := VehicleSim.create_initial_state("lut")
	air_st.y += 3.0
	VehicleSim.step_simulation(air_st, gas, "lut", bal_susp, GameTypes.DifficultyMode.SURVIVAL, dt)
	for wi in range(4):
		_assert_true(not air_st.wheels[wi].grounded, "airborne wheel %d reports ungrounded" % wi)
		_assert_true(is_equal_approx(air_st.wheels[wi].local_y, VehicleSim.WHEEL_DROOP_Y), "airborne wheel %d clamps at droop limit" % wi)

	world.free()


func _test_paper_map_and_full_map_ui() -> void:
	PaperMapCache.clear_all()
	var seed_val := 104729
	PaperMapCache.ensure_fog_seed(seed_val)
	var added := PaperMapCache.reveal_circle(0.0, 0.0, 320.0, seed_val)
	_assert_true(added > 0, "PaperMapCache reveal_circle revealed fog cells")
	_assert_true(PaperMapCache.is_revealed(0.0, 0.0), "origin revealed after reveal_circle")
	_assert_true(not PaperMapCache.is_revealed(5000.0, 5000.0), "far cell remains unrevealed")

	var exported := PaperMapCache.export_fog_cells()
	PaperMapCache.clear_fog()
	_assert_true(not PaperMapCache.is_revealed(0.0, 0.0), "clear_fog clears revealed cells")
	PaperMapCache.import_fog_cells(exported, seed_val)
	_assert_true(PaperMapCache.is_revealed(0.0, 0.0), "import_fog_cells restores revealed cells")

	var t0 := PaperMapCache.get_or_bake_tile(0, 0, "lut", seed_val)
	var t_far := PaperMapCache.get_or_bake_tile(10, -10, "lut", seed_val)
	_assert_true(t0.has("image") and t0["image"] is Image, "PaperMapCache baked tile (0,0) image")
	_assert_true((t0["image"] as Image).get_width() == PaperMapCache.TILE_PX, "baked tile width == 128")
	_assert_true(t_far.has("texture") and t_far["texture"] is ImageTexture, "PaperMapCache baked far tile texture")
	var cached := PaperMapCache.get_tile_if_cached(0, 0, seed_val)
	_assert_true(not cached.is_empty(), "PaperMapCache tile (0,0) cached")

	# FullMapModal pan, zoom, and pin placement/removal
	var modal := FullMapModal.new()
	get_root().add_child(modal)
	var stage := DesertNetwork.generate_next_stage(1, Vector2.ZERO, seed_val, GameTypes.BiomeId.ERG_DUNES)
	var crumbs: Array[GameTypes.BreadcrumbPoint] = [GameTypes.BreadcrumbPoint.new(0.0, 0.0, GameTypes.SurfaceId.TRAIL)]
	var pins: Array[GameTypes.MapPin] = []
	var collected: Array[String] = []
	var disc_biomes: Array[int] = [GameTypes.BiomeId.ERG_DUNES]
	modal.open_map("lut", seed_val, 0.0, 0.0, 0.0, collected, stage, 1, disc_biomes, crumbs, pins, 0.0, false, Vector2.ZERO)
	_assert_true(modal.visible, "FullMapModal opens cleanly")

	var z0 := modal._map_canvas.get_m_per_px()
	modal._map_canvas.adjust_zoom(0.5)
	var z_in := modal._map_canvas.get_m_per_px()
	_assert_true(z_in < z0 and z_in >= 0.5, "FullMapModal zoom in works and respects 0.5 clamp")
	modal._map_canvas.adjust_zoom(100.0)
	_assert_true(is_equal_approx(modal._map_canvas.get_m_per_px(), 12.0), "FullMapModal zoom out clamps at 12.0")

	modal._map_canvas._cam_x = 400.0
	modal._map_canvas._cam_z = -400.0
	modal._map_canvas.center_on_vehicle()
	_assert_true(is_equal_approx(modal._map_canvas._cam_x, 0.0) and is_equal_approx(modal._map_canvas._cam_z, 0.0), "FullMapModal center_on_vehicle resets pan")

	modal._on_canvas_pin_placed(120.0, -340.0)
	_assert_true(modal._pins.size() == 1, "FullMapModal places manual pin")
	modal._on_canvas_pin_remove(120.0, -340.0)
	_assert_true(modal._pins.size() == 0, "FullMapModal removes manual pin")
	modal.free()


func _test_lod_and_tire_tracks() -> void:
	var mat := ShaderMaterial.new()
	var lod := TerrainLodSystem.new()
	get_root().add_child(lod)
	lod.build(mat, GameTypes.QualityPreset.HIGH, false)
	lod.set_region("lut")
	lod.update_around(0.0, 0.0, true)
	_assert_true(lod._rings.size() == 4, "TerrainLodSystem has 4 concentric rings")
	var high_r3 := lod._rings[3].size()
	var vis_count := 0
	for ch in lod._rings[0]:
		if (ch["mi"] as MeshInstance3D).visible:
			vis_count += 1
	_assert_true(vis_count == 16, "TerrainLodSystem Ring 0 has 16 visible chunks")
	var r0_col_count := 0
	for ch in lod._rings[0]:
		var mi := ch["mi"] as MeshInstance3D
		for child in mi.get_children():
			if child is StaticBody3D:
				for sub in child.get_children():
					if sub is CollisionShape3D and (sub as CollisionShape3D).shape != null:
						r0_col_count += 1
						break
	_assert_true(r0_col_count == 16, "TerrainLodSystem Ring 0 chunks have StaticBody3D + CollisionShape3D (%d/16)" % r0_col_count)
	lod.update_around(500.0, -500.0, true)

	lod.set_quality(GameTypes.QualityPreset.BALANCED)
	lod.update_around(500.0, -500.0, true)
	var bal_r3 := lod._rings[3].size()
	_assert_true(bal_r3 < high_r3, "BALANCED preset uses fewer Ring 3 chunks than HIGH (%d < %d)" % [bal_r3, high_r3])
	lod.free()

	var tracks := TireTracks.new()
	get_root().add_child(tracks)
	tracks.build()
	var st := VehicleSim.create_initial_state("lut")
	st.forward_speed = 10.0
	for wi in range(4):
		st.wheels[wi].grounded = true
		st.wheels[wi].surface = GameTypes.SurfaceId.SOFT_SAND
		st.wheels[wi].ground_y = 0.6
	tracks.update_tracks(st, "lut")
	st.z -= 1.5
	tracks.update_tracks(st, "lut")
	st.z -= 1.5
	tracks.update_tracks(st, "lut")
	_assert_true(tracks._total_written > 0, "TireTracks writes segments on deformable surface")
	tracks.free()


func _test_save_data() -> void:
	var test_path := "user://test_progress_tmp.json"
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))

	var p := SaveData.create_default_progress()
	p.selected_region = "kaluts"
	p.paint_finish = "olive"
	p.difficulty = GameTypes.DifficultyMode.RELAXED
	var new_best := SaveData.record_expedition_win(p, "kaluts", 94.3, test_path)
	_assert_true(new_best, "first win is new best")
	var inf_best := SaveData.record_infinite_expedition_stats(p, 4, 27.5, test_path)
	_assert_true(inf_best, "infinite expedition stats recorded")

	var loaded := SaveData.load_progress(test_path)
	_assert_true(loaded.selected_region == "kaluts", "saved region restored")
	_assert_true(loaded.paint_finish == "olive", "saved paint restored")
	_assert_true(loaded.difficulty == GameTypes.DifficultyMode.RELAXED, "saved difficulty restored")
	_assert_true(loaded.completed_regions.has("kaluts"), "completed region saved")
	_assert_true(int(loaded.best_times_sec.get("kaluts", 0)) == 94, "best time saved")
	_assert_true(loaded.best_stage_count == 4 and is_equal_approx(loaded.best_total_km, 27.5), "best_stage_count and best_total_km persisted")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))


func _test_main_scene_boot() -> void:
	var packed := load("res://scenes/main.tscn") as PackedScene
	_assert_true(packed != null, "main.tscn loads cleanly")
	if packed == null:
		return
	var inst := packed.instantiate()
	_assert_true(inst != null, "main.tscn instantiates cleanly")
	get_root().add_child(inst)
	inst._ready()
	inst._process(1.0 / 60.0)
	_assert_true(inst._world != null and inst._world.vehicle_rig != null, "3D world & vehicle rig built")
	_assert_true(inst._game_hud != null and inst._title_overlay != null and inst._full_map != null, "all UI layers built")
	_assert_true(not ResourceLoader.exists("res://scripts/ui/minimap.gd"), "legacy minimap.gd removed")
	_assert_true(not ResourceLoader.exists("res://scripts/core/region_map_cache.gd"), "legacy region_map_cache.gd removed")
	_assert_true(inst._game_hud.find_child("*Minimap*", true, false) == null, "GameHud has no MinimapControl")

	# Simulate starting expedition and stepping a frame
	inst._start_expedition()
	inst._process(1.0 / 60.0)
	_assert_true(inst._phase == GameTypes.GamePhase.PLAYING, "start expedition enters PLAYING phase")

	# Exercise 4x4 controls, camera cycle, time of day, mute, full map + waypoint, pause
	inst._toggle_4l()
	_assert_true(inst._sim.low_range_4l, "4L toggled on")
	inst._toggle_diff_lock()
	_assert_true(inst._sim.diff_lock, "diff lock toggled on")
	inst._cycle_tire_pressure()
	_assert_true(inst._sim.tire_pressure == GameTypes.TirePressureMode.LOW, "tire pressure cycled to LOW")
	inst._cycle_camera()
	_assert_true(inst._camera_mode == GameTypes.CameraMode.HOOD, "camera cycled to HOOD")
	inst._toggle_binoculars()
	_assert_true(inst._sim.binoculars_active, "binoculars toggled on")
	inst._toggle_binoculars()
	_assert_true(not inst._sim.binoculars_active, "binoculars toggled off")
	inst._cycle_time_of_day()
	inst._toggle_mute()
	inst._open_full_map()
	_assert_true(inst._full_map_open and inst._full_map.visible, "full map opened")
	inst._on_waypoint_selected(true, Vector2(50.0, -500.0))
	_assert_true(inst._has_waypoint, "custom waypoint placed")
	inst._close_full_map()
	_assert_true(not inst._full_map_open and not inst._full_map.visible, "full map closed")
	inst._pause_game()
	_assert_true(inst._phase == GameTypes.GamePhase.PAUSED, "game paused")
	inst._resume_game()
	_assert_true(inst._phase == GameTypes.GamePhase.PLAYING, "game resumed")
	inst._process(1.0 / 60.0)
	inst.free()
