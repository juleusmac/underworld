extends SceneTree

func _init() -> void:
	var expected := ["juleus_mac","bambii"]
	for k in expected:
		assert(NpcRoster.NPCS.has(k), "missing npc " + k)
		var d: Dictionary = NpcRoster.NPCS[k]
		for f in ["id","display_name","gender","role","district"]:
			assert(d.has(f), "missing field " + f + " in " + k)
	assert(NpcRoster.NPCS["bambii"]["role"] == "hoe_role_quest_giver", "bambii role mismatch")
	print("PASS: NpcRoster validation (2 NPCs)")
	quit()