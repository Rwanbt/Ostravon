extends RefCounted

# Item icons. Original PNG art ships for the delivered catalogue items that have
# it; every other id keeps the generated vector silhouette below, so a missing or
# not-yet-imported file degrades instead of breaking the grid.

const PNG_BY_ID: Dictionary = {
	"lab_axe": "res://assets/ui/inventory/lab_axe.png",
	"lab_pickaxe": "res://assets/ui/inventory/lab_pickaxe.png",
	"lab_bandage": "res://assets/ui/inventory/lab_bandage.png",
	"lab_wood": "res://assets/ui/inventory/lab_wood.png",
	"lab_stone": "res://assets/ui/inventory/lab_stone.png",
	"lab_iron_ore": "res://assets/ui/inventory/lab_iron_ore.png",
	"primitive_branch": "res://assets/ui/inventory/primitive_branch.png",
	"primitive_fiber": "res://assets/ui/inventory/primitive_fiber.png",
	"primitive_rope": "res://assets/ui/inventory/primitive_rope.png",
	"primitive_axe": "res://assets/ui/inventory/primitive_axe.png",
	"primitive_pickaxe": "res://assets/ui/inventory/primitive_pickaxe.png",
	"primitive_bench": "res://assets/ui/inventory/primitive_bench.png",
	"primitive_bow": "res://assets/ui/inventory/primitive_bow.png",
	"primitive_arrow": "res://assets/ui/inventory/primitive_arrow.png",
}

var _cache: Dictionary[String, Texture2D] = {}


