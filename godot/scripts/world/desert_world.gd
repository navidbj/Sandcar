class_name DesertWorld
extends Node3D

const MAX_OBSTACLES := 180
const MAX_PARTICLES := 160
const POI_STREAM_RADIUS := 2400.0
const POI_REQUERY_DIST := 220.0

const ROCK_GLB_PATH := "res://assets/models/rock_boulder.glb"
const BUSH_GLB_PATH := "res://assets/models/nebka_bush.glb"
const KALUT_PILLAR_GLB_PATH := "res://assets/models/kalut_pillar.glb"
const SAXAUL_TREE_GLB_PATH := "res://assets/models/saxaul_tree.glb"
const ROUTE_POST_GLB_PATH := "res://assets/models/route_post.glb"
const SALT_OUTCROP_GLB_PATH := "res://assets/models/salt_outcrop.glb"
const CARAVANSERAI_GLB_PATH := "res://assets/models/caravanserai_ruin.glb"
const ABANDONED_WRECK_GLB_PATH := "res://assets/models/abandoned_wreck.glb"
const CAMP_TENT_GLB_PATH := "res://assets/models/camp_tent.glb"
const VICTORY_ARCH_GLB_PATH := "res://assets/models/victory_arch.glb"
const FUEL_CACHE_GLB_PATH := "res://assets/models/fuel_cache.glb"
const OASIS_PALM_GLB_PATH := "res://assets/models/oasis_palm.glb"
const CAIRN_LANDMARK_GLB_PATH := "res://assets/models/cairn_landmark.glb"
const TERRAIN_SHADER_PATH := "res://shaders/desert_terrain.gdshader"

var world_env: WorldEnvironment
var env_res: Environment
var sky_mat: ShaderMaterial
var sun_light: DirectionalLight3D

var _terrain_lod: TerrainLodSystem
var _terrain_mat: ShaderMaterial
var _tire_tracks: TireTracks

var rock_multi: MultiMeshInstance3D
var bush_multi: MultiMeshInstance3D
var _prop_pools: Dictionary = {} # kind -> {multi, mm, uses_glb, base_color}
var _solid_body_pool: Array[Dictionary] = []
var _last_obs_cell_x: int = 999999
var _last_obs_cell_z: int = 999999

var poi_root: Node3D
var poi_visuals: Array[Dictionary] = []
var _poi_by_id: Dictionary = {}
var _last_poi_query_pos := Vector2(999999.0, 999999.0)
var _last_stage_index: int = -1

var particle_multi: MultiMeshInstance3D
var _particles: Array[Dictionary] = []
var _particle_cursor: int = 0

var vehicle_rig: VehicleRig
var camera: Camera3D

var _region_id: String = "lut"
var _world_seed: int = 104729
var _quality_preset: int = GameTypes.QualityPreset.HIGH
var _cam_pos := Vector3(6.0, 4.5, 9.0)
var _cam_look := Vector3(0.0, 1.2, 0.0)
var _cam_yaw: float = 0.0
var _cam_roll: float = 0.0
var _bino_yaw_off: float = 0.0
var _bino_pitch_off: float = 0.0
var _was_bino_active: bool = false
var _last_camera_mode: int = GameTypes.CameraMode.CHASE
var _last_phase: int = GameTypes.GamePhase.TITLE
var _title_orbit_angle: float = 0.55
var _anim_clock_sec: float = 0.0
var _rng := RandomNumberGenerator.new()


func build(initial_region: String, initial_paint: String) -> void:
	_region_id = initial_region
	_world_seed = Regions.get_region(initial_region).seed_val
	_rng.randomize()

	# 1. Sky + Environment + Sun
	world_env = WorldEnvironment.new()
	env_res = Environment.new()
	env_res.background_mode = Environment.BG_SKY
	env_res.tonemap_mode = Environment.TONE_MAPPER_ACES
	env_res.tonemap_exposure = 1.06
	env_res.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_res.ambient_light_color = Color.hex(0x88bae3ff)
	env_res.ambient_light_energy = 0.62
	env_res.fog_enabled = true
	env_res.fog_mode = Environment.FOG_MODE_DEPTH
	env_res.fog_light_color = Color.hex(0xe6c39cff)
	env_res.fog_depth_begin = 480.0
	env_res.fog_depth_end = 4200.0
	env_res.fog_density = 0.72

	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = _create_sky_shader()
	sky_mat.set_shader_parameter("u_top_color", Color.hex(0x2f6ba8ff))
	sky_mat.set_shader_parameter("u_horizon_color", Color.hex(0xe6be91ff))
	sky_mat.set_shader_parameter("u_sun_dir", Vector3(0.65, 0.34, -0.55).normalized())
	sky_mat.set_shader_parameter("u_sun_color", Color.hex(0xfff0c8ff))
	sky.sky_material = sky_mat
	env_res.sky = sky
	world_env.environment = env_res
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.light_color = Color.hex(0xffddb0ff)
	sun_light.light_energy = 1.85
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun_light.directional_shadow_max_distance = 160.0
	sun_light.shadow_bias = 0.04
	sun_light.shadow_normal_bias = 1.2
	add_child(sun_light)

	# 2. Camera (4.8km far clip for 3.8km horizon)
	camera = Camera3D.new()
	camera.fov = 60.0
	camera.near = 0.25
	camera.far = 4800.0
	camera.current = true
	add_child(camera)

	# 3. 4-Ring Multi-LOD Terrain System + Desert Shader
	_terrain_mat = ShaderMaterial.new()
	if ResourceLoader.exists(TERRAIN_SHADER_PATH):
		_terrain_mat.shader = load(TERRAIN_SHADER_PATH) as Shader
	else:
		_terrain_mat.shader = Shader.new()

	_terrain_lod = TerrainLodSystem.new()
	add_child(_terrain_lod)
	var use_threads := DisplayServer.get_name() != "headless"
	_terrain_lod.build(_terrain_mat, _quality_preset, use_threads)

	# 4. Ring-Buffer Tire Tracks
	_tire_tracks = TireTracks.new()
	add_child(_tire_tracks)
	_tire_tracks.build()

	# 5. 6 Instanced Prop Pools
	_init_obstacles()

	# 6. Vehicle Rig
	vehicle_rig = VehicleRig.new()
	add_child(vehicle_rig)
	vehicle_rig.build(initial_paint, true)
	add_child(vehicle_rig.contact_shadow)

	# 7. Dynamic POI Root
	poi_root = Node3D.new()
	add_child(poi_root)

	# 8. Pooled Dust Particles
	_init_particles()

	set_region(initial_region)


