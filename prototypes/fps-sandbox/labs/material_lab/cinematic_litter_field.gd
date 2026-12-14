extends RefCounted
## One-metre texels, generated from actual accepted dressing transforms.
## R: plant-derived litter potential; G: sheltered rock margins.
const SIZE:=512
const HALF:=256.0
var _plant:=PackedFloat32Array()
var _rock:=PackedFloat32Array()
var plant_sources:=0
var rock_sources:=0

func _init()->void:
	_plant.resize(SIZE*SIZE)
	_rock.resize(SIZE*SIZE)

func add_batch(transforms:Array[Transform3D],kind:int)->void:
	for t in transforms:
		var p:=t.origin
		var c:=Vector2i(floori(p.x+HALF),floori(p.z+HALF))
		if c.x<1 or c.y<1 or c.x>=SIZE-1 or c.y>=SIZE-1: continue
		var radius:=1 if kind==0 else 2
		var weight:=0.20 if kind==0 else (0.65 if kind==1 else 0.58)
		if kind==2: rock_sources+=1
		else: plant_sources+=1
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				var q:=c+Vector2i(x,y)
				if q.x<0 or q.y<0 or q.x>=SIZE or q.y>=SIZE: continue
				var falloff:=maxf(0.0,1.0-Vector2(x,y).length()/float(radius+1))
				var index:=q.y*SIZE+q.x
				if kind==2: _rock[index]+=weight*falloff
				else: _plant[index]+=weight*falloff

func image()->Image:
	var bytes:=PackedByteArray()
	bytes.resize(SIZE*SIZE*2)
	for y in SIZE:
		for x in SIZE:
			var i:=y*SIZE+x
			var p:=Vector2(float(x)+0.5-HALF,float(y)+0.5-HALF)
			var outside:=(p.abs()-Vector2(10.0,13.0)).max(Vector2.ZERO).length()
			var edge:=minf(minf(float(x),float(y)),minf(float(SIZE-1-x),float(SIZE-1-y)))
			var mask:=smoothstep(1.0,5.0,outside)*smoothstep(1.0,8.0,edge)
			bytes[2*i]=roundi(255.0*mask*clampf(_plant[i],0.0,1.0))
			bytes[2*i+1]=roundi(255.0*mask*clampf(_rock[i],0.0,1.0))
	var result:=Image.create_from_data(SIZE,SIZE,false,Image.FORMAT_RG8,bytes)
	result.generate_mipmaps()
	return result
