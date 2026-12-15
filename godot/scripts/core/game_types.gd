class_name GameTypes
extends RefCounted

enum GamePhase {
	TITLE,
	PLAYING,
	PAUSED,
	VICTORY,
	GAMEOVER,
}

enum CameraMode {
	CHASE,
	HOOD,
	OVERHEAD,
	CABIN,
}

enum SurfaceId {
	SOFT_SAND = 0,
	FIRM_SAND = 1,
	GRAVEL = 2,
	SALT_DRY = 3,
	SALT_WET = 4,
	CLAY_ROCK = 5,
	TRAIL = 6,
}

enum TirePressureMode {
	LOW,
	NORMAL,
	HIGH,
}

enum DifficultyMode {
	SURVIVAL,
	RELAXED,
}

enum SandstormPhase {
	CLEAR,
	WARNING,
	ACTIVE,
}

enum BiomeId {
	ERG_DUNES = 0,
	KALUT_BADLANDS = 1,
	HAMADA_GRAVEL = 2,
	SALT_PLAYA = 3,
	WADI_CANYON = 4,
	MOUNTAIN_RIDGE = 5,
}

enum QualityPreset {
	HIGH = 0,
	BALANCED = 1,
}


class BiomeDef extends RefCounted:
	var id: int
	var key: String
	var name_fa: String
	var subtitle_fa: String
	var geology_fa: String
	var map_color: Color
	var ambient_heat: float

	func _init(
		p_id: int,
		p_key: String,
		p_name_fa: String,
		p_subtitle_fa: String,
		p_geology_fa: String,
		p_map_color: Color,
		p_ambient_heat: float
	) -> void:
		id = p_id
		key = p_key
		name_fa = p_name_fa
		subtitle_fa = p_subtitle_fa
		geology_fa = p_geology_fa
		map_color = p_map_color
		ambient_heat = p_ambient_heat


class BiomeSample extends RefCounted:
	var weights: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 1.0, 0.0, 0.0, 0.0])
	var dominant_biome: int = BiomeId.HAMADA_GRAVEL
	var wind_dir: Vector2 = Vector2(0.866, 0.5)
	var wind_strength: float = 0.6
	var ambient_heat: float = 0.65
	var salt_wetness: float = 0.0
	var strata_phase: float = 0.0
	var wadi_factor: float = 0.0
	var heat_field: float = 0.5
	var sand_supply: float = 0.4
	var salt_basin: float = 0.0
	var kalut_erosion: float = 0.0
	var mountain_ridge: float = 0.0


class ExpeditionStage extends RefCounted:
	var stage_index: int = 1
	var start_pos: Vector2 = Vector2.ZERO
	var target_pos: Vector2 = Vector2.ZERO
	var target_name_fa: String = ""
	var target_biome: int = BiomeId.HAMADA_GRAVEL
	var stage_distance_km: float = 1.8
	var difficulty_mult: float = 1.0


class MapPin extends RefCounted:
	var id: int = 0
	var x: float = 0.0
	var z: float = 0.0
	var label_fa: String = ""
	var kind: String = "pin"

	func _init(p_id: int = 0, p_x: float = 0.0, p_z: float = 0.0, p_label_fa: String = "", p_kind: String = "pin") -> void:
		id = p_id
		x = p_x
		z = p_z
		label_fa = p_label_fa
		kind = p_kind


class BreadcrumbPoint extends RefCounted:
	var x: float = 0.0
	var z: float = 0.0
	var surface: int = SurfaceId.FIRM_SAND

	func _init(p_x: float = 0.0, p_z: float = 0.0, p_surface: int = SurfaceId.FIRM_SAND) -> void:
		x = p_x
		z = p_z
		surface = p_surface


class SurfaceDef extends RefCounted:
	var id: int
	var name_fa: String
	var grip: float
	var sink_rate: float
	var fuel_mult: float
	var drag_mult: float
	var color: Color
	var dust_color: Color

	func _init(
		p_id: int,
		p_name_fa: String,
		p_grip: float,
		p_sink_rate: float,
		p_fuel_mult: float,
		p_drag_mult: float,
		p_color: Color,
		p_dust_color: Color
	) -> void:
		id = p_id
		name_fa = p_name_fa
		grip = p_grip
		sink_rate = p_sink_rate
		fuel_mult = p_fuel_mult
		drag_mult = p_drag_mult
		color = p_color
		dust_color = p_dust_color