func set_quality_preset(preset: int) -> void:
	_quality_preset = preset
	if _terrain_lod != null:
		_terrain_lod.set_quality(preset)
		_terrain_lod.update_around(_last_poi_query_pos.x, _last_poi_query_pos.y, true)
	_last_obs_cell_x = 999999
	_last_obs_cell_z = 999999


func set_world_seed(seed_val: int) -> void:
	_world_seed = seed_val
	_last_poi_query_pos = Vector2(999999.0, 999999.0)


func adjust_binoculars_look(dyaw: float, dpitch: float) -> void:
	_bino_yaw_off = clampf(_bino_yaw_off + dyaw, -1.4, 1.4)
	_bino_pitch_off = clampf(_bino_pitch_off + dpitch, -0.35, 0.45)


func set_region(region_id: String) -> void:
	_region_id = region_id
	var reg := Regions.get_region(region_id)
	_world_seed = reg.seed_val
	_last_obs_cell_x = 999999
	_last_obs_cell_z = 999999
	_last_poi_query_pos = Vector2(999999.0, 999999.0)
	_last_stage_index = -1

	if _tire_tracks != null:
		_tire_tracks.clear()
	if _terrain_lod != null:
		_terrain_lod.set_region(region_id)
		_terrain_lod.update_around(reg.start_pos.x, reg.start_pos.y, true)

	_stream_nearby_pois(reg.start_pos.x, reg.start_pos.y, null)
	_update_obstacles_around(reg.start_pos.x, reg.start_pos.y)


func set_paint_finish(finish_id: String) -> void:
	vehicle_rig.set_paint_finish(finish_id)


func render_frame(
	state: GameTypes.VehicleSimState,
	phase: int,
	camera_mode: int,
	braking: bool,
	dt: float
) -> void:
	_anim_clock_sec += dt
	if state.world_seed != 0 and state.world_seed != _world_seed:
		_world_seed = state.world_seed

	if _terrain_lod != null:
		_terrain_lod.update_around(state.x, state.z, false)
	_update_obstacles_around(state.x, state.z)
	_sync_solid_collider_bodies(state.x, state.z)
	_stream_nearby_pois(state.x, state.z, state.active_stage)

	var night_factor := _update_environment_lighting(state)

	for pv in poi_visuals:
		var poi: GameTypes.PoiDef = pv["poi"]
		var grp: Node3D = pv["group"]
		var collected := state.collected_poi_ids.has(poi.id)
		if poi.type == "fuel":
			grp.visible = not collected
		if pv.has("animated") and pv["animated"] != null:
			var anim_node: Node3D = pv["animated"]
			anim_node.rotation.y += dt * 1.8
			if pv.has("base_y"):
				anim_node.position.y = float(pv["base_y"]) + sin(_anim_clock_sec * 3.2) * 0.35
		if pv.has("smoke") and pv["smoke"] != null:
			_animate_smoke_plume(pv["smoke"] as Node3D, state, dt)
		if pv.has("night_light") and pv["night_light"] != null:
			var nl := pv["night_light"] as OmniLight3D
			nl.light_energy = night_factor * 2.8

	vehicle_rig.sync_from_state(state, braking, night_factor, dt)
	if phase == GameTypes.GamePhase.PLAYING:
		if _tire_tracks != null:
			_tire_tracks.update_tracks(state, _region_id)
		_update_particles(state, dt)
	_update_camera(state, phase, camera_mode, dt)


func _extract_mesh_from_glb(path: String, node_name: String = "") -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	if inst == null:
		return null
	var target: MeshInstance3D = null
	if node_name != "":
		target = inst.find_child(node_name, true, false) as MeshInstance3D
	if target == null:
		target = _find_first_mesh_instance(inst)
	var extracted: Mesh = target.mesh if target != null else null
	inst.free()
	return extracted


func _find_first_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_first_mesh_instance(child)
		if found != null:
			return found
	return null


