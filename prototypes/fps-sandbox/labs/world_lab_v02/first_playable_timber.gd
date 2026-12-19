extends RefCounted

# Solo pilot, selected from placement_manifest_v02. Preserve original timber
# ordering so existing stock instance ids stay unchanged. No duplicate meshes.
const CONTRACTS := ["ostravon-pine", "ostravon-pin-eleve", "ostravon-pin-trapu"]
const TREES := {
	"pine_203": 2,
	"pine_104": 2,
	"pine_330": 2,
	"pine_090": 2,
	"pine_332": 2,
	"pine_103": 2,
	"pine_125": 2,
	"pine_057": 2,
	"pine_285": 2,
	"pine_178": 1,
	"pine_316": 2,
	"pine_105": 2,
	"pine_368": 1,
	"pine_196": 2,
	"pine_182": 0,
	"pine_374": 1,
	"pine_197": 1,
	"pine_208": 2,
	"pine_222": 1,
	"pine_143": 2,
	"pine_230": 2,
	"pine_286": 2,
	"pine_331": 0,
	"pine_135": 2,
	"pine_323": 0,
	"pine_278": 2,
	"pine_020": 1,
	"pine_292": 0,
	"pine_267": 2,
	"pine_348": 1,
	"pine_033": 2,
	"pine_307": 2,
	"pine_034": 0,
	"pine_350": 1,
	"pine_086": 2,
	"pine_167": 2,
	"pine_253": 0,
	"pine_351": 2,
	"pine_219": 1,
	"pine_199": 0,
	"pine_011": 1,
	"pine_109": 1,
}


static func prepare(placements: Array) -> Array:
	var result := []
	var extra := []
	for entry: Dictionary in placements:
		var id := str(entry.get("id", ""))
		if entry.get("kind") != "pine" or not TREES.has(id):
			result.append(entry)
			continue
		var tree := entry.duplicate(true)
		tree["kind"] = "timber"
		tree["tree_contract"] = CONTRACTS[TREES[id]]
		tree["scale"] = 1.0
		var point: Array = entry["position"].duplicate()
		point[1] = entry["center_height"]
		tree["position"] = point
		extra.append(tree)
	result.append_array(extra)
	return result
