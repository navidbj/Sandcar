class_name TerrainGen
extends RefCounted

const OBSTACLE_CELL_SIZE := 20.0
const POI_MACRO_CELL_SIZE := 420.0

static var _surf_mutex := Mutex.new()
static var _surf_colors: PackedColorArray
static var _surf_init: bool = false


class SlopeInfo extends RefCounted:
	var height: float
	var nx: float
	var ny: float
	var nz: float
	var slope: float

	func _init(p_h: float, p_nx: float, p_ny: float, p_nz: float, p_slope: float) -> void:
		height = p_h
		nx = p_nx
		ny = p_ny
		nz = p_nz
		slope = p_slope


class ObstacleInstance extends RefCounted:
	var kind: String # "rock", "kalut_pillar", "bush", "saxaul", "route_post", "salt_outcrop"
	var x: float
	var y: float
	var z: float
	var radius: float
	var scale_val: float
	var rot_y: float
	var tint: float


class SolidCollider extends RefCounted:
	var kind: String # "rock", "kalut_pillar", "salt_outcrop", "route_post", "ruin", "camp", "oasis", "fuel", "viewpoint"
	var x: float
	var y: float
	var z: float
	var radius: float

	func _init(p_kind: String = "rock", p_x: float = 0.0, p_z: float = 0.0, p_radius: float = 1.0, p_y: float = 0.0) -> void:
		kind = p_kind
		x = p_x
		y = p_y
		z = p_z
		radius = p_radius


class TerrainVertexSample extends RefCounted:
	var height: float = 0.6
	var nx: float = 0.0
	var ny: float = 1.0
	var nz: float = 0.0
	var slope: float = 0.0
	var surface: int = GameTypes.SurfaceId.FIRM_SAND
	var color: Color = Color(0.8, 0.6, 0.4, 1.0)
	var salt_wetness: float = 0.0
	var strata_phase: float = 0.0
	var wind_angle: float = 0.5
	var biome_sample: GameTypes.BiomeSample = null


static func _ensure_surf_init() -> void:
	if _surf_init:
		return
	_surf_mutex.lock()
	if not _surf_init:
		_surf_colors.resize(7)
		for sid in range(7):
			_surf_colors[sid] = Regions.get_surface(sid).color
		_surf_init = true
	_surf_mutex.unlock()


static func _resolve_world_params(region_id: String) -> Vector2i:
	var region := Regions.get_region(region_id)
	return Vector2i(region.seed_val, region.primary_biome)


static func _hash_2d(ix: int, iz: int, seed_val: int) -> float:
	return DesertBiomes.hash_2d(ix, iz, seed_val)


static func value_noise_2d(x: float, z: float, seed_val: int) -> float:
	return DesertBiomes.value_noise_2d(x, z, seed_val)


static func fbm_2d(x: float, z: float, seed_val: int, octaves: int = 3) -> float:
	return DesertBiomes.fbm_2d(x, z, seed_val, octaves)


static func ridged_2d(x: float, z: float, seed_val: int, octaves: int = 3) -> float:
	return DesertBiomes.ridged_2d(x, z, seed_val, octaves)


static func barchan_profile(u: float) -> float:
	return DesertBiomes.barchan_profile(u)


static func distance_to_trail(x: float, z: float, region: GameTypes.RegionDef) -> float:
	var inf := DesertNetwork.get_path_influence(x, z, region.seed_val, region.primary_biome)
	return minf(inf.trail_dist, inf.wadi_dist)