func _instantiate_glb(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	return packed.instantiate() as Node3D


func _init_obstacles() -> void:
	var specs := [
		{"kind": "rock", "path": ROCK_GLB_PATH, "node": "Rock_Boulder", "shadow": true, "col": Color.hex(0x7c5a43ff)},
		{"kind": "bush", "path": BUSH_GLB_PATH, "node": "Nebka_Bush", "shadow": false, "col": Color.hex(0x4e663dff)},
		{"kind": "kalut_pillar", "path": KALUT_PILLAR_GLB_PATH, "node": "Kalut_Pillar", "shadow": true, "col": Color.hex(0xa86442ff)},
		{"kind": "saxaul", "path": SAXAUL_TREE_GLB_PATH, "node": "Saxaul_Tree", "shadow": true, "col": Color.hex(0x6b6748ff)},
		{"kind": "route_post", "path": ROUTE_POST_GLB_PATH, "node": "Route_Post", "shadow": true, "col": Color.hex(0xc4a47eff)},
		{"kind": "salt_outcrop", "path": SALT_OUTCROP_GLB_PATH, "node": "Salt_Outcrop", "shadow": false, "col": Color.hex(0xebe5daff)},
	]

	for sp in specs:
		var kind: String = sp["kind"]
		var mesh := _extract_mesh_from_glb(String(sp["path"]), String(sp["node"]))
		var uses_glb := (mesh != null)
		if mesh == null:
			mesh = _create_fallback_prop_mesh(kind)

		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = Color.WHITE
		mat.roughness = 0.88 if kind != "salt_outcrop" else 0.42
		mat.metallic = 0.04

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = MAX_OBSTACLES

		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.extra_cull_margin = 260.0
		if not bool(sp["shadow"]):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

		_prop_pools[kind] = {
			"multi": mmi,
			"mm": mm,
			"uses_glb": uses_glb,
			"base_color": sp["col"],
			"idx": 0,
		}
		if kind == "rock":
			rock_multi = mmi
		elif kind == "bush":
			bush_multi = mmi

	# Pool of real StaticBody3D + CollisionShape3D for nearby solid obstacles/POIs
	for _i in range(24):
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = SphereShape3D.new()
		cs.disabled = true
		sb.add_child(cs)
		add_child(sb)
		_solid_body_pool.append({"body": sb, "shape": cs})


func _sync_solid_collider_bodies(vx: float, vz: float) -> void:
	var colliders := TerrainGen.get_nearby_solid_colliders(vx, vz, _region_id, 55.0)
	var count := mini(colliders.size(), _solid_body_pool.size())
	for i in range(count):
		var c := colliders[i]
		var entry := _solid_body_pool[i]
		var sb := entry["body"] as StaticBody3D
		var cs := entry["shape"] as CollisionShape3D
		var cy := TerrainGen.get_terrain_height(c.x, c.z, _region_id)
		sb.position = Vector3(c.x, cy + c.radius * 0.5, c.z)
		cs.scale = Vector3.ONE * maxf(0.2, c.radius)
		cs.disabled = false
	for i in range(count, _solid_body_pool.size()):
		(_solid_body_pool[i]["shape"] as CollisionShape3D).disabled = true


func _create_fallback_prop_mesh(kind: String) -> Mesh:
	if kind == "bush" or kind == "saxaul":
		var c := CylinderMesh.new()
		c.top_radius = 0.12
		c.bottom_radius = 0.9
		c.height = 1.6 if kind == "saxaul" else 1.3
		c.radial_segments = 7
		return c
	if kind == "route_post":
		var b := BoxMesh.new()
		b.size = Vector3(0.22, 2.2, 0.22)
		return b
	var s := SphereMesh.new()
	s.radius = 1.15
	s.height = 1.8
	s.radial_segments = 6
	s.rings = 3
	return s


func _update_obstacles_around(vx: float, vz: float) -> void:
	var cx0 := int(floor(vx / TerrainGen.OBSTACLE_CELL_SIZE))
	var cz0 := int(floor(vz / TerrainGen.OBSTACLE_CELL_SIZE))
	if cx0 == _last_obs_cell_x and cz0 == _last_obs_cell_z:
		return
	_last_obs_cell_x = cx0
	_last_obs_cell_z = cz0

	for k in _prop_pools.keys():
		_prop_pools[k]["idx"] = 0

	var cell_radius := 8 if _quality_preset == GameTypes.QualityPreset.HIGH else 6
	for dz in range(-cell_radius, cell_radius + 1):
		for dx in range(-cell_radius, cell_radius + 1):
			var props := TerrainGen.get_cell_props(cx0 + dx, cz0 + dz, _region_id)
			for obs in props:
				if not _prop_pools.has(obs.kind):
					continue
				var pool: Dictionary = _prop_pools[obs.kind]
				var idx := int(pool["idx"])
				if idx >= MAX_OBSTACLES:
					continue
				var mm: MultiMesh = pool["mm"]
				var uses_glb := bool(pool["uses_glb"])
				var sy := obs.scale_val * (0.85 + (obs.tint - 0.85) * 0.8)
				var b := Basis(Vector3.UP, obs.rot_y).scaled(Vector3(obs.scale_val, sy, obs.scale_val))
				var y_off := 0.0
				if not uses_glb:
					y_off = 0.55 * sy
				var xform := Transform3D(b, Vector3(obs.x, obs.y - 0.08 + y_off, obs.z))
				mm.set_instance_transform(idx, xform)
				var base_col: Color = pool["base_color"]
				mm.set_instance_color(idx, base_col * obs.tint)
				pool["idx"] = idx + 1

	var hidden_xform := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0.0, -999.0, 0.0))
	for k in _prop_pools.keys():
		var pool: Dictionary = _prop_pools[k]
		var mm: MultiMesh = pool["mm"]
		var start_idx := int(pool["idx"])
		for i in range(start_idx, MAX_OBSTACLES):
			mm.set_instance_transform(i, hidden_xform)