class PoiDef extends RefCounted:
	var id: String
	var type: String # "camp", "fuel", "oasis", "viewpoint", "landmark", "hazard", "destination"
	var name_fa: String
	var x: float
	var z: float
	var radius: float
	var fuel_amount: float
	var reveal_radius: float
	var is_procedural: bool = false

	func _init(
		p_id: String,
		p_type: String,
		p_name_fa: String,
		p_x: float,
		p_z: float,
		p_radius: float,
		p_fuel_amount: float = 22.0,
		p_reveal_radius: float = 0.0
	) -> void:
		id = p_id
		type = p_type
		name_fa = p_name_fa
		x = p_x
		z = p_z
		radius = p_radius
		fuel_amount = p_fuel_amount
		reveal_radius = p_reveal_radius


class RegionDef extends RefCounted:
	var id: String
	var name_fa: String
	var subtitle_fa: String
	var description_fa: String
	var difficulty_fa: String
	var difficulty_level: int
	var seed_val: int
	var distance_km: float
	var world_radius: float
	var start_pos: Vector2
	var start_heading: float
	var ambient_heat: float
	var sandstorm_chance: float
	var base_sky_top: Color
	var base_sky_horizon: Color
	var start_world_offset: Vector2 = Vector2.ZERO
	var primary_biome: int = BiomeId.HAMADA_GRAVEL
	var trail_points: Array[Vector2] = []
	var pois: Array[PoiDef] = []


class PaintFinishDef extends RefCounted:
	var id: String
	var name_fa: String
	var color: Color

	func _init(p_id: String, p_name_fa: String, p_color: Color) -> void:
		id = p_id
		name_fa = p_name_fa
		color = p_color


class SuspensionConfig extends RefCounted:
	var preset: String = "balanced"
	var stiffness: float = 1.0
	var damping: float = 1.0
	var ride_height: float = 1.0

	func duplicate_cfg() -> SuspensionConfig:
		var c := SuspensionConfig.new()
		c.preset = preset
		c.stiffness = stiffness
		c.damping = damping
		c.ride_height = ride_height
		return c


class ControlInput extends RefCounted:
	var throttle: float = 0.0
	var brake: float = 0.0
	var steer: float = 0.0
	var handbrake: bool = false


class WheelSimState extends RefCounted:
	var compression: float = 0.52
	var ground_y: float = 0.6
	var local_y: float = -0.176
	var surface: int = SurfaceId.FIRM_SAND
	var grounded: bool = true
	var spin_angle: float = 0.0
	var steer_angle: float = 0.0


class SimToastEvent extends RefCounted:
	var id: int = 0
	var text_fa: String = ""
	var tone: String = "teal" # "teal", "ochre", "terracotta", "error"

	func _init(p_id: int = 0, p_text_fa: String = "", p_tone: String = "teal") -> void:
		id = p_id
		text_fa = p_text_fa
		tone = p_tone


