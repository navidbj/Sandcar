class_name VehicleRig
extends Node3D

const LANDCRUISER_GLB_PATH := "res://assets/models/vehicles/landcruiser.glb"

var body_group: Node3D
var wheel_steer_pivots: Array[Node3D] = []
var wheel_spin_meshes: Array[Node3D] = []
var coil_springs: Array[Node3D] = []
var driveshaft: Node3D
var antenna_pivot: Node3D
var contact_shadow: MeshInstance3D

var paint_material: StandardMaterial3D
var brake_light_material: StandardMaterial3D
var headlight_material: StandardMaterial3D
var headlight_spots: Array[SpotLight3D] = []
var shadow_material: StandardMaterial3D

var _ant_pitch: float = 0.0
var _ant_pitch_vel: float = 0.0
var _ant_roll: float = 0.0
var _ant_roll_vel: float = 0.0
var _prev_fwd_speed: float = 0.0


func _init() -> void:
	rotation_order = EULER_ORDER_YXZ


func build(initial_paint: String = "terracotta", enable_shadows: bool = true) -> void:
	body_group = Node3D.new()
	add_child(body_group)

	var paint_def := Regions.get_paint_finish(initial_paint)

	paint_material = StandardMaterial3D.new()
	paint_material.albedo_color = paint_def.color
	paint_material.roughness = 0.36
	paint_material.metallic = 0.18
	paint_material.clearcoat_enabled = true
	paint_material.clearcoat = 0.72
	paint_material.clearcoat_roughness = 0.24

	headlight_material = StandardMaterial3D.new()
	headlight_material.albedo_color = Color.hex(0xfff5dcff)
	headlight_material.emission_enabled = true
	headlight_material.emission = Color.hex(0xffe4a8ff)
	headlight_material.emission_energy_multiplier = 0.7
	headlight_material.roughness = 0.15
	headlight_material.metallic = 0.1

	brake_light_material = StandardMaterial3D.new()
	brake_light_material.albedo_color = Color.hex(0x991b1bff)
	brake_light_material.emission_enabled = true
	brake_light_material.emission = Color.hex(0xff2820ff)
	brake_light_material.emission_energy_multiplier = 0.28
	brake_light_material.roughness = 0.24
	brake_light_material.metallic = 0.1

	if not _build_from_glb(paint_def.color, enable_shadows):
		_build_procedural_fallback(enable_shadows)

	# Nighttime twin spotlights
	for sx in [-0.62, 0.62]:
		var spot := SpotLight3D.new()
		spot.light_color = Color.hex(0xffe9bcff)
		spot.light_energy = 0.0
		spot.spot_range = 58.0
		spot.spot_angle = 36.0
		spot.spot_angle_attenuation = 1.4
		spot.position = Vector3(sx, 0.72, -2.25)
		spot.look_at_from_position(Vector3(sx, 0.72, -2.25), Vector3(sx * 1.4, -0.8, -22.0), Vector3.UP)
		body_group.add_child(spot)
		headlight_spots.append(spot)

	# Soft radial contact shadow disc (added to DesertWorld by caller)
	contact_shadow = MeshInstance3D.new()
	var quad := PlaneMesh.new()
	quad.size = Vector2(3.2, 5.2)
	contact_shadow.mesh = quad
	shadow_material = StandardMaterial3D.new()
	shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	shadow_material.albedo_texture = _create_contact_shadow_texture()
	shadow_material.albedo_color = Color(1.0, 1.0, 1.0, 0.52)
	contact_shadow.material_override = shadow_material