func _stream_nearby_pois(vx: float, vz: float, active_stage: GameTypes.ExpeditionStage) -> void:
	var cur := Vector2(vx, vz)
	var stage_idx := active_stage.stage_index if active_stage != null else -1
	if cur.distance_to(_last_poi_query_pos) < POI_REQUERY_DIST and stage_idx == _last_stage_index:
		return
	_last_poi_query_pos = cur
	_last_stage_index = stage_idx

	var pois := TerrainGen.get_pois_in_radius(vx, vz, POI_STREAM_RADIUS, _region_id)

	# Ensure active stage destination is represented when within streaming range
	if active_stage != null:
		var dist_to_stage := cur.distance_to(active_stage.target_pos)
		if dist_to_stage <= POI_STREAM_RADIUS + 300.0:
			var stage_id := "stage-dest-%d" % active_stage.stage_index
			var already := false
			for p in pois:
				if p.id == stage_id or Vector2(p.x, p.z).distance_to(active_stage.target_pos) < 35.0:
					already = true
					break
			if not already:
				pois.append(GameTypes.PoiDef.new(
					stage_id, "destination", active_stage.target_name_fa,
					active_stage.target_pos.x, active_stage.target_pos.y, 28.0
				))

	var wanted_ids: Dictionary = {}
	for p in pois:
		if p.type == "hazard":
			continue
		wanted_ids[p.id] = p

	# Remove POIs out of range
	var kept: Array[Dictionary] = []
	for pv in poi_visuals:
		var p: GameTypes.PoiDef = pv["poi"]
		if wanted_ids.has(p.id):
			kept.append(pv)
			wanted_ids.erase(p.id)
		else:
			_poi_by_id.erase(p.id)
			(pv["group"] as Node3D).queue_free()
	poi_visuals = kept

	# Spawn newly entered POIs
	for pid in wanted_ids.keys():
		var poi: GameTypes.PoiDef = wanted_ids[pid]
		var pv := _create_poi_visual(poi)
		poi_visuals.append(pv)
		_poi_by_id[pid] = pv


func _create_poi_visual(poi: GameTypes.PoiDef) -> Dictionary:
	var g := Node3D.new()
	var gy := TerrainGen.get_poi_elevation(poi, _region_id)
	g.position = Vector3(poi.x, gy, poi.z)

	var animated: Node3D = null
	var base_y := 0.0
	var smoke: Node3D = null
	var night_light: OmniLight3D = null

	if poi.type == "camp" or poi.type == "destination":
		var is_dest := poi.type == "destination"
		if is_dest:
			var arch_inst := _instantiate_glb(VICTORY_ARCH_GLB_PATH)
			if arch_inst != null:
				g.add_child(arch_inst)
			else:
				var pole_mat := _mat(Color.hex(0x3b332dff), 0.55, 0.55)
				var accent_mat := _mat_emissive(Color.hex(0x1f7975ff), Color.hex(0x0f4d4aff), 0.4, 0.45)
				_poi_cyl(0.24, 0.34, 9.5, 8, pole_mat, Vector3(-5.2, 4.75, -6.0), Vector3.ZERO, g)
				_poi_cyl(0.24, 0.34, 9.5, 8, pole_mat, Vector3(5.2, 4.75, -6.0), Vector3.ZERO, g)
				_poi_box(Vector3(11.0, 1.4, 0.35), accent_mat, Vector3(0.0, 8.8, -6.0), Vector3.ZERO, g)

		var camp_inst := _instantiate_glb(CAMP_TENT_GLB_PATH)
		if camp_inst != null:
			camp_inst.position = Vector3(-5.5, 0.0, 2.0) if is_dest else Vector3.ZERO
			g.add_child(camp_inst)
		elif not is_dest:
			var tent_mat := _mat(Color.hex(0xdcc2a3ff), 0.88, 0.0)
			_poi_cyl(0.15, 3.2, 2.6, 4, tent_mat, Vector3(-3.5, 1.3, -2.5), Vector3(0.0, PI / 4.0, 0.0), g)

		# Distant camp smoke plume (natural horizon cue instead of arcade sky beam)
		smoke = _create_smoke_plume(is_dest)
		smoke.position = Vector3(2.2, 1.2, -1.8)
		g.add_child(smoke)

		night_light = OmniLight3D.new()
		night_light.light_color = Color.hex(0xffa452ff)
		night_light.omni_range = 28.0
		night_light.light_energy = 0.0
		night_light.position = Vector3(2.2, 2.4, -1.8)
		g.add_child(night_light)

	elif poi.type == "fuel":
		var fuel_inst := _instantiate_glb(FUEL_CACHE_GLB_PATH)
		if fuel_inst != null:
			g.add_child(fuel_inst)
			var marker_node := fuel_inst.find_child("Animated_Marker", true, false) as Node3D
			if marker_node != null:
				animated = marker_node
				base_y = marker_node.position.y
		else:
			var teal_mat := _mat_emissive(Color.hex(0x16a39cff), Color.hex(0x0b5955ff), 0.65, 0.35, 0.25)
			for p in [Vector3(0.0, 0.55, 0.0), Vector3(0.95, 0.55, 0.35)]:
				_poi_box(Vector3(0.66, 1.08, 0.38), teal_mat, p, Vector3.ZERO, g)
			animated = _poi_octahedron(0.85, teal_mat, Vector3(0.0, 3.6, 0.0), g)
			base_y = 3.6

	elif poi.type == "oasis":
		var water_mat := _mat_emissive(Color.hex(0x178580ff), Color.hex(0x0a3836ff), 0.35, 0.12, 0.25)
		_poi_cyl(7.2, 7.2, 0.12, 20, water_mat, Vector3(0.0, 0.04, 0.0), Vector3.ZERO, g)
		var palm_specs := [
			{"pos": Vector3(-6.5, -0.05, -3.5), "h": 6.2, "yaw": 0.4},
			{"pos": Vector3(6.2, -0.05, -4.8), "h": 5.4, "yaw": 2.3},
			{"pos": Vector3(-4.8, -0.05, 5.6), "h": 5.0, "yaw": 4.2},
		]
		var has_palm_glb := ResourceLoader.exists(OASIS_PALM_GLB_PATH)
		for spec in palm_specs:
			var ppos: Vector3 = spec["pos"]
			var h: float = spec["h"]
			var palm_inst := _instantiate_glb(OASIS_PALM_GLB_PATH) if has_palm_glb else null
			if palm_inst != null:
				palm_inst.position = ppos
				palm_inst.rotation.y = float(spec["yaw"])
				palm_inst.scale = Vector3.ONE * (h / 5.6)
				g.add_child(palm_inst)
			else:
				var trunk_mat := _mat(Color.hex(0x6b4c32ff), 0.92, 0.0)
				_poi_cyl(0.2, 0.34, h, 7, trunk_mat, Vector3(ppos.x, h * 0.5, ppos.z), Vector3.ZERO, g)

	elif poi.type == "landmark":
		var h: int = absi(poi.id.hash()) % 3
		var landmark_path := CARAVANSERAI_GLB_PATH if h == 0 else (ABANDONED_WRECK_GLB_PATH if h == 1 else CAIRN_LANDMARK_GLB_PATH)
		var ruin_inst := _instantiate_glb(landmark_path)
		if ruin_inst != null:
			g.add_child(ruin_inst)
		else:
			var cairn_inst := _instantiate_glb(CAIRN_LANDMARK_GLB_PATH)
			if cairn_inst != null:
				g.add_child(cairn_inst)

	elif poi.type == "viewpoint":
		var cairn_inst := _instantiate_glb(CAIRN_LANDMARK_GLB_PATH)
		if cairn_inst != null:
			g.add_child(cairn_inst)
			var marker_node := cairn_inst.find_child("Animated_Marker", true, false) as Node3D
			if marker_node != null:
				animated = marker_node
				base_y = marker_node.position.y
		else:
			var stone_mat := _mat(Color.hex(0x8f5d3cff), 0.9, 0.0)
			_poi_cyl(1.4, 2.4, 2.6, 7, stone_mat, Vector3(0.0, 1.3, 0.0), Vector3.ZERO, g)

	poi_root.add_child(g)
	return {
		"poi": poi,
		"group": g,
		"animated": animated,
		"base_y": base_y,
		"smoke": smoke,
		"night_light": night_light,
	}


