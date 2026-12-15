class_name PaperMapCache
extends RefCounted

const TILE_SIZE := 256.0
const TILE_PX := 64
const MAX_CACHED_TILES := 400
const FOG_CELL_SIZE := 32.0

const PARCHMENT_UNEXPLORED := Color("d8c39e")
const INK_MAJOR_CONTOUR := Color("4a3214")
const INK_MINOR_CONTOUR := Color("7b5a3a")
const INK_WADI := Color("9c7c54")
const INK_TRAIL := Color("7a4b2a")

static var _tiles: Dictionary = {}
static var _lru_tick: int = 0
static var _fog_cells: Dictionary = {}
static var _fog_seed: int = -1


static func world_to_tile(wx: float, wz: float) -> Vector2i:
	return Vector2i(floori(wx / TILE_SIZE), floori(wz / TILE_SIZE))


static func tile_to_world_origin(tx: int, tz: int) -> Vector2:
	return Vector2(float(tx) * TILE_SIZE, float(tz) * TILE_SIZE)


static func ensure_fog_seed(world_seed: int) -> void:
	if _fog_seed != world_seed:
		_fog_seed = world_seed
		_fog_cells.clear()


static func clear_fog() -> void:
	_fog_cells.clear()


static func clear_cache() -> void:
	_tiles.clear()
	_lru_tick = 0


static func clear_all() -> void:
	clear_cache()
	clear_fog()
	_fog_seed = -1


static func get_cached_tile_count() -> int:
	return _tiles.size()


static func get_revealed_cell_count() -> int:
	return _fog_cells.size()


static func reveal_circle(wx: float, wz: float, radius: float, world_seed: int = -1) -> int:
	if world_seed >= 0:
		ensure_fog_seed(world_seed)
	var r := maxf(FOG_CELL_SIZE, radius)
	var r_sq := r * r
	var min_cx := floori((wx - r) / FOG_CELL_SIZE)
	var max_cx := floori((wx + r) / FOG_CELL_SIZE)
	var min_cz := floori((wz - r) / FOG_CELL_SIZE)
	var max_cz := floori((wz + r) / FOG_CELL_SIZE)
	var added := 0
	for cz in range(min_cz, max_cz + 1):
		var cell_z := (float(cz) + 0.5) * FOG_CELL_SIZE
		var dz := cell_z - wz
		var dz_sq := dz * dz
		for cx in range(min_cx, max_cx + 1):
			var cell_x := (float(cx) + 0.5) * FOG_CELL_SIZE
			var dx := cell_x - wx
			if dx * dx + dz_sq <= r_sq:
				var key := Vector2i(cx, cz)
				if not _fog_cells.has(key):
					_fog_cells[key] = true
					added += 1
	return added


static func is_revealed(wx: float, wz: float) -> bool:
	var key := Vector2i(floori(wx / FOG_CELL_SIZE), floori(wz / FOG_CELL_SIZE))
	return _fog_cells.has(key)


static func export_fog_cells() -> Array:
	var out: Array = []
	for k in _fog_cells.keys():
		var v: Vector2i = k
		out.append([v.x, v.y])
	return out


static func import_fog_cells(cells: Array, world_seed: int) -> void:
	_fog_seed = world_seed
	_fog_cells.clear()
	for item in cells:
		if item is Array and item.size() >= 2:
			_fog_cells[Vector2i(int(item[0]), int(item[1]))] = true


static func get_tile_if_cached(tx: int, tz: int, world_seed: int) -> Dictionary:
	var key := "%d:%d:%d" % [world_seed, tx, tz]
	if not _tiles.has(key):
		return {}
	_lru_tick += 1
	var entry: Dictionary = _tiles[key]
	entry["last_used"] = _lru_tick
	return entry


