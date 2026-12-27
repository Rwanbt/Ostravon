extends RefCounted
## Humanoit src/hair-studio/curves.js:accentMask and paint-selection.js:plan.
## Adapted to sparse Ostravon IDs and multiple colors. MIT notice and revision
## in humanoit_root_pigment.gdshaderinc. Preview state only.
const WIDTH := 512
var _colors: Dictionary[int,Color] = {}

func paint(ids: Array[int], pigment: Color, strength: float, erase: bool) -> void:
	if not is_finite(strength) or strength<=0.0 or strength>1.0:
		return
	var goal := 0.0 if erase else 1.0
	for id: int in ids:
		var value := _colors.get(id,Color.TRANSPARENT) as Color
		if not erase:
			value = Color(pigment,value.a)
		value.a += (goal-value.a)*strength
		if value.a==0.0:
			_colors.erase(id)
		else:
			_colors[id] = value

func clear() -> void:
	_colors.clear()

func bind(materials: Array[ShaderMaterial], source: Dictionary, expansion: RefCounted) -> int:
	var texture: ImageTexture
	var matches := 0
	if not _colors.is_empty() and not source.is_empty() and not source.parents.is_empty():
		var height := ceili((float(source.parents.keys().max())+1.0)/WIDTH)
		var image := Image.create_empty(WIDTH,height*2,false,Image.FORMAT_RGBAF)
		for id: int in source.parents:
			var guide: int = expansion.parent_of(source.parents[id])
			if not _colors.has(guide):
				continue
			var points: PackedVector3Array = source.curves[id]
			var length_m := 0.0
			for i in range(1,points.size()):
				length_m += points[i].distance_to(points[i-1])
			# Ribbon knots hold normalized rest arc. Keep physical span per fiber.
			image.set_pixel(id%WIDTH,id/WIDTH,_colors[guide].srgb_to_linear())
			image.set_pixel(id%WIDTH,height+id/WIDTH,Color(length_m,guide,0,0))
			matches += 1
		if matches>0:
			texture = ImageTexture.create_from_image(image)
	for material in materials:
		material.set_shader_parameter("studio_tint_enabled",texture!=null)
		material.set_shader_parameter("studio_tint_map",texture)
	return matches