func _create_smoke_plume(is_dest: bool) -> Node3D:
	var root := Node3D.new()
	var puff_mat := StandardMaterial3D.new()
	puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puff_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	puff_mat.albedo_color = Color(0.86, 0.82, 0.77, 0.42) if not is_dest else Color(0.95, 0.86, 0.75, 0.52)

	var count := 7 if is_dest else 5
	var max_h := 62.0 if is_dest else 42.0
	for i in range(count):
		var t := float(i) / float(count - 1)
		var s := SphereMesh.new()
		var r := lerpf(1.2, 4.8 if is_dest else 3.4, t)
		s.radius = r
		s.height = r * 1.45
		s.radial_segments = 6
		s.rings = 3
		var mi := MeshInstance3D.new()
		mi.mesh = s
		mi.material_override = puff_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(t * 9.0, t * max_h, t * 4.0)
		mi.set_meta("phase_off", t * TAU)
		mi.set_meta("base_y", t * max_h)
		root.add_child(mi)
	return root


func _animate_smoke_plume(smoke_root: Node3D, state: GameTypes.VehicleSimState, _dt: float) -> void:
	var reg := Regions.get_region(_region_id)
	var bs := DesertBiomes.sample_biome(state.x, state.z, _world_seed, reg.primary_biome)
	var wind := bs.wind_dir
	for child in smoke_root.get_children():
		var mi := child as MeshInstance3D
		if mi == null:
			continue
		var phase_off := float(mi.get_meta("phase_off", 0.0))
		var base_y := float(mi.get_meta("base_y", 10.0))
		var h_norm := clampf(base_y / 60.0, 0.0, 1.0)
		var sway := sin(_anim_clock_sec * 1.1 + phase_off) * (1.5 + h_norm * 3.0)
		mi.position.x = wind.x * h_norm * 14.0 + sway
		mi.position.z = wind.y * h_norm * 14.0 + cos(_anim_clock_sec * 0.9 + phase_off) * 1.2
		mi.position.y = base_y + sin(_anim_clock_sec * 0.7 + phase_off) * 1.1


func _init_particles() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.3, 2.3)
	var p_mat := StandardMaterial3D.new()
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	p_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	p_mat.vertex_color_use_as_albedo = true
	p_mat.albedo_texture = _create_soft_particle_texture()

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = MAX_PARTICLES

	particle_multi = MultiMeshInstance3D.new()
	particle_multi.multimesh = mm
	particle_multi.material_override = p_mat
	particle_multi.extra_cull_margin = 300.0
	particle_multi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particle_multi)

	var hidden := Transform3D(Basis.IDENTITY, Vector3(0.0, -999.0, 0.0))
	for i in range(MAX_PARTICLES):
		_particles.append({
			"x": 0.0, "y": -999.0, "z": 0.0,
			"vx": 0.0, "vy": 0.0, "vz": 0.0,
			"life": 0.0, "max_life": 1.0,
			"color": Color(0.85, 0.72, 0.5, 0.62),
		})
		mm.set_instance_transform(i, hidden)
		mm.set_instance_color(i, Color(0.85, 0.72, 0.5, 0.0))


func _emit_dust(x: float, y: float, z: float, vx: float, vy: float, vz: float, col: Color) -> void:
	var p: Dictionary = _particles[_particle_cursor]
	_particle_cursor = (_particle_cursor + 1) % MAX_PARTICLES
	p["x"] = x
	p["y"] = y
	p["z"] = z
	p["vx"] = vx
	p["vy"] = vy
	p["vz"] = vz
	var ml := 0.65 + _rng.randf() * 0.55
	p["max_life"] = ml
	p["life"] = ml
	p["color"] = col


