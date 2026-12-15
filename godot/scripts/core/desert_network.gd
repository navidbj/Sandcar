class_name DesertNetwork
extends RefCounted

const SECTOR_SIZE := 1600.0
const MAX_CACHED_SECTORS := 96

static var _mutex := Mutex.new()
static var _sector_cache: Dictionary = {}
static var _sector_lru: Array[String] = []


class SectorData extends RefCounted:
	var sx: int = 0
	var sz: int = 0
	var world_seed: int = 0
	var hub: Vector2 = Vector2.ZERO
	var pois: Array[GameTypes.PoiDef] = []
	var segments: Array[Dictionary] = [] # {pts: PackedVector2Array, kind: String, width: float, min_x, max_x, min_z, max_z}


class PathInfluence extends RefCounted:
	var trail_dist: float = 9999.0
	var wadi_dist: float = 9999.0
	var trail_tame: float = 1.0
	var wadi_carve: float = 0.0
	var poi_flatten: float = 1.0
	var in_hazard: bool = false


static func _sector_hash(sx: int, sz: int, world_seed: int, salt: int) -> float:
	return DesertBiomes.hash_2d(sx, sz, world_seed + salt)


static func _sector_hub_pos(sx: int, sz: int, world_seed: int) -> Vector2:
	if sx == 0 and sz == 0:
		return Vector2.ZERO
	var h1 := _sector_hash(sx, sz, world_seed, 1009)
	var h2 := _sector_hash(sx, sz, world_seed, 2027)
	return Vector2(
		(float(sx) + 0.22 + h1 * 0.56) * SECTOR_SIZE,
		(float(sz) + 0.22 + h2 * 0.56) * SECTOR_SIZE
	)


static func _make_bezier_segment(a: Vector2, b: Vector2, sx: int, sz: int, world_seed: int, salt: int, kind: String, width: float) -> Dictionary:
	var mid := (a + b) * 0.5
	var dir := b - a
	var perp := Vector2(-dir.y, dir.x).normalized()
	var bend := (_sector_hash(sx, sz, world_seed, salt) - 0.5) * dir.length() * 0.42
	var ctrl := mid + perp * bend

	var pts := PackedVector2Array()
	var steps := 7
	pts.resize(steps)
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for i in range(steps):
		var t := float(i) / float(steps - 1)
		var omt := 1.0 - t
		var p := a * (omt * omt) + ctrl * (2.0 * omt * t) + b * (t * t)
		pts[i] = p
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_z = minf(min_z, p.y)
		max_z = maxf(max_z, p.y)

	var pad := width + 32.0
	return {
		"pts": pts,
		"kind": kind,
		"width": width,
		"min_x": min_x - pad,
		"max_x": max_x + pad,
		"min_z": min_z - pad,
		"max_z": max_z + pad,
	}


static func _camp_name_for_biome(biome_id: int, h: float) -> String:
	match biome_id:
		GameTypes.BiomeId.ERG_DUNES:
			return "کمپ رمل‌نوردان" if h < 0.5 else "کاروانسرای ریگ"
		GameTypes.BiomeId.KALUT_BADLANDS:
			return "کمپ دالان کلوت" if h < 0.5 else "پناهگاه شهداد"
		GameTypes.BiomeId.SALT_PLAYA:
			return "کاروانسرای نمک‌زار" if h < 0.5 else "کمپ ساحل کویر"
		GameTypes.BiomeId.MOUNTAIN_RIDGE:
			return "پناهگاه گردنه" if h < 0.5 else "کمپ کوهستان"
		_:
			return "کمپ حمادا" if h < 0.5 else "رباط کاروانی"


