extends SceneTree

const Catalog = preload("res://systems/inventory/item_catalog.gd")
const LAB_DATA: String = "res://systems/inventory/lab_items.json"

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	var catalog := Catalog.new()
	_expect(catalog.load_file(LAB_DATA) == OK, "Fixture loads")
	_expect(catalog.size() == 12, "Twelve fixture definitions")
	_expect(catalog.contains("lab_component"), "Stable ID lookup")
	_expect(catalog.definition("lab_missing").is_empty(), "Unknown ID returns empty")
	var item := catalog.definition("lab_component")
	_expect(item.get("weight_grams") == 150 and typeof(item.get("weight_grams")) == TYPE_INT,
		"Weight stored as integer grams")
	item["weight_grams"] = 1
	_expect(catalog.definition("lab_component").get("weight_grams") == 150, "Lookup cannot mutate catalog")
	_expect(catalog.definition("lab_tool").get("max_stack") == 1, "Non-stackable fixture")
	_expect(catalog.load_file("res://tests/no_such_catalog.json") != OK, "Missing file is rejected")
	_reject(catalog, "{", "Malformed JSON")
	_reject(catalog, "[]", "Non-object root")
	_reject(catalog, '{"schema_version":2,"items":[]}', "Unknown version")
	_reject(catalog, '{"schema_version":1,"items":{}}', "Non-array items")
	var valid := {"id":"test_item", "category":"tool", "display_name":"Test", "description":"",
		"weight_grams":10, "max_stack":1}
	for invalid: Dictionary in [
		{"id":""}, {"id":"Bad ID"}, {"id":"9invalid"}, {"category":"unknown"},
		{"display_name":" "}, {"description":null}, {"weight_grams":0}, {"weight_grams":-1},
		{"weight_grams":1.5}, {"weight_grams":"10"}, {"max_stack":0}, {"max_stack":true},
	]:
		var entry := valid.duplicate()
		entry.merge(invalid, true)
		_reject(catalog, _document([entry]), "Invalid definition: %s" % str(invalid))
	_reject(catalog, _document([valid, valid]), "Duplicate ID")
	_expect(catalog.size() == 12 and catalog.contains("lab_component"), "Failed reload preserves catalog")
	_expect(catalog.load_json(_document([valid])) == OK and catalog.size() == 1,
		"Successful reload replaces catalog")
	_expect(not catalog.contains("lab_component") and catalog.last_error.is_empty(), "Reload clears old entries and error")
	print("Item catalog: %d passed, %d failed." % [_checks - _failures, _failures])
	quit(0 if _failures == 0 else 1)


func _document(items: Array) -> String:
	return JSON.stringify({"schema_version":1, "items":items})


func _reject(catalog: Catalog, content: String, label: String) -> void:
	_expect(catalog.load_json(content) != OK and not catalog.last_error.is_empty(), label)


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
