class_name TerrainLodSystem
extends Node3D

const SKIRT_DEPTH := 16.0

# Ring configurations:
# Ring 0: 32m chunks, 16 segs (2m step), covers +-128m (8x8 = 64 chunks)
# Ring 1: 128m chunks, 16 segs (8m step), covers +-512m excluding inner 2x2 (60 chunks)
# Ring 2: 512m chunks, 20 segs (25.6m step), covers +-1536m excluding inner 2x2 (32 chunks)
# Ring 3: 1280m chunks (HIGH: +-3840m, 6x6-2x2 = 32 chunks; BALANCED: +-2560m, 4x4-1x1 or 512m-based)
# Using power-of-2 / clean nested bounds:
# Ring 0: size=32,  half_n=4 (8x8),   skip_half=0
# Ring 1: size=128, half_n=4 (8x8),   skip_half=1 (inner 2x2 = 256m = Ring 0)
# Ring 2: size=512, half_n=3 (6x6),   skip_half=1 (inner 2x2 = 1024m = Ring 1)
# Ring 3 (HIGH):     size=1536? Wait: inner 2x2 of 1536 is 3072m = 6x6 of 512m!
#   6 * 512 = 3072m -> inner 2x2 of 1536m = 3072m! Outer 3x3 or 5x5?
#   Even simpler: size=1024, skip_half=1.5? No, integer half_n:
#   If Ring 2 is size=512, half_n=3 -> 6x6 = 3072m (+-1536m).
#   If Ring 3 is size=1024, half_n=4 (HIGH -> +-4096m, covers >3840m) or half_n=3 (BALANCED -> +-3072m / 2560m):
#   Inner 3x3 of 1024m = 3072m! With center snapped to 1024m (odd-centered 3x3 = [-1..1] around center_cx).
#   Let's use odd-centered rings for Ring 2 & 3 or even-centered for all!
#   Wait: if Ring 0 is snapped to 128m?
#   Let's check:
#   Ring 0: size=32,   segs=16 (step=2.0m),  grid [-4..3] relative to 128m snap -> 256m (+-128m)
#   Ring 1: size=128,  segs=16 (step=8.0m),  grid [-4..3] relative to 512m snap -> 1024m (+-512m), skip [-1..0] (256m)
#   Ring 2: size=512,  segs=20 (step=25.6m), grid [-3..2] relative to 1024m snap -> 3072m (+-1536m), skip [-1..0] (1024m)
#   Ring 3: size=1280, segs=20 (step=64.0m), HIGH: grid [-3..2] -> +-3840m; BALANCED: grid [-2..1] -> +-2560m!
#   With skirts of 16m on every chunk, Ring 2 and Ring 3 overlap slightly around 1536m with zero gaps!

var _region_id: String = "lut"
var _quality_preset: int = GameTypes.QualityPreset.HIGH
var _terrain_mat: ShaderMaterial
var _use_threading: bool = true

var _ring_templates: Array[Dictionary] = []
var _rings: Array[Array] = []
var _last_snap: Array[Vector2i] = []
var _pending_tasks: Array[Dictionary] = []


func build(mat: ShaderMaterial, quality_preset: int = GameTypes.QualityPreset.HIGH, threading: bool = true) -> void:
	_terrain_mat = mat
	_quality_preset = quality_preset
	_use_threading = threading and OS.get_processor_count() > 1
	_rebuild_pool()


func set_quality(quality_preset: int) -> void:
	if _quality_preset == quality_preset and _rings.size() == 4:
		return
	_quality_preset = quality_preset
	_rebuild_pool()


func set_region(region_id: String) -> void:
	_region_id = region_id
	_wait_all_tasks()
	for r in range(_rings.size()):
		_last_snap[r] = Vector2i(999999, 999999)
		for ch in _rings[r]:
			ch["cx"] = 999999
			ch["cz"] = 999999
			ch["dirty"] = false
			ch["building"] = false
			(ch["mi"] as MeshInstance3D).visible = false
			if ch.has("col_shape") and ch["col_shape"] != null:
				(ch["col_shape"] as CollisionShape3D).disabled = true