func _update_particles(state: GameTypes.VehicleSimState, dt: float) -> void:
	var speed := Vector2(state.forward_speed, state.lateral_speed).length()
	var surf_def := Regions.get_surface(state.surface)

	if speed > 2.0:
		var sin_h := sin(state.heading)
		var cos_h := cos(state.heading)
		var rear_indices := [2, 3]
		for k in range(2):
			var w := state.wheels[rear_indices[k]]
			if not w.grounded:
				continue
			if speed < 9.0 and _rng.randf() > 0.55:
				continue
			var side := -0.95 if k == 0 else 0.95
			var wx := state.x + cos_h * side + sin_h * 1.42
			var wz := state.z - sin_h * side + cos_h * 1.42
			var wy := w.ground_y + 0.1
			_emit_dust(
				wx + (_rng.randf() - 0.5) * 0.25,
				wy,
				wz + (_rng.randf() - 0.5) * 0.25,
				sin_h * (1.2 + speed * 0.18) + (_rng.randf() - 0.5) * 1.4,
				0.95 + _rng.randf() * 1.15 + speed * 0.06,
				cos_h * (1.2 + speed * 0.18) + (_rng.randf() - 0.5) * 1.4,
				Regions.get_surface(w.surface).dust_color
			)

	if state.last_impact_strength > 0.15:
		for _k in range(14):
			var a := _rng.randf() * TAU
			var sp := 2.0 + _rng.randf() * 5.0
			_emit_dust(
				state.x, state.y + 0.3, state.z,
				cos(a) * sp, 1.5 + _rng.randf() * 3.5, sin(a) * sp,
				surf_def.dust_color
			)

	if state.sandstorm_intensity > 0.15:
		for _k in range(2):
			_emit_dust(
				state.x + (_rng.randf() - 0.5) * 32.0,
				state.y + 0.5 + _rng.randf() * 6.0,
				state.z + (_rng.randf() - 0.5) * 32.0,
				14.0 * state.sandstorm_intensity,
				0.3,
				-6.0 * state.sandstorm_intensity,
				Color.hex(0xd4a462ff)
			)

	var mm := particle_multi.multimesh
	var hidden := Transform3D(Basis.IDENTITY, Vector3(0.0, -999.0, 0.0))
	for i in range(MAX_PARTICLES):
		var p: Dictionary = _particles[i]
		var life: float = p["life"]
		if life > 0.0:
			life -= dt
			p["life"] = life
			p["x"] = float(p["x"]) + float(p["vx"]) * dt
			p["y"] = float(p["y"]) + float(p["vy"]) * dt
			p["z"] = float(p["z"]) + float(p["vz"]) * dt
			p["vy"] = float(p["vy"]) - 1.2 * dt
			var fade := maxf(0.0, life / float(p["max_life"]))
			var c: Color = p["color"]
			var scale_p := lerpf(1.25, 0.65, fade)
			mm.set_instance_transform(
				i,
				Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * scale_p), Vector3(float(p["x"]), float(p["y"]), float(p["z"])))
			)
			mm.set_instance_color(i, Color(c.r * (0.7 + 0.3 * fade), c.g * (0.7 + 0.3 * fade), c.b * (0.7 + 0.3 * fade), 0.62 * fade))
		else:
			mm.set_instance_transform(i, hidden)


func _update_environment_lighting(state: GameTypes.VehicleSimState) -> float:
	var region := Regions.get_region(_region_id)
	var tod := state.time_of_day
	var sun_angle := (tod - 0.25) * TAU
	var sun_elev := sin(sun_angle)
	var sun_az := cos(sun_angle)

	var night_factor := clampf((-sun_elev + 0.12) / 0.42, 0.0, 1.0)
	var sunset_factor := maxf(0.0, 1.0 - absf(sun_elev - 0.14) * 3.8)
	var clamped_elev := maxf(0.14, sun_elev)
	var sun_dir := Vector3(sun_az * 0.85, clamped_elev, -0.55).normalized()

	var sky_top := region.base_sky_top
	var sky_horizon := region.base_sky_horizon
	var sun_col := Color.hex(0xfff1cfff)

	if sunset_factor > 0.01:
		sky_top = sky_top.lerp(Color.hex(0x523954ff), sunset_factor * 0.55)
		sky_horizon = sky_horizon.lerp(Color.hex(0xdc7d42ff), sunset_factor * 0.72)
		sun_col = sun_col.lerp(Color.hex(0xff9b54ff), sunset_factor * 0.75)
	if night_factor > 0.01:
		sky_top = sky_top.lerp(Color.hex(0x090f1dff), night_factor * 0.94)
		sky_horizon = sky_horizon.lerp(Color.hex(0x161c2bff), night_factor * 0.92)
		sun_col = sun_col.lerp(Color.hex(0x283652ff), night_factor * 0.95)

	var storm := state.sandstorm_intensity
	if storm > 0.01:
		sky_top = sky_top.lerp(Color.hex(0xb8854cff), storm * 0.85)
		sky_horizon = sky_horizon.lerp(Color.hex(0xc99657ff), storm * 0.92)

	sky_mat.set_shader_parameter("u_top_color", sky_top)
	sky_mat.set_shader_parameter("u_horizon_color", sky_horizon)
	sky_mat.set_shader_parameter("u_sun_dir", sun_dir)
	sky_mat.set_shader_parameter("u_sun_color", sun_col)

	var horizon_dist := 3840.0 if _quality_preset == GameTypes.QualityPreset.HIGH else 2560.0
	var night_far := horizon_dist * (1.0 - night_factor * 0.45)
	env_res.fog_light_color = sky_horizon
	env_res.fog_depth_begin = maxf(24.0, 480.0 * (1.0 - storm * 0.9))
	env_res.fog_depth_end = maxf(90.0, night_far * (1.0 - storm * 0.88))

	sun_light.light_color = sun_col
	sun_light.light_energy = maxf(0.12, (1.9 - sunset_factor * 0.35) * (1.0 - night_factor * 0.9) * (1.0 - storm * 0.32))
	var target_pos := Vector3(state.x, state.y, state.z)
	sun_light.look_at_from_position(target_pos + sun_dir * 85.0, target_pos, Vector3.UP)

	env_res.ambient_light_color = sky_top
	env_res.ambient_light_energy = maxf(0.12, 0.68 * (1.0 - night_factor * 0.82))

	if _terrain_mat != null:
		var bs := DesertBiomes.sample_biome(state.x, state.z, _world_seed, region.primary_biome)
		_terrain_mat.set_shader_parameter("u_wind_dir", bs.wind_dir)
		_terrain_mat.set_shader_parameter("u_wind_strength", bs.wind_strength)
		_terrain_mat.set_shader_parameter("u_sun_dir", sun_dir)
		_terrain_mat.set_shader_parameter("u_sun_color", sun_col)
		_terrain_mat.set_shader_parameter("u_horizon_color", sky_horizon)
		_terrain_mat.set_shader_parameter("u_fog_start", maxf(80.0, 220.0 * (1.0 - storm * 0.7)))
		_terrain_mat.set_shader_parameter("u_fog_end", horizon_dist)
		_terrain_mat.set_shader_parameter("u_sandstorm", storm)
		_terrain_mat.set_shader_parameter("u_night_factor", night_factor)
		_terrain_mat.set_shader_parameter("u_time", _anim_clock_sec)

	return night_factor