static func _build_sector(sx: int, sz: int, world_seed: int, start_biome_bias: int) -> SectorData:
	var sec := SectorData.new()
	sec.sx = sx
	sec.sz = sz
	sec.world_seed = world_seed
	var hub := _sector_hub_pos(sx, sz, world_seed)
	sec.hub = hub

	var hub_biome := DesertBiomes.sample_biome(hub.x, hub.y, world_seed, start_biome_bias)
	var h_name := _sector_hash(sx, sz, world_seed, 3041)
	var camp_name := "کمپ آغازین اکسپدیشن" if (sx == 0 and sz == 0) else _camp_name_for_biome(hub_biome.dominant_biome, h_name)
	sec.pois.append(GameTypes.PoiDef.new(
		"sec_%d_%d_camp" % [sx, sz],
		"camp",
		camp_name,
		hub.x,
		hub.y,
		24.0,
		0.0,
		340.0
	))

	# Outgoing bezier trails & wadis to east (sx+1, sz) and south (sx, sz+1)
	var hub_e := _sector_hub_pos(sx + 1, sz, world_seed)
	var hub_s := _sector_hub_pos(sx, sz + 1, world_seed)
	var seg_e := _make_bezier_segment(hub, hub_e, sx, sz, world_seed, 4111, "trail", 7.5)
	var seg_s := _make_bezier_segment(hub, hub_s, sx, sz, world_seed, 4219, "trail", 7.5)
	sec.segments.append(seg_e)
	sec.segments.append(seg_s)

	# Secondary wadi branch carving passes through dunes/kaluts/mountains
	if _sector_hash(sx, sz, world_seed, 4337) < 0.65:
		var hub_se := _sector_hub_pos(sx + 1, sz + 1, world_seed)
		sec.segments.append(_make_bezier_segment(hub, hub_se, sx, sz, world_seed, 4451, "wadi", 14.0))

	# Place fuel cache near midpoint of east or south trail
	var fuel_seg := seg_e if _sector_hash(sx, sz, world_seed, 5003) < 0.5 else seg_s
	var fuel_pts: PackedVector2Array = fuel_seg["pts"]
	var fuel_p := fuel_pts[3]
	sec.pois.append(GameTypes.PoiDef.new(
		"sec_%d_%d_fuel" % [sx, sz],
		"fuel",
		"انبار سوخت صحرایی",
		fuel_p.x,
		fuel_p.y,
		15.0,
		24.0,
		0.0
	))

	# Place viewpoint in sector
	var vh1 := _sector_hash(sx, sz, world_seed, 6101)
	var vh2 := _sector_hash(sx, sz, world_seed, 6203)
	var vp_x := (float(sx) + 0.15 + vh1 * 0.7) * SECTOR_SIZE
	var vp_z := (float(sz) + 0.15 + vh2 * 0.7) * SECTOR_SIZE
	if Vector2(vp_x, vp_z).distance_to(hub) < 220.0:
		vp_x += 280.0
	sec.pois.append(GameTypes.PoiDef.new(
		"sec_%d_%d_view" % [sx, sz],
		"viewpoint",
		"قله دیدبانی افق",
		vp_x,
		vp_z,
		18.0,
		0.0,
		950.0
	))

	# Place oasis or landmark
	var oh1 := _sector_hash(sx, sz, world_seed, 7109)
	var oh2 := _sector_hash(sx, sz, world_seed, 7211)
	var ox := (float(sx) + 0.18 + oh1 * 0.64) * SECTOR_SIZE
	var oz := (float(sz) + 0.18 + oh2 * 0.64) * SECTOR_SIZE
	if Vector2(ox, oz).distance_to(hub) < 200.0:
		oz -= 260.0
	if _sector_hash(sx, sz, world_seed, 7307) < 0.55:
		sec.pois.append(GameTypes.PoiDef.new(
			"sec_%d_%d_oasis" % [sx, sz],
			"oasis",
			"چاه آب و واحه کویری",
			ox,
			oz,
			20.0,
			0.0,
			0.0
		))
	else:
		sec.pois.append(GameTypes.PoiDef.new(
			"sec_%d_%d_landmark" % [sx, sz],
			"landmark",
			"ویرانه کاروانسرای قدیم",
			ox,
			oz,
			19.0,
			0.0,
			0.0
		))

	# Place hazard (salt bog or extreme heat depression) away from origin
	if not (sx == 0 and sz == 0) or _sector_hash(sx, sz, world_seed, 8111) < 0.5:
		var hh1 := _sector_hash(sx, sz, world_seed, 8209)
		var hh2 := _sector_hash(sx, sz, world_seed, 8317)
		var hx := (float(sx) + 0.2 + hh1 * 0.6) * SECTOR_SIZE
		var hz := (float(sz) + 0.2 + hh2 * 0.6) * SECTOR_SIZE
		if Vector2(hx, hz).distance_to(hub) > 260.0:
			var h_biome := DesertBiomes.sample_biome(hx, hz, world_seed, start_biome_bias)
			var h_name_fa := "باتلاق شوره خیس" if h_biome.dominant_biome == GameTypes.BiomeId.SALT_PLAYA else "گودال حرارتی کویر"
			sec.pois.append(GameTypes.PoiDef.new(
				"sec_%d_%d_hazard" % [sx, sz],
				"hazard",
				h_name_fa,
				hx,
				hz,
				135.0,
				0.0,
				0.0
			))

	return sec