func update_around(vx: float, vz: float, sync_build: bool = false) -> void:
	if _rings.size() < 4:
		return

	_poll_completed_tasks(sync_build)

	var configs := _get_ring_configs()
	for r in range(4):
		var cfg: Dictionary = configs[r]
		var snap_unit := float(cfg["snap"])
		var sx := int(floor(vx / snap_unit))
		var sz := int(floor(vz / snap_unit))
		var snap_key := Vector2i(sx, sz)
		if snap_key == _last_snap[r]:
			continue
		_last_snap[r] = snap_key
		_assign_ring_chunks(r, cfg, sx, sz)

	if sync_build:
		_build_sync_ring0(not _use_threading)
		_dispatch_and_build_budgeted(4)
	else:
		_dispatch_and_build_budgeted(2)


func _exit_tree() -> void:
	_wait_all_tasks()


func _get_ring_configs() -> Array[Dictionary]:
	var r3_min := -3 if _quality_preset == GameTypes.QualityPreset.HIGH else -2
	var r3_max := 2 if _quality_preset == GameTypes.QualityPreset.HIGH else 1
	return [
		{
			"ring": 0, "size": 64.0, "segs": 48, "snap": 64.0,
			"min_i": -2, "max_i": 1, "skip_min": 999, "skip_max": -999,
		},
		{
			"ring": 1, "size": 128.0, "segs": 12, "snap": 256.0,
			"min_i": -4, "max_i": 3, "skip_min": -1, "skip_max": 0,
		},
		{
			"ring": 2, "size": 512.0, "segs": 10, "snap": 1024.0,
			"min_i": -3, "max_i": 2, "skip_min": -1, "skip_max": 0,
		},
		{
			"ring": 3, "size": 1280.0, "segs": 8, "snap": 1280.0,
			"min_i": r3_min, "max_i": r3_max, "skip_min": -1, "skip_max": 0,
		},
	]


func _rebuild_pool() -> void:
	_wait_all_tasks()
	for child in get_children():
		child.queue_free()
	_rings.clear()
	_ring_templates.clear()
	_last_snap.clear()

	var configs := _get_ring_configs()
	for cfg in configs:
		var segs := int(cfg["segs"])
		var size := float(cfg["size"])
		var tmpl := _create_ring_template(size, segs)
		_ring_templates.append(tmpl)
		_last_snap.append(Vector2i(999999, 999999))

		var count := 0
		var min_i := int(cfg["min_i"])
		var max_i := int(cfg["max_i"])
		var smin := int(cfg["skip_min"])
		var smax := int(cfg["skip_max"])
		for dz in range(min_i, max_i + 1):
			for dx in range(min_i, max_i + 1):
				if dx >= smin and dx <= smax and dz >= smin and dz <= smax:
					continue
				count += 1

		var ring_arr: Array = []
		var v_count := int(tmpl["v_count"])
		var r_idx := int(cfg["ring"])
		var n := int(tmpl["n"])
		var step := size / float(segs)
		for _k in range(count):
			var verts := PackedVector3Array()
			verts.resize(v_count)
			var normals := PackedVector3Array()
			normals.resize(v_count)
			var colors := PackedColorArray()
			colors.resize(v_count)
			var uv2s := PackedVector2Array()
			uv2s.resize(v_count)

			var amesh := ArrayMesh.new()
			var mi := MeshInstance3D.new()
			mi.mesh = amesh
			mi.material_override = _terrain_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visible = false
			add_child(mi)

			var col_body: StaticBody3D = null
			var col_shape: CollisionShape3D = null
			var col_heights := PackedFloat32Array()
			if r_idx == 0:
				col_body = StaticBody3D.new()
				col_shape = CollisionShape3D.new()
				var hm := HeightMapShape3D.new()
				hm.map_width = n
				hm.map_depth = n
				col_heights.resize(n * n)
				col_shape.shape = hm
				col_shape.scale = Vector3(step, 1.0, step)
				col_shape.disabled = true
				col_body.add_child(col_shape)
				mi.add_child(col_body)

			ring_arr.append({
				"ring": r_idx,
				"cx": 999999,
				"cz": 999999,
				"dirty": false,
				"building": false,
				"dist_sq": 0,
				"mi": mi,
				"mesh": amesh,
				"verts": verts,
				"normals": normals,
				"colors": colors,
				"uv2s": uv2s,
				"col_body": col_body,
				"col_shape": col_shape,
				"col_heights": col_heights,
			})
		_rings.append(ring_arr)


