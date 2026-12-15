class_name SaveData
extends RefCounted

const SAVE_PATH := "user://kavirnavard_progress_v1.json"


static func create_default_progress() -> GameTypes.SavedProgress:
	var prog := GameTypes.SavedProgress.new()
	prog.selected_region = "lut"
	prog.paint_finish = "terracotta"
	var bal: Dictionary = Regions.get_suspension_preset("balanced")
	prog.suspension = (bal["config"] as GameTypes.SuspensionConfig).duplicate_cfg()
	prog.difficulty = GameTypes.DifficultyMode.SURVIVAL
	prog.muted = false
	prog.completed_regions = []
	prog.best_times_sec = {}
	prog.quality_preset = GameTypes.QualityPreset.HIGH
	prog.world_seed = 104729
	prog.best_stage_count = 0
	prog.best_total_km = 0.0
	return prog


static func load_progress(path: String = SAVE_PATH) -> GameTypes.SavedProgress:
	var prog := create_default_progress()
	if not FileAccess.file_exists(path):
		return prog
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return prog
	var raw := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return prog
	var d: Dictionary = parsed

	if d.has("selected_region") and typeof(d["selected_region"]) == TYPE_STRING:
		prog.selected_region = d["selected_region"]
	if d.has("paint_finish") and typeof(d["paint_finish"]) == TYPE_STRING:
		prog.paint_finish = d["paint_finish"]
	if d.has("difficulty") and typeof(d["difficulty"]) in [TYPE_INT, TYPE_FLOAT]:
		prog.difficulty = int(d["difficulty"])
	if d.has("muted") and typeof(d["muted"]) == TYPE_BOOL:
		prog.muted = d["muted"]

	if d.has("suspension") and typeof(d["suspension"]) == TYPE_DICTIONARY:
		var sd: Dictionary = d["suspension"]
		if sd.has("preset"):
			prog.suspension.preset = str(sd["preset"])
		if sd.has("stiffness"):
			prog.suspension.stiffness = clampf(float(sd["stiffness"]), 0.6, 1.5)
		if sd.has("damping"):
			prog.suspension.damping = clampf(float(sd["damping"]), 0.6, 1.5)
		if sd.has("ride_height"):
			prog.suspension.ride_height = clampf(float(sd["ride_height"]), 0.85, 1.25)

	if d.has("completed_regions") and typeof(d["completed_regions"]) == TYPE_ARRAY:
		prog.completed_regions.clear()
		for item in d["completed_regions"]:
			prog.completed_regions.append(str(item))

	if d.has("best_times_sec") and typeof(d["best_times_sec"]) == TYPE_DICTIONARY:
		var bt: Dictionary = d["best_times_sec"]
		for k in bt.keys():
			prog.best_times_sec[str(k)] = int(bt[k])

	if d.has("quality_preset") and typeof(d["quality_preset"]) in [TYPE_INT, TYPE_FLOAT]:
		var qp := int(d["quality_preset"])
		if qp == GameTypes.QualityPreset.HIGH or qp == GameTypes.QualityPreset.BALANCED:
			prog.quality_preset = qp
	if d.has("world_seed") and typeof(d["world_seed"]) in [TYPE_INT, TYPE_FLOAT]:
		prog.world_seed = int(d["world_seed"])
	if d.has("best_stage_count") and typeof(d["best_stage_count"]) in [TYPE_INT, TYPE_FLOAT]:
		prog.best_stage_count = maxi(0, int(d["best_stage_count"]))
	if d.has("best_total_km") and typeof(d["best_total_km"]) in [TYPE_INT, TYPE_FLOAT]:
		prog.best_total_km = maxf(0.0, float(d["best_total_km"]))

	return prog


static func save_progress(prog: GameTypes.SavedProgress, path: String = SAVE_PATH) -> void:
	var payload := {
		"selected_region": prog.selected_region,
		"paint_finish": prog.paint_finish,
		"difficulty": prog.difficulty,
		"muted": prog.muted,
		"suspension": {
			"preset": prog.suspension.preset,
			"stiffness": prog.suspension.stiffness,
			"damping": prog.suspension.damping,
			"ride_height": prog.suspension.ride_height,
		},
		"completed_regions": prog.completed_regions,
		"best_times_sec": prog.best_times_sec,
		"quality_preset": prog.quality_preset,
		"world_seed": prog.world_seed,
		"best_stage_count": prog.best_stage_count,
		"best_total_km": prog.best_total_km,
	}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(payload))
	file.close()


static func record_expedition_win(
	current: GameTypes.SavedProgress,
	region_id: String,
	elapsed_sec: float,
	path: String = SAVE_PATH
) -> bool:
	var prev_best: Variant = current.best_times_sec.get(region_id, null)
	var is_new_best := prev_best == null or elapsed_sec < float(prev_best)
	if not current.completed_regions.has(region_id):
		current.completed_regions.append(region_id)
	if is_new_best:
		current.best_times_sec[region_id] = int(round(elapsed_sec))
	save_progress(current, path)
	return is_new_best


static func record_infinite_expedition_stats(
	current: GameTypes.SavedProgress,
	stages_completed: int,
	total_km: float,
	path: String = SAVE_PATH
) -> bool:
	var is_new_best := false
	if stages_completed > current.best_stage_count:
		current.best_stage_count = stages_completed
		is_new_best = true
	if total_km > current.best_total_km:
		current.best_total_km = roundf(total_km * 100.0) / 100.0
		is_new_best = true
	save_progress(current, path)
	return is_new_best