static func get_sector_data(sx: int, sz: int, world_seed: int, start_biome_bias: int = -1) -> SectorData:
	var key := "%d_%d_%d_%d" % [sx, sz, world_seed, start_biome_bias]
	_mutex.lock()
	if _sector_cache.has(key):
		var cached: SectorData = _sector_cache[key]
		_mutex.unlock()
		return cached
	_mutex.unlock()

	var built := _build_sector(sx, sz, world_seed, start_biome_bias)

	_mutex.lock()
	if not _sector_cache.has(key):
		_sector_cache[key] = built
		_sector_lru.append(key)
		while _sector_lru.size() > MAX_CACHED_SECTORS:
			var old_key: String = _sector_lru.pop_front()
			_sector_cache.erase(old_key)
	else:
		built = _sector_cache[key]
	_mutex.unlock()
	return built


static func query_nearby_pois(
	x: float,
	z: float,
	radius: float,
	world_seed: int,
	start_biome_bias: int = -1
) -> Array[GameTypes.PoiDef]:
	var out: Array[GameTypes.PoiDef] = []
	var min_sx := int(floorf((x - radius) / SECTOR_SIZE))
	var max_sx := int(floorf((x + radius) / SECTOR_SIZE))
	var min_sz := int(floorf((z - radius) / SECTOR_SIZE))
	var max_sz := int(floorf((z + radius) / SECTOR_SIZE))
	var r_sq := radius * radius

	for sz in range(min_sz, max_sz + 1):
		for sx in range(min_sx, max_sx + 1):
			var sec := get_sector_data(sx, sz, world_seed, start_biome_bias)
			for p in sec.pois:
				var dx := p.x - x
				var dz := p.z - z
				if dx * dx + dz * dz <= r_sq:
					out.append(p)
	return out


static func _dist_to_polyline_sq(x: float, z: float, pts: PackedVector2Array) -> float:
	var min_sq := INF
	var count := pts.size() - 1
	for i in range(count):
		var a := pts[i]
		var b := pts[i + 1]
		var dx := b.x - a.x
		var dz := b.y - a.y
		var lsq := dx * dx + dz * dz
		var t := 0.0
		if lsq > 1e-4:
			t = clampf(((x - a.x) * dx + (z - a.y) * dz) / lsq, 0.0, 1.0)
		var px := a.x + dx * t
		var pz := a.y + dz * t
		var dsq := (x - px) * (x - px) + (z - pz) * (z - pz)
		if dsq < min_sq:
			min_sq = dsq
	return min_sq


