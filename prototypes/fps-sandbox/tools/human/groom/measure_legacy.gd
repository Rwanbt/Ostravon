extends SceneTree
const DNA=preload('res://systems/character/human_dna.gd')
const Roots=preload('res://systems/character/groom/legacy/hair_roots.gd')
const Builder=preload('res://systems/character/groom/legacy/human_hair_mesh.gd')
func _initialize():
 var dna=DNA.new(); var r=Roots.shared(); var b=Builder.new(); var d=r.deform(dna.morphs)
 for scenario in ['default','long','sculpt','brush','drape']:
  dna=DNA.new(); var s=dna.hair
  s.set_value('hair_density',1.0)
  if scenario!='default': s.set_value('hair_length',0.20)
  if scenario=='sculpt':
   s.set_value('hair_sculpt_front_mid_z',0.08); s.set_value('hair_sculpt_front_tip_x',0.12); s.set_value('hair_sculpt_front_tip_y',-0.09)
  if scenario=='brush': s.add_stroke([500,0.07,0.12,-0.05,0.07,0])
  if scenario=='drape': s.set_value('hair_face_drape',1.0)
  var result=b.build(0,r,d,s); var v=result.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]; var n=int(result.segments); var stride=4*(n+1); var max_angle=0.0; var sharp=0; var stretched=0; var flipped=0; var max_ratio=0.0
  for i in range(0,v.size(),stride):
   var lengths=PackedFloat32Array(); var local_max=0.0; var flip=false
   for j in range(1,n):
    var a=(v[i+2*(j-1)]+v[i+2*(j-1)+1])*0.5; var p=(v[i+2*j]+v[i+2*j+1])*0.5; var q=(v[i+2*(j+1)]+v[i+2*(j+1)+1])*0.5
    if (p-a).length()>0.00001 and (q-p).length()>0.00001: local_max=maxf(local_max,rad_to_deg((p-a).angle_to(q-p)))
    var side=(v[i+2*j+1]-v[i+2*j]).normalized(); var prev=(v[i+2*(j-1)+1]-v[i+2*(j-1)]).normalized()
    if side.dot(prev)<0: flip=true
    lengths.append((p-a).length())
   if local_max>=80: sharp+=1
   if flip: flipped+=1
   max_angle=maxf(max_angle,local_max)
   var lo=INF; var hi=0.0
   for l in lengths:
    lo=minf(lo,l); hi=maxf(hi,l)
   var ratio=hi/maxf(lo,0.000001); max_ratio=maxf(max_ratio,ratio)
   if ratio>4: stretched+=1
  var min_front_y=INF; var max_front_z=-INF
  for id in result.pick_ids:
   var p=r.base_positions[id]
   if absf(p.x)<0.035 and p.z>0.10: min_front_y=minf(min_front_y,p.y);max_front_z=maxf(max_front_z,p.z)
  print(scenario,' roots=',result.roots,' >=80deg=',sharp,' card orientation reversals=',flipped,' segment ratio >4=',stretched,' max turn=',snappedf(max_angle,0.1),' max ratio=',snappedf(max_ratio,0.1),' front root minY=',min_front_y,' maxZ=',max_front_z)
 quit()
