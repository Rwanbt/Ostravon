extends SceneTree
const Volume=preload("res://systems/lighting/cinematic_cloud_volume.gd")

func _initialize()->void:
	var a:=Volume.generate()
	var b:=Volume.generate()
	var hash_a:=HashingContext.new()
	var hash_b:=HashingContext.new()
	hash_a.start(HashingContext.HASH_SHA256)
	hash_b.start(HashingContext.HASH_SHA256)
	var valid:=a.size()==Volume.SIZE and b.size()==Volume.SIZE
	var min_value:=255
	var max_value:=0
	for i in a.size():
		valid=valid and a[i].get_format()==Image.FORMAT_R8 and a[i].get_size()==Vector2i(Volume.SIZE,Volume.SIZE)
		var data:=a[i].get_data()
		hash_a.update(data)
		hash_b.update(b[i].get_data())
		for v in data:
			min_value=mini(min_value,v)
			max_value=maxi(max_value,v)
	var hash:=hash_a.finish().hex_encode()
	valid=valid and hash==hash_b.finish().hex_encode() and max_value-min_value>100
	valid=valid and a[0].get_data()!=a[Volume.SIZE/2].get_data()
	var rng:=RandomNumberGenerator.new()
	rng.seed=42
	var lattice:=PackedFloat32Array()
	for i in 64: lattice.append(rng.randf())
	var p:=Vector3(0.13,0.27,0.72)
	var sample:=Volume._sample(lattice,4,p)
	for axis in [Vector3.RIGHT,Vector3.UP,Vector3.BACK]:
		valid=valid and absf(Volume._sample(lattice,4,p+axis)-sample)<0.00001
	print("CLOUD VOLUME ",valid," R8 bytes=",Volume.SIZE*Volume.SIZE*Volume.SIZE," range=",min_value,"..",max_value," sha256=",hash)
	print("Cloud volume: %d passed, %d failed" % [int(valid),int(not valid)])
	quit(0 if valid else 1)