static func get_sectors_around(
	x: float,
	z: float,
	world_seed: int,
	start_biome_bias: int = -1,
	half_extent: float = 0.0
) -> Array[SectorData]:
	var min_sx := int(floorf((x - half_extent) / SECTOR_SIZE)) - 1
	var max_sx := int(floorf((x + half_extent) / SECTOR_SIZE)) + 1
	var min_sz := int(floorf((z - half_extent) / SECTOR_SIZE)) - 1
	var max_sz := int(floorf((z + half_extent) / SECTOR_SIZE)) + 1
	var out: Array[SectorData] = []
	for sz in range(min_sz, max_sz + 1):
		for sx in range(min_sx, max_sx + 1):
			out.append(get_sector_data(sx, sz, world_seed, start_biome_bias))
	return out


static func get_path_influence_from_sectors(
	x: float,
	z: float,
	sectors: Array[SectorData],
	out_inf: PathInfluence = null
) -> PathInfluence:
	var inf := out_inf if out_inf != null else PathInfluence.new()
	inf.trail_dist = 9999.0
	inf.wadi_dist = 9999.0
	inf.trail_tame = 1.0
	inf.wadi_carve = 0.0
	inf.poi_flatten = 1.0
	inf.in_hazard = false

	var min_trail_sq := INF
	var min_wadi_sq := INF
	var flat := 1.0

	for sec in sectors:
		for seg in sec.segments:
			if x < float(seg["min_x"]) or x > float(seg["max_x"]) or z < float(seg["min_z"]) or z > float(seg["max_z"]):
				continue
			var dsq := _dist_to_polyline_sq(x, z, seg["pts"])
			if seg["kind"] == "trail":
				if dsq < min_trail_sq:
					min_trail_sq = dsq
			else:
				if dsq < min_wadi_sq:
					min_wadi_sq = dsq

		for p in sec.pois:
			var pdx := x - p.x
			var pdz := z - p.z
			var pdsq := pdx * pdx + pdz * pdz
			if p.type == "hazard":
				if pdsq < p.radius * p.radius:
					inf.in_hazard = true
			else:
				var pad := 15.0 if (p.type == "camp" or p.type == "destination") else 11.0
				var mr := pad + 18.0
				if pdsq < mr * mr:
					var dist := sqrt(pdsq)
					if dist < pad:
						flat = 0.0
					else:
						var t := (dist - pad) / 18.0
						var f := t * t * (3.0 - 2.0 * t)
						if f < flat:
							flat = f

	if min_trail_sq < INF:
		inf.trail_dist = sqrt(min_trail_sq)
	if min_wadi_sq < INF:
		inf.wadi_dist = sqrt(min_wadi_sq)

	var combined_dist := minf(inf.trail_dist, inf.wadi_dist)
	if combined_dist < 22.0:
		var tt := maxf(0.0, (combined_dist - 6.0) / 16.0)
		inf.trail_tame = 0.25 + 0.75 * (tt * tt * (3.0 - 2.0 * tt))

	if inf.wadi_dist < 38.0:
		var wt := 1.0 - clampf((inf.wadi_dist - 10.0) / 28.0, 0.0, 1.0)
		inf.wadi_carve = wt * wt * (3.0 - 2.0 * wt)
	elif inf.trail_dist < 26.0:
		var wt2 := 1.0 - clampf((inf.trail_dist - 8.0) / 18.0, 0.0, 1.0)
		inf.wadi_carve = wt2 * wt2 * (3.0 - 2.0 * wt2) * 0.65

	inf.poi_flatten = flat
	return inf


