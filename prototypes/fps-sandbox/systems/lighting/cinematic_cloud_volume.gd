extends RefCounted
## Deterministic periodic 3D value-noise FBM. Linear R8, no external assets.
const SIZE := 64
const SEED := 2026

static func generate(seed: int = SEED) -> Array[Image]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var lattices: Array[PackedFloat32Array] = []
	for cells in [4, 8, 16]:
		var lattice := PackedFloat32Array()
		lattice.resize(cells*cells*cells)
		for i in lattice.size(): lattice[i] = rng.randf()
		lattices.append(lattice)
	var images: Array[Image] = []
	for z in SIZE:
		var pixels := PackedByteArray()
		pixels.resize(SIZE*SIZE)
		for y in SIZE:
			for x in SIZE:
				var p := (Vector3(x,y,z)+Vector3.ONE*0.5)/float(SIZE)
				var value := 0.60*_sample(lattices[0],4,p)+0.28*_sample(lattices[1],8,p)+0.12*_sample(lattices[2],16,p)
				pixels[y*SIZE+x] = roundi(clampf(0.5+(value-0.5)*1.7,0.0,1.0)*255.0)
		images.append(Image.create_from_data(SIZE,SIZE,false,Image.FORMAT_R8,pixels))
	return images

static func _sample(lattice: PackedFloat32Array, cells: int, p: Vector3) -> float:
	var q := p*float(cells)
	var base := Vector3i(q.floor())
	var f := q-q.floor()
	f = f*f*(Vector3.ONE*3.0-f*2.0)
	var x := posmod(base.x,cells)
	var y := posmod(base.y,cells)
	var z := posmod(base.z,cells)
	var nx := (x+1)%cells
	var ny := (y+1)%cells
	var nz := (z+1)%cells
	var a := lerpf(lattice[(z*cells+y)*cells+x],lattice[(z*cells+y)*cells+nx],f.x)
	var b := lerpf(lattice[(z*cells+ny)*cells+x],lattice[(z*cells+ny)*cells+nx],f.x)
	var c := lerpf(lattice[(nz*cells+y)*cells+x],lattice[(nz*cells+y)*cells+nx],f.x)
	var d := lerpf(lattice[(nz*cells+ny)*cells+x],lattice[(nz*cells+ny)*cells+nx],f.x)
	return lerpf(lerpf(a,b,f.y),lerpf(c,d,f.y),f.z)