static func get_or_bake_tile(tx: int, tz: int, region_id: String, world_seed: int) -> Dictionary:
	var cached := get_tile_if_cached(tx, tz, world_seed)
	if not cached.is_empty():
		return cached

	_evict_lru_if_needed()
	var img := _bake_tile_image(tx, tz, region_id, world_seed)
	var tex := ImageTexture.create_from_image(img)
	_lru_tick += 1
	var key := "%d:%d:%d" % [world_seed, tx, tz]
	var entry := {
		"tx": tx,
		"tz": tz,
		"seed": world_seed,
		"image": img,
		"texture": tex,
		"last_used": _lru_tick,
	}
	_tiles[key] = entry
	return entry


static func _evict_lru_if_needed() -> void:
	while _tiles.size() >= MAX_CACHED_TILES:
		var oldest_key := ""
		var oldest_tick := 2147483647
		for k in _tiles.keys():
			var t := int(_tiles[k]["last_used"])
			if t < oldest_tick:
				oldest_tick = t
				oldest_key = str(k)
		if oldest_key == "":
			break
		_tiles.erase(oldest_key)


static func _bake_tile_image(tx: int, tz: int, region_id: String, world_seed: int) -> Image:
	var img := Image.create(TILE_PX, TILE_PX, false, Image.FORMAT_RGB8)
	var origin := tile_to_world_origin(tx, tz)
	var px_step := TILE_SIZE / float(TILE_PX)
	var inv_step := 1.0 / px_step

	var reg := Regions.get_region(region_id)
	var start_bias := reg.primary_biome
	var effective_seed := world_seed if world_seed >= 0 else reg.seed_val

	var center_x := origin.x + TILE_SIZE * 0.5
	var center_z := origin.y + TILE_SIZE * 0.5
	var sectors := DesertNetwork.get_sectors_around(center_x, center_z, effective_seed, start_bias, TILE_SIZE * 0.65)
	var macro_pois := TerrainGen._get_macro_pois_for_bounds(center_x, center_z, TILE_SIZE * 0.65 + 34.0, region_id)

	# Pre-filter segments & POIs to only those overlapping this tile (+45m margin)
	var b_min_x := origin.x - 45.0
	var b_max_x := origin.x + TILE_SIZE + 45.0
	var b_min_z := origin.y - 45.0
	var b_max_z := origin.y + TILE_SIZE + 45.0
	var tile_sec := DesertNetwork.SectorData.new()
	for sec in sectors:
		for seg in sec.segments:
			if float(seg["max_x"]) < b_min_x or float(seg["min_x"]) > b_max_x or float(seg["max_z"]) < b_min_z or float(seg["min_z"]) > b_max_z:
				continue
			tile_sec.segments.append(seg)
		for p in sec.pois:
			if p.x >= b_min_x and p.x <= b_max_x and p.z >= b_min_z and p.z <= b_max_z:
				tile_sec.pois.append(p)
	var tile_sectors: Array[DesertNetwork.SectorData] = [tile_sec]

	# Coarse 9x9 biome grid (32m spacing; biome wavelength is ~2500m)
	const COARSE_N := 9
	var coarse_samples: Array[GameTypes.BiomeSample] = []
	coarse_samples.resize(COARSE_N * COARSE_N)
	var coarse_step := TILE_SIZE / float(COARSE_N - 1)
	for cy in range(COARSE_N):
		var cz_w := origin.y + float(cy) * coarse_step
		for cx in range(COARSE_N):
			var cx_w := origin.x + float(cx) * coarse_step
			coarse_samples[cy * COARSE_N + cx] = DesertBiomes.sample_biome(cx_w, cz_w, effective_seed, start_bias)

	var grid_n := TILE_PX + 1
	var heights := PackedFloat32Array()
	heights.resize(grid_n * grid_n)

	var px_total := TILE_PX * TILE_PX
	var surfs := PackedInt32Array()
	surfs.resize(px_total)
	var dom_biomes := PackedInt32Array()
	dom_biomes.resize(px_total)
	var trail_dists := PackedFloat32Array()
	trail_dists.resize(px_total)
	var wadi_dists := PackedFloat32Array()
	wadi_dists.resize(px_total)

	var sample := GameTypes.BiomeSample.new()
	var inf := DesertNetwork.PathInfluence.new()
	var coarse_scale := float(COARSE_N - 1) / float(TILE_PX)

	for py in range(grid_n):
		var wz := origin.y + (float(py) + 0.5) * px_step
		var row_off := py * grid_n
		var fy_f := clampf(float(py) * coarse_scale, 0.0, float(COARSE_N - 1) - 0.0001)
		var cy0 := int(fy_f)
		var cy1 := mini(COARSE_N - 1, cy0 + 1)
		var ty := fy_f - float(cy0)
		for px in range(grid_n):
			var wx := origin.x + (float(px) + 0.5) * px_step
			var fx_f := clampf(float(px) * coarse_scale, 0.0, float(COARSE_N - 1) - 0.0001)
			var cx0 := int(fx_f)
			var cx1 := mini(COARSE_N - 1, cx0 + 1)
			var tx_f := fx_f - float(cx0)

			var b00 := coarse_samples[cy0 * COARSE_N + cx0]
			var b10 := coarse_samples[cy0 * COARSE_N + cx1]
			var b01 := coarse_samples[cy1 * COARSE_N + cx0]
			var b11 := coarse_samples[cy1 * COARSE_N + cx1]
			var w00 := (1.0 - tx_f) * (1.0 - ty)
			var w10 := tx_f * (1.0 - ty)
			var w01 := (1.0 - tx_f) * ty
			var w11 := tx_f * ty

			sample.wind_dir = (b00.wind_dir * w00 + b10.wind_dir * w10 + b01.wind_dir * w01 + b11.wind_dir * w11).normalized()
			sample.sand_supply = b00.sand_supply * w00 + b10.sand_supply * w10 + b01.sand_supply * w01 + b11.sand_supply * w11
			sample.kalut_erosion = b00.kalut_erosion * w00 + b10.kalut_erosion * w10 + b01.kalut_erosion * w01 + b11.kalut_erosion * w11
			sample.salt_basin = b00.salt_basin * w00 + b10.salt_basin * w10 + b01.salt_basin * w01 + b11.salt_basin * w11
			sample.mountain_ridge = b00.mountain_ridge * w00 + b10.mountain_ridge * w10 + b01.mountain_ridge * w01 + b11.mountain_ridge * w11
			sample.salt_wetness = b00.salt_wetness * w00 + b10.salt_wetness * w10 + b01.salt_wetness * w01 + b11.salt_wetness * w11
			var best_bi := 2
			var best_bw := -1.0
			for bi in range(6):
				var bw := b00.weights[bi] * w00 + b10.weights[bi] * w10 + b01.weights[bi] * w01 + b11.weights[bi] * w11
				sample.weights[bi] = bw
				if bw > best_bw:
					best_bw = bw
					best_bi = bi
			sample.dominant_biome = best_bi

			DesertNetwork.get_path_influence_from_sectors(wx, wz, tile_sectors, inf)
			var macro_flat := TerrainGen._macro_poi_flatten_from_list(wx, wz, macro_pois)
			var h := TerrainGen._height_from_samples(wx, wz, effective_seed, sample, inf, macro_flat)
			heights[row_off + px] = h
			if py < TILE_PX and px < TILE_PX:
				var pidx := py * TILE_PX + px
				dom_biomes[pidx] = best_bi
				trail_dists[pidx] = inf.trail_dist
				wadi_dists[pidx] = inf.wadi_dist
				surfs[pidx] = TerrainGen._surface_from_sample(wx, wz, h, 0.0, effective_seed, sample, inf)

	var light_dir := Vector3(-0.62, 0.52, -0.58).normalized()

	for py in range(TILE_PX):
		var wz := origin.y + (float(py) + 0.5) * px_step
		var r0 := py * grid_n
		var r1 := (py + 1) * grid_n
		var prow := py * TILE_PX
		for px in range(TILE_PX):
			var wx := origin.x + (float(px) + 0.5) * px_step
			var h := heights[r0 + px]
			var hx := heights[r0 + px + 1]
			var hz := heights[r1 + px]

			var dhdx := (hx - h) * inv_step
			var dhdz := (hz - h) * inv_step
			var slope := sqrt(dhdx * dhdx + dhdz * dhdz)

			var pidx := prow + px
			var surf := surfs[pidx]
			if slope >= 0.44 and surf == GameTypes.SurfaceId.TRAIL:
				surf = GameTypes.SurfaceId.FIRM_SAND
			elif slope >= 0.35 and surf == GameTypes.SurfaceId.GRAVEL:
				surf = GameTypes.SurfaceId.FIRM_SAND
			elif slope >= 0.42 and (surf == GameTypes.SurfaceId.FIRM_SAND or surf == GameTypes.SurfaceId.SOFT_SAND):
				surf = GameTypes.SurfaceId.CLAY_ROCK

			var col := _parchment_color_for_surface(surf)
			if ((px ^ py) & 1) == 0:
				var b_def := Regions.get_biome(dom_biomes[pidx])
				col = col.lerp(b_def.map_color, 0.22)

			# NW Hillshading
			var nrm := Vector3(-dhdx, 1.0, -dhdz).normalized()
			var shade := clampf(0.78 + (nrm.dot(light_dir) - 0.50) * 0.65, 0.72, 1.18)

			# Subtle paper grain
			var grain_hash := sin(wx * 0.37 + wz * 0.53) * 43758.5453
			var grain := (grain_hash - floorf(grain_hash) - 0.5) * 0.035
			col = Color(
				clampf(col.r * shade + grain, 0.0, 1.0),
				clampf(col.g * shade + grain, 0.0, 1.0),
				clampf(col.b * shade + grain, 0.0, 1.0),
				1.0
			)

			# Wadi & Trail ink drawing from pre-sampled DesertNetwork distances
			var w_dist := wadi_dists[pidx]
			if w_dist < 14.0:
				var w_alpha := clampf(1.0 - w_dist / 14.0, 0.0, 1.0) * 0.36
				col = col.lerp(INK_WADI, w_alpha)
			if trail_dists[pidx] < 6.0 or surf == GameTypes.SurfaceId.TRAIL:
				col = col.lerp(INK_TRAIL, 0.42)

			# Topographic contour lines (4m minor, 16m major)
			var b0_16 := floori(h / 16.0)
			var bx_16 := floori(hx / 16.0)
			var bz_16 := floori(hz / 16.0)
			if b0_16 != bx_16 or b0_16 != bz_16:
				col = col.lerp(INK_MAJOR_CONTOUR, 0.65)
			else:
				var b0_4 := floori(h / 4.0)
				var bx_4 := floori(hx / 4.0)
				var bz_4 := floori(hz / 4.0)
				if b0_4 != bx_4 or b0_4 != bz_4:
					col = col.lerp(INK_MINOR_CONTOUR, 0.28)

			img.set_pixel(px, py, col)

	return img


static func _parchment_color_for_surface(surf: int) -> Color:
	match surf:
		GameTypes.SurfaceId.SOFT_SAND:
			return Color.hex(0xe8d5b5ff)
		GameTypes.SurfaceId.FIRM_SAND:
			return Color.hex(0xdfc59bff)
		GameTypes.SurfaceId.GRAVEL:
			return Color.hex(0xd6b88cff)
		GameTypes.SurfaceId.SALT_DRY:
			return Color.hex(0xf3ece0ff)
		GameTypes.SurfaceId.SALT_WET:
			return Color.hex(0xe2ddd2ff)
		GameTypes.SurfaceId.CLAY_ROCK:
			return Color.hex(0xb87b55ff)
		GameTypes.SurfaceId.TRAIL:
			return Color.hex(0xc9a77dff)
		_:
			return Color.hex(0xe0cba8ff)
