extends SceneTree
const FILTER := preload("res://labs/material_lab/specular_mip_filter.gd")
var checks := 0
var failed := 0
func _initialize() -> void:
	_run.call_deferred()
func _expect(condition: bool,label: String) -> void:
	checks += 1
	failed += int(not condition)
	print("%s: %s" % ["PASS" if condition else "FAIL",label])
func _run() -> void:
	var orm := Image.create_empty(8,8,false,Image.FORMAT_RGB8)
	orm.fill(Color8(180,90,0))
	var normal := Image.create_empty(8,8,false,Image.FORMAT_RGB8)
	normal.fill(Color8(128,128,255))
	var reference := orm.duplicate() as Image
	reference.generate_mipmaps()
	var flat := FILTER.build(orm,normal)
	_expect(flat != null and flat.get_data()==reference.get_data(),"Flat normals retain the original mip chain")
	_expect(FILTER.build(null,normal)==null and FILTER.build(orm,Image.create_empty(4,4,false,Image.FORMAT_RGB8))==null,"Reject absent/mismatched map")
	for y in 8:
		for x in 8:
			normal.set_pixel(x,y,Color8(204 if (x+y)%2==0 else 51,128,230))
	var output := FILTER.build(orm,normal)
	_expect(output!=null and output.get_mipmap_count()==3,"Complete mip chain")
	if output==null:
		quit(1)
		return
	var a := reference.get_data()
	var b := output.get_data()
	_expect(a.slice(0,192)==b.slice(0,192),"Base pixels identical")
	var good := true
	var increased := 0
	for i in range(192,a.size(),3):
		good=good and a[i]==b[i] and a[i+2]==b[i+2] and b[i+1]>=a[i+1] and b[i+1]-a[i+1]<=39
		increased+=int(b[i+1]>a[i+1])
	_expect(good and increased>0,"Only roughness increases in filtered mips")
	_expect(FILTER.build(orm,normal).get_data()==b,"Deterministic output")
	_expect(not orm.has_mipmaps() and not normal.has_mipmaps(),"No source mutation")
	print("Specular mip filter: %d passed, %d failed." % [checks-failed,failed])
	quit(0 if failed==0 else 1)
