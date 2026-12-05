# VehicleBuilder.gd
class_name VehicleBuilder
extends RefCounted

static func build_pickup_bed(vehicle: Dictionary) -> Dictionary:
	return {"bed_type": "pickup", "vehicle": vehicle}

static func build_suv_roofline(vehicle: Dictionary) -> Dictionary:
	return {"roofline": "suv", "vehicle": vehicle}

static func build_supercar_proportions(vehicle: Dictionary) -> Dictionary:
	return {"proportions": "low_slung_exotic", "vehicle": vehicle}