func _create_ring_template(chunk_size: float, segs: int) -> Dictionary:
	var n := segs + 1
	var surf_count := n * n
	# Skirt adds n vertices for each of the 4 edges: top(z=0), bottom(z=segs), left(x=0), right(x=segs)
	var skirt_count := n * 4
	var v_count := surf_count + skirt_count

	var uvs := PackedVector2Array()
	uvs.resize(v_count)
	for iz in range(n):
		for ix in range(n):
			uvs[iz * n + ix] = Vector2(float(ix) / float(segs), float(iz) / float(segs))
	for i in range(n):
		var u := float(i) / float(segs)
		uvs[surf_count + i] = Vector2(u, 0.0)
		uvs[surf_count + n + i] = Vector2(u, 1.0)
		uvs[surf_count + n * 2 + i] = Vector2(0.0, u)
		uvs[surf_count + n * 3 + i] = Vector2(1.0, u)

	var surf_tris := segs * segs * 2
	var skirt_tris := segs * 4 * 2
	var indices := PackedInt32Array()
	indices.resize((surf_tris + skirt_tris) * 3)
	var k := 0
	for iz in range(segs):
		for ix in range(segs):
			var v0 := iz * n + ix
			var v1 := v0 + 1
			var v2 := v0 + n
			var v3 := v2 + 1
			indices[k] = v0
			indices[k + 1] = v1
			indices[k + 2] = v2
			indices[k + 3] = v1
			indices[k + 4] = v3
			indices[k + 5] = v2
			k += 6

	# Skirt indices (facing outward)
	var sk_top := surf_count
	var sk_bot := surf_count + n
	var sk_left := surf_count + n * 2
	var sk_right := surf_count + n * 3
	for i in range(segs):
		# Top edge (z = 0, normal -Z)
		var t0 := i
		var t1 := i + 1
		var s0 := sk_top + i
		var s1 := sk_top + i + 1
		indices[k] = t0; indices[k + 1] = s0; indices[k + 2] = t1
		indices[k + 3] = t1; indices[k + 4] = s0; indices[k + 5] = s1
		k += 6

		# Bottom edge (z = segs, normal +Z)
		var b0 := segs * n + i
		var b1 := b0 + 1
		var sb0 := sk_bot + i
		var sb1 := sk_bot + i + 1
		indices[k] = b0; indices[k + 1] = b1; indices[k + 2] = sb0
		indices[k + 3] = b1; indices[k + 4] = sb1; indices[k + 5] = sb0
		k += 6

		# Left edge (x = 0, normal -X)
		var l0 := i * n
		var l1 := (i + 1) * n
		var sl0 := sk_left + i
		var sl1 := sk_left + i + 1
		indices[k] = l0; indices[k + 1] = l1; indices[k + 2] = sl0
		indices[k + 3] = l1; indices[k + 4] = sl1; indices[k + 5] = sl0
		k += 6

		# Right edge (x = segs, normal +X)
		var r0 := i * n + segs
		var r1 := (i + 1) * n + segs
		var sr0 := sk_right + i
		var sr1 := sk_right + i + 1
		indices[k] = r0; indices[k + 1] = sr0; indices[k + 2] = r1
		indices[k + 3] = r1; indices[k + 4] = sr0; indices[k + 5] = sr1
		k += 6

	return {
		"size": chunk_size,
		"segs": segs,
		"n": n,
		"v_count": v_count,
		"uvs": uvs,
		"indices": indices,
	}