class VehicleSimState extends RefCounted:
	var x: float = 0.0
	var y: float = 0.6
	var z: float = 0.0
	var vy: float = 0.0
	var heading: float = 0.0
	var forward_speed: float = 0.0
	var lateral_speed: float = 0.0
	var speed_kmh: int = 0
	var pitch: float = 0.0
	var roll: float = 0.0
	var pitch_vel: float = 0.0
	var roll_vel: float = 0.0
	var rpm: float = 850.0
	var gear: int = 1
	var steer_visual: float = 0.0
	var fuel: float = 45.0
	var max_fuel: float = 45.0
	var engine_temp: float = 62.0
	var hull_health: float = 100.0
	var sink_depth: float = 0.0
	var low_range_4l: bool = false
	var diff_lock: bool = false
	var tire_pressure: int = TirePressureMode.NORMAL
	var surface: int = SurfaceId.TRAIL
	var slope_deg: int = 0
	var suspension_pct: int = 35
	var distance_traveled: float = 0.0
	var distance_to_dest: float = 1600.0
	var range_estimate_km: float = 3.4
	var elapsed_sec: float = 0.0
	var collected_poi_ids: Array[String] = []
	var discovered_poi_ids: Array[String] = []
	var wheels: Array[WheelSimState] = []
	var hitstop_timer: float = 0.0
	var trauma: float = 0.0
	var recovery_cooldown: float = 0.0
	var in_heat_zone: bool = false
	var is_overheated: bool = false
	var sandstorm_phase: int = SandstormPhase.CLEAR
	var sandstorm_timer: float = 48.0
	var sandstorm_intensity: float = 0.0
	var time_of_day: float = 0.34
	var fail_reason: String = "" # "", "fuel", "damage"
	var last_impact_strength: float = 0.0
	var last_pickup_kind: String = "" # "", "fuel", "oasis", "viewpoint", "landmark"
	var toast: SimToastEvent = null
	var toast_timer: float = 0.0
	var current_biome: int = BiomeId.HAMADA_GRAVEL
	var stage_index: int = 1
	var stages_completed: int = 0
	var active_stage: ExpeditionStage = null
	var discovered_biomes: Array[int] = []
	var binoculars_active: bool = false
	var sun_azimuth_deg: float = 110.0
	var world_seed: int = 104729


class HudSnapshot extends RefCounted:
	var speed_kmh: int = 0
	var gear: int = 1
	var rpm: int = 850
	var fuel: float = 45.0
	var max_fuel: float = 45.0
	var range_estimate_km: float = 3.4
	var distance_traveled_km: float = 0.0
	var distance_to_dest_km: float = 1.6
	var total_trip_km: float = 1.6
	var slope_deg: int = 0
	var suspension_pct: int = 35
	var engine_temp: int = 62
	var hull_health: int = 100
	var sink_depth: int = 0
	var x: int = 0
	var z: int = 0
	var heading: float = 0.0
	var target_bearing_deg: int = 0
	var target_dist_meters: int = 0
	var target_label_fa: String = ""
	var surface_name_fa: String = ""
	var surface_id: int = SurfaceId.TRAIL
	var low_range_4l: bool = false
	var diff_lock: bool = false
	var tire_pressure: int = TirePressureMode.NORMAL
	var in_heat_zone: bool = false
	var is_overheated: bool = false
	var sandstorm_phase: int = SandstormPhase.CLEAR
	var sandstorm_timer: int = 48
	var time_of_day: float = 0.34
	var elapsed_sec: int = 0
	var collected_count: int = 0
	var discovered_count: int = 1
	var total_pois: int = 8
	var recovery_cooldown: int = 0
	var toast: SimToastEvent = null
	var current_biome: int = BiomeId.HAMADA_GRAVEL
	var current_biome_name_fa: String = ""
	var stage_index: int = 1
	var stages_completed: int = 0
	var active_stage: ExpeditionStage = null
	var discovered_biomes: Array[int] = []
	var binoculars_active: bool = false
	var sun_azimuth_deg: float = 110.0


class RunSummary extends RefCounted:
	var outcome: String = "victory" # "victory" or "gameover"
	var fail_reason: String = ""
	var region_id: String = "lut"
	var region_name_fa: String = ""
	var elapsed_sec: float = 0.0
	var distance_traveled_km: float = 0.0
	var distance_remaining_km: float = 0.0
	var fuel_remaining: float = 0.0
	var hull_remaining: float = 100.0
	var pois_found: int = 0
	var total_pois: int = 0
	var is_new_best: bool = false
	var stages_completed: int = 0
	var discovered_biomes_count: int = 1


class SavedProgress extends RefCounted:
	var selected_region: String = "lut"
	var paint_finish: String = "terracotta"
	var suspension: SuspensionConfig = SuspensionConfig.new()
	var difficulty: int = DifficultyMode.SURVIVAL
	var muted: bool = false
	var completed_regions: Array[String] = []
	var best_times_sec: Dictionary = {}
	var quality_preset: int = QualityPreset.HIGH
	var world_seed: int = 104729
	var best_stage_count: int = 0
	var best_total_km: float = 0.0


class FogRevealZone extends RefCounted:
	var x: float
	var z: float
	var radius: float

	func _init(p_x: float, p_z: float, p_radius: float) -> void:
		x = p_x
		z = p_z
		radius = p_radius
