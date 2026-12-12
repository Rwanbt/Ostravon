extends SceneTree
## Explicit local integration test of real staged artistic revisions.
## Not a CI fixture and does not create source assets.
const TARGETS := {
	"brick_red": "artisticrgb_e5aa3e4a1985",
	"cobble_stone": "artisticrgb_07ce29d93189",
	"plaster_aged": "artisticrgb_56fe6e8bb066",
	"carbon_composite": "artisticrgb_d3879b63df1d",
	"fabric_technical": "artisticrgb_92490837c5e9",
}
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	checks += 1
	failures += int(not condition)
	print(("PASS " if condition else "FAIL ") + message)

func _run() -> void:
	for key: String in TARGETS:
		var root := GeneratedPlasterPreview.SOURCE_ROOT.path_join(key)
		var rev: String = TARGETS[key]
		var parent_rev: String = GeneratedPlasterPreview.ARTISTIC_PARENTS[key][0]
		var parent := GeneratedPlasterPreview.new()
		var child := GeneratedPlasterPreview.new()
		_expect(rev in GeneratedPlasterPreview.available(root),key + " discovered")
		var parent_ok := parent.load_candidate(parent_rev,root,StringName(key)) == OK
		var child_ok := child.load_candidate(rev,root,StringName(key)) == OK
		_expect(parent_ok,key + " parent loads " + parent.last_error)
		_expect(child_ok,key + " child loads " + child.last_error)
		if not parent_ok or not child_ok:
			continue
		_expect(child.source_sha == parent.source_sha and child.runtime_size == parent.runtime_size and child.is_relief_study == parent.is_relief_study and child.has_microdetail == parent.has_microdetail,key + " inherited identity/relief")
		_expect(child.material.uv1_scale == parent.material.uv1_scale and child.material.uv1_triplanar == parent.material.uv1_triplanar,key + " metric mapping preserved")
		_expect(child.material.normal_texture.get_image().get_data() == parent.material.normal_texture.get_image().get_data(),key + " normal byte-identical")
		_expect(child.material.orm_texture.get_image().get_data() == parent.material.orm_texture.get_image().get_data(),key + " ORM byte-identical")
		_expect(child.depth.get_image().get_data() == parent.depth.get_image().get_data(),key + " depth byte-identical")
		_expect(child.material.albedo_texture.get_image().get_data() != parent.material.albedo_texture.get_image().get_data(),key + " actual albedo changed")
		_expect(child.material.albedo_texture.get_image().has_mipmaps(),key + " mipmaps")
		_expect(child.load_candidate(rev,root,&"steel_plate") != OK and child.material == null,key + " wrong ID rejected and previous material cleared")
	print("ARTISTIC RGB ACTUAL: ",checks-failures,"/",checks)
	quit(int(failures>0))