func _assign_ring_chunks(ring_idx: int, cfg: Dictionary, sx: int, sz: int) -> void:
	var size := float(cfg["size"])
	var snap := float(cfg["snap"])
	var ratio := int(roundf(snap / size))
	var base_cx := sx * ratio
	var base_cz := sz * ratio

	var min_i := int(cfg["min_i"])
	var max_i := int(cfg["max_i"])
	var smin := int(cfg["skip_min"])
	var smax := int(cfg["skip_max"])

	var needed: Dictionary = {}
	for dz in range(min_i, max_i + 1):
		for dx in range(min_i, max_i + 1):
			if dx >= smin and dx <= smax and dz >= smin and dz <= smax:
				continue
			needed[Vector2i(base_cx + dx, base_cz + dz)] = true

	var ring_arr: Array = _rings[ring_idx]
	var free_slots: Array[Dictionary] = []
	for ch in ring_arr:
		var key := Vector2i(int(ch["cx"]), int(ch["cz"]))
		if needed.has(key):
			needed.erase(key)
			var ddx := int(ch["cx"]) - base_cx
			var ddz := int(ch["cz"]) - base_cz
			ch["dist_sq"] = ddx * ddx + ddz * ddz
		else:
			free_slots.append(ch)

	var slot_idx := 0
	for key: Vector2i in needed.keys():
		if slot_idx >= free_slots.size():
			break
		var ch: Dictionary = free_slots[slot_idx]
		slot_idx += 1
		ch["cx"] = key.x
		ch["cz"] = key.y
		ch["dirty"] = true
		var ddx := key.x - base_cx
		var ddz := key.y - base_cz
		ch["dist_sq"] = ddx * ddx + ddz * ddz
		var mi: MeshInstance3D = ch["mi"]
		mi.position = Vector3(float(key.x) * size + size * 0.5, 0.0, float(key.y) * size + size * 0.5)
		mi.visible = false


func _build_sync_ring0(build_all: bool = true) -> void:
	for ch in _rings[0]:
		if bool(ch["dirty"]) and not bool(ch["building"]):
			if not build_all and int(ch["dist_sq"]) > 2:
				continue
			_fill_chunk_arrays(ch, _region_id)
			_commit_chunk_mesh(ch)


func _dispatch_and_build_budgeted(max_sync_or_commit: int) -> void:
	var dirty_list: Array[Dictionary] = []
	for r in range(4):
		for ch in _rings[r]:
			if bool(ch["dirty"]) and not bool(ch["building"]):
				dirty_list.append(ch)

	if dirty_list.is_empty():
		return

	dirty_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(a["ring"])
		var rb := int(b["ring"])
		if ra != rb:
			return ra < rb
		return int(a["dist_sq"]) < int(b["dist_sq"])
	)

	if _use_threading:
		var max_inflight := 10
		for ch in dirty_list:
			if _pending_tasks.size() >= max_inflight:
				break
			ch["building"] = true
			ch["dirty"] = false
			var reg := _region_id
			var task_dict := {"ch": ch, "cx": int(ch["cx"]), "cz": int(ch["cz"]), "task_id": -1}
			var tid := WorkerThreadPool.add_task(func() -> void:
				_fill_chunk_arrays(ch, reg)
			)
			task_dict["task_id"] = tid
			_pending_tasks.append(task_dict)
	else:
		var built := 0
		for ch in dirty_list:
			if built >= max_sync_or_commit:
				break
			_fill_chunk_arrays(ch, _region_id)
			_commit_chunk_mesh(ch)
			built += 1


func _poll_completed_tasks(wait_all: bool) -> void:
	if _pending_tasks.is_empty():
		return
	var remaining: Array[Dictionary] = []
	var committed := 0
	var max_commits := 9999 if wait_all else 4
	for td in _pending_tasks:
		var tid := int(td["task_id"])
		if wait_all or (committed < max_commits and WorkerThreadPool.is_task_completed(tid)):
			WorkerThreadPool.wait_for_task_completion(tid)
			var ch: Dictionary = td["ch"]
			ch["building"] = false
			# Only commit if chunk wasn't reassigned while in flight
			if int(ch["cx"]) == int(td["cx"]) and int(ch["cz"]) == int(td["cz"]):
				_commit_chunk_mesh(ch)
				committed += 1
			else:
				ch["dirty"] = true
		else:
			remaining.append(td)
	_pending_tasks = remaining