func _build_from_glb(initial_color: Color, enable_shadows: bool) -> bool:
	if not ResourceLoader.exists(LANDCRUISER_GLB_PATH):
		return false
	var packed := load(LANDCRUISER_GLB_PATH) as PackedScene
	if packed == null:
		return false
	var glb_root := packed.instantiate()
	if glb_root == null:
		return false

	var body_node := glb_root.find_child("Body", true, false) as Node3D
	var shaft_node := glb_root.find_child("Driveshaft", true, false) as Node3D
	var ant_node := glb_root.find_child("Antenna_Pivot", true, false) as Node3D

	var wheel_names := ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]
	var caliper_names := ["Caliper_FL", "Caliper_FR", "Caliper_RL", "Caliper_RR"]
	var spring_names := ["Spring_FL", "Spring_FR", "Spring_RL", "Spring_RR"]
	var wheel_nodes: Array[Node3D] = []
	var caliper_nodes: Array[Node3D] = []
	var spring_nodes: Array[Node3D] = []
	for i in range(4):
		var wn := glb_root.find_child(wheel_names[i], true, false) as Node3D
		var sn := glb_root.find_child(spring_names[i], true, false) as Node3D
		if wn == null or sn == null:
			glb_root.free()
			return false
		wheel_nodes.append(wn)
		spring_nodes.append(sn)
		caliper_nodes.append(glb_root.find_child(caliper_names[i], true, false) as Node3D)

	if body_node == null or shaft_node == null or ant_node == null:
		glb_root.free()
		return false

	# Duplicate GLB materials for dynamic paint, headlights, and taillights
	var glb_paint_dup: StandardMaterial3D = null
	var glb_head_dup: StandardMaterial3D = null
	var glb_tail_dup: StandardMaterial3D = null
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances(glb_root, meshes)

	for mi in meshes:
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.mesh.surface_get_material(s)
			if mat == null:
				continue
			if mat.resource_name == "Mat_Body_Paint" and glb_paint_dup == null and mat is StandardMaterial3D:
				glb_paint_dup = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				glb_paint_dup.albedo_color = initial_color
			elif mat.resource_name == "Mat_Headlight" and glb_head_dup == null and mat is StandardMaterial3D:
				glb_head_dup = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				glb_head_dup.emission_enabled = true
				glb_head_dup.emission = Color.hex(0xffe4a8ff)
				glb_head_dup.emission_energy_multiplier = 0.7
			elif mat.resource_name == "Mat_Taillight" and glb_tail_dup == null and mat is StandardMaterial3D:
				glb_tail_dup = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				glb_tail_dup.emission_enabled = true
				glb_tail_dup.emission = Color.hex(0xff2820ff)
				glb_tail_dup.emission_energy_multiplier = 0.28

	if glb_paint_dup != null:
		paint_material = glb_paint_dup
	if glb_head_dup != null:
		headlight_material = glb_head_dup
	if glb_tail_dup != null:
		brake_light_material = glb_tail_dup

	var shadow_mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enable_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi in meshes:
		mi.cast_shadow = shadow_mode
		if mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.mesh.surface_get_material(s)
			if mat == null:
				continue
			match mat.resource_name:
				"Mat_Body_Paint":
					mi.set_surface_override_material(s, paint_material)
				"Mat_Headlight":
					mi.set_surface_override_material(s, headlight_material)
				"Mat_Taillight":
					mi.set_surface_override_material(s, brake_light_material)

	# Reparent chassis parts into body_group
	for n in [body_node, shaft_node, ant_node]:
		n.get_parent().remove_child(n)
		_clear_owner_recursive(n)
		body_group.add_child(n)

	driveshaft = shaft_node
	antenna_pivot = ant_node

	# Reparent springs into body_group and wheels under steer pivots
	for i in range(4):
		var sn := spring_nodes[i]
		sn.get_parent().remove_child(sn)
		_clear_owner_recursive(sn)
		body_group.add_child(sn)
		coil_springs.append(sn)

		var off := VehicleSim.WHEEL_OFFSETS[i]
		var steer_pivot := Node3D.new()
		steer_pivot.position = Vector3(float(off["lx"]), -0.18, float(off["lz"]))
		var wn := wheel_nodes[i]
		wn.get_parent().remove_child(wn)
		_clear_owner_recursive(wn)
		wn.position = Vector3.ZERO
		wn.rotation = Vector3.ZERO
		steer_pivot.add_child(wn)
		var cn := caliper_nodes[i]
		if cn != null:
			cn.get_parent().remove_child(cn)
			_clear_owner_recursive(cn)
			cn.position = Vector3.ZERO
			cn.rotation = Vector3.ZERO
			steer_pivot.add_child(cn)
		add_child(steer_pivot)
		wheel_steer_pivots.append(steer_pivot)
		wheel_spin_meshes.append(wn)

	glb_root.free()
	return true


func _clear_owner_recursive(node: Node) -> void:
	node.owner = null
	for child in node.get_children():
		_clear_owner_recursive(child)