func _update_camera(
	state: GameTypes.VehicleSimState,
	phase: int,
	camera_mode: int,
	dt: float
) -> void:
	var damp := 1.0 - exp(-7.5 * dt)

	if phase == GameTypes.GamePhase.TITLE:
		_title_orbit_angle += dt * 0.14
		var radius := 8.4
		var orbit_a := 0.72 + sin(_title_orbit_angle) * 0.42
		var want_pos := Vector3(
			state.x + sin(orbit_a) * radius,
			state.y + 2.75 + sin(_title_orbit_angle * 0.7) * 0.4,
			state.z + cos(orbit_a) * radius
		)
		var want_look := Vector3(state.x + 1.9, state.y + 1.15, state.z - 0.8)
		_cam_pos = _cam_pos.lerp(want_pos, damp)
		_cam_look = _cam_look.lerp(want_look, damp)
		_cam_yaw = state.heading
		_cam_roll = 0.0
		camera.look_at_from_position(_cam_pos, _cam_look, Vector3.UP)
		camera.fov += (54.0 - camera.fov) * damp
		_last_phase = phase
		return

	# Binoculars Z zoom mode (18 deg FOV from roof vantage)
	if state.binoculars_active:
		if not _was_bino_active:
			_bino_yaw_off = 0.0
			_bino_pitch_off = 0.0
			_was_bino_active = true
		var b_yaw := state.heading + _bino_yaw_off
		var b_fwd := Vector3(-sin(b_yaw) * cos(_bino_pitch_off), sin(_bino_pitch_off), -cos(b_yaw) * cos(_bino_pitch_off))
		var b_pos := Vector3(state.x, state.y + 2.15, state.z)
		var b_look := b_pos + b_fwd * 120.0
		_cam_pos = _cam_pos.lerp(b_pos, 1.0 - exp(-14.0 * dt))
		_cam_look = _cam_look.lerp(b_look, 1.0 - exp(-14.0 * dt))
		camera.look_at_from_position(_cam_pos, _cam_look, Vector3.UP)
		camera.fov += (18.0 - camera.fov) * (1.0 - exp(-10.0 * dt))
		_last_phase = phase
		return
	_was_bino_active = false

	var snapped := camera_mode != _last_camera_mode or (_last_phase == GameTypes.GamePhase.TITLE and phase == GameTypes.GamePhase.PLAYING)
	_last_camera_mode = camera_mode
	_last_phase = phase
	if snapped:
		_cam_yaw = state.heading
		_cam_roll = 0.0

	var sin_h := sin(state.heading)
	var cos_h := cos(state.heading)
	var fwd_x := -sin_h
	var fwd_z := -cos_h
	var right_x := cos_h
	var right_z := -sin_h

	var speed_norm := clampf(float(state.speed_kmh) / 90.0, 0.0, 1.0)
	var desired_fov := lerpf(58.0, 72.0, speed_norm)
	var want_pos := Vector3.ZERO
	var want_look := Vector3.ZERO
	var target_cam_roll := 0.0

	if camera_mode == GameTypes.CameraMode.CHASE:
		var vel_x := fwd_x * state.forward_speed + right_x * state.lateral_speed
		var vel_z := fwd_z * state.forward_speed + right_z * state.lateral_speed
		var target_yaw := state.heading
		if state.forward_speed > 2.0 and (vel_x * vel_x + vel_z * vel_z) > 1.0:
			var vel_yaw := atan2(-vel_x, -vel_z)
			var drift_blend := clampf((state.forward_speed - 2.0) / 10.0, 0.0, 0.35)
			var yaw_delta := VehicleSim.wrap_angle(vel_yaw - state.heading)
			target_yaw = VehicleSim.wrap_angle(state.heading + clampf(yaw_delta, -0.45, 0.45) * drift_blend)

		var yaw_follow_rate := lerpf(4.2, 6.2, clampf(absf(state.forward_speed) / 22.0, 0.0, 1.0))
		var yaw_alpha := 1.0 - exp(-yaw_follow_rate * dt)
		_cam_yaw = VehicleSim.wrap_angle(_cam_yaw + VehicleSim.wrap_angle(target_yaw - _cam_yaw) * yaw_alpha)

		var cam_sin := sin(_cam_yaw)
		var cam_cos := cos(_cam_yaw)
		var cam_fwd_x := -cam_sin
		var cam_fwd_z := -cam_cos

		var dist := lerpf(7.8, 9.8, speed_norm)
		var height_off := 3.25 + clampf(-state.pitch * 1.4, -0.55, 0.75) + speed_norm * 0.25
		want_pos = Vector3(state.x - cam_fwd_x * dist, state.y + height_off, state.z - cam_fwd_z * dist)
		want_look = Vector3(
			state.x + fwd_x * 5.8 + cam_fwd_x * 2.4,
			state.y + 1.25 + clampf(state.pitch * 2.2, -0.8, 0.8),
			state.z + fwd_z * 5.8 + cam_fwd_z * 2.4
		)
		target_cam_roll = clampf(state.roll * 0.22, -0.09, 0.09)
	elif camera_mode == GameTypes.CameraMode.HOOD:
		desired_fov = 66.0 + minf(8.0, float(state.speed_kmh) * 0.1)
		want_pos = Vector3(state.x + fwd_x * 1.05, state.y + 1.48, state.z + fwd_z * 1.05)
		want_look = Vector3(state.x + fwd_x * 18.0, state.y + 0.95 + state.pitch * 8.0, state.z + fwd_z * 18.0)
	elif camera_mode == GameTypes.CameraMode.OVERHEAD:
		desired_fov = 54.0
		want_pos = Vector3(state.x - fwd_x * 8.5, state.y + 16.5, state.z - fwd_z * 8.5)
		want_look = Vector3(state.x + fwd_x * 3.0, state.y + 0.5, state.z + fwd_z * 3.0)
	else:
		desired_fov = 64.0
		want_pos = Vector3(state.x + right_x * 1.45 - fwd_x * 1.1, state.y + 1.72, state.z + right_z * 1.45 - fwd_z * 1.1)
		want_look = Vector3(state.x + fwd_x * 15.0, state.y + 1.05, state.z + fwd_z * 15.0)

	var cam_ground := TerrainGen.get_terrain_height(want_pos.x, want_pos.z, _region_id)
	if want_pos.y < cam_ground + 1.15:
		want_pos.y = cam_ground + 1.15

	if snapped:
		_cam_pos = want_pos
		_cam_look = want_look
	else:
		var pos_damp := (1.0 - exp(-18.0 * dt)) if (camera_mode == GameTypes.CameraMode.HOOD or camera_mode == GameTypes.CameraMode.CABIN) else (1.0 - exp(-9.0 * dt))
		_cam_pos = _cam_pos.lerp(want_pos, pos_damp)
		_cam_look = _cam_look.lerp(want_look, pos_damp)

	_cam_roll += (target_cam_roll - _cam_roll) * (1.0 - exp(-6.0 * dt))

	var shake := state.trauma * state.trauma
	var shake_offset := Vector3.ZERO
	if shake > 0.002:
		var t := _anim_clock_sec * 42.0
		shake_offset = Vector3(
			sin(t * 1.3) * shake * 0.45,
			cos(t * 1.9) * shake * 0.32,
			sin(t * 2.1) * shake * 0.28
		)

	var eye_pos := _cam_pos + shake_offset
	var cam_up := Vector3.UP
	if camera_mode == GameTypes.CameraMode.CHASE and absf(_cam_roll) > 0.0001:
		var view_dir := _cam_look - eye_pos
		if view_dir.length_squared() > 0.001:
			cam_up = Vector3.UP.rotated(view_dir.normalized(), _cam_roll)

	camera.look_at_from_position(eye_pos, _cam_look, cam_up)
	if absf(camera.fov - desired_fov) > 0.05:
		camera.fov += (desired_fov - camera.fov) * damp


