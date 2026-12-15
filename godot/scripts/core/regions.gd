class_name Regions
extends RefCounted

static var _surfaces: Dictionary = {}
static var _paint_finishes: Array[GameTypes.PaintFinishDef] = []
static var _suspension_presets: Dictionary = {}
static var _regions: Array[GameTypes.RegionDef] = []
static var _regions_by_id: Dictionary = {}
static var _biomes: Dictionary = {}
static var _biomes_list: Array[GameTypes.BiomeDef] = []
static var _initialized: bool = false


static func _ensure_init() -> void:
	if _initialized:
		return
	_initialized = true

	_surfaces = {
		GameTypes.SurfaceId.SOFT_SAND: GameTypes.SurfaceDef.new(
			0, "ماسه‌ی نرم", 0.5, 1.0, 1.55, 1.45,
			Color.hex(0xd9a458ff), Color.hex(0xdfb16eff)
		),
		GameTypes.SurfaceId.FIRM_SAND: GameTypes.SurfaceDef.new(
			1, "ماسه‌ی سفت", 0.8, 0.2, 1.1, 1.08,
			Color.hex(0xc28a46ff), Color.hex(0xc99658ff)
		),
		GameTypes.SurfaceId.GRAVEL: GameTypes.SurfaceDef.new(
			2, "سنگ‌ریزه و حمادا", 0.9, 0.0, 1.0, 1.0,
			Color.hex(0x8e6b4fff), Color.hex(0x9e7d61ff)
		),
		GameTypes.SurfaceId.SALT_DRY: GameTypes.SurfaceDef.new(
			3, "پوسته‌ی نمکی", 0.72, 0.0, 1.0, 0.94,
			Color.hex(0xe6dfd3ff), Color.hex(0xede7dcff)
		),
		GameTypes.SurfaceId.SALT_WET: GameTypes.SurfaceDef.new(
			4, "شوره‌ی خیس", 0.3, 0.65, 1.35, 1.32,
			Color.hex(0xbcb6aaff), Color.hex(0xc6c0b4ff)
		),
		GameTypes.SurfaceId.CLAY_ROCK: GameTypes.SurfaceDef.new(
			5, "صخره و کلوت", 0.95, 0.0, 1.05, 1.02,
			Color.hex(0x9b5a3aff), Color.hex(0xb06e4aff)
		),
		GameTypes.SurfaceId.TRAIL: GameTypes.SurfaceDef.new(
			6, "مسیل خاکی", 0.86, 0.05, 0.95, 0.96,
			Color.hex(0xa68764ff), Color.hex(0xb79a78ff)
		),
	}

	_paint_finishes = [
		GameTypes.PaintFinishDef.new("terracotta", "تراکوتا", Color.hex(0xb84a1eff)),
		GameTypes.PaintFinishDef.new("sand", "شنی کویری", Color.hex(0xd1b182ff)),
		GameTypes.PaintFinishDef.new("white", "سفید اکسپدیشن", Color.hex(0xede8dfff)),
		GameTypes.PaintFinishDef.new("olive", "سبز زیتونی", Color.hex(0x546346ff)),
	]

	var soft_cfg := GameTypes.SuspensionConfig.new()
	soft_cfg.preset = "soft"
	soft_cfg.stiffness = 0.72
	soft_cfg.damping = 0.78
	soft_cfg.ride_height = 1.12

	var bal_cfg := GameTypes.SuspensionConfig.new()
	bal_cfg.preset = "balanced"
	bal_cfg.stiffness = 1.0
	bal_cfg.damping = 1.0
	bal_cfg.ride_height = 1.0

	var firm_cfg := GameTypes.SuspensionConfig.new()
	firm_cfg.preset = "firm"
	firm_cfg.stiffness = 1.32
	firm_cfg.damping = 1.24
	firm_cfg.ride_height = 0.92

	_suspension_presets = {
		"soft": {
			"name_fa": "نرم (تپه‌نوردی)",
			"hint_fa": "جذب بالا روی تپه‌های شنی و چاله‌ها، حرکت نرم بدنه",
			"config": soft_cfg,
		},
		"balanced": {
			"name_fa": "متعادل (اکسپدیشن)",
			"hint_fa": "تعادل ایده‌آل برای مسیرهای ترکیبی ماسه، ریگ و کلوت",
			"config": bal_cfg,
		},
		"firm": {
			"name_fa": "سفت (سرعت بالا)",
			"hint_fa": "پایداری دقیق در دشت‌های سنگ‌ریزه‌ای و دریاچه نمک",
			"config": firm_cfg,
		},
	}

	# 1. Dasht-e Lut
	var lut := GameTypes.RegionDef.new()
	lut.id = "lut"
	lut.name_fa = "دشت لوت"
	lut.subtitle_fa = "گندم بریان و نبکاهای شرقی"
	lut.description_fa = "دشت وسیع سنگ‌ریزه‌ای با تپه‌های کشیده در جهت باد و ناحیه داغ گندم بریان. دمای موتور را مدیریت کن و انبارهای فیروزه‌ای را از دست نده."
	lut.difficulty_fa = "متوسط"
	lut.difficulty_level = 1
	lut.seed_val = 104729
	lut.distance_km = 1.6
	lut.world_radius = 2100.0
	lut.start_pos = Vector2(0.0, 0.0)
	lut.start_heading = 0.0
	lut.ambient_heat = 0.78
	lut.sandstorm_chance = 0.25
	lut.base_sky_top = Color.hex(0x3a7bc8ff)
	lut.base_sky_horizon = Color.hex(0xe6c39cff)
	lut.start_world_offset = Vector2(0.0, 0.0)
	lut.primary_biome = GameTypes.BiomeId.HAMADA_GRAVEL
	lut.trail_points = [
		Vector2(0, 0), Vector2(35, -180), Vector2(115, -380), Vector2(60, -610),
		Vector2(-75, -860), Vector2(-120, -1120), Vector2(-30, -1360), Vector2(40, -1580),
	]
	lut.pois = [
		GameTypes.PoiDef.new("lut-camp", "camp", "کمپ شروع لوت", 0, 0, 22, 0, 320),
		GameTypes.PoiDef.new("lut-fuel-1", "fuel", "انبار سوخت نبکا", 95, -310, 14, 22),
		GameTypes.PoiDef.new("lut-view-1", "viewpoint", "دیدبانی تپه بادگیر", -130, -520, 18, 0, 560),
		GameTypes.PoiDef.new("lut-hazard-1", "hazard", "حوزه داغ گندم بریان", 140, -740, 150),
		GameTypes.PoiDef.new("lut-oasis-1", "oasis", "چاه آب شورگز", -85, -880, 20),
		GameTypes.PoiDef.new("lut-fuel-2", "fuel", "انبار سوخت حمادا", -115, -1160, 14, 24),
		GameTypes.PoiDef.new("lut-landmark-1", "landmark", "ستون سنگی قدیم", 75, -1290, 18),
		GameTypes.PoiDef.new("lut-dest", "destination", "مقصد: کمپ مرکزی لوت", 40, -1580, 26),
	]

	# 2. Kaluts of Shahdad
	var kaluts := GameTypes.RegionDef.new()
	kaluts.id = "kaluts"
	kaluts.name_fa = "کلوت‌های شهداد"
	kaluts.subtitle_fa = "دالان‌های رسی و شهر کلوت"
	kaluts.description_fa = "دیواره‌های لایه‌ای و فرسایش‌یافته کلوت با دالان‌های باریک و صخره‌ای. مسیر مسیل را دنبال کن و از قله دیدبانی شهر کلوت مسیر را باز کن."
	kaluts.difficulty_fa = "سخت"
	kaluts.difficulty_level = 2
	kaluts.seed_val = 228911
	kaluts.distance_km = 1.75
	kaluts.world_radius = 2200.0
	kaluts.start_pos = Vector2(0.0, 0.0)
	kaluts.start_heading = 0.0
	kaluts.ambient_heat = 0.68
	kaluts.sandstorm_chance = 0.35
	kaluts.base_sky_top = Color.hex(0x476b8cff)
	kaluts.base_sky_horizon = Color.hex(0xe3b488ff)
	kaluts.start_world_offset = Vector2(18000.0, -9000.0)
	kaluts.primary_biome = GameTypes.BiomeId.KALUT_BADLANDS
	kaluts.trail_points = [
		Vector2(0, 0), Vector2(-45, -210), Vector2(-120, -460), Vector2(-30, -730),
		Vector2(110, -980), Vector2(65, -1260), Vector2(-40, -1500), Vector2(-90, -1730),
	]
	kaluts.pois = [
		GameTypes.PoiDef.new("kal-camp", "camp", "کمپ دروازه شهداد", 0, 0, 22, 0, 320),
		GameTypes.PoiDef.new("kal-fuel-1", "fuel", "انبار سوخت دالان اول", -95, -370, 14, 22),
		GameTypes.PoiDef.new("kal-view-1", "viewpoint", "قله دیدبانی شهر کلوت", 90, -640, 18, 0, 620),
		GameTypes.PoiDef.new("kal-oasis-1", "oasis", "چشمه فصلی شهداد", 105, -970, 20),
		GameTypes.PoiDef.new("kal-fuel-2", "fuel", "انبار سوخت تنگه سرخ", 55, -1270, 14, 24),
		GameTypes.PoiDef.new("kal-landmark-1", "landmark", "تاق فرسایشی کلوت", -110, -1450, 18),
		GameTypes.PoiDef.new("kal-dest", "destination", "مقصد: کمپ اکو شهداد", -90, -1730, 26),
	]

	# 3. Maranjab Desert
	var maranjab := GameTypes.RegionDef.new()
	maranjab.id = "maranjab"
	maranjab.name_fa = "کویر مرنجاب"
	maranjab.subtitle_fa = "کاروانسرا تا دریاچه نمک"
	maranjab.description_fa = "دشت باز با پوسته‌های سفید نمکی و تپه‌های کوتاه. مراقب حاشیه شوره‌های خیس و لغزنده باش؛ فرمان‌پذیری روی شوره خیس به شدت افت می‌کند."
	maranjab.difficulty_fa = "متوسط"
	maranjab.difficulty_level = 1
	maranjab.seed_val = 391407
	maranjab.distance_km = 1.65
	maranjab.world_radius = 2100.0
	maranjab.start_pos = Vector2(0.0, 0.0)
	maranjab.start_heading = 0.0
	maranjab.ambient_heat = 0.56
	maranjab.sandstorm_chance = 0.2
	maranjab.base_sky_top = Color.hex(0x5280a6ff)
	maranjab.base_sky_horizon = Color.hex(0xebdcc6ff)
	maranjab.start_world_offset = Vector2(-16000.0, 14000.0)
	maranjab.primary_biome = GameTypes.BiomeId.SALT_PLAYA
	maranjab.trail_points = [
		Vector2(0, 0), Vector2(60, -230), Vector2(155, -510), Vector2(90, -800),
		Vector2(-60, -1080), Vector2(-135, -1350), Vector2(-20, -1630),
	]
	maranjab.pois = [
		GameTypes.PoiDef.new("mar-camp", "camp", "کاروانسرای مرنجاب", 0, 0, 22, 0, 340),
		GameTypes.PoiDef.new("mar-fuel-1", "fuel", "انبار سوخت چاه دستکن", 120, -420, 14, 22),
		GameTypes.PoiDef.new("mar-hazard-1", "hazard", "باتلاق شوره‌زار نمک", -45, -690, 140),
		GameTypes.PoiDef.new("mar-view-1", "viewpoint", "دیدبانی جزیره سرگردان", 145, -850, 18, 0, 620),
		GameTypes.PoiDef.new("mar-oasis-1", "oasis", "چاه آب کاروانسرا", -70, -1090, 20),
		GameTypes.PoiDef.new("mar-fuel-2", "fuel", "انبار سوخت حاشیه نمک", -125, -1360, 14, 22),
		GameTypes.PoiDef.new("mar-dest", "destination", "مقصد: ساحل دریاچه نمک", -20, -1630, 26),
	]

	# 4. Rig-e Jenn
	var rig_jenn := GameTypes.RegionDef.new()
	rig_jenn.id = "rig_jenn"
	rig_jenn.name_fa = "ریگ جن"
	rig_jenn.subtitle_fa = "تپه‌های هلالی و رمل‌های بلند"
	rig_jenn.description_fa = "سخت‌ترین مسیر اکسپدیشن؛ تپه‌های بلند هلالی (برخان) با شیب‌های تند و ماسه عمیق. باد لاستیک را کم کن و از دنده سنگین ۴L بهره ببر."
	rig_jenn.difficulty_fa = "بسیار سخت"
	rig_jenn.difficulty_level = 3
	rig_jenn.seed_val = 517893
	rig_jenn.distance_km = 1.85
	rig_jenn.world_radius = 2300.0
	rig_jenn.start_pos = Vector2(0.0, 0.0)
	rig_jenn.start_heading = 0.0
	rig_jenn.ambient_heat = 0.72
	rig_jenn.sandstorm_chance = 0.45
	rig_jenn.base_sky_top = Color.hex(0x4c688aff)
	rig_jenn.base_sky_horizon = Color.hex(0xe3b884ff)
	rig_jenn.start_world_offset = Vector2(28000.0, 22000.0)
	rig_jenn.primary_biome = GameTypes.BiomeId.ERG_DUNES
	rig_jenn.trail_points = [
		Vector2(0, 0), Vector2(-60, -220), Vector2(40, -490), Vector2(145, -790),
		Vector2(30, -1100), Vector2(-110, -1410), Vector2(15, -1820),
	]
	rig_jenn.pois = [
		GameTypes.PoiDef.new("rig-camp", "camp", "کمپ حاشیه ریگ جن", 0, 0, 22, 0, 300),
		GameTypes.PoiDef.new("rig-fuel-1", "fuel", "انبار سوخت دره باد", 15, -430, 14, 24),
		GameTypes.PoiDef.new("rig-view-1", "viewpoint", "قله برخان بزرگ", 150, -780, 18, 0, 650),
		GameTypes.PoiDef.new("rig-oasis-1", "oasis", "گودال آب باران", 25, -1110, 20),
		GameTypes.PoiDef.new("rig-fuel-2", "fuel", "انبار سوخت رمل سرخ", -105, -1420, 14, 25),
		GameTypes.PoiDef.new("rig-hazard-1", "hazard", "گودال نمک‌زار مخفی", 95, -1520, 135),
		GameTypes.PoiDef.new("rig-dest", "destination", "مقصد: قلب ریگ جن", 15, -1820, 26),
	]

	_regions = [lut, kaluts, maranjab, rig_jenn]
	_regions_by_id = {
		"lut": lut,
		"kaluts": kaluts,
		"maranjab": maranjab,
		"rig_jenn": rig_jenn,
	}

	var b_erg := GameTypes.BiomeDef.new(
		GameTypes.BiomeId.ERG_DUNES, "erg_dunes",
		"رمل‌های هلالی و ستاره‌ای", "ریگ‌زار و تپه‌های بادی",
		"تپه‌های برخان و ستاره‌ای شکل‌گرفته در مسیر باد غالب کویر با ماسه عمیق.",
		Color.hex(0xe4be84ff), 0.74
	)
	var b_kalut := GameTypes.BiomeDef.new(
		GameTypes.BiomeId.KALUT_BADLANDS, "kalut_badlands",
		"دالان کلوت‌های لایه‌ای", "یاردانگ‌ها و تنگه‌های رسی",
		"برجستگی‌های رسوبی فرسایش‌یافته توسط بادهای ۱۲۰ روزه با دالان‌های موازی.",
		Color.hex(0xb87b55ff), 0.70
	)
	var b_hamada := GameTypes.BiomeDef.new(
		GameTypes.BiomeId.HAMADA_GRAVEL, "hamada_gravel",
		"دشت سنگ‌ریزه‌ای حمادا", "ریگ‌فرش و مخروط‌افکنه",
		"دشت سفت پوشیده از سنگ‌ریزه و نبکاهای پراکنده در حاشیه کوه و کویر.",
		Color.hex(0xd6b88cff), 0.78
	)
	var b_salt := GameTypes.BiomeDef.new(
		GameTypes.BiomeId.SALT_PLAYA, "salt_playa",
		"دریاچه و کویر نمک", "چندضلعی‌های نمکی و شوره",
		"فرونشست بسته کویری با پوسته شش‌ضلعی نمک و حاشیه مرطوب و لغزنده.",
		Color.hex(0xf3ece0ff), 0.58
	)
	var b_wadi := GameTypes.BiomeDef.new(
		GameTypes.BiomeId.WADI_CANYON, "wadi_canyon",
		"بستر مسیل و وادی", "گذرگاه فصلی سیلاب",
		"دره و بستر خشک رودخانه فصلی که گذرگاه طبیعی میان تپه‌ها و کلوت‌هاست.",
		Color.hex(0xc9a982ff), 0.62
	)
	var b_mtn := GameTypes.BiomeDef.new(
		GameTypes.BiomeId.MOUNTAIN_RIDGE, "mountain_ridge",
		"رشته‌کوه و فلات حاشیه", "بلندی‌های صخره‌ای و گردنه",
		"ارتفاعات سنگی ۴۰ تا ۱۱۰ متری پیرامون حوضه‌های کویری با گردنه‌های مسیل.",
		Color.hex(0x9a6d54ff), 0.50
	)
	_biomes_list = [b_erg, b_kalut, b_hamada, b_salt, b_wadi, b_mtn]
	_biomes = {
		GameTypes.BiomeId.ERG_DUNES: b_erg,
		GameTypes.BiomeId.KALUT_BADLANDS: b_kalut,
		GameTypes.BiomeId.HAMADA_GRAVEL: b_hamada,
		GameTypes.BiomeId.SALT_PLAYA: b_salt,
		GameTypes.BiomeId.WADI_CANYON: b_wadi,
		GameTypes.BiomeId.MOUNTAIN_RIDGE: b_mtn,
	}