static func _smoothstep01(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func get_biome_weights(x: float, z: float, region_id: String) -> PackedFloat32Array:
	var params := _resolve_world_params(region_id)
	return DesertBiomes.sample_biome(x, z, params.x, params.y).weights


static func get_dominant_biome(x: float, z: float, region_id: String) -> int:
	var params := _resolve_world_params(region_id)
	return DesertBiomes.sample_biome(x, z, params.x, params.y).dominant_biome


const MACRO_POI_NAMES := {
	"fuel": ["انبار سوخت صحرایی", "مخزن ذخیره کویر", "بشکه‌های سوخت متروکه"],
	"oasis": ["چشمه کویری", "چاه آب کاروانی", "واحه پنهان"],
	"camp": ["پناهگاه صحرا", "کمپ اضطراری", "ایستگاه بادیه‌نشین"],
	"landmark": ["خرابه‌های کاروانسرا", "ستون سنگی باستانی", "میل راهنمای قدیم"],
	"viewpoint": ["تپه دیدبانی", "قله بادگیر", "نقطه رصد کویر"],
	"hazard": ["شوره‌زار داغ", "حوزه حرارتی کویر", "باتلاق نمکی پنهان"],
}


static func get_macro_cell_poi(mx: int, mz: int, region_id: String) -> GameTypes.PoiDef:
	var region := Regions.get_region(region_id)
	var s := region.seed_val
	var h0 := _hash_2d(mx, mz, s + 42013)
	if h0 > 0.72:
		return null

	var h1 := _hash_2d(mx, mz, s + 13001)
	var h2 := _hash_2d(mx, mz, s + 27103)
	var h3 := _hash_2d(mx, mz, s + 55109)
	var h4 := _hash_2d(mx, mz, s + 79111)

	var px := (float(mx) + 0.2 + h1 * 0.6) * POI_MACRO_CELL_SIZE
	var pz := (float(mz) + 0.2 + h2 * 0.6) * POI_MACRO_CELL_SIZE

	if px * px + pz * pz < 280.0 * 280.0:
		return null

	for p in region.pois:
		var dx := px - p.x
		var dz := pz - p.z
		if dx * dx + dz * dz < 160.0 * 160.0:
			return null

	var ptype := "fuel"
	if h3 < 0.34:
		ptype = "fuel"
	elif h3 < 0.52:
		ptype = "oasis"
	elif h3 < 0.66:
		ptype = "camp"
	elif h3 < 0.82:
		ptype = "landmark"
	elif h3 < 0.90:
		ptype = "viewpoint"
	else:
		ptype = "hazard"

	var arr: Array = MACRO_POI_NAMES[ptype]
	var name_fa: String = str(arr[int(floorf(h4 * float(arr.size()))) % arr.size()])

	var rad := 18.0
	if ptype == "camp":
		rad = 22.0
	elif ptype == "oasis":
		rad = 20.0
	elif ptype == "fuel":
		rad = 14.0
	elif ptype == "hazard":
		rad = 95.0 + floorf(h4 * 40.0)

	var fuel_amt := (22.0 + floorf(h4 * 7.0)) if ptype == "fuel" else 0.0
	var reveal_rad := 580.0 if ptype == "viewpoint" else (340.0 if ptype == "camp" else 0.0)

	var poi := GameTypes.PoiDef.new(
		"proc-%s-%d_%d" % [region_id, mx, mz],
		ptype,
		name_fa,
		px,
		pz,
		rad,
		fuel_amt,
		reveal_rad
	)
	poi.is_procedural = true
	return poi


static func get_pois_in_radius(x: float, z: float, radius: float, region_id: String) -> Array[GameTypes.PoiDef]:
	var params := _resolve_world_params(region_id)
	var out: Array[GameTypes.PoiDef] = DesertNetwork.query_nearby_pois(x, z, radius, params.x, params.y)
	var r_sq := radius * radius

	var min_mx := int(floorf((x - radius) / POI_MACRO_CELL_SIZE))
	var max_mx := int(floorf((x + radius) / POI_MACRO_CELL_SIZE))
	var min_mz := int(floorf((z - radius) / POI_MACRO_CELL_SIZE))
	var max_mz := int(floorf((z + radius) / POI_MACRO_CELL_SIZE))

	for mz in range(min_mz, max_mz + 1):
		for mx in range(min_mx, max_mx + 1):
			var p := get_macro_cell_poi(mx, mz, region_id)
			if p == null:
				continue
			var dx := p.x - x
			var dz := p.z - z
			if dx * dx + dz * dz <= r_sq:
				# Avoid duplicating if a DesertNetwork POI is very close (< 65m)
				var too_close := false
				for existing in out:
					var ex := existing.x - p.x
					var ez := existing.z - p.z
					if ex * ex + ez * ez < 65.0 * 65.0:
						too_close = true
						break
				if not too_close:
					out.append(p)
	return out


static func get_poi_elevation(poi: GameTypes.PoiDef, region_id: String) -> float:
	return get_terrain_height(poi.x, poi.z, region_id)


static func _get_macro_pois_for_bounds(
	cx_world: float,
	cz_world: float,
	half_extent: float,
	region_id: String
) -> Array[GameTypes.PoiDef]:
	var out: Array[GameTypes.PoiDef] = []
	var min_mx := int(floorf((cx_world - half_extent) / POI_MACRO_CELL_SIZE))
	var max_mx := int(floorf((cx_world + half_extent) / POI_MACRO_CELL_SIZE))
	var min_mz := int(floorf((cz_world - half_extent) / POI_MACRO_CELL_SIZE))
	var max_mz := int(floorf((cz_world + half_extent) / POI_MACRO_CELL_SIZE))
	for mz in range(min_mz, max_mz + 1):
		for mx in range(min_mx, max_mx + 1):
			var p := get_macro_cell_poi(mx, mz, region_id)
			if p != null and p.type != "hazard":
				out.append(p)
	return out


static func _macro_poi_flatten_from_list(x: float, z: float, pois: Array[GameTypes.PoiDef]) -> float:
	if pois.is_empty():
		return 1.0
	var factor := 1.0
	for p in pois:
		var dx := x - p.x
		var dz := z - p.z
		var dist_sq := dx * dx + dz * dz
		var pad := 14.0 if p.type == "camp" else 11.0
		var max_r := pad + 18.0
		if dist_sq >= max_r * max_r:
			continue
		var dist := sqrt(dist_sq)
		if dist < pad:
			return 0.0
		var f := _smoothstep01((dist - pad) / 18.0)
		if f < factor:
			factor = f
	return factor


static func _macro_poi_flatten(x: float, z: float, region_id: String) -> float:
	# Macro POIs sit in [0.2..0.8] * 420m (>= 84m from cell edges), and max pad+blend is 32m,
	# so only the containing cell (mx0, mz0) can ever flatten (x, z).
	var mx0 := int(floorf(x / POI_MACRO_CELL_SIZE))
	var mz0 := int(floorf(z / POI_MACRO_CELL_SIZE))
	var s := _resolve_world_params(region_id).x
	var h0 := _hash_2d(mx0, mz0, s + 42013)
	if h0 > 0.72:
		return 1.0
	var h3 := _hash_2d(mx0, mz0, s + 55109)
	if h3 >= 0.90:
		return 1.0 # hazard has no flat pad
	var h1 := _hash_2d(mx0, mz0, s + 13001)
	var h2 := _hash_2d(mx0, mz0, s + 27103)
	var px := (float(mx0) + 0.2 + h1 * 0.6) * POI_MACRO_CELL_SIZE
	var pz := (float(mz0) + 0.2 + h2 * 0.6) * POI_MACRO_CELL_SIZE
	var dx := x - px
	var dz := z - pz
	var dist_sq := dx * dx + dz * dz
	var pad := 14.0 if (h3 >= 0.52 and h3 < 0.66) else 11.0
	var max_r := pad + 18.0
	if dist_sq >= max_r * max_r:
		return 1.0
	if px * px + pz * pz < 280.0 * 280.0:
		return 1.0
	var region := Regions.get_region(region_id)
	for p in region.pois:
		var rdx := px - p.x
		var rdz := pz - p.z
		if rdx * rdx + rdz * rdz < 160.0 * 160.0:
			return 1.0
	var dist := sqrt(dist_sq)
	if dist < pad:
		return 0.0
	return _smoothstep01((dist - pad) / 18.0)


static func _height_from_samples(
	x: float,
	z: float,
	world_seed: int,
	sample: GameTypes.BiomeSample,
	inf: DesertNetwork.PathInfluence,
	macro_flat: float = 1.0
) -> float:
	var flat := minf(inf.poi_flatten, macro_flat)
	if flat == 0.0:
		return 0.6
	var raw_h := DesertBiomes.compute_geomorphology_height(x, z, world_seed, sample)
	# Wadi carving opens navigable canyons through ridges, dunes & kaluts
	if inf.wadi_carve > 0.001:
		var wadi_floor := 0.55 + (fbm_2d(x * 0.006, z * 0.006, world_seed + 911, 2) - 0.5) * 0.6
		raw_h = lerpf(raw_h, wadi_floor, inf.wadi_carve * 0.85)
	var base_elevation := 0.6
	return base_elevation + (raw_h - base_elevation) * flat * (0.35 + 0.65 * inf.trail_tame)


static func get_terrain_height(x: float, z: float, region_id: String) -> float:
	var params := _resolve_world_params(region_id)
	var world_seed := params.x
	var bias := params.y
	var inf := DesertNetwork.get_path_influence(x, z, world_seed, bias)
	var macro_flat := _macro_poi_flatten(x, z, region_id)
	if inf.poi_flatten == 0.0 or macro_flat == 0.0:
		return 0.6
	var sample := DesertBiomes.sample_biome(x, z, world_seed, bias)
	return _height_from_samples(x, z, world_seed, sample, inf, macro_flat)


static func get_terrain_slope_and_normal(
	x: float,
	z: float,
	region_id: String,
	step: float = 1.6
) -> SlopeInfo:
	var h := get_terrain_height(x, z, region_id)
	var hx := get_terrain_height(x + step, z, region_id)
	var hz := get_terrain_height(x, z + step, region_id)
	var dhdx := (hx - h) / step
	var dhdz := (hz - h) / step
	var inv_len := 1.0 / sqrt(dhdx * dhdx + 1.0 + dhdz * dhdz)
	var nx := -dhdx * inv_len
	var ny := inv_len
	var nz := -dhdz * inv_len
	var slope := sqrt(dhdx * dhdx + dhdz * dhdz)
	return SlopeInfo.new(h, nx, ny, nz, slope)


static func _surface_from_sample(
	x: float,
	z: float,
	height: float,
	slope: float,
	world_seed: int,
	sample: GameTypes.BiomeSample,
	inf: DesertNetwork.PathInfluence
) -> int:
	if slope < 0.44 and inf.trail_dist < 7.8:
		return GameTypes.SurfaceId.TRAIL

	if inf.in_hazard and sample.weights[GameTypes.BiomeId.SALT_PLAYA] > 0.25:
		return GameTypes.SurfaceId.SALT_WET

	if inf.wadi_dist < 13.0 and slope < 0.35:
		var wg := value_noise_2d(x * 0.02, z * 0.02, world_seed + 373)
		return GameTypes.SurfaceId.GRAVEL if wg > 0.42 else GameTypes.SurfaceId.FIRM_SAND

	var dom := sample.dominant_biome
	if dom == GameTypes.BiomeId.SALT_PLAYA or sample.weights[GameTypes.BiomeId.SALT_PLAYA] > 0.48:
		if height < 1.8:
			if sample.salt_wetness > 0.68:
				return GameTypes.SurfaceId.SALT_WET
			return GameTypes.SurfaceId.SALT_DRY
		return GameTypes.SurfaceId.FIRM_SAND

	if dom == GameTypes.BiomeId.MOUNTAIN_RIDGE or dom == GameTypes.BiomeId.KALUT_BADLANDS:
		if slope > 0.32 or height > 5.0:
			return GameTypes.SurfaceId.CLAY_ROCK
		var kg := value_noise_2d(x * 0.018, z * 0.018, world_seed + 333)
		return GameTypes.SurfaceId.GRAVEL if kg > 0.44 else GameTypes.SurfaceId.FIRM_SAND

	if dom == GameTypes.BiomeId.ERG_DUNES:
		if height > 4.2 or slope > 0.23:
			return GameTypes.SurfaceId.SOFT_SAND
		return GameTypes.SurfaceId.FIRM_SAND

	if slope > 0.42:
		return GameTypes.SurfaceId.CLAY_ROCK
	if height > 5.2 and sample.weights[GameTypes.BiomeId.ERG_DUNES] > 0.25:
		return GameTypes.SurfaceId.SOFT_SAND
	var gravel_mask := fbm_2d(x * 0.005, z * 0.005, world_seed + 809, 2)
	if gravel_mask < 0.56 and height < 3.4:
		return GameTypes.SurfaceId.GRAVEL
	return GameTypes.SurfaceId.FIRM_SAND


static func get_surface_type(
	x: float,
	z: float,
	height: float,
	slope: float,
	region_id: String
) -> int:
	var params := _resolve_world_params(region_id)
	var inf := DesertNetwork.get_path_influence(x, z, params.x, params.y)
	var sample := DesertBiomes.sample_biome(x, z, params.x, params.y)
	return _surface_from_sample(x, z, height, slope, params.x, sample, inf)


static func _color_from_biome_id(
	x: float,
	z: float,
	height: float,
	slope: float,
	surface: int,
	dominant_biome: int
) -> Color:
	_ensure_surf_init()
	var base := _surf_colors[surface]

	# Blend subtle biome tint so transitions feel natural even on shared surfaces
	var biome_tint := Color.WHITE
	if dominant_biome == GameTypes.BiomeId.KALUT_BADLANDS:
		biome_tint = Color(1.03, 0.94, 0.88, 1.0)
	elif dominant_biome == GameTypes.BiomeId.ERG_DUNES:
		biome_tint = Color(1.04, 1.01, 0.95, 1.0)
	elif dominant_biome == GameTypes.BiomeId.SALT_PLAYA:
		biome_tint = Color(1.02, 1.02, 1.03, 1.0)

	var ripple := sin((x * 0.28 + z * 0.14) + value_noise_2d(x * 0.05, z * 0.05, 991) * 3.0) * 0.025
	var micro := (value_noise_2d(x * 0.12, z * 0.12, 421) - 0.5) * 0.08 + ripple
	var slope_shade := 1.0 - minf(0.24, slope * 0.28)
	var height_lift := 0.0
	if surface == GameTypes.SurfaceId.CLAY_ROCK:
		height_lift = 0.045 if (int(floorf(height / 2.2)) % 2 == 0) else -0.045
	else:
		height_lift = minf(0.06, maxf(-0.04, (height - 2.0) * 0.005))

	var mult := clampf(slope_shade + micro + height_lift, 0.55, 1.18)
	return Color(
		clampf(base.r * biome_tint.r * mult, 0.0, 1.0),
		clampf(base.g * biome_tint.g * mult, 0.0, 1.0),
		clampf(base.b * biome_tint.b * mult, 0.0, 1.0),
		1.0
	)


static func _color_from_sample(
	x: float,
	z: float,
	height: float,
	slope: float,
	surface: int,
	sample: GameTypes.BiomeSample
) -> Color:
	return _color_from_biome_id(x, z, height, slope, surface, sample.dominant_biome)


static func get_terrain_color_rgb(
	x: float,
	z: float,
	height: float,
	slope: float,
	surface: int,
	region_id: String
) -> Color:
	var params := _resolve_world_params(region_id)
	var sample := DesertBiomes.sample_biome(x, z, params.x, params.y)
	return _color_from_sample(x, z, height, slope, surface, sample)


static func sample_chunk_grid(
	cx_world: float,
	cz_world: float,
	size: float,
	segs: int,
	region_id: String,
	verts: PackedVector3Array,
	normals: PackedVector3Array,
	colors: PackedColorArray,
	uv2s: PackedVector2Array
) -> void:
	var n := segs + 1
	var step := size / float(segs)
	var half := size * 0.5
	var params := _resolve_world_params(region_id)
	var world_seed := params.x
	var bias := params.y
	var sectors := DesertNetwork.get_sectors_around(cx_world, cz_world, world_seed, bias, half + step)
	var b_pad := half + step + 45.0
	var b_min_x := cx_world - b_pad
	var b_max_x := cx_world + b_pad
	var b_min_z := cz_world - b_pad
	var b_max_z := cz_world + b_pad
	var chunk_sec := DesertNetwork.SectorData.new()
	for sec in sectors:
		for seg in sec.segments:
			if float(seg["max_x"]) < b_min_x or float(seg["min_x"]) > b_max_x or float(seg["max_z"]) < b_min_z or float(seg["min_z"]) > b_max_z:
				continue
			chunk_sec.segments.append(seg)
		for p in sec.pois:
			if p.x >= b_min_x and p.x <= b_max_x and p.z >= b_min_z and p.z <= b_max_z:
				chunk_sec.pois.append(p)
	var chunk_sectors: Array[DesertNetwork.SectorData] = [chunk_sec]
	var macro_pois := _get_macro_pois_for_bounds(cx_world, cz_world, half + step + 34.0, region_id)

	var grid_n := n + 1
	var grid_total := grid_n * grid_n
	var heights := PackedFloat32Array()
	heights.resize(grid_total)
	var sample := GameTypes.BiomeSample.new()
	var inf := DesertNetwork.PathInfluence.new()

	var v_total := n * n
	var dom_biomes := PackedInt32Array()
	dom_biomes.resize(v_total)
	var salt_wets := PackedFloat32Array()
	salt_wets.resize(v_total)
	var strata_phases := PackedFloat32Array()
	strata_phases.resize(v_total)
	var surfs := PackedInt32Array()
	surfs.resize(v_total)

	for iz in range(grid_n):
		var lz := -half + float(iz) * step
		var wz := cz_world + lz
		for ix in range(grid_n):
			var lx := -half + float(ix) * step
			var wx := cx_world + lx
			DesertBiomes.sample_biome_into(wx, wz, world_seed, bias, sample)
			DesertNetwork.get_path_influence_from_sectors(wx, wz, chunk_sectors, inf)
			var macro_flat := _macro_poi_flatten_from_list(wx, wz, macro_pois)
			var h := _height_from_samples(wx, wz, world_seed, sample, inf, macro_flat)
			heights[iz * grid_n + ix] = h
			if iz < n and ix < n:
				var v_idx := iz * n + ix
				dom_biomes[v_idx] = sample.dominant_biome
				salt_wets[v_idx] = sample.salt_wetness
				strata_phases[v_idx] = sample.strata_phase
				surfs[v_idx] = _surface_from_sample(wx, wz, h, 0.0, world_seed, sample, inf)

	for iz in range(n):
		var lz := -half + float(iz) * step
		var wz := cz_world + lz
		for ix in range(n):
			var lx := -half + float(ix) * step
			var wx := cx_world + lx
			var g_idx := iz * grid_n + ix
			var h := heights[g_idx]
			var hx := heights[g_idx + 1]
			var hz := heights[g_idx + grid_n]
			var dhdx := (hx - h) / step
			var dhdz := (hz - h) / step
			var inv_len := 1.0 / sqrt(dhdx * dhdx + 1.0 + dhdz * dhdz)
			var nx := -dhdx * inv_len
			var ny := inv_len
			var nz := -dhdz * inv_len
			var slope := sqrt(dhdx * dhdx + dhdz * dhdz)

			var idx := iz * n + ix
			var surf := surfs[idx]
			if slope >= 0.44 and surf == GameTypes.SurfaceId.TRAIL:
				surf = GameTypes.SurfaceId.FIRM_SAND
			elif slope >= 0.35 and surf == GameTypes.SurfaceId.GRAVEL:
				surf = GameTypes.SurfaceId.FIRM_SAND
			elif slope >= 0.42 and (surf == GameTypes.SurfaceId.FIRM_SAND or surf == GameTypes.SurfaceId.SOFT_SAND):
				surf = GameTypes.SurfaceId.CLAY_ROCK

			var c := _color_from_biome_id(wx, wz, h, slope, surf, dom_biomes[idx])
			c.a = clampf(salt_wets[idx], 0.0, 1.0)

			verts[idx] = Vector3(lx, h, lz)
			normals[idx] = Vector3(nx, ny, nz)
			colors[idx] = c
			uv2s[idx] = Vector2(float(surf), strata_phases[idx])


static func sample_terrain_vertex(
	x: float,
	z: float,
	region_id: String,
	step: float = 2.0
) -> TerrainVertexSample:
	var params := _resolve_world_params(region_id)
	var world_seed := params.x
	var bias := params.y

	var sample := DesertBiomes.sample_biome(x, z, world_seed, bias)
	var inf := DesertNetwork.get_path_influence(x, z, world_seed, bias)
	var macro_flat := _macro_poi_flatten(x, z, region_id)
	var h := _height_from_samples(x, z, world_seed, sample, inf, macro_flat)
	var hx := get_terrain_height(x + step, z, region_id)
	var hz := get_terrain_height(x, z + step, region_id)
	var dhdx := (hx - h) / step
	var dhdz := (hz - h) / step
	var inv_len := 1.0 / sqrt(dhdx * dhdx + 1.0 + dhdz * dhdz)
	var nx := -dhdx * inv_len
	var ny := inv_len
	var nz := -dhdz * inv_len
	var slope := sqrt(dhdx * dhdx + dhdz * dhdz)

	var surf := _surface_from_sample(x, z, h, slope, world_seed, sample, inf)
	var col := _color_from_sample(x, z, h, slope, surf, sample)

	var v := TerrainVertexSample.new()
	v.height = h
	v.nx = nx
	v.ny = ny
	v.nz = nz
	v.slope = slope
	v.surface = surf
	v.color = col
	v.salt_wetness = sample.salt_wetness
	v.strata_phase = sample.strata_phase
	v.wind_angle = atan2(sample.wind_dir.y, sample.wind_dir.x)
	v.biome_sample = sample
	return v


static func get_cell_props(cx: int, cz: int, region_id: String) -> Array[ObstacleInstance]:
	var out: Array[ObstacleInstance] = []
	var params := _resolve_world_params(region_id)
	var world_seed := params.x
	var bias := params.y

	var h0 := _hash_2d(cx, cz, world_seed + 7717)
	var h1 := _hash_2d(cx, cz, world_seed + 1103)
	var h2 := _hash_2d(cx, cz, world_seed + 2591)
	var h3 := _hash_2d(cx, cz, world_seed + 4447)
	var h4 := _hash_2d(cx, cz, world_seed + 6199)

	var x := (float(cx) + 0.15 + h1 * 0.7) * OBSTACLE_CELL_SIZE
	var z := (float(cz) + 0.15 + h2 * 0.7) * OBSTACLE_CELL_SIZE

	if x * x + z * z < 34.0 * 34.0:
		return out

	var inf := DesertNetwork.get_path_influence(x, z, world_seed, bias)
	if inf.poi_flatten < 0.35 or _macro_poi_flatten(x, z, region_id) < 0.35:
		return out

	# Route posts placed periodically along the desert trail edge
	if inf.trail_dist >= 7.8 and inf.trail_dist <= 11.8 and ((cx + cz) & 3) == 0 and h0 < 0.55:
		var post := ObstacleInstance.new()
		post.kind = "route_post"
		post.x = x
		post.y = get_terrain_height(x, z, region_id)
		post.z = z
		post.radius = 0.55
		post.scale_val = 1.0 + h3 * 0.15
		post.rot_y = h4 * TAU
		post.tint = 0.92 + h3 * 0.16
		out.append(post)
		return out

	if inf.trail_dist < 11.5:
		return out

	var sample := DesertBiomes.sample_biome(x, z, world_seed, bias)
	var dom := sample.dominant_biome

	var rock_thresh := 0.07
	var pillar_thresh := 0.0
	var salt_thresh := 0.0
	var saxaul_thresh := 0.04
	var bush_thresh := 0.09

	match dom:
		GameTypes.BiomeId.KALUT_BADLANDS:
			rock_thresh = 0.10
			pillar_thresh = 0.08
			bush_thresh = 0.04
			saxaul_thresh = 0.02
		GameTypes.BiomeId.MOUNTAIN_RIDGE:
			rock_thresh = 0.16
			pillar_thresh = 0.07
			bush_thresh = 0.03
			saxaul_thresh = 0.01
		GameTypes.BiomeId.SALT_PLAYA:
			rock_thresh = 0.03
			salt_thresh = 0.10
			bush_thresh = 0.05
			saxaul_thresh = 0.01
		GameTypes.BiomeId.ERG_DUNES:
			rock_thresh = 0.03
			bush_thresh = 0.06
			saxaul_thresh = 0.05
		_:
			rock_thresh = 0.10
			bush_thresh = 0.12
			saxaul_thresh = 0.04

	var total := rock_thresh + pillar_thresh + salt_thresh + saxaul_thresh + bush_thresh
	if h0 > total:
		return out

	var kind := "bush"
	var acc := rock_thresh
	if h0 < acc:
		kind = "rock"
	else:
		acc += pillar_thresh
		if h0 < acc:
			kind = "kalut_pillar"
		else:
			acc += salt_thresh
			if h0 < acc:
				kind = "salt_outcrop"
			else:
				acc += saxaul_thresh
				if h0 < acc:
					kind = "saxaul"

	var scale_val := 1.0
	var radius := 1.0
	match kind:
		"rock":
			scale_val = 0.85 + h3 * 1.35
			radius = 1.15 * scale_val
		"kalut_pillar":
			scale_val = 0.9 + h3 * 1.1
			radius = 1.55 * scale_val
		"salt_outcrop":
			scale_val = 0.8 + h3 * 1.0
			radius = 1.1 * scale_val
		"saxaul":
			scale_val = 0.85 + h3 * 0.75
			radius = 0.95 * scale_val
		_:
			scale_val = 0.8 + h3 * 0.9
			radius = 0.95 * scale_val

	var obs := ObstacleInstance.new()
	obs.kind = kind
	obs.x = x
	obs.y = get_terrain_height(x, z, region_id)
	obs.z = z
	obs.radius = radius
	obs.scale_val = scale_val
	obs.rot_y = h4 * TAU
	obs.tint = 0.86 + h3 * 0.24
	out.append(obs)
	return out


static func get_cell_obstacle(cx: int, cz: int, region_id: String) -> ObstacleInstance:
	var props := get_cell_props(cx, cz, region_id)
	if props.is_empty():
		return null
	return props[0]


static func get_nearby_obstacles(
	x: float,
	z: float,
	region_id: String,
	cell_radius: int = 1
) -> Array[ObstacleInstance]:
	var cx0 := int(floorf(x / OBSTACLE_CELL_SIZE))
	var cz0 := int(floorf(z / OBSTACLE_CELL_SIZE))
	var out: Array[ObstacleInstance] = []
	for dz in range(-cell_radius, cell_radius + 1):
		for dx in range(-cell_radius, cell_radius + 1):
			var props := get_cell_props(cx0 + dx, cz0 + dz, region_id)
			for obs in props:
				out.append(obs)
	return out


static func get_nearby_solid_colliders(
	x: float,
	z: float,
	region_id: String,
	query_radius: float = 45.0
) -> Array[SolidCollider]:
	var out: Array[SolidCollider] = []
	var cell_rad := maxi(1, int(ceilf(query_radius / OBSTACLE_CELL_SIZE)))
	var obstacles := get_nearby_obstacles(x, z, region_id, cell_rad)
	for obs in obstacles:
		if obs.kind == "bush" or obs.kind == "saxaul":
			continue
		out.append(SolidCollider.new(obs.kind, obs.x, obs.z, obs.radius, obs.y))

	var pois := get_pois_in_radius(x, z, query_radius, region_id)
	for p in pois:
		if p.type == "hazard" or p.type == "destination":
			continue
		if p.type == "camp":
			var cx := p.x + 8.0
			var cz := p.z - 6.0
			out.append(SolidCollider.new("camp", cx, cz, 2.6, get_terrain_height(cx, cz, region_id)))
		elif p.type == "landmark":
			out.append(SolidCollider.new("ruin", p.x, p.z, 2.1, get_terrain_height(p.x, p.z, region_id)))
		elif p.type == "oasis":
			var ox := p.x + 4.5
			var oz := p.z + 3.5
			out.append(SolidCollider.new("oasis", ox, oz, 1.7, get_terrain_height(ox, oz, region_id)))
		elif p.type == "fuel":
			var fx := p.x + 3.5
			out.append(SolidCollider.new("fuel", fx, p.z, 1.3, get_terrain_height(fx, p.z, region_id)))
		elif p.type == "viewpoint":
			var vx := p.x - 4.0
			var vz := p.z - 4.0
			out.append(SolidCollider.new("viewpoint", vx, vz, 1.5, get_terrain_height(vx, vz, region_id)))

	return out
