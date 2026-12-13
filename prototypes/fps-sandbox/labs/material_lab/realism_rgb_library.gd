extends RefCounted
## Local review source set only; never loads authoring originals or production masters.
const ROOT := "res://assets/materials/realism_review/"
const MANIFEST_SHA := "71a7d200c01648f07d254257118d768ad2f692fc512eb43594fbc355b8239b57"
const IDS := ["clay_plain","concrete_fine","concrete_cast","mortar_lime"]
static func load_library() -> Dictionary:
	if not OS.has_feature("editor") or FileAccess.get_sha256(ROOT+"review_manifest.json")!=MANIFEST_SHA:
		return {}
	var doc: Variant=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"review_manifest.json"))
	if not doc is Dictionary or doc.get("contract")!="realism-rgb-review-v1" or not doc.get("review_only",false) or doc.get("promotion_ready",true) or doc.get("materials",[]).size()!=4:
		return {}
	var out: Dictionary={}
	for row: Dictionary in doc["materials"]:
		var id: String=row["id"]
		if id not in IDS or out.has(id):
			return {}
		var folder:=ROOT+id+"/"
		if FileAccess.get_sha256(folder+"manifest.json")!=row["manifest_sha256"]:
			return {}
		var e: Variant=JSON.parse_string(FileAccess.get_file_as_string(folder+"manifest.json"))
		if not e is Dictionary or e.get("id")!=id or e.get("status")!="review_only" or e.get("provisional_seam_gate")!=true:
			return {}
		var maps: Dictionary={}
		for key: String in ["albedo.png","normal.png","orm.png","depth.png"]:
			if FileAccess.get_sha256(folder+key)!=e["files"][key]:
				return {}
			var t:=ResourceLoader.load(folder+key) as CompressedTexture2D
			if t==null or t.get_size()!=Vector2(1024,1024):
				return {}
			maps[key]=t
		var m:=ORMMaterial3D.new()
		m.albedo_texture=maps["albedo.png"]
		m.normal_texture=maps["normal.png"]
		m.orm_texture=maps["orm.png"]
		m.normal_enabled=true
		m.ao_enabled=true
		m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.uv1_scale=Vector3.ONE/float(e["tile_meters"][0])
		out[id]={"material":m,"depth":maps["depth.png"],"entry":e}
	return out