static func get_surface(surface_id: int) -> GameTypes.SurfaceDef:
	if not _initialized:
		_ensure_init()
	return _surfaces.get(surface_id, _surfaces[GameTypes.SurfaceId.FIRM_SAND])


static func get_paint_finishes() -> Array[GameTypes.PaintFinishDef]:
	if not _initialized:
		_ensure_init()
	return _paint_finishes


static func get_paint_finish(paint_id: String) -> GameTypes.PaintFinishDef:
	if not _initialized:
		_ensure_init()
	for p in _paint_finishes:
		if p.id == paint_id:
			return p
	return _paint_finishes[0]


static func get_suspension_preset(preset_id: String) -> Dictionary:
	if not _initialized:
		_ensure_init()
	return _suspension_presets.get(preset_id, _suspension_presets["balanced"])


static func get_all_regions() -> Array[GameTypes.RegionDef]:
	if not _initialized:
		_ensure_init()
	return _regions


static func get_region(region_id: String) -> GameTypes.RegionDef:
	if not _initialized:
		_ensure_init()
	return _regions_by_id.get(region_id, _regions[0])


static func get_biome(biome_id: int) -> GameTypes.BiomeDef:
	if not _initialized:
		_ensure_init()
	return _biomes.get(biome_id, _biomes[GameTypes.BiomeId.HAMADA_GRAVEL])


static func get_all_biomes() -> Array[GameTypes.BiomeDef]:
	if not _initialized:
		_ensure_init()
	return _biomes_list
