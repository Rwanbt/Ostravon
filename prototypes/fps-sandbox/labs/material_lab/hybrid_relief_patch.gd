class_name HybridReliefPatch
extends Node3D
## Single bounded tile, visual-only. The full tangent-space normal map
## supplies the shading slope once; displaced vertices retain a planar frame.
## No collision. Optional spatial morph and residual POM are experimental.

const ADAPTIVE := preload("res://labs/material_lab/adaptive_relief_mesh.gd")
const PROGRESSIVE_SHADER := preload("res://labs/material_lab/hybrid_progressive.gdshader")
const TILE_M := 1.6
const MORPH_NEAR := 1.4
const MORPH_FAR := 2.2
const NEAR_ENTER := 1.4
const NEAR_EXIT := 1.8
const FAR_ENTER := 12.5
const FAR_EXIT := 11.5
enum Detail { GEOMETRY, PARALLAX, NORMAL }
var current_detail := Detail.PARALLAX
var geometry_node: MeshInstance3D
var flat_node: MeshInstance3D
var native_material: ORMMaterial3D
var parallax_material: ShaderMaterial
var segments := 0
var progressive_material: ShaderMaterial
var progressive_active := false
var progressive_min_distance := 0.0


static func sample_depth(image: Image, u: float, v: float) -> float:
	# Pixel-centre texture convention, periodic bilinear sampling.
	var w := image.get_width()
	var h := image.get_height()
	var x := u * w - 0.5
	var y := v * h - 0.5
	var ix := floori(x)
	var iy := floori(y)
	var fx := x - ix
	var fy := y - iy
	var a := lerpf(image.get_pixel(posmod(ix,w),posmod(iy,h)).r,
		image.get_pixel(posmod(ix+1,w),posmod(iy,h)).r,fx)
	var b := lerpf(image.get_pixel(posmod(ix,w),posmod(iy+1,h)).r,
		image.get_pixel(posmod(ix+1,w),posmod(iy+1,h)).r,fx)
	return lerpf(a,b,fy)


static func mesh_from_depth(image: Image, relief_m: float, count: int) -> ArrayMesh:
	if image == null or image.is_empty() or image.is_compressed() \
			or image.get_width() != image.get_height() or image.get_width() not in [1024,2048] \
			or not is_finite(relief_m) or relief_m <= 0.0 or relief_m > 0.025 or count not in [128,256]:
		return null
	var stride := count + 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	vertices.resize(stride*stride)
	normals.resize(vertices.size())
	tangents.resize(vertices.size()*4)
	uv.resize(vertices.size())
	indices.resize(count*count*6)
	for y in stride:
		for x in stride:
			var i := y*stride+x
			var u := float(x)/count
			var v := float(y)/count
			var d := sample_depth(image,u,v)
			vertices[i] = Vector3((u-0.5)*TILE_M,-d*relief_m,(v-0.5)*TILE_M)
			normals[i] = Vector3.UP
			tangents[i*4] = 1.0
			tangents[i*4+3] = 1.0
			uv[i] = Vector2(u,v)
	for y in count:
		for x in count:
			var i := y*stride+x
			var k := (y*count+x)*6
			indices[k] = i
			indices[k+1] = i+1
			indices[k+2] = i+stride
			indices[k+3] = i+1
			indices[k+4] = i+stride+1
			indices[k+5] = i+stride
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh


static func build(review: GeneratedPlasterPreview, count: int = 256, defer_mesh: bool = false) -> HybridReliefPatch:
	if review == null or not review.is_relief_study or review.material == null or count not in [0,128,256]:
		return null
	var contract: Array = GeneratedPlasterPreview.STRUCTURED.get(str(review.material_id),[])
	if contract.is_empty():
		return null
	var mesh: ArrayMesh
	if not defer_mesh:
		mesh = build_geometry(review,count)
		if mesh == null:
			return null
	var native := MaterialVisuals.variant(review.material,TILE_M,1.0) as ORMMaterial3D
	native.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# All modes share the identical UVs and normal data; disable colour variation
	# here to make the geometric comparison meaningful.
	var pom := review.parallax(native,1.0,1.0,24,0.0,0.0,0.0)
	if pom == null:
		return null
	var patch := HybridReliefPatch.new()
	patch.segments = count
	patch.native_material = native
	patch.parallax_material = pom
	# Separate editor shader; no production shader or shared POM resource mutation.
	patch.progressive_material = ShaderMaterial.new()
	patch.progressive_material.shader = PROGRESSIVE_SHADER
	for key: StringName in [&"base_color_map",&"normal_map",&"orm_map",&"tile_scale",
			&"normal_strength",&"wetness",&"macro_strength",&"tint",&"ao_enabled",
			&"stone_variation_strength",&"depth_map",&"relief_uv",&"max_steps"]:
		patch.progressive_material.set_shader_parameter(key,pom.get_shader_parameter(key))
	patch.progressive_material.set_shader_parameter("morph_near_m",MORPH_NEAR)
	patch.progressive_material.set_shader_parameter("morph_far_m",MORPH_FAR)
	patch.geometry_node = MeshInstance3D.new()
	patch.geometry_node.mesh = mesh
	patch.geometry_node.material_override = native
	patch.add_child(patch.geometry_node)
	# Same UV frame and winding as the displaced tile, at the POM top datum.
	var flat := PlaneMesh.new()
	flat.size = Vector2(TILE_M,TILE_M)
	patch.flat_node = MeshInstance3D.new()
	patch.flat_node.mesh = flat
	patch.add_child(patch.flat_node)
	patch.set_detail(Detail.PARALLAX)
	return patch


