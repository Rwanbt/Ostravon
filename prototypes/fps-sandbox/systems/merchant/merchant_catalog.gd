class_name MerchantCatalog
extends RefCounted

## Merchant price book and stock seed. This module owns every volatile economy
## value: prices, starting balances, stock and per-trade quantity limits. The
## merchant script and the UI never hardcode a price.

const Catalog = preload("res://systems/inventory/item_catalog.gd")

const SCHEMA_VERSION: int = 1
const MAX_CREDITS: int = 1000000000
const MAX_SLOTS: int = 1024
const MAX_WEIGHT_GRAMS: int = 1000000000

var currency: String = "crédits"
var player_credits: int = 0
var merchant_credits: int = 0
var stock_slots: int = 0
var stock_weight_grams: int = 0
var last_error: String = ""

var _offers: Dictionary[String, Dictionary] = {}
var _order: Array[String] = []


func load_file(path: String, items: Catalog) -> Error:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "Cannot open merchant catalog: %s" % path
		return FileAccess.get_open_error()
	return load_json(file.get_as_text(), items)


func load_json(content: String, items: Catalog) -> Error:
	if items == null:
		return _reject("Item catalog is required")
	var json := JSON.new()
	if json.parse(content) != OK:
		return _reject("Invalid JSON at line %d" % json.get_error_line())
	if not json.data is Dictionary:
		return _reject("Catalog root must be an object")
	var document: Dictionary = json.data
	if not _is_integer(document.get("schema_version"), SCHEMA_VERSION, SCHEMA_VERSION):
		return _reject("Unsupported merchant catalog version")
	if not document.get("currency") is String or document["currency"].strip_edges().is_empty():
		return _reject("Currency must be a non-empty string")
	if not _is_integer(document.get("player_credits"), 0, MAX_CREDITS):
		return _reject("Invalid player starting credits")
	if not _is_integer(document.get("merchant_credits"), 0, MAX_CREDITS):
		return _reject("Invalid merchant starting credits")
	if not _is_integer(document.get("stock_slots"), 1, MAX_SLOTS):
		return _reject("Invalid stock slot count")
	if not _is_integer(document.get("stock_weight_grams"), 1, MAX_WEIGHT_GRAMS):
		return _reject("Invalid stock weight")
	if not document.get("items") is Array or document["items"].is_empty():
		return _reject("Merchant items must be a non-empty array")
	var next: Dictionary[String, Dictionary] = {}
	var order: Array[String] = []
	for raw: Variant in document["items"]:
		if not raw is Dictionary:
			return _reject("Merchant offer must be an object")
		var error := _validate_offer(raw as Dictionary, items, next)
		if not error.is_empty():
			return _reject(error)
		var item_id: String = raw["item_id"]
		order.append(item_id)
	# Replace only after every offer passed validation.
	currency = document["currency"].strip_edges()
	player_credits = int(document["player_credits"])
	merchant_credits = int(document["merchant_credits"])
	stock_slots = int(document["stock_slots"])
	stock_weight_grams = int(document["stock_weight_grams"])
	_offers = next
	_order = order
	last_error = ""
	return OK


func has_offer(item_id: String) -> bool:
	return _offers.has(item_id)


func offer(item_id: String) -> Dictionary:
	return _offers.get(item_id, {}).duplicate(true)


# JSON order is the display order: the catalog author decides how the shop reads.
func offers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item_id: String in _order:
		result.append(_offers[item_id].duplicate(true))
	return result


func size() -> int:
	return _offers.size()


func buy_price(item_id: String) -> int:
	return int(_offers.get(item_id, {}).get("buy", -1))


func sell_price(item_id: String) -> int:
	return int(_offers.get(item_id, {}).get("sell", -1))


func max_trade_quantity(item_id: String) -> int:
	return int(_offers.get(item_id, {}).get("max_quantity", 0))


func stock_seed(item_id: String) -> int:
	return int(_offers.get(item_id, {}).get("stock", 0))


func _validate_offer(entry: Dictionary, items: Catalog, seen: Dictionary[String, Dictionary]) -> String:
	if not entry.get("item_id") is String or entry["item_id"].is_empty():
		return "Offer item ID must be a non-empty string"
	var item_id: String = entry["item_id"]
	if seen.has(item_id):
		return "Duplicate merchant item ID: %s" % item_id
	if not items.contains(item_id):
		return "Unknown item in merchant catalog: %s" % item_id
	if not _is_integer(entry.get("buy"), 0, MAX_CREDITS):
		return "Invalid buy price for %s" % item_id
	if not _is_integer(entry.get("sell"), 0, MAX_CREDITS):
		return "Invalid sell price for %s" % item_id
	if int(entry["sell"]) > int(entry["buy"]):
		return "Sell price above buy price for %s" % item_id
	if not _is_integer(entry.get("stock"), 0, MAX_CREDITS):
		return "Invalid stock for %s" % item_id
	if not _is_integer(entry.get("max_quantity"), 1, MAX_CREDITS):
		return "Invalid trade quantity limit for %s" % item_id
	seen[item_id] = {
		"item_id": item_id,
		"buy": int(entry["buy"]),
		"sell": int(entry["sell"]),
		"stock": int(entry["stock"]),
		"max_quantity": int(entry["max_quantity"]),
	}
	return ""


func _is_integer(value: Variant, minimum: int, maximum: int) -> bool:
	# JSON numbers may be parsed as floats, including integral values.
	if not (value is int or value is float):
		return false
	var number := float(value)
	return is_finite(number) and number >= minimum and number <= maximum and floor(number) == number


func _reject(message: String) -> Error:
	last_error = message
	return ERR_INVALID_DATA