static func get_path_influence(
	x: float,
	z: float,
	world_seed: int,
	start_biome_bias: int = -1
) -> PathInfluence:
	var inf := PathInfluence.new()
	var sx0 := int(floorf(x / SECTOR_SIZE))
	var sz0 := int(floorf(z / SECTOR_SIZE))

	var min_trail_sq := INF
	var min_wadi_sq := INF
	var flat := 1.0

	# Check current and left/top neighbor sectors (whose segments can enter this sector)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var sec := get_sector_data(sx0 + dx, sz0 + dz, world_seed, start_biome_bias)
			for seg in sec.segments:
				if x < float(seg["min_x"]) or x > float(seg["max_x"]) or z < float(seg["min_z"]) or z > float(seg["max_z"]):
					continue
				var dsq := _dist_to_polyline_sq(x, z, seg["pts"])
				if seg["kind"] == "trail":
					if dsq < min_trail_sq:
						min_trail_sq = dsq
				else:
					if dsq < min_wadi_sq:
						min_wadi_sq = dsq

			for p in sec.pois:
				var pdx := x - p.x
				var pdz := z - p.z
				var pdsq := pdx * pdx + pdz * pdz
				if p.type == "hazard":
					if pdsq < p.radius * p.radius:
						inf.in_hazard = true
				else:
					var pad := 15.0 if (p.type == "camp" or p.type == "destination") else 11.0
					var mr := pad + 18.0
					if pdsq < mr * mr:
						var dist := sqrt(pdsq)
						if dist < pad:
							flat = 0.0
						else:
							var t := (dist - pad) / 18.0
							var f := t * t * (3.0 - 2.0 * t)
							if f < flat:
								flat = f

	if min_trail_sq < INF:
		inf.trail_dist = sqrt(min_trail_sq)
	if min_wadi_sq < INF:
		inf.wadi_dist = sqrt(min_wadi_sq)

	var combined_dist := minf(inf.trail_dist, inf.wadi_dist)
	if combined_dist < 22.0:
		var tt := maxf(0.0, (combined_dist - 6.0) / 16.0)
		inf.trail_tame = 0.25 + 0.75 * (tt * tt * (3.0 - 2.0 * tt))

	if inf.wadi_dist < 38.0:
		var wt := 1.0 - clampf((inf.wadi_dist - 10.0) / 28.0, 0.0, 1.0)
		inf.wadi_carve = wt * wt * (3.0 - 2.0 * wt)
	elif inf.trail_dist < 26.0:
		var wt2 := 1.0 - clampf((inf.trail_dist - 8.0) / 18.0, 0.0, 1.0)
		inf.wadi_carve = wt2 * wt2 * (3.0 - 2.0 * wt2) * 0.65

	inf.poi_flatten = flat
	return inf


static func generate_next_stage(
	stage_index: int,
	from_pos: Vector2,
	world_seed: int,
	start_biome_bias: int = -1
) -> GameTypes.ExpeditionStage:
	var st := GameTypes.ExpeditionStage.new()
	st.stage_index = maxi(1, stage_index)
	st.start_pos = from_pos

	var target_dist := minf(5400.0, 1800.0 + float(st.stage_index - 1) * 450.0)
	var angle := _sector_hash(st.stage_index, 97, world_seed, 9001) * TAU
	var approx := from_pos + Vector2(cos(angle), sin(angle)) * target_dist

	var sx := int(floorf(approx.x / SECTOR_SIZE))
	var sz := int(floorf(approx.y / SECTOR_SIZE))
	var sec := get_sector_data(sx, sz, world_seed, start_biome_bias)
	var camp := sec.pois[0]
	var target_v := Vector2(camp.x, camp.z)

	# Ensure stage target is never too close to start_pos
	if target_v.distance_to(from_pos) < 900.0:
		sec = get_sector_data(sx + 1, sz - 1, world_seed, start_biome_bias)
		camp = sec.pois[0]
		target_v = Vector2(camp.x, camp.z)

	var biome := DesertBiomes.sample_biome(target_v.x, target_v.y, world_seed, start_biome_bias)
	st.target_pos = target_v
	st.target_name_fa = "مرحله %d: %s" % [st.stage_index, camp.name_fa]
	st.target_biome = biome.dominant_biome
	st.stage_distance_km = roundf((from_pos.distance_to(target_v) / 1000.0) * 100.0) / 100.0
	st.difficulty_mult = 1.0 + float(st.stage_index - 1) * 0.14
	return st
