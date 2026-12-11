extends RefCounted
## Starting recipes only; every value remains independently editable.
const Style = preload("res://systems/character/groom/data/human_hair_style.gd")
const PRESETS: Dictionary = {
	"Hair": {
		"Bald": {"hair_density":0.0},
		"Buzz cut": {"hair_density":1.0,"hair_length":0.006,"side_length":0.95,"hair_volume":0.1},
		"Crew cut": {"hair_density":1.0,"hair_length":0.035,"side_length":0.25,"hair_fade":0.9,"hair_fade_height":0.45,"hair_front_length":1.4,"hair_spike":0.25},
		"Undercut / swept back": {"hair_density":1.0,"hair_length":0.095,"side_length":0.1,"hair_fade":1.0,"hair_fade_height":0.85,"hair_back_sweep":1.0,"hair_volume":0.45},
		"Side part": {"hair_density":1.0,"hair_length":0.07,"side_length":0.45,"hair_part":-0.8,"hair_sweep":0.95,"hair_volume":0.32},
		"Fringe": {"hair_density":1.0,"hair_face_drape":0.55,"hair_length":0.055,"hair_front_length":1.3,"hair_fringe":1.0,"hair_fringe_sweep":0.55,"side_length":0.4},
		"Mohawk": {"hair_density":1.0,"hair_length":0.10,"hair_strip":1.0,"hair_strip_width":0.3,"hair_spike":1.0,"side_length":1.0},
		"Curly crop": {"hair_density":1.0,"hair_type":5,"hair_length":0.075,"hair_curl":1.0,"hair_volume":0.7,"hair_spike":0.3,"side_length":0.5},
		"Long hair": {"hair_density":1.0,"hair_length":0.24,"side_length":1.0,"hair_back_length":1.3,"hair_volume":0.18,"hair_curl":0.05},
		"Receding hairline": {"hair_density":0.75,"hair_length":0.045,"hairline":0.65,"temple_recession":1.0},
	},
	"Beard": {
		"Clean shaven": {"beard_density":0.0},
		"Stubble": {"beard_density":1.0,"beard_length":0.003,"beard_cheek":1.0,"beard_sideburn":1.0},
		"Full beard": {"beard_density":1.0,"beard_length":0.035,"beard_cheek":1.0,"beard_sideburn":1.0},
		"Short boxed beard": {"beard_density":1.0,"beard_length":0.018,"beard_cheek_line":0.65,"beard_neck_line":0.15,"beard_sideburn":0.9},
		"Goatee": {"beard_density":1.0,"beard_length":0.035,"beard_goatee":1.0,"beard_width":0.5},
		"Pointed beard": {"beard_density":1.0,"beard_length":0.045,"beard_point":1.0,"beard_chin_length":1.4,"beard_side_length":0.7},
		"Chin patch": {"beard_density":1.0,"beard_length":0.013,"beard_soul_patch":1.0,"beard_width":0.4},
	},
	"Moustache": {
		"Clean shaven": {"moustache_density":0.0},
		"Pencil": {"moustache_density":0.65,"moustache_length":0.005,"moustache_thickness":0.6,"moustache_width":0.8},
		"Chevron": {"moustache_density":1.0,"moustache_length":0.019,"moustache_thickness":1.4,"moustache_sweep":0.2},
		"Handlebar": {"moustache_density":1.0,"moustache_length":0.021,"moustache_sweep":1.0,"moustache_tip_length":2.1,"moustache_tip_lift":0.95},
		"Split moustache": {"moustache_density":1.0,"moustache_length":0.019,"moustache_center_gap":0.65,"moustache_sweep":0.8},
		"Downturned": {"moustache_density":1.0,"moustache_length":0.023,"moustache_tip_length":1.6,"moustache_tip_lift":-0.75},
	},
}

static func apply(style: RefCounted, region: String, name: String) -> bool:
	if not PRESETS.has(region) or not PRESETS[region].has(name):
		return false
	var prefix: String = region.to_lower()+"_"
	var zone: int = ["Hair","Beard","Moustache"].find(region)
	for i: int in range(style.strokes.size()-1,-1,-1):
		var root: int = int(style.strokes[i][0])
		if (0 if root<2200 else 1 if root<3200 else 2)==zone:
			style.strokes.remove_at(i)
	for key: String in Style.RANGES:
		if (key.begins_with(prefix) or (region=="Hair" and key in ["hairline","side_length","temple_recession"])) and not key.ends_with("_grey") and key!="hair_roughness" and not key.ends_with("_type") and not key.ends_with("_weight") and not key.ends_with("_gravity") and not key.ends_with("_stiffness") and key not in ["hair_curl_scale","hair_clump","hair_frizz"]:
			style.set_value(key,Style.RANGES[key].z)
	for key: String in PRESETS[region][name]:
		if not style.set_value(key,PRESETS[region][name][key]):
			return false
	return true
