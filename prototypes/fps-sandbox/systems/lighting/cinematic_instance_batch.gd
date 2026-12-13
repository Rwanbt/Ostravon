extends RefCounted
## MultiMesh transforms are 12 float32 values in 3D without color/custom data.
## The shaders use INSTANCE_ID to place instances; preserve identity transforms.
static func resize(mesh:MultiMesh,capacity:int)->bool:
	if mesh==null or capacity<0 or mesh.transform_format!=MultiMesh.TRANSFORM_3D or mesh.use_colors or mesh.use_custom_data: return false
	if mesh.instance_count==capacity: return true
	mesh.visible_instance_count=0
	mesh.instance_count=capacity
	if capacity>0:
		var buffer:=PackedFloat32Array()
		buffer.resize(capacity*12)
		for i in capacity:
			buffer[i*12]=1.0
			buffer[i*12+5]=1.0
			buffer[i*12+10]=1.0
		mesh.buffer=buffer
	return true
