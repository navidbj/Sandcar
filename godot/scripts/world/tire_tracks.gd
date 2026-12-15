class_name TireTracks
extends Node3D

const MAX_SEGMENTS := 1920 # 480 segments per wheel (~350m trail)
const STEP_DIST := 0.72
const TRACK_WIDTH := 0.44

const WHEEL_OFFSETS := [
	Vector2(-0.95, 1.42),  # FL
	Vector2(0.95, 1.42),   # FR
	Vector2(-0.95, -1.42), # RL
	Vector2(0.95, -1.42),  # RR
]

var _multi: MultiMeshInstance3D
var _mm: MultiMesh
var _cursor: int = 0
var _total_written: int = 0
var _last_pos: Array[Vector3] = []
var _has_last: Array[bool] = [false, false, false, false]
var _seg_colors: PackedColorArray


func _ready() -> void:
	_setup_multimesh()


func build() -> void:
	if _multi == null:
		_setup_multimesh()
	clear()


func clear() -> void:
	_cursor = 0
	_total_written = 0
	_has_last = [false, false, false, false]
	_last_pos.resize(4)
	for i in range(4):
		_last_pos[i] = Vector3.ZERO
	if _mm != null:
		var hidden := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.001), Vector3(0.0, -999.0, 0.0))
		for i in range(MAX_SEGMENTS):
			_mm.set_instance_transform(i, hidden)
			_seg_colors[i] = Color(0.5, 0.4, 0.3, 0.0)
			_mm.set_instance_color(i, _seg_colors[i])


func update_tracks(state: GameTypes.VehicleSimState, region_id: String) -> void:
	if _mm == null:
		return
	var speed := Vector2(state.forward_speed, state.lateral_speed).length()
	if speed < 0.35:
		return

	var sin_h := sin(state.heading)
	var cos_h := cos(state.heading)
	var fwd_x := -sin_h
	var fwd_z := -cos_h
	var right_x := cos_h
	var right_z := -sin_h

	var added := false
	for wi in range(4):
		if wi >= state.wheels.size():
			break
		var w := state.wheels[wi]
		if not w.grounded or not _is_deformable_surface(w.surface):
			_has_last[wi] = false
			continue

		var off: Vector2 = WHEEL_OFFSETS[wi]
		var wx := state.x + right_x * off.x + fwd_x * off.y
		var wz := state.z + right_z * off.x + fwd_z * off.y
		var wy := w.ground_y + 0.035
		var cur_pos := Vector3(wx, wy, wz)

		if not _has_last[wi]:
			_last_pos[wi] = cur_pos
			_has_last[wi] = true
			continue

		var delta := cur_pos - _last_pos[wi]
		var flat_dist := Vector2(delta.x, delta.z).length()
		if flat_dist < STEP_DIST:
			continue
		if flat_dist > 8.0:
			# Teleported or reset
			_last_pos[wi] = cur_pos
			continue

		var mid := (_last_pos[wi] + cur_pos) * 0.5
		var seg_dir := delta.normalized()
		var sn := TerrainGen.get_terrain_slope_and_normal(mid.x, mid.z, region_id)
		var up := Vector3(sn.nx, sn.ny, sn.nz).normalized()
		var right := seg_dir.cross(up)
		if right.length_squared() < 0.0001:
			right = Vector3(right_x, 0.0, right_z)
		right = right.normalized()
		var fwd := up.cross(right).normalized()

		var seg_len := maxf(flat_dist * 1.18, STEP_DIST)
		var b := Basis(right * TRACK_WIDTH, up, fwd * seg_len)
		var xform := Transform3D(b, Vector3(mid.x, mid.y, mid.z))

		var surf_col := _rut_color_for_surface(w.surface)
		var idx := _cursor
		_mm.set_instance_transform(idx, xform)
		_seg_colors[idx] = surf_col
		_mm.set_instance_color(idx, surf_col)

		_cursor = (_cursor + 1) % MAX_SEGMENTS
		_total_written += 1
		_last_pos[wi] = cur_pos
		added = true

	if added and _total_written > 120:
		# Smoothly fade out the oldest ~160 segments behind the ring-buffer head
		var tail_count := mini(160, _total_written)
		for k in range(tail_count):
			var idx := (_cursor + k) % MAX_SEGMENTS
			var c := _seg_colors[idx]
			if c.a <= 0.005:
				continue
			var fade := float(k) / float(tail_count)
			_mm.set_instance_color(idx, Color(c.r, c.g, c.b, c.a * fade))


func _is_deformable_surface(surface_id: int) -> bool:
	return (
		surface_id == GameTypes.SurfaceId.SOFT_SAND
		or surface_id == GameTypes.SurfaceId.FIRM_SAND
		or surface_id == GameTypes.SurfaceId.SALT_WET
		or surface_id == GameTypes.SurfaceId.TRAIL
	)


func _rut_color_for_surface(surface_id: int) -> Color:
	match surface_id:
		GameTypes.SurfaceId.SOFT_SAND:
			return Color(0.56, 0.40, 0.21, 0.78)
		GameTypes.SurfaceId.FIRM_SAND:
			return Color(0.49, 0.34, 0.19, 0.62)
		GameTypes.SurfaceId.SALT_WET:
			return Color(0.36, 0.35, 0.33, 0.85)
		GameTypes.SurfaceId.TRAIL:
			return Color(0.42, 0.33, 0.24, 0.48)
		_:
			return Color(0.48, 0.36, 0.24, 0.55)


func _setup_multimesh() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.0, 1.0)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1

	var mat := ShaderMaterial.new()
	mat.shader = _create_track_shader()

	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = plane
	_mm.instance_count = MAX_SEGMENTS

	_seg_colors.resize(MAX_SEGMENTS)

	_multi = MultiMeshInstance3D.new()
	_multi.multimesh = _mm
	_multi.material_override = mat
	_multi.extra_cull_margin = 500.0
	_multi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_multi)


func _create_track_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley;

void fragment() {
	vec2 uv = UV;
	// Cross-section rut profile: raised bright edges, darkened compressed tire groove, subtle chevron tread
	float cx = abs(uv.x - 0.5) * 2.0; // 0 at center, 1 at edge
	float groove = 1.0 - smoothstep(0.55, 0.92, cx);
	float ridge = smoothstep(0.62, 0.85, cx) * (1.0 - smoothstep(0.85, 1.0, cx));
	float end_fade = smoothstep(0.0, 0.18, uv.y) * (1.0 - smoothstep(0.82, 1.0, uv.y));
	float tread = 0.88 + 0.12 * sin(uv.y * 18.8495 - cx * 3.5);

	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec3 col = mix(base * 0.72 * tread, base * 1.28, ridge);
	float alpha = COLOR.a * clamp(groove * 0.85 + ridge * 0.55, 0.0, 1.0) * end_fade;

	ALBEDO = col;
	ROUGHNESS = 0.92;
	ALPHA = alpha;
}
"""
	return sh