func texture(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var output := _raster(id)
	if output == null:
		output = _silhouette(id)
	if output == null:
		return null
	_cache[id] = output
	return output


func _raster(id: String) -> Texture2D:
	var path := str(PNG_BY_ID.get(id, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D


func _silhouette(id: String) -> Texture2D:
	var image := Image.new()
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="96" viewBox="0 0 128 96"><g stroke="#d5e0df" stroke-width="2" stroke-linejoin="round">' + _shape(id) + '</g></svg>'
	if image.load_svg_from_string(svg) != OK:
		return null
	return ImageTexture.create_from_image(image)


func _shape(id: String) -> String:
	match id:
		"lab_axe":
			return '<path d="M37 84L29 78 79 15 86 21Z" fill="#9c7658"/><path d="M72 12L103 17 95 39 69 29 62 20Z" fill="#9aadb3"/><path d="M95 39L103 17 110 21 102 44Z" fill="#d5dfdf"/>'
		"lab_pickaxe":
			return '<path d="M35 85L27 79 75 13 83 19Z" fill="#987455"/><path d="M32 13Q75 1 112 39L101 33 73 21 48 19Z" fill="#91a9b0"/>'
		"lab_bandage":
			return '<rect x="26" y="23" width="75" height="52" rx="8" fill="#d1c6a9"/><path d="M33 35H93M33 64H93" stroke="#9f9a85"/><path d="M58 34H68V44H78V54H68V64H58V54H48V44H58Z" fill="#a9504a" stroke="none"/>'
		"lab_shield_cell":
			return '<path d="M38 17H89L101 36V68L90 80H37L26 68V36Z" fill="#41606e"/><path d="M63 27L81 35V50Q81 65 63 72Q45 65 45 50V35Z" fill="#83c9d3"/><path d="M50 46H76M63 35V64" stroke="#e8ffff"/>'
		"lab_component":
			return '<path d="M24 28L44 15H102L108 35V75H24Z" fill="#647d82"/><rect x="40" y="32" width="42" height="29" rx="4" fill="#263a40"/><path d="M44 21V28M57 21V28M70 21V28M83 21V28M31 68H101" stroke="#c5a873" stroke-width="4"/>'
		"lab_ammo":
			return '<g fill="#a99c69"><path d="M33 70V31L41 17 49 31V70Z"/><path d="M57 70V24L65 10 73 24V70Z"/><path d="M81 70V33L89 19 97 33V70Z"/></g><path d="M32 72H50M56 72H74M80 72H98" stroke="#d1cba5" stroke-width="5"/>'
		"lab_wood":
			return '<path d="M19 54L88 18 108 31V51L40 81 19 68Z" fill="#8c674a"/><ellipse cx="33" cy="65" rx="16" ry="15" fill="#bda281"/><ellipse cx="33" cy="65" rx="9" ry="8" fill="none" stroke="#896747"/><path d="M41 49L98 25M49 60L103 38" stroke="#c4a780"/>'
		"lab_stone", "lab_iron_ore":
			return '<path d="M19 59L36 24 68 14 103 36 113 65 88 81 36 81Z" fill="#7c8b91"/><path d="M36 24L61 43 68 14 103 36 80 54 113 65M61 43L36 81M61 43L80 54 88 81" fill="none" stroke="#bdc6c7"/>'
		"lab_pistol":
			return '<path d="M20 24H107V39H66L55 76H34L42 41H20Z" fill="#647780"/><path d="M66 39L71 53H60" fill="none"/><path d="M30 29H100M38 64L54 64" stroke="#a9b8bd"/>'
		"smg":
			return '<path d="M10 31H111V43H91L82 57H65L55 73H36L42 53H20L10 46Z" fill="#647780"/><path d="M27 29H92V23H36Z" fill="#93a2a7"/><path d="M49 45H65V57H57Z" fill="#14252c"/>'
		"lab_frag_grenade":
			return '<path d="M40 34H88Q96 34 96 42V72Q96 82 86 82H42Q32 82 32 72V42Q32 34 40 34Z" fill="#63665c"/><path d="M46 30H82V38H46Z" fill="#3f423e"/><path d="M58 18H70V30H58Z" fill="#8f9490"/><path d="M70 20Q86 22 88 34L80 36Q78 28 68 28Z" fill="#a9aeaa"/><path d="M52 24Q44 30 46 38" fill="none"/><path d="M40 48H88M40 60H88" stroke="#7d8177"/>'
		"lab_smoke_grenade":
			return '<path d="M42 34H86Q94 34 94 42V74Q94 84 84 84H44Q34 84 34 74V42Q34 34 42 34Z" fill="#5d6357"/><path d="M48 30H80V38H48Z" fill="#3f423e"/><path d="M58 16H70V30H58Z" fill="#8f9490"/><path d="M70 18Q86 20 88 32L80 34Q78 26 68 26Z" fill="#a9aeaa"/><path d="M46 60H82M46 68H82" stroke="#c8c4b4" stroke-width="4"/><path d="M46 76H82" stroke="#c8961a" stroke-width="4"/>'
		"primitive_branch":
			return '<path d="M20 78L94 20" stroke="#8c674a" stroke-width="9" stroke-linecap="round"/><path d="M62 47L78 30M74 37L88 40M43 62L28 57" stroke="#7a5738" stroke-width="5" stroke-linecap="round"/>'
		"primitive_fiber":
			return '<g stroke-linecap="round" fill="none"><path d="M40 82Q36 48 46 16" stroke="#9bb36a" stroke-width="5"/><path d="M54 82Q58 46 66 22" stroke="#c0cd8a" stroke-width="5"/><path d="M68 82Q74 54 84 34" stroke="#87a05c" stroke-width="5"/><path d="M28 82Q26 60 30 44" stroke="#c0cd8a" stroke-width="4"/></g>'
		"primitive_rope":
			return '<path d="M24 74Q44 30 64 60Q84 90 104 44" fill="none" stroke="#c9a86a" stroke-width="11" stroke-linecap="round"/><path d="M24 74Q44 30 64 60Q84 90 104 44" fill="none" stroke="#8d7244" stroke-width="3" stroke-dasharray="7 6"/>'
		"primitive_axe":
			return '<path d="M38 84L30 76 74 24 82 32Z" fill="#8c674a"/><path d="M66 14L104 22 96 46 62 36 58 24Z" fill="#9aa4a2"/><path d="M96 46L104 22 111 26 103 50Z" fill="#d5dfdf"/>'
		"primitive_pickaxe":
			return '<path d="M36 85L28 77 76 20 84 28Z" fill="#8c674a"/><path d="M30 18Q74 6 110 40L99 33 74 24 48 24Z" fill="#9aa4a2"/>'
		"primitive_bench":
			return '<rect x="20" y="36" width="88" height="12" rx="3" fill="#8c674a"/><path d="M30 48V78M98 48V78M46 48V70M82 48V70" stroke="#6f4f35" stroke-width="7"/><path d="M20 52H108" stroke="#b28a63" stroke-width="4"/>'
		"primitive_bow":
			return '<path d="M44 14Q96 48 44 82" fill="none" stroke="#8c674a" stroke-width="7"/><path d="M44 14L44 82" stroke="#d8cdb0" stroke-width="2"/><path d="M44 48H104" stroke="#c9a86a" stroke-width="4"/><path d="M96 40L108 48 96 56Z" fill="#9aa4a2"/>'
		"primitive_arrow":
			return '<g stroke="#c9a86a" stroke-width="4"><path d="M20 32H92M20 52H92M20 72H92"/></g><g fill="#9aa4a2"><path d="M92 24L108 32 92 40Z"/><path d="M92 44L108 52 92 60Z"/><path d="M92 64L108 72 92 80Z"/></g>'
		"primitive_chisel":
			return '<path d="M56 84L44 72 76 26 92 34Z" fill="#8c674a"/><path d="M70 14L104 30 96 44 62 28Z" fill="#9aa4a2"/>'
		"primitive_hammer":
			return '<path d="M60 84L50 74 74 44 84 54Z" fill="#8c674a"/><rect x="62" y="18" width="54" height="26" rx="4" fill="#8f9a99"/><path d="M62 31H116" stroke="#c3cccb" stroke-width="3"/>'
		"primitive_chest":
			return '<rect x="20" y="40" width="88" height="42" rx="4" fill="#8c674a"/><path d="M20 40Q64 14 108 40Z" fill="#a57c52"/><rect x="58" y="48" width="12" height="16" rx="2" fill="#c9a86a"/><path d="M20 62H108" stroke="#6f4f35" stroke-width="3"/>'
		_:
			return '<rect x="34" y="20" width="60" height="56" rx="6" fill="#637f88"/><path d="M34 34H94M49 20V34M79 20V34"/>'
