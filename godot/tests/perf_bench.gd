extends SceneTree


func _init() -> void:
	print("=== KavirNavard Infinite Desert Performance Benchmark ===")

	# 1. DesertBiomes.sample_biome benchmark
	var t0 := Time.get_ticks_usec()
	var sum_h := 0.0
	for i in range(5000):
		var x := float((i * 137) % 100000 - 50000)
		var z := float((i * 293) % 100000 - 50000)
		var b := DesertBiomes.sample_biome(x, z, 104729, GameTypes.BiomeId.ERG_DUNES)
		sum_h += b.ambient_heat
	var dt_biome_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("DesertBiomes.sample_biome x5000: %.2f ms (%.2f us/call, chk=%.1f)" % [dt_biome_ms, dt_biome_ms * 1000.0 / 5000.0, sum_h])

	# 2. TerrainGen.get_terrain_height benchmark
	t0 = Time.get_ticks_usec()
	var h_acc := 0.0
	for i in range(5000):
		var x := float((i * 173) % 100000 - 50000)
		var z := float((i * 311) % 100000 - 50000)
		h_acc += TerrainGen.get_terrain_height(x, z, "lut")
	var dt_height_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("TerrainGen.get_terrain_height x5000: %.2f ms (%.2f us/call, chk=%.1f)" % [dt_height_ms, dt_height_ms * 1000.0 / 5000.0, h_acc])

	# 3. TerrainGen.sample_terrain_vertex benchmark
	t0 = Time.get_ticks_usec()
	var v_acc := 0.0
	for i in range(2000):
		var x := float((i * 197) % 40000 - 20000)
		var z := float((i * 251) % 40000 - 20000)
		var vs := TerrainGen.sample_terrain_vertex(x, z, "kaluts")
		v_acc += vs.height
	var dt_vtx_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("TerrainGen.sample_terrain_vertex x2000: %.2f ms (%.2f us/call, chk=%.1f)" % [dt_vtx_ms, dt_vtx_ms * 1000.0 / 2000.0, v_acc])

	# 4. PaperMapCache tile baking benchmark (4 tiles, 128x128 px each)
	PaperMapCache.clear_all()
	t0 = Time.get_ticks_usec()
	for tx in range(2):
		for tz in range(2):
			PaperMapCache.get_or_bake_tile(tx, tz, "lut", 104729)
	var dt_tile_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("PaperMapCache.get_or_bake_tile x4: %.2f ms (%.2f ms/tile)" % [dt_tile_ms, dt_tile_ms / 4.0])

	# 5. TerrainLodSystem chunk build benchmark (BALANCED & HIGH)
	var mat := ShaderMaterial.new()
	for preset_name in ["BALANCED", "HIGH"]:
		var preset := GameTypes.QualityPreset.BALANCED if preset_name == "BALANCED" else GameTypes.QualityPreset.HIGH
		var lod := TerrainLodSystem.new()
		get_root().add_child(lod)
		lod.build(mat, preset, false)
		lod.set_region("lut")

		var chunk_count := 0
		for r in lod._rings:
			chunk_count += r.size()

		t0 = Time.get_ticks_usec()
		lod.update_around(0.0, 0.0, true)
		var dt_lod_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		print("TerrainLodSystem %s initial sync build (%d chunks): %.2f ms (%.2f ms/chunk)" % [preset_name, chunk_count, dt_lod_ms, dt_lod_ms / float(max(1, chunk_count))])

		t0 = Time.get_ticks_usec()
		lod.update_around(72.0, -72.0, true)
		var dt_step_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		print("TerrainLodSystem %s incremental step (+72m): %.2f ms" % [preset_name, dt_step_ms])
		lod.free()

	print("=== Benchmark Complete ===")
	quit(0)
