shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec2 u_wind_dir = vec2(0.85, 0.52);
uniform float u_wind_strength = 0.65;
uniform vec3 u_sun_dir = vec3(0.65, 0.34, -0.55);
uniform vec3 u_sun_color : source_color = vec3(1.0, 0.94, 0.78);
uniform vec3 u_horizon_color : source_color = vec3(0.90, 0.75, 0.57);
uniform float u_fog_start = 180.0;
uniform float u_fog_end = 3840.0;
uniform float u_sandstorm = 0.0;
uniform float u_night_factor = 0.0;
uniform float u_time = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_surface_id;
varying float v_wetness;
varying float v_strata_phase;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Returns vec2(min_dist_to_cell_center, edge_distance)
vec2 voronoi_hex(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float md1 = 8.0;
	float md2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			vec2 r = g + (0.18 + 0.64 * o) - f;
			float d = dot(r, r);
			if (d < md1) {
				md2 = md1;
				md1 = d;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}
	float d1 = sqrt(md1);
	float d2 = sqrt(md2);
	return vec2(d1, d2 - d1);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_surface_id = UV2.x;
	v_wetness = clamp(COLOR.a, 0.0, 1.0);
	v_strata_phase = UV2.y;
}

void fragment() {
	// Convert vertex sRGB color to linear space to match StandardMaterial3D
	vec3 base_albedo = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec3 w_norm = normalize(v_world_normal);
	float slope = clamp(1.0 - w_norm.y, 0.0, 1.0);
	float dist = length(CAMERA_POSITION_WORLD - v_world_pos);
	vec2 xz = v_world_pos.xz;

	// Surface weights from interpolated surface_id (0..6)
	float sid = v_surface_id;
	float w_soft = max(0.0, 1.0 - abs(sid - 0.0));
	float w_firm = max(0.0, 1.0 - abs(sid - 1.0));
	float w_gravel = max(0.0, 1.0 - abs(sid - 2.0));
	float w_salt_dry = max(0.0, 1.0 - abs(sid - 3.0));
	float w_salt_wet = max(0.0, 1.0 - abs(sid - 4.0));
	float w_clay = max(0.0, 1.0 - abs(sid - 5.0));
	float w_trail = max(0.0, 1.0 - abs(sid - 6.0));
	float w_sand = clamp(w_soft + w_firm, 0.0, 1.0);
	float w_salt = clamp(w_salt_dry + w_salt_wet, 0.0, 1.0);

	vec2 wind = normalize(u_wind_dir + vec2(0.0001));
	vec2 wind_perp = vec2(-wind.y, wind.x);

	// 1. Multi-scale wind-sculpted sand ripples aligned with wind & dune slope (fade out smoothly before Moire)
	float ripple_fade = (1.0 - smoothstep(20.0, 92.0, dist)) * w_sand * (1.0 - smoothstep(0.38, 0.78, slope));
	float macro_n = value_noise(xz * 0.045);
	vec2 slope_warp = vec2(w_norm.x, w_norm.z) * 0.45;
	float ripple_coord = dot(xz + slope_warp, wind) * 4.4 + value_noise(xz * 0.35) * 1.6 + dot(xz, wind_perp) * 0.25;
	float ripple_wave = sin(ripple_coord);
	float ripple_fine = sin(ripple_coord * 2.35 + value_noise(xz * 0.95) * 1.3);
	float ripple_blend = mix(ripple_wave, ripple_fine, 0.28);
	float ripple_crest = pow(0.5 + 0.5 * ripple_blend, 1.6) * 2.0 - 1.0;
	float ripple_deriv = (cos(ripple_coord) * 4.4 + cos(ripple_coord * 2.35) * 2.6 * 0.28) * ripple_fade * (0.45 + 0.55 * u_wind_strength);

	// 2. Hexagonal / Voronoi salt crust cracks
	float salt_fade = 1.0 - smoothstep(35.0, 220.0, dist);
	vec2 vor = voronoi_hex(xz * 0.42 + vec2(macro_n * 0.18));
	float crack_mask = (1.0 - smoothstep(0.015, 0.085, vor.y)) * salt_fade;
	float ridge_mask = (1.0 - smoothstep(0.06, 0.18, vor.y)) * smoothstep(0.01, 0.05, vor.y) * salt_fade;

	// 3. Stratified kalut clay bands on steep slopes & clay rock
	float strata_w = clamp(w_clay + smoothstep(0.16, 0.48, slope) * 0.85, 0.0, 1.0);
	float strata_y = v_world_pos.y * 1.55 + v_strata_phase + macro_n * 0.9;
	float strata_band = sin(strata_y * 3.2) * 0.5 + sin(strata_y * 7.8 + 1.1) * 0.28 + cos(strata_y * 15.0) * 0.12;

	// 4. Gravel & trail micro-detail
	float detail_fade = 1.0 - smoothstep(14.0, 75.0, dist);
	float pebble_n = value_noise(xz * 3.8);
	float coarse_n = value_noise(xz * 0.65);

	// Albedo modulation
	vec3 col = base_albedo;
	// Macro desert variation + subtle slope-based dune relief
	col *= mix(0.92, 1.08, macro_n);
	col *= mix(0.93, 1.06, smoothstep(0.03, 0.34, slope));

	// Wind ripple shading
	col *= 1.0 + ripple_crest * 0.068 * ripple_fade;

	// Salt crust polygons & wet brine darkening
	col = mix(col, col * 1.16 + vec3(0.04, 0.04, 0.035), ridge_mask * w_salt_dry * 0.85);
	col = mix(col, col * 0.62, crack_mask * w_salt_dry * 0.75);
	float wet_amt = clamp(w_salt_wet + v_wetness * 0.85, 0.0, 1.0);
	col = mix(col, col * 0.74, wet_amt * 0.55);
	col = mix(col, col * 0.55, crack_mask * wet_amt * 0.65);

	// Kalut strata bands (sedimentary ochre/terracotta layering)
	vec3 strata_light = col * vec3(1.20, 1.12, 1.01);
	vec3 strata_dark = col * vec3(0.73, 0.65, 0.59);
	col = mix(col, mix(strata_dark, strata_light, strata_band * 0.5 + 0.5), strata_w * 0.62);

	// Gravel stony reg & compacted expedition trail hardpack
	float gravel_w = clamp(w_gravel + w_trail * 0.55, 0.0, 1.0);
	float reg_contrast = (pebble_n - 0.5) * 0.22 * w_gravel * detail_fade + (coarse_n - 0.5) * 0.11;
	col *= 1.0 + reg_contrast;
	float trail_track = sin(dot(xz, wind_perp) * 3.1 + coarse_n * 1.8) * 0.5 + 0.5;
	col *= 1.0 - w_trail * (0.06 + 0.05 * trail_track) * detail_fade;

	// 5. Quartz sand sparkle & soft-sand crest sheen in sunlight
	float sparkle_fade = (1.0 - smoothstep(6.0, 42.0, dist)) * (1.0 - u_night_factor) * (1.0 - u_sandstorm * 0.85);
	float sparkle_mask = clamp(w_sand + w_salt_dry * 0.8, 0.0, 1.0) * sparkle_fade;
	vec2 sp_cell = floor(xz * 26.0);
	float sp_rnd = hash21(sp_cell);
	vec3 view_dir = normalize(CAMERA_POSITION_WORLD - v_world_pos);
	vec3 sun_n = normalize(u_sun_dir);
	vec3 half_v = normalize(sun_n + view_dir);
	vec3 grain_n = normalize(w_norm + vec3((sp_rnd - 0.5) * 0.6, 0.35, (fract(sp_rnd * 17.3) - 0.5) * 0.6));
	float glints = pow(max(dot(grain_n, half_v), 0.0), 96.0) * step(0.93, sp_rnd);
	col += u_sun_color * glints * sparkle_mask * 0.9;

	float fresnel_sheen = pow(1.0 - max(dot(w_norm, view_dir), 0.0), 3.0);
	col += u_sun_color * fresnel_sheen * w_soft * (0.04 + 0.05 * smoothstep(0.08, 0.35, slope)) * (1.0 - u_night_factor) * 0.45;

	// Perturb normal in view space using world tangent frame
	vec3 world_perturb = vec3(
		wind.x * ripple_deriv * 0.12 + (pebble_n - 0.5) * 0.21 * gravel_w * detail_fade,
		0.0,
		wind.y * ripple_deriv * 0.12 + (coarse_n - 0.5) * 0.16 * gravel_w * detail_fade
	);
	world_perturb.y -= strata_band * strata_w * 0.09 * detail_fade;
	vec3 final_wn = normalize(w_norm + world_perturb);
	NORMAL = normalize((VIEW_MATRIX * vec4(final_wn, 0.0)).xyz);

	// Roughness & specular (wet salt is glossy, compacted trail is slightly firmer)
	float rough = 0.93;
	rough = mix(rough, 0.88, w_gravel + w_clay);
	rough = mix(rough, 0.83, w_trail);
	rough = mix(rough, 0.78, w_salt_dry);
	rough = mix(rough, 0.16, wet_amt);
	ROUGHNESS = clamp(rough, 0.12, 0.98);
	METALLIC = mix(0.0, 0.05, wet_amt);
	SPECULAR = mix(0.32, 0.78, wet_amt);

	// 6. Aerial perspective horizon haze up to 3.8km
	float fog_span = max(u_fog_end - u_fog_start, 100.0);
	float fog_t = clamp((dist - u_fog_start) / fog_span, 0.0, 1.0);
	float height_atten = exp(-max(v_world_pos.y, 0.0) * 0.008);
	float haze = clamp(pow(fog_t, 0.78) * mix(0.72, 1.0, height_atten), 0.0, 1.0);
	haze = clamp(max(haze, u_sandstorm * smoothstep(14.0, 140.0, dist) * 0.92), 0.0, 0.97);

	vec3 cam_to_frag = normalize(v_world_pos - CAMERA_POSITION_WORLD);
	float sun_mie = pow(max(dot(cam_to_frag, sun_n), 0.0), 6.0) * (1.0 - u_night_factor);
	vec3 horizon_lin = pow(max(u_horizon_color, vec3(0.0)), vec3(2.2));
	vec3 sun_lin = pow(max(u_sun_color, vec3(0.0)), vec3(2.2));
	vec3 haze_col = horizon_lin + sun_lin * sun_mie * 0.22;

	ALBEDO = col;
	// Blend aerial perspective via emission + albedo attenuation so distant terrain melts into the sky
	ALBEDO = mix(col, haze_col * 0.25, haze);
	EMISSION = haze_col * haze * 0.78;
}
