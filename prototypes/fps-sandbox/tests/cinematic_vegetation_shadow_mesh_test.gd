extends SceneTree
const Shadow=preload("res://tests/fixtures/vegetation_shadow_lod.gd")
const Details=preload("res://labs/material_lab/cinematic_landscape_details.gd")
const Lod=preload("res://systems/lighting/cinematic_vegetation_lod.gd")
func _initialize()->void:
	var checks:=0
	var failed:=0
	for species in 3:
		for fine in [true,false]:
			var mesh:=Details._meadow_mesh(species,fine)
			var proxy:=Shadow.simplify(mesh,species,fine)
			var ok:=proxy!=null and Lod.triangles(proxy)<Lod.triangles(mesh) and mesh.get_aabb().grow(0.0001).encloses(proxy.get_aabb())
			checks+=1
			failed+=int(not ok)
			if proxy!=null: print("SHADOW MESH ",species," ",fine," ",Lod.triangles(mesh)," -> ",Lod.triangles(proxy))
			var valid:=true
			if proxy!=null:
				var verts:PackedVector3Array=proxy.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				for i in range(0,verts.size(),3): valid=valid and verts[i].is_finite() and (verts[i+1]-verts[i]).cross(verts[i+2]-verts[i]).length_squared()>1e-14
			checks+=1
			failed+=int(not valid)
			# The proxy has to retain the source blade roots and seed heads,
			# rather than merely fit inside the original bounds.
			var roots_ok:=proxy!=null
			if proxy!=null:
				var source:PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var dest:PackedVector3Array=proxy.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var blades:int=[10,8,11][species] if fine else [6,5,7][species]
				var stride:=36 if fine else 12
				var a:=0
				var b:=0
				for blade in blades:
					roots_ok=roots_ok and source[a].is_equal_approx(dest[b]) and source[a+(8 if fine else 2)].is_equal_approx(dest[b+2])
					a+=stride
					b+=9
					if fine and species==1 and blade<2:
						for j in 15: roots_ok=roots_ok and source[a+j].is_equal_approx(dest[b+j])
						a+=15
						b+=15
			checks+=1
			failed+=int(not roots_ok)
	checks+=1
	failed+=int(Shadow.simplify(Details._meadow_mesh(3,true),3,true)!=null)
	print("Vegetation shadow mesh: %d passed, %d failed"%[checks-failed,failed])
	quit(int(failed>0))
