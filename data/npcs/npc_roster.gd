# ==============================================================================
# NpcRoster.gd
# Place in your Godot 4.x project folder.
# Centralized NPC data resource for future NPC implementation.
# ==============================================================================

class_name NpcRoster
extends RefCounted

const NPCS: Dictionary = {
	"juleus_mac": {
		"id": "npc_001",
		"display_name": "Juleus Mac",
		"gender": "male",
		"role": "civilian_contact",
		"district": "downtown_civic_core",
		"description": "A street-level contact in downtown Oakland.",
		"visual_features": {
			"body_type": "male_adult",
			"clothing": "contemporary_streetwear"
		},
		"dialogue": {
			"greeting": "Hey. You new around here?"
		}
	},

	"bambii": {
		"id": "npc_002",
		"display_name": "Bambii",
		"gender": "female",
		"role": "hoe_role_quest_giver",
		"district": "west_oakland_prescott",
		"description": "Gives the Hoe role their first mission.",
		"visual_features": {
			"body_type": "female_adult",
			"clothing": "contemporary_streetwear"
		},
		"dialogue": {
			"greeting": "You looking for work? I got something for you.",
			"first_mission": "hoe_role_intro"
		}
	}
}