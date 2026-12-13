extends SceneTree
## Exercise the fail-closed geometry guard without a costly dense groom.
const Transport = preload("res://systems/character/groom/curves/reference_sheet_transport.gd")

class PlaneSurface extends RefCounted:
	var queries: int = 0
	var block_all: bool = false
	func prepare_contacts() -> bool:
		return true
	func segment_contact(a: Vector3,b: Vector3) -> Dictionary:
		queries+=1
		if block_all:
			return {"point":a.lerp(b,0.5)}
		# Exact interior crossing of x=0, in either direction.
		if a.x*b.x<0.0:
			return {"point": a.lerp(b, a.x/(a.x-b.x))}
		return {}

var checks: int = 0
var failures: int = 0

func _initialize() -> void:
	var surface := PlaneSurface.new()
	var a := PackedVector3Array([Vector3(0.01,0.04,0),Vector3(0.01,0.03,0),Vector3(0.01,0.02,0),Vector3(0.01,0.01,0)])
	var b := a.duplicate()
	_expect(Transport.accepts_deformation(a,b,surface) and surface.queries==0,"Identity performs no contact queries")
	b[2].x=0.005
	b[3].x=0.005
	_expect(Transport.accepts_deformation(a,b,surface),"Safe horizontal relocation")
	b[2].x=-0.005
	_expect(not Transport.accepts_deformation(a,b,surface),"Changed first movable edge crossing rejected")
	b=a.duplicate()
	b[2].x=0.005
	b[3].x=-0.005
	_expect(not Transport.accepts_deformation(a,b,surface),"Changed lower edge crossing rejected")
	var old := PackedVector3Array([Vector3(0.01,0.04,0),Vector3(0.01,0.03,0),Vector3(-0.005,0.02,0),Vector3(-0.005,0.01,0)])
	b=old.duplicate()
	b[2].x=0.005
	b[3].x=0.005
	_expect(not Transport.accepts_deformation(old,b,surface),"Endpoint displacement through surface rejected even when final edges are clear")
	b=a.duplicate()
	b[0].x+=0.001
	_expect(not Transport.accepts_deformation(a,b,surface),"Root immutable")
	b=a.duplicate()
	b[1].x+=0.001
	_expect(not Transport.accepts_deformation(a,b,surface),"First edge immutable")
	b=a.duplicate()
	b[2].x=NAN
	_expect(not Transport.accepts_deformation(a,b,surface),"Nonfinite proposal rejected")
	_expect(not Transport.accepts_deformation(a,PackedVector3Array(),surface),"Topology mismatch rejected")
	_expect(not Transport.accepts_deformation(a,a,null),"No surface cannot approve")
	_expect(Transport.apply({}, {}, PackedVector3Array(), PackedVector3Array(), {},surface).is_empty(),"Invalid population fails closed")
	_test_interpolation(surface)
	print("Human groom reference sheet transport: %d passed, %d failed" % [checks-failures,failures])
	quit(0 if failures==0 else 1)

## A complete synthetic follicle domain, two compatible nearby guides and
## a single daughter fibre. Tests accounting and whole-curve rollback.
func _test_interpolation(surface: PlaneSurface) -> void:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var guides: Dictionary = {}
	for id: int in 768:
		var root: Vector3 = Vector3(-1.0,0.4,1.0+id*0.05)
		if id==0:
			root=Vector3(0.10,0.4,0)
		elif id==1:
			root=Vector3(0.11,0.4,0)
		positions.append(root)
		normals.append(Vector3.UP)
		var tail: Vector3 = root+Vector3(0.012 if id==1 else 0.0,-0.35,0)
		guides[id]=PackedVector3Array([root,tail])
	var line := PackedVector3Array()
	for i: int in 16:
		line.append(Vector3(0.104,0.4-i*0.02,0))
	var source: Dictionary = {"curves":{0:line},"parents":{0:0},"omitted":0,"attached":0,"width_scales":{0:1.0}}
	var samples: Dictionary = {"normals":PackedVector3Array([Vector3.UP])}
	var candidate: Dictionary = Transport.apply(source,samples,positions,normals,guides,surface)
	if not _expect(not candidate.is_empty(),"Complete synthetic interpolation"):
		return
	_expect(candidate.sheet_changed==1 and candidate.sheet_collision_refused==0,"One compatible daughter moved")
	_expect(source.curves[0]==line and source.parents==candidate.parents and source.width_scales==candidate.width_scales,"Original input and metadata untouched")
	var moved: PackedVector3Array = candidate.curves[0]
	_expect(moved[0]==line[0] and moved[1]==line[1],"Exact root and first edge after interpolation")
	_expect(is_equal_approx(moved[15].x-moved[14].x,line[15].x-line[14].x),"Released tail edge preserved")
	surface.block_all=true
	var refused: Dictionary = Transport.apply(source,samples,positions,normals,guides,surface)
	surface.block_all=false
	_expect(not refused.is_empty() and refused.sheet_changed==0 and refused.sheet_collision_refused==1 and refused.curves[0]==line,"Collision rolls back the complete fibre")
	_expect(Transport.apply(source,samples,positions,normals,guides,surface,NAN).is_empty(),"Reject nonfinite strength")

func _expect(ok: bool,message: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",message)
	return ok