func _collect_mesh_instances(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_mesh_instances(child, out)


func _build_procedural_fallback(enable_shadows: bool) -> void:
	var roof_white_mat := _make_std_mat(Color.hex(0xebe6d8ff), 0.48, 0.08)
	var trim_mat := _make_std_mat(Color.hex(0x221d1aff), 0.84, 0.12)
	var steel_mat := _make_std_mat(Color.hex(0x252325ff), 0.46, 0.78)
	var chrome_mat := _make_std_mat(Color.hex(0xcfcfd2ff), 0.2, 0.92)
	var spring_red_mat := _make_std_mat(Color.hex(0xcc2211ff), 0.38, 0.52)
	var glass_mat := _make_std_mat(Color.hex(0x1a262cff), 0.1, 0.35)
	var teal_gear_mat := _make_std_mat(Color.hex(0x167a75ff), 0.46, 0.16)
	var crate_wood_mat := _make_std_mat(Color.hex(0xb58856ff), 0.78, 0.04)
	var ochre_board_mat := _make_std_mat(Color.hex(0xd9a61aff), 0.58, 0.1)
	var tire_mat := _make_std_mat(Color.hex(0x161517ff), 0.88, 0.04)

	# 1. UNDERCARRIAGE & DRIVETRAIN
	var undercarriage := Node3D.new()
	body_group.add_child(undercarriage)

	_add_box(Vector3(0.14, 0.16, 4.05), steel_mat, Vector3(-0.48, 0.14, 0.0), Vector3.ZERO, false, undercarriage)
	_add_box(Vector3(0.14, 0.16, 4.05), steel_mat, Vector3(0.48, 0.14, 0.0), Vector3.ZERO, false, undercarriage)
	_add_box(Vector3(1.26, 0.09, 0.72), chrome_mat, Vector3(0.0, 0.12, -1.96), Vector3(0.36, 0.0, 0.0), false, undercarriage)

	for az in [-1.42, 1.38]:
		_add_cyl(0.055, 0.055, 1.78, 10, steel_mat, Vector3(0.0, -0.08, az), Vector3(0.0, 0.0, PI / 2.0), false, undercarriage)
		_add_box(Vector3(0.26, 0.22, 0.26), steel_mat, Vector3(0.1 if az < 0.0 else 0.0, -0.08, az), Vector3.ZERO, false, undercarriage)

	driveshaft = _add_cyl(0.042, 0.042, 2.75, 8, chrome_mat, Vector3(0.0, -0.03, -0.02), Vector3(PI / 2.0, 0.0, 0.0), false, undercarriage)
	var flange := MeshInstance3D.new()
	var flange_box := BoxMesh.new()
	flange_box.size = Vector3(0.12, 0.04, 0.14)
	flange.mesh = flange_box
	flange.material_override = steel_mat
	flange.position = Vector3(0.0, 0.6, 0.0)
	driveshaft.add_child(flange)

	_add_box(Vector3(0.24, 0.15, 0.62), chrome_mat, Vector3(-0.34, 0.02, 0.72), Vector3.ZERO, false, undercarriage)
	_add_cyl(0.036, 0.036, 1.25, 8, chrome_mat, Vector3(-0.42, 0.04, 1.62), Vector3(PI / 2.0 - 0.08, 0.0, 0.0), false, undercarriage)

	# 2. SCULPTED LAND CRUISER BODY
	var hull_mesh := _build_sculpted_hull_mesh()
	var hull_inst := MeshInstance3D.new()
	hull_inst.mesh = hull_mesh
	hull_inst.material_override = paint_material
	hull_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enable_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_group.add_child(hull_inst)

	_add_box(Vector3(1.76, 0.09, 2.28), roof_white_mat, Vector3(0.0, 1.62, 0.68), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(1.18, 0.1, 1.18), paint_material, Vector3(0.0, 0.92, -1.45), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(1.58, 0.34, 0.08), trim_mat, Vector3(0.0, 0.64, -2.18), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(1.1, 0.05, 0.1), chrome_mat, Vector3(0.0, 0.7, -2.19), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(1.1, 0.05, 0.1), chrome_mat, Vector3(0.0, 0.58, -2.19), Vector3.ZERO, enable_shadows)

	_add_box(Vector3(1.58, 0.54, 0.1), glass_mat, Vector3(0.0, 1.24, -0.68), Vector3(-0.52, 0.0, 0.0), false)
	_add_box(Vector3(1.54, 0.48, 0.1), glass_mat, Vector3(0.0, 1.24, 1.96), Vector3(0.3, 0.0, 0.0), false)
	_add_box(Vector3(1.88, 0.44, 2.02), glass_mat, Vector3(0.0, 1.26, 0.66), Vector3.ZERO, false)
	_add_box(Vector3(1.91, 0.46, 0.11), paint_material, Vector3(0.0, 1.26, 0.25), Vector3.ZERO, false)
	_add_box(Vector3(1.91, 0.46, 0.12), paint_material, Vector3(0.0, 1.26, 1.15), Vector3.ZERO, false)

	for side in [-1.0, 1.0]:
		_add_box(Vector3(0.05, 0.05, 0.18), chrome_mat, Vector3(side * 0.93, 0.84, -0.15), Vector3.ZERO, false)
		_add_box(Vector3(0.05, 0.05, 0.18), chrome_mat, Vector3(side * 0.93, 0.84, 0.75), Vector3.ZERO, false)
		_add_box(Vector3(0.18, 0.04, 0.04), trim_mat, Vector3(side * 0.96, 1.04, -0.78), Vector3.ZERO, false)
		_add_box(Vector3(0.09, 0.17, 0.12), trim_mat, Vector3(side * 1.07, 1.08, -0.78), Vector3.ZERO, false)

	_add_box(Vector3(0.22, 0.22, 1.08), trim_mat, Vector3(-0.94, 0.52, -1.42), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(0.22, 0.22, 1.08), trim_mat, Vector3(0.94, 0.52, -1.42), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(0.22, 0.22, 1.08), trim_mat, Vector3(-0.94, 0.52, 1.38), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(0.22, 0.22, 1.08), trim_mat, Vector3(0.94, 0.52, 1.38), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(0.16, 0.08, 1.75), steel_mat, Vector3(-0.96, 0.2, -0.02), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(0.16, 0.08, 1.75), steel_mat, Vector3(0.96, 0.2, -0.02), Vector3.ZERO, enable_shadows)

	_add_box(Vector3(1.94, 0.22, 0.24), steel_mat, Vector3(0.0, 0.36, -2.26), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(1.06, 0.34, 0.08), steel_mat, Vector3(0.0, 0.66, -2.32), Vector3.ZERO, enable_shadows)
	_add_cyl(0.09, 0.09, 0.42, 10, chrome_mat, Vector3(0.0, 0.46, -2.34), Vector3(0.0, 0.0, PI / 2.0), enable_shadows)
	_add_box(Vector3(1.92, 0.2, 0.22), steel_mat, Vector3(0.0, 0.34, 2.2), Vector3.ZERO, enable_shadows)

	for side in [-1.0, 1.0]:
		_add_cyl(0.12, 0.12, 0.08, 14, headlight_material, Vector3(side * 0.62, 0.68, -2.18), Vector3(PI / 2.0, 0.0, 0.0), false)
		_add_box(Vector3(0.28, 0.24, 0.08), brake_light_material, Vector3(side * 0.72, 0.7, 2.15), Vector3.ZERO, false)

	_add_box(Vector3(1.52, 0.06, 1.98), steel_mat, Vector3(0.0, 1.71, 0.68), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(1.54, 0.05, 0.06), steel_mat, Vector3(0.0, 1.78, -0.26), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(1.54, 0.05, 0.06), steel_mat, Vector3(0.0, 1.78, 1.62), Vector3.ZERO, enable_shadows)

	for lx in [-0.45, -0.15, 0.15, 0.45]:
		_add_cyl(0.085, 0.075, 0.1, 12, steel_mat, Vector3(lx, 1.84, -0.3), Vector3(PI / 2.0, 0.0, 0.0), false)
		_add_cyl(0.065, 0.065, 0.04, 12, headlight_material, Vector3(lx, 1.84, -0.35), Vector3(PI / 2.0, 0.0, 0.0), false)

	for jx in [-0.44, -0.08]:
		_add_box(Vector3(0.3, 0.26, 0.44), teal_gear_mat, Vector3(jx, 1.87, 0.36), Vector3.ZERO, enable_shadows)
		_add_cyl(0.04, 0.04, 0.06, 8, chrome_mat, Vector3(jx + 0.06, 2.02, 0.22), Vector3.ZERO, false)

	_add_box(Vector3(0.54, 0.25, 0.62), crate_wood_mat, Vector3(0.4, 1.86, 0.42), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(0.28, 0.05, 1.06), ochre_board_mat, Vector3(-0.42, 1.77, 1.08), Vector3.ZERO, enable_shadows)
	_add_box(Vector3(0.28, 0.05, 1.06), ochre_board_mat, Vector3(0.42, 1.77, 1.08), Vector3.ZERO, enable_shadows)

	_add_cyl(0.05, 0.055, 0.92, 8, trim_mat, Vector3(0.94, 1.18, -0.82), Vector3(-0.22, 0.0, 0.0), enable_shadows)
	_add_box(Vector3(0.14, 0.13, 0.16), trim_mat, Vector3(0.94, 1.64, -0.74), Vector3.ZERO, enable_shadows)

	antenna_pivot = Node3D.new()
	antenna_pivot.position = Vector3(-0.82, 0.92, 2.06)
	_add_cyl(0.008, 0.018, 1.48, 6, chrome_mat, Vector3(0.0, 0.74, 0.0), Vector3.ZERO, false, antenna_pivot)
	var tip := MeshInstance3D.new()
	var tip_sphere := SphereMesh.new()
	tip_sphere.radius = 0.032
	tip_sphere.height = 0.064
	tip_sphere.radial_segments = 8
	tip_sphere.rings = 6
	tip.mesh = tip_sphere
	tip.material_override = spring_red_mat
	tip.position = Vector3(0.0, 1.48, 0.0)
	antenna_pivot.add_child(tip)
	body_group.add_child(antenna_pivot)

	_add_box(Vector3(0.22, 0.24, 0.18), steel_mat, Vector3(0.24, 0.88, 2.15), Vector3.ZERO, enable_shadows)
	var spare_wheel := _build_offroad_wheel(tire_mat, chrome_mat, steel_mat, enable_shadows, 0.88)
	spare_wheel.rotation.y = PI / 2.0
	spare_wheel.position = Vector3(0.24, 0.88, 2.3)
	body_group.add_child(spare_wheel)

	var coil_torus := TorusMesh.new()
	coil_torus.inner_radius = 0.056
	coil_torus.outer_radius = 0.088
	coil_torus.rings = 12
	coil_torus.ring_segments = 6

	for i in range(4):
		var off := VehicleSim.WHEEL_OFFSETS[i]
		var lx: float = off["lx"]
		var lz: float = off["lz"]

		var spring_unit := Node3D.new()
		spring_unit.position = Vector3(lx * 0.68, 0.32, lz)
		_add_cyl(0.032, 0.032, 0.44, 8, chrome_mat, Vector3(0.0, -0.22, 0.0), Vector3.ZERO, false, spring_unit)
		for c in range(5):
			var coil := MeshInstance3D.new()
			coil.mesh = coil_torus
			coil.material_override = spring_red_mat
			coil.position = Vector3(0.0, -0.07 - float(c) * 0.068, 0.0)
			spring_unit.add_child(coil)
		body_group.add_child(spring_unit)
		coil_springs.append(spring_unit)

		var steer_pivot := Node3D.new()
		steer_pivot.position = Vector3(lx, -0.18, lz)
		var spin_group := _build_offroad_wheel(tire_mat, chrome_mat, steel_mat, enable_shadows, 1.0)
		steer_pivot.add_child(spin_group)
		add_child(steer_pivot)
		wheel_steer_pivots.append(steer_pivot)
		wheel_spin_meshes.append(spin_group)


func set_paint_finish(finish_id: String) -> void:
	if paint_material != null:
		paint_material.albedo_color = Regions.get_paint_finish(finish_id).color


func sync_from_state(state: GameTypes.VehicleSimState, braking: bool, night_factor: float, dt: float) -> void:
	position = Vector3(state.x, state.y, state.z)
	rotation = Vector3(state.pitch, state.heading, state.roll)

	for i in range(4):
		var w := state.wheels[i]
		var off := VehicleSim.WHEEL_OFFSETS[i]
		wheel_steer_pivots[i].position = Vector3(float(off["lx"]), w.local_y, float(off["lz"]))
		wheel_steer_pivots[i].rotation.y = w.steer_angle
		wheel_spin_meshes[i].rotation.x = -w.spin_angle

		# Keep helical spring & shock anchored between chassis top mount (+0.32) and wheel hub (w.local_y)
		var spring_scale := clampf((0.32 - w.local_y) / 0.44, 0.45, 1.85)
		coil_springs[i].scale = Vector3(1.0, spring_scale, 1.0)

	if driveshaft != null:
		driveshaft.rotation.z += state.forward_speed * dt * 5.2

	var safe_dt := clampf(dt, 0.004, 0.05)
	var accel := (state.forward_speed - _prev_fwd_speed) / safe_dt
	_prev_fwd_speed = state.forward_speed
	var target_ant_pitch := clampf(accel * 0.028 + state.forward_speed * 0.014 - state.vy * 0.035, -0.55, 0.55)
	var target_ant_roll := clampf(state.lateral_speed * 0.075 - state.steer_visual * state.forward_speed * 0.015, -0.55, 0.55)

	_ant_pitch_vel += ((target_ant_pitch - _ant_pitch) * 62.0 - _ant_pitch_vel * 5.2) * safe_dt
	_ant_roll_vel += ((target_ant_roll - _ant_roll) * 62.0 - _ant_roll_vel * 5.2) * safe_dt
	_ant_pitch += _ant_pitch_vel * safe_dt
	_ant_roll += _ant_roll_vel * safe_dt
	if antenna_pivot != null:
		antenna_pivot.rotation = Vector3(_ant_pitch, 0.0, _ant_roll)

	brake_light_material.emission_energy_multiplier = 2.6 if braking else 0.3
	var beam_power := (night_factor * 14.0) if night_factor > 0.15 else 0.0
	headlight_material.emission_energy_multiplier = 0.65 + night_factor * 2.4
	for spot in headlight_spots:
		spot.light_energy = beam_power

	var avg_g := (
		state.wheels[0].ground_y
		+ state.wheels[1].ground_y
		+ state.wheels[2].ground_y
		+ state.wheels[3].ground_y
	) * 0.25
	var front_g := (state.wheels[0].ground_y + state.wheels[1].ground_y) * 0.5
	var rear_g := (state.wheels[2].ground_y + state.wheels[3].ground_y) * 0.5
	var left_g := (state.wheels[0].ground_y + state.wheels[2].ground_y) * 0.5
	var right_g := (state.wheels[1].ground_y + state.wheels[3].ground_y) * 0.5
	var g_pitch := atan2(front_g - rear_g, 2.8)
	var g_roll := atan2(right_g - left_g, 1.9)
	contact_shadow.rotation_order = EULER_ORDER_YXZ
	contact_shadow.position = Vector3(state.x, avg_g + 0.05, state.z)
	contact_shadow.rotation = Vector3(g_pitch, state.heading, g_roll)
	var height_gap := maxf(0.0, state.y - avg_g - 0.58)
	shadow_material.albedo_color.a = maxf(0.15, 0.54 - height_gap * 0.25)


func _build_offroad_wheel(
	tire_mat: StandardMaterial3D,
	rim_mat: StandardMaterial3D,
	hub_mat: StandardMaterial3D,
	cast_shadow: bool,
	scale_val: float
) -> Node3D:
	var wheel := Node3D.new()
	var r := VehicleSim.WHEEL_RADIUS * scale_val
	var w := 0.34 * scale_val

	_add_cyl(r, r, w, 20, tire_mat, Vector3.ZERO, Vector3(0.0, 0.0, PI / 2.0), cast_shadow, wheel)

	var tread_size := Vector3(0.28 * scale_val, 0.045 * scale_val, 0.085 * scale_val)
	for i in range(12):
		var angle := (TAU / 12.0) * float(i)
		_add_box(
			tread_size,
			tire_mat,
			Vector3(0.0, sin(angle) * r, cos(angle) * r),
			Vector3(-angle, 0.0, 0.0),
			false,
			wheel
		)

	_add_cyl(r * 0.56, r * 0.56, w + 0.025, 12, rim_mat, Vector3.ZERO, Vector3(0.0, 0.0, PI / 2.0), false, wheel)
	_add_box(Vector3(w + 0.04, 0.1 * scale_val, 0.32 * scale_val), hub_mat, Vector3.ZERO, Vector3.ZERO, false, wheel)
	return wheel


func _build_sculpted_hull_mesh() -> ArrayMesh:
	# Side profile in (z_back_to_front, y) matching Three.js hullShape rotated Y+90deg
	# Points ordered CCW in 2D: (-Z front is negative z, +Z rear is positive z)
	var poly := PackedVector2Array([
		Vector2(2.12, 0.24),
		Vector2(-2.14, 0.24),
		Vector2(-2.16, 0.86),
		Vector2(-0.84, 0.90),
		Vector2(-0.45, 1.56),
		Vector2(1.82, 1.56),
		Vector2(2.06, 0.90),
	])
	var half_w := 0.89
	var tris := Geometry2D.triangulate_polygon(poly)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Right side (+X) and Left side (-X)
	for t_idx in range(0, tris.size(), 3):
		var p0 := poly[tris[t_idx]]
		var p1 := poly[tris[t_idx + 1]]
		var p2 := poly[tris[t_idx + 2]]

		var r0 := Vector3(half_w, p0.y, p0.x)
		var r1 := Vector3(half_w, p1.y, p1.x)
		var r2 := Vector3(half_w, p2.y, p2.x)
		# Godot front-face is CW, so (v2 - v0) x (v1 - v0) points along outward normal
		if (r2 - r0).cross(r1 - r0).x < 0.0:
			var tmp := r1
			r1 = r2
			r2 = tmp

		st.set_normal(Vector3.RIGHT)
		st.add_vertex(r0)
		st.add_vertex(r1)
		st.add_vertex(r2)

		var l0 := Vector3(-half_w, r0.y, r0.z)
		var l1 := Vector3(-half_w, r2.y, r2.z)
		var l2 := Vector3(-half_w, r1.y, r1.z)
		st.set_normal(Vector3.LEFT)
		st.add_vertex(l0)
		st.add_vertex(l1)
		st.add_vertex(l2)

	# Side extrusion rim quads
	var n := poly.size()
	for i in range(n):
		var a := poly[i]
		var b := poly[(i + 1) % n]
		var v_al := Vector3(-half_w, a.y, a.x)
		var v_ar := Vector3(half_w, a.y, a.x)
		var v_bl := Vector3(-half_w, b.y, b.x)
		var v_br := Vector3(half_w, b.y, b.x)
		# Outward normal from center (0, 0.8, 0)
		var mid := (v_al + v_ar + v_bl + v_br) * 0.25
		var norm := (v_bl - v_ar).cross(v_al - v_ar).normalized()
		if norm.dot(mid - Vector3(0.0, 0.8, 0.0)) < 0.0:
			norm = -norm
			st.set_normal(norm)
			st.add_vertex(v_ar)
			st.add_vertex(v_bl)
			st.add_vertex(v_al)
			st.add_vertex(v_ar)
			st.add_vertex(v_br)
			st.add_vertex(v_bl)
		else:
			st.set_normal(norm)
			st.add_vertex(v_ar)
			st.add_vertex(v_al)
			st.add_vertex(v_bl)
			st.add_vertex(v_ar)
			st.add_vertex(v_bl)
			st.add_vertex(v_br)

	return st.commit()


func _create_contact_shadow_texture() -> ImageTexture:
	var size := 128
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(64.0, 64.0)
	for py in range(size):
		for px in range(size):
			var d := Vector2(float(px), float(py)).distance_to(center) / 60.0
			var a := 0.0
			if d < 1.0:
				if d < 0.2:
					a = 0.72
				elif d < 0.55:
					a = lerpf(0.72, 0.42, (d - 0.2) / 0.35)
				else:
					a = lerpf(0.42, 0.0, (d - 0.55) / 0.45)
			img.set_pixel(px, py, Color(0.07, 0.047, 0.031, a))
	return ImageTexture.create_from_image(img)


func _make_std_mat(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


func _add_box(
	size_val: Vector3,
	mat: Material,
	pos: Vector3,
	rot: Vector3,
	cast_shadow: bool,
	parent: Node3D = null
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size_val
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else body_group).add_child(mi)
	return mi


func _add_cyl(
	top_r: float,
	bot_r: float,
	height_val: float,
	seg: int,
	mat: Material,
	pos: Vector3,
	rot: Vector3,
	cast_shadow: bool,
	parent: Node3D = null
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = top_r
	cyl.bottom_radius = bot_r
	cyl.height = height_val
	cyl.radial_segments = seg
	cyl.rings = 1
	mi.mesh = cyl
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else body_group).add_child(mi)
	return mi