func _create_sky_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type sky;
uniform vec3 u_top_color : source_color = vec3(0.18, 0.42, 0.66);
uniform vec3 u_horizon_color : source_color = vec3(0.90, 0.75, 0.57);
uniform vec3 u_sun_dir = vec3(0.65, 0.34, -0.55);
uniform vec3 u_sun_color : source_color = vec3(1.0, 0.94, 0.78);

void sky() {
	vec3 dir = normalize(EYEDIR);
	float h = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(u_horizon_color, u_top_color, pow(h, 0.58));
	float sun_dot = max(dot(dir, normalize(u_sun_dir)), 0.0);
	col += u_sun_color * pow(sun_dot, 260.0) * 1.5;
	col += u_sun_color * pow(sun_dot, 14.0) * 0.24;
	COLOR = col;
}
"""
	return sh


func _create_soft_particle_texture() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(32.0, 32.0)
	for py in range(size):
		for px in range(size):
			var d := Vector2(float(px), float(py)).distance_to(center) / 30.0
			var a := 0.0
			if d < 1.0:
				a = lerpf(0.85, 0.35, d * 2.0) if d < 0.5 else lerpf(0.35, 0.0, (d - 0.5) * 2.0)
			img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


func _mat_emissive(col: Color, em: Color, em_energy: float, rough: float, metal: float = 0.0) -> StandardMaterial3D:
	var m := _mat(col, rough, metal)
	m.emission_enabled = true
	m.emission = em
	m.emission_energy_multiplier = em_energy
	return m


func _poi_box(sz: Vector3, mat: Material, pos: Vector3, rot: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = sz
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _poi_cyl(top_r: float, bot_r: float, h: float, seg: int, mat: Material, pos: Vector3, rot: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = top_r
	c.bottom_radius = bot_r
	c.height = h
	c.radial_segments = seg
	mi.mesh = c
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _poi_octahedron(r: float, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 4
	s.rings = 1
	mi.mesh = s
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