func _wait_all_tasks() -> void:
	for td in _pending_tasks:
		WorkerThreadPool.wait_for_task_completion(int(td["task_id"]))
		var ch: Dictionary = td["ch"]
		ch["building"] = false
	_pending_tasks.clear()


func _fill_chunk_arrays(ch: Dictionary, region_id: String) -> void:
	var r_idx := int(ch["ring"])
	var tmpl := _ring_templates[r_idx]
	var size := float(tmpl["size"])
	var segs := int(tmpl["segs"])
	var n := int(tmpl["n"])
	var half := size * 0.5
	var cx_world := float(int(ch["cx"])) * size + half
	var cz_world := float(int(ch["cz"])) * size + half

	var verts: PackedVector3Array = ch["verts"]
	var normals: PackedVector3Array = ch["normals"]
	var colors: PackedColorArray = ch["colors"]
	var uv2s: PackedVector2Array = ch["uv2s"]

	TerrainGen.sample_chunk_grid(cx_world, cz_world, size, segs, region_id, verts, normals, colors, uv2s)

	# Copy perimeter vertices down for skirts
	var surf_count := n * n
	var sk_top := surf_count
	var sk_bot := surf_count + n
	var sk_left := surf_count + n * 2
	var sk_right := surf_count + n * 3
	for i in range(n):
		var src_t := i
		verts[sk_top + i] = verts[src_t] - Vector3(0.0, SKIRT_DEPTH, 0.0)
		normals[sk_top + i] = normals[src_t]
		colors[sk_top + i] = colors[src_t]
		uv2s[sk_top + i] = uv2s[src_t]

		var src_b := segs * n + i
		verts[sk_bot + i] = verts[src_b] - Vector3(0.0, SKIRT_DEPTH, 0.0)
		normals[sk_bot + i] = normals[src_b]
		colors[sk_bot + i] = colors[src_b]
		uv2s[sk_bot + i] = uv2s[src_b]

		var src_l := i * n
		verts[sk_left + i] = verts[src_l] - Vector3(0.0, SKIRT_DEPTH, 0.0)
		normals[sk_left + i] = normals[src_l]
		colors[sk_left + i] = colors[src_l]
		uv2s[sk_left + i] = uv2s[src_l]

		var src_r := i * n + segs
		verts[sk_right + i] = verts[src_r] - Vector3(0.0, SKIRT_DEPTH, 0.0)
		normals[sk_right + i] = normals[src_r]
		colors[sk_right + i] = colors[src_r]
		uv2s[sk_right + i] = uv2s[src_r]


func _commit_chunk_mesh(ch: Dictionary) -> void:
	ch["dirty"] = false
	var r_idx := int(ch["ring"])
	var tmpl := _ring_templates[r_idx]
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = ch["verts"]
	arrays[Mesh.ARRAY_NORMAL] = ch["normals"]
	arrays[Mesh.ARRAY_COLOR] = ch["colors"]
	arrays[Mesh.ARRAY_TEX_UV] = tmpl["uvs"]
	arrays[Mesh.ARRAY_TEX_UV2] = ch["uv2s"]
	arrays[Mesh.ARRAY_INDEX] = tmpl["indices"]

	var amesh: ArrayMesh = ch["mesh"]
	amesh.clear_surfaces()
	amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	(ch["mi"] as MeshInstance3D).visible = true

	if r_idx == 0 and ch.has("col_shape") and ch["col_shape"] != null:
		var col_shape := ch["col_shape"] as CollisionShape3D
		var hm := col_shape.shape as HeightMapShape3D
		var col_heights: PackedFloat32Array = ch["col_heights"]
		var verts: PackedVector3Array = ch["verts"]
		var grid_count := col_heights.size()
		for idx in range(grid_count):
			col_heights[idx] = verts[idx].y
		hm.map_data = col_heights
		col_shape.disabled = false
