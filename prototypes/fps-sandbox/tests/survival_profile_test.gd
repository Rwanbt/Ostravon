extends SceneTree

# The First Playable profile is pure data: an empty bag, a minimal transport
# capacity and the world resource quotas that feed the primitive loop.

const Profile = preload("res://systems/primitive/survival_profile.gd")
const PATH := "res://systems/primitive/first_playable.json"

var _failures: int = 0
var _checks: int = 0


func _initialize() -> void:
	_check_first_playable()
	_check_rejections()
	print("Survival profile: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _check_first_playable() -> void:
	var profile := Profile.new()
	_expect(profile.load_file(PATH) == OK, "First Playable profile loads")
	_expect(profile.id() == "first_playable", "Profile id")
	_expect(profile.starting_items().is_empty(), "Inventory starts empty")
	_expect(profile.max_weight_grams() == 20000, "Temporary First Playable capacity is 20 kg")
	_expect(profile.credits() == 0, "No starting credits")
	_expect(profile.loose_branches() == 4, "Dead branches are placed on the ground")
	_expect(profile.woody_bushes() == 5, "Woody bushes are the branch source")
	_expect(profile.bush_hits() == 2, "Two punches per bush transition")
	var yields := profile.bush_yields()
	_expect(yields.size() == 2 and yields[0] == 2 and yields[1] == 1,
		"First transition yields two branches, second one")
	_expect(is_equal_approx(profile.bush_respawn_seconds(), 0.0),
		"Bush regeneration is modelled but disabled")
	_expect(profile.loose_stones() == 14, "Loose stones are placed")
	_expect(profile.fiber_patches() == 6 and profile.fiber_yield() == 4,
		"Fiber plants are placed")
	_expect(is_equal_approx(profile.fiber_respawn_seconds(), 20.0), "Fiber respawn")


func _check_rejections() -> void:
	var profile := Profile.new()
	_expect(profile.load_json("{") == ERR_INVALID_DATA, "Broken JSON is rejected")
	_expect(profile.load_json("{\"schema_version\":2,\"id\":\"x\",\"inventory\":{\"max_weight_grams\":1}}") == ERR_INVALID_DATA,
		"Unsupported version is rejected")
	_expect(profile.load_json("{\"schema_version\":1,\"id\":\"x\",\"inventory\":{\"max_weight_grams\":0}}") == ERR_INVALID_DATA,
		"Zero capacity is rejected")
	_expect(profile.load_json("{\"schema_version\":1,\"id\":\"x\",\"inventory\":{\"max_weight_grams\":10},\"loose_branches\":-1}") == ERR_INVALID_DATA,
		"Negative branch count is rejected")
	_expect(profile.load_json("{\"schema_version\":1,\"id\":\"x\",\"inventory\":{\"max_weight_grams\":10},\"bush_yields\":[2]}") == ERR_INVALID_DATA,
		"A bush yield list must describe both transitions")
	_expect(profile.load_json("{\"schema_version\":1,\"id\":\"x\",\"inventory\":{\"max_weight_grams\":10},\"items\":[{\"item_id\":\"\",\"quantity\":1}]}") == ERR_INVALID_DATA,
		"Empty starting item id is rejected")
	_expect(not profile.last_error.is_empty(), "Rejection leaves a readable error")
	_expect(profile.id().is_empty(), "A rejected profile never exposes partial state")


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
