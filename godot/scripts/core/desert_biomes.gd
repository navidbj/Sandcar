class_name DesertBiomes
extends RefCounted

const BIOME_COUNT := 6


static func hash_2d(ix: int, iz: int, seed_val: int) -> float:
	var n: int = ((ix * 374761393) + (iz * 668265263) + (seed_val * 1442695041)) & 0xFFFFFFFF
	n = (n ^ (n >> 13)) & 0xFFFFFFFF
	n = (n * 1274126177) & 0xFFFFFFFF
	n = (n ^ (n >> 16)) & 0xFFFFFFFF
	return float(n) * 2.3283064370807974e-10


static func smoothstep01(t: float) -> float:
	var c := clampf(t, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


static func smoothstep_range(edge0: float, edge1: float, x: float) -> float:
	if absf(edge1 - edge0) < 1e-6:
		return 1.0 if x >= edge1 else 0.0
	return smoothstep01((x - edge0) / (edge1 - edge0))


static func value_noise_2d(x: float, z: float, seed_val: int) -> float:
	var ix := int(floorf(x))
	var iz := int(floorf(z))
	var tx := x - float(ix)
	var tz := z - float(iz)
	var fx := tx * tx * (3.0 - 2.0 * tx)
	var fz := tz * tz * (3.0 - 2.0 * tz)

	var v00 := hash_2d(ix, iz, seed_val)
	var v10 := hash_2d(ix + 1, iz, seed_val)
	var v01 := hash_2d(ix, iz + 1, seed_val)
	var v11 := hash_2d(ix + 1, iz + 1, seed_val)

	var vx0 := v00 + (v10 - v00) * fx
	var vx1 := v01 + (v11 - v01) * fx
	return vx0 + (vx1 - vx0) * fz


static func fbm_2d(x: float, z: float, seed_val: int, octaves: int = 3) -> float:
	var sum := 0.0
	var amp := 0.5
	var freq := 1.0
	var norm := 0.0
	for i in range(octaves):
		sum += value_noise_2d(x * freq, z * freq, seed_val + i * 97) * amp
		norm += amp
		freq *= 2.02
		amp *= 0.5
	return sum / norm


static func ridged_2d(x: float, z: float, seed_val: int, octaves: int = 3) -> float:
	var sum := 0.0
	var amp := 0.5
	var freq := 1.0
	var norm := 0.0
	for i in range(octaves):
		var n := value_noise_2d(x * freq, z * freq, seed_val + i * 131) * 2.0 - 1.0
		var r := 1.0 - absf(n)
		sum += r * r * amp
		norm += amp
		freq *= 2.05
		amp *= 0.5
	return sum / norm


## Asymmetrical barchan dune profile: gentle windward climb (70%), steep slipface (30%)
static func barchan_profile(u: float) -> float:
	var t := fposmod(u, 1.0)
	var raw := (t / 0.7) if t < 0.7 else ((1.0 - t) / 0.3)
	return raw * raw * (3.0 - 2.0 * raw)


## Softened sedimentary staircase for stratified kalut walls
static func smooth_staircase(val: float, step_size: float, sharpness: float = 0.55) -> float:
	if step_size <= 0.001:
		return val
	var q := val / step_size
	var base := floorf(q)
	var frac := q - base
	var smooth_frac := smoothstep01(frac)
	var stepped := (base + smooth_frac * smooth_frac) * step_size
	return lerpf(val, stepped, clampf(sharpness, 0.0, 1.0))


static func sample_biome(
	x: float,
	z: float,
	world_seed: int,
	start_biome_bias: int = -1
) -> GameTypes.BiomeSample:
	return sample_biome_into(x, z, world_seed, start_biome_bias, GameTypes.BiomeSample.new())


static func sample_biome_into(
	x: float,
	z: float,
	world_seed: int,
	start_biome_bias: int,
	s: GameTypes.BiomeSample
) -> GameTypes.BiomeSample:

	# Macro domain warp (wavelength ~2500m)
	var wx := (fbm_2d(x * 0.00024, z * 0.00024, world_seed + 17, 2) - 0.5) * 900.0
	var wz := (fbm_2d(x * 0.00024, z * 0.00024, world_seed + 53, 2) - 0.5) * 900.0
	var px := x + wx
	var pz := z + wz

	# Regional prevailing wind direction
	var wind_n := fbm_2d(px * 0.00016, pz * 0.00016, world_seed + 101, 2)
	var wind_angle := 0.52 + (wind_n - 0.5) * 1.1
	s.wind_dir = Vector2(cos(wind_angle), sin(wind_angle)).normalized()
	s.wind_strength = clampf(0.35 + 0.65 * value_noise_2d(px * 0.00028, pz * 0.00028, world_seed + 149), 0.2, 1.0)

	# Continuous macro climate & geology fields
	s.heat_field = fbm_2d(px * 0.00028, pz * 0.00028, world_seed + 211, 3)
	s.sand_supply = fbm_2d(px * 0.00031, pz * 0.00031, world_seed + 307, 3)
	s.salt_basin = fbm_2d(px * 0.00025, pz * 0.00025, world_seed + 409, 3)

	# Directional kalut erosion field aligned with wind
	var u_w := px * s.wind_dir.x + pz * s.wind_dir.y
	var v_w := -px * s.wind_dir.y + pz * s.wind_dir.x
	s.kalut_erosion = fbm_2d(u_w * 0.00024, v_w * 0.00042, world_seed + 503, 3)

	# Macro mountain ridges surrounding basins
	s.mountain_ridge = ridged_2d(px * 0.00019, pz * 0.00019, world_seed + 613, 3)

	# Optional smooth starting-region biome bias near origin (0, 0)
	if start_biome_bias >= 0:
		var r_origin := sqrt(x * x + z * z)
		var bias_w := 1.0 - smoothstep_range(550.0, 1450.0, r_origin)
		if bias_w > 0.001:
			match start_biome_bias:
				GameTypes.BiomeId.ERG_DUNES:
					s.sand_supply = lerpf(s.sand_supply, 0.86, bias_w)
					s.salt_basin = lerpf(s.salt_basin, 0.22, bias_w)
					s.mountain_ridge = lerpf(s.mountain_ridge, 0.25, bias_w)
				GameTypes.BiomeId.KALUT_BADLANDS:
					s.kalut_erosion = lerpf(s.kalut_erosion, 0.84, bias_w)
					s.sand_supply = lerpf(s.sand_supply, 0.34, bias_w)
					s.salt_basin = lerpf(s.salt_basin, 0.22, bias_w)
					s.mountain_ridge = lerpf(s.mountain_ridge, 0.30, bias_w)
				GameTypes.BiomeId.SALT_PLAYA:
					s.salt_basin = lerpf(s.salt_basin, 0.84, bias_w)
					s.sand_supply = lerpf(s.sand_supply, 0.26, bias_w)
					s.mountain_ridge = lerpf(s.mountain_ridge, 0.18, bias_w)
				GameTypes.BiomeId.HAMADA_GRAVEL:
					s.sand_supply = lerpf(s.sand_supply, 0.38, bias_w)
					s.salt_basin = lerpf(s.salt_basin, 0.28, bias_w)
					s.kalut_erosion = lerpf(s.kalut_erosion, 0.30, bias_w)
					s.mountain_ridge = lerpf(s.mountain_ridge, 0.32, bias_w)
					s.heat_field = lerpf(s.heat_field, 0.78, bias_w)

	# Compute smooth biome blend weights
	var w_salt := smoothstep_range(0.56, 0.74, s.salt_basin) * (1.0 - smoothstep_range(0.55, 0.72, s.mountain_ridge))
	var w_mtn := smoothstep_range(0.62, 0.82, s.mountain_ridge) * (1.0 - w_salt * 0.85)
	var non_basin := (1.0 - w_salt * 0.9) * (1.0 - w_mtn * 0.75)
	var w_kalut := smoothstep_range(0.52, 0.70, s.kalut_erosion) * non_basin * (1.0 - smoothstep_range(0.65, 0.82, s.sand_supply) * 0.55)
	var w_erg := smoothstep_range(0.50, 0.72, s.sand_supply) * non_basin * (1.0 - w_kalut * 0.45)
	var w_hamada := maxf(0.08, 1.0 - clampf(w_salt + w_mtn + w_kalut + w_erg, 0.0, 0.96))

	var w_sum := w_erg + w_kalut + w_hamada + w_salt + w_mtn
	if w_sum <= 1e-5:
		w_hamada = 1.0
		w_sum = 1.0

	var inv_sum := 1.0 / w_sum
	if s.weights.size() != BIOME_COUNT:
		s.weights.resize(BIOME_COUNT)
	s.weights[0] = w_erg * inv_sum
	s.weights[1] = w_kalut * inv_sum
	s.weights[2] = w_hamada * inv_sum
	s.weights[3] = w_salt * inv_sum
	s.weights[4] = 0.0 # WADI_CANYON blended by DesertNetwork/TerrainGen
	s.weights[5] = w_mtn * inv_sum

	var best_id := GameTypes.BiomeId.HAMADA_GRAVEL
	var best_w := -1.0
	for i in range(BIOME_COUNT):
		if s.weights[i] > best_w:
			best_w = s.weights[i]
			best_id = i
	s.dominant_biome = best_id

	# Salt wetness (highest in low playa interior and transition rim)
	var wet_noise := value_noise_2d(x * 0.0042, z * 0.0042, world_seed + 719)
	s.salt_wetness = clampf(s.weights[GameTypes.BiomeId.SALT_PLAYA] * (0.45 + 0.55 * wet_noise), 0.0, 1.0)
	s.strata_phase = fmod(fbm_2d(x * 0.0035, z * 0.0035, world_seed + 823, 2) * 4.0, 1.0)

	# Ambient heat weighted by biome + regional heat_field
	var base_heat := (
		s.weights[GameTypes.BiomeId.ERG_DUNES] * 0.74
		+ s.weights[GameTypes.BiomeId.KALUT_BADLANDS] * 0.70
		+ s.weights[GameTypes.BiomeId.HAMADA_GRAVEL] * 0.76
		+ s.weights[GameTypes.BiomeId.SALT_PLAYA] * 0.58
		+ s.weights[GameTypes.BiomeId.MOUNTAIN_RIDGE] * 0.48
	)
	s.ambient_heat = clampf(base_heat * 0.72 + s.heat_field * 0.34, 0.35, 0.98)

	return s


static func erg_height(x: float, z: float, world_seed: int, sample: GameTypes.BiomeSample) -> float:
	var u := x * sample.wind_dir.x + z * sample.wind_dir.y
	var v := -x * sample.wind_dir.y + z * sample.wind_dir.x
	var warp := (fbm_2d(x * 0.0038, z * 0.0038, world_seed + 31, 2) - 0.5) * 58.0

	# Barchan crescent dunes
	var crescent := barchan_profile(u * 0.011 + warp * 0.017) * (0.62 + 0.38 * sin((v * 0.007 + warp * 0.008) * TAU))

	# Star dune radial arms in deep sand supply zones
	var star_mask := smoothstep_range(0.62, 0.86, sample.sand_supply)
	var arm1 := barchan_profile(u * 0.008 - v * 0.006 + warp * 0.01)
	var arm2 := barchan_profile(-u * 0.005 + v * 0.009 - warp * 0.012)
	var star_h := maxf(arm1, arm2) * 1.15

	# Inter-dune wind-scoured corridors
	var corridor := smoothstep_range(0.28, 0.65, fbm_2d(u * 0.0022, v * 0.0048, world_seed + 409, 2))
	var macro := fbm_2d(x * 0.0028, z * 0.0028, world_seed + 419, 3) * 6.5

	var dune_h := lerpf(crescent, star_h, star_mask * 0.55) * (9.0 + sample.sand_supply * 8.5) * (0.45 + 0.55 * corridor)
	return 0.4 + macro + dune_h


static func kalut_height(x: float, z: float, world_seed: int, sample: GameTypes.BiomeSample) -> float:
	var u := x * sample.wind_dir.x + z * sample.wind_dir.y
	var v := -x * sample.wind_dir.y + z * sample.wind_dir.x
	var warp := (value_noise_2d(x * 0.0045, z * 0.0045, world_seed + 7) - 0.5) * 28.0

	# Elongated yardang ridges parallel to prevailing wind
	var ridge := ridged_2d(u * 0.0032, (v + warp) * 0.0115, world_seed + 83, 3)
	var raw_wall := maxf(0.0, ridge - 0.34) * 29.0
	var terraced := smooth_staircase(raw_wall, 2.8, 0.62)
	var valley := (fbm_2d(x * 0.0055, z * 0.0055, world_seed + 88, 2) - 0.5) * 2.4
	return 0.4 + valley + terraced


static func hamada_height(x: float, z: float, world_seed: int) -> float:
	var broad := fbm_2d(x * 0.0026, z * 0.0026, world_seed + 191, 3)
	var fan := fbm_2d(x * 0.0095, z * 0.0095, world_seed + 229, 2)
	return 0.5 + (broad - 0.35) * 6.5 + (fan - 0.5) * 1.4


static func salt_height(x: float, z: float, world_seed: int) -> float:
	var micro := (value_noise_2d(x * 0.022, z * 0.022, world_seed + 317) - 0.5) * 0.14
	var basin_dip := (fbm_2d(x * 0.004, z * 0.004, world_seed + 353, 2) - 0.5) * 0.35
	return 0.18 + micro + basin_dip


static func mountain_height(x: float, z: float, world_seed: int, sample: GameTypes.BiomeSample) -> float:
	var warp := (fbm_2d(x * 0.0018, z * 0.0018, world_seed + 541, 2) - 0.5) * 140.0
	var ridge_main := ridged_2d((x + warp) * 0.0016, (z - warp * 0.7) * 0.0016, world_seed + 601, 4)
	var spur := ridged_2d(x * 0.0048, z * 0.0048, world_seed + 647, 3)
	var raw := maxf(0.0, ridge_main - 0.22) * 118.0 + maxf(0.0, spur - 0.42) * 26.0
	var terraced := smooth_staircase(raw, 7.5, 0.35)
	var intensity := clampf(0.45 + sample.mountain_ridge * 0.75, 0.45, 1.2)
	return 4.0 + terraced * intensity


static func compute_geomorphology_height(
	x: float,
	z: float,
	world_seed: int,
	sample: GameTypes.BiomeSample
) -> float:
	var h := 0.0
	var w_erg := sample.weights[GameTypes.BiomeId.ERG_DUNES]
	var w_kalut := sample.weights[GameTypes.BiomeId.KALUT_BADLANDS]
	var w_hamada := sample.weights[GameTypes.BiomeId.HAMADA_GRAVEL]
	var w_salt := sample.weights[GameTypes.BiomeId.SALT_PLAYA]
	var w_mtn := sample.weights[GameTypes.BiomeId.MOUNTAIN_RIDGE]

	if w_erg > 0.005:
		h += erg_height(x, z, world_seed, sample) * w_erg
	if w_kalut > 0.005:
		h += kalut_height(x, z, world_seed, sample) * w_kalut
	if w_hamada > 0.005:
		h += hamada_height(x, z, world_seed) * w_hamada
	if w_salt > 0.005:
		h += salt_height(x, z, world_seed) * w_salt
	if w_mtn > 0.005:
		h += mountain_height(x, z, world_seed, sample) * w_mtn

	return h
