extends SceneTree

func _init() -> void:
	var expected := ["vespera_senator_77","halcyon_crest_64","bayshore_warden_86","calumet_nocturne_87","lakeshore_timberline_73","foundry_380_92"]
	for k in expected:
		assert(VehicleRoster.VEHICLES.has(k), "missing vehicle " + k)
		var d: Dictionary = VehicleRoster.VEHICLES[k]
		for f in ["id","display_name","dimensions_m","wheelbase_m","ride_height_m","colors","visual_features","handling"]:
			assert(d.has(f), "missing field " + f + " in " + k)
	print("PASS: VehicleRoster validation (6 vehicles)")
	quit()