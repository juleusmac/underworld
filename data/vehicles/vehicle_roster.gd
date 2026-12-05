# ==============================================================================
# VehicleRoster.gd
# Place in your Godot 4.x project folder alongside VehicleBuilder.gd
# ==============================================================================

class_name VehicleRoster
extends RefCounted

const VEHICLES: Dictionary = {
	"vespera_senator_77": {
		"id": "001",
		"display_name": "1977 Vespera Senator",
		"category": "luxury_sedan",
		"doors": 4,
		"dimensions_m": Vector3(2.05, 1.42, 5.65),
		"wheelbase_m": 3.25,
		"ride_height_m": 0.18,
		"colors": {
			"primary_body": Color("#4A121E"),
			"secondary_roof": Color("#E8DEC8"),
			"interior": Color("#5C1E28"),
			"trim": Color("#D8DCE0")
		},
		"visual_features": {
			"body_style": "massive_long_hood_luxury_yacht",
			"roof_type": "padded_vinyl_half_top",
			"grille": "wide_vertical_chrome_waterfall",
			"headlights": "quad_rectangular_chrome_bezel",
			"rear_fender_skirts": true,
			"wheel_style": "wire_hubcaps_with_wide_whitewalls",
			"body_damage_or_wear": "clean_classic"
		},
		"handling": {
			"top_speed_mph": 108.0,
			"acceleration": 5.2,
			"handling_grip": 0.62,
			"suspension_stiffness": 18.0,
			"mass_kg": 2150.0
		}
	},

	"halcyon_crest_64": {
		"id": "002",
		"display_name": "1964 Halcyon Crest",
		"category": "convertible_lowrider",
		"doors": 2,
		"dimensions_m": Vector3(1.98, 1.24, 5.35),
		"wheelbase_m": 3.02,
		"ride_height_m": 0.10,
		"colors": {
			"primary_body": Color("#D95A16"),
			"secondary_roof": Color("#EFE6D5"),
			"pinstripe": Color("#D4AF37"),
			"interior": Color("#EFE6D5"),
			"trim": Color("#E2E6EA")
		},
		"visual_features": {
			"body_style": "sleek_low_horizontal_chrome_spear",
			"roof_type": "open_top_convertible",
			"grille": "full_width_horizontal_chrome_bar",
			"headlights": "quad_round_chrome_bezels",
			"rear_fender_skirts": false,
			"wheel_style": "13_inch_chrome_multi_spoke_wire_wheels_whitewalls",
			"hydraulics_capable": true,
			"body_damage_or_wear": "show_car_gloss"
		},
		"handling": {
			"top_speed_mph": 102.0,
			"acceleration": 5.6,
			"handling_grip": 0.68,
			"suspension_stiffness": 22.0,
			"mass_kg": 1780.0
		}
	},

	"bayshore_warden_86": {
		"id": "003",
		"display_name": "1986 Bayshore Warden",
		"category": "street_cruiser_sedan",
		"doors": 4,
		"dimensions_m": Vector3(1.94, 1.44, 5.38),
		"wheelbase_m": 2.95,
		"ride_height_m": 0.17,
		"colors": {
			"primary_body": Color("#4E6882"),
			"secondary_roof": Color("#4E6882"),
			"interior": Color("#2E3842"),
			"trim": Color("#CFD4D9")
		},
		"visual_features": {
			"body_style": "crisp_boxy_full_size_sedan",
			"roof_type": "upright_formal_greenhouse",
			"grille": "chrome_egg_crate_rectangular",
			"headlights": "quad_rectangular",
			"window_tint_rear": 0.85,
			"wheel_style": "polished_5_spoke_deep_dish_street_wheels",
			"body_damage_or_wear": "clean_street_build"
		},
		"handling": {
			"top_speed_mph": 116.0,
			"acceleration": 6.4,
			"handling_grip": 0.74,
			"suspension_stiffness": 28.0,
			"mass_kg": 1820.0
		}
	},

	"calumet_nocturne_87": {
		"id": "004",
		"display_name": "1987 Calumet Nocturne",
		"category": "g_body_muscle_coupe",
		"doors": 2,
		"dimensions_m": Vector3(1.86, 1.35, 5.08),
		"wheelbase_m": 2.75,
		"ride_height_m": 0.14,
		"colors": {
			"primary_body": Color("#181A1D"),
			"secondary_roof": Color("#181A1D"),
			"interior": Color("#222426"),
			"trim": Color("#121315")
		},
		"visual_features": {
			"body_style": "sleek_long_hood_g_body_coupe",
			"hood_feature": "sculpted_center_power_bulge",
			"roof_type": "formal_opera_quarter_windows",
			"trunk_feature": "subtle_integrated_lip_spoiler",
			"grille": "blacked_out_split_grille",
			"headlights": "quad_rectangular_dark_bezels",
			"wheel_style": "dark_mesh_basketweave_rims_wide_rear_tires",
			"body_damage_or_wear": "clean_menacing_gloss"
		},
		"handling": {
			"top_speed_mph": 134.0,
			"acceleration": 8.3,
			"handling_grip": 0.81,
			"suspension_stiffness": 34.0,
			"mass_kg": 1610.0
		}
	},

	"lakeshore_timberline_73": {
		"id": "005",
		"display_name": "1973 Lakeshore Timberline",
		"category": "station_wagon",
		"doors": 4,
		"dimensions_m": Vector3(2.02, 1.48, 5.58),
		"wheelbase_m": 3.18,
		"ride_height_m": 0.19,
		"colors": {
			"primary_body": Color("#7A8B74"),
			"wood_paneling": Color("#6B4226"),
			"wood_trim": Color("#C2A67E"),
			"interior": Color("#5A5243"),
			"trim": Color("#C8CCD0")
		},
		"visual_features": {
			"body_style": "long_roof_family_station_wagon",
			"side_paneling": "walnut_faux_woodgrain_doors_and_quarters",
			"roof_feature": "chrome_luggage_roof_rack",
			"grille": "wide_chrome_crosshatch",
			"headlights": "quad_round_chrome_bezels",
			"wheel_style": "classic_chrome_dish_hubcaps_thin_whitewalls",
			"body_damage_or_wear": "slightly_weathered_patina"
		},
		"handling": {
			"top_speed_mph": 100.0,
			"acceleration": 4.9,
			"handling_grip": 0.64,
			"suspension_stiffness": 20.0,
			"mass_kg": 2100.0
		}
	},

	"foundry_380_92": {
		"id": "006",
		"display_name": "1992 Foundry 380",
		"category": "commuter_beater_sedan",
		"doors": 4,
		"dimensions_m": Vector3(1.76, 1.38, 4.68),
		"wheelbase_m": 2.62,
		"ride_height_m": 0.16,
		"colors": {
			"primary_body": Color("#C8B594"),
			"mismatched_panel": Color("#6E7275"),
			"bumper_strips": Color("#242526"),
			"interior": Color("#5C564E"),
			"trim": Color("#2E3033")
		},
		"visual_features": {
			"body_style": "rounded_box_early_90s_compact_sedan",
			"mismatched_parts": "front_left_fender_matte_gray_primer",
			"clearcoat_peel": true,
			"grille": "narrow_body_color_slotted",
			"headlights": "flush_rectangular_slightly_yellowed_plastic",
			"wheel_style": "3_silver_plastic_hubcaps_1_front_left_exposed_black_steelie",
			"body_damage_or_wear": "sun_faded_daily_beater"
		},
		"handling": {
			"top_speed_mph": 106.0,
			"acceleration": 5.8,
			"handling_grip": 0.72,
			"suspension_stiffness": 24.0,
			"mass_kg": 1340.0
		}
	}
}