static func build_geometry(review: GeneratedPlasterPreview,count: int) -> ArrayMesh:
	if review == null or not review.is_relief_study:
		return null
	var contract: Array = GeneratedPlasterPreview.STRUCTURED.get(str(review.material_id),[])
	if contract.is_empty():
		return null
	return ADAPTIVE.new().build(review.relief_depth_image,float(contract[3])) as ArrayMesh if count == 0 \
		else mesh_from_depth(review.relief_depth_image,float(contract[3]),count)


func set_detail(detail: Detail) -> void:
	if detail == Detail.GEOMETRY and geometry_node.mesh == null:
		detail = Detail.PARALLAX
	progressive_active = false
	current_detail = detail
	geometry_node.material_override = native_material
	geometry_node.visible = detail == Detail.GEOMETRY
	flat_node.visible = detail != Detail.GEOMETRY
	flat_node.material_override = parallax_material if detail == Detail.PARALLAX else native_material


func update_distance(distance_m: float) -> void:
	if not is_finite(distance_m) or distance_m < 0.0:
		return
	if progressive_active:
		set_detail(current_detail)
	if distance_m >= FAR_ENTER:
		set_detail(Detail.NORMAL)
	elif distance_m <= NEAR_ENTER:
		set_detail(Detail.GEOMETRY)
	elif current_detail == Detail.GEOMETRY and distance_m >= NEAR_EXIT:
		set_detail(Detail.PARALLAX)
	elif current_detail == Detail.NORMAL and distance_m <= FAR_EXIT:
		set_detail(Detail.PARALLAX)


static func morph_weight(distance_m: float) -> float:
	return 1.0-smoothstep(MORPH_NEAR,MORPH_FAR,distance_m)


func minimum_top_distance(camera_world: Vector3) -> float:
	# Exact closest point for orthogonal axes (floor, wall, rotated/scaled tile).
	# Conservative lower bound for sheared bases: never flatten too early.
	var t := global_transform
	var delta := camera_world-t.origin
	var x := t.basis.x
	var z := t.basis.z
	var xx := x.length_squared()
	var zz := z.length_squared()
	if xx < 0.000001 or zz < 0.000001 or absf(x.dot(z))>0.00001*sqrt(xx*zz):
		return maxf(0.0,delta.length()-TILE_M*0.5*(x.length()+z.length()))
	var nearest := x*clampf(delta.dot(x)/xx,-TILE_M*0.5,TILE_M*0.5) \
		+z*clampf(delta.dot(z)/zz,-TILE_M*0.5,TILE_M*0.5)
	return (delta-nearest).length()


func update_progressive(camera_world: Vector3, near_m: float = MORPH_NEAR, far_m: float = MORPH_FAR, enabled: bool = true) -> void:
	if not camera_world.is_finite() or progressive_material == null or not is_finite(near_m) \
			or not is_finite(far_m) or near_m < 0.0 or far_m <= near_m:
		return
	configure_progressive_shader(camera_world,near_m,far_m,enabled)
	apply_progressive_state(minimum_top_distance(camera_world),far_m,enabled)


func configure_progressive_shader(camera_world: Vector3,near_m: float,far_m: float,enabled: bool) -> void:
	progressive_material.set_shader_parameter("detail_camera_world",camera_world)
	progressive_material.set_shader_parameter("morph_near_m",near_m)
	progressive_material.set_shader_parameter("morph_far_m",far_m)
	progressive_material.set_shader_parameter("geometry_gain",1.0 if enabled else 0.0)


func apply_progressive_state(distance_m: float,far_m: float,enabled: bool) -> void:
	progressive_min_distance = distance_m
	if not progressive_active:
		geometry_node.material_override = progressive_material
		flat_node.material_override = progressive_material
	progressive_active = true
	# Keep geometry until every vertex is flat. Shared shader on both meshes.
	var needs_geometry := enabled and distance_m < far_m and geometry_node.mesh != null
	if geometry_node.visible != needs_geometry:
		geometry_node.visible = needs_geometry
	if flat_node.visible == needs_geometry:
		flat_node.visible = not needs_geometry
	current_detail = Detail.GEOMETRY if needs_geometry else Detail.PARALLAX
	if not needs_geometry and distance_m >= 12.0:
		current_detail = Detail.NORMAL


func triangle_count() -> int:
	return geometry_node.mesh.surface_get_array_index_len(0)/3 if current_detail == Detail.GEOMETRY else 2
