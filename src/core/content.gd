extends RefCounted
## Loads the JSON files in data/. Everything the player can buy, sell or break is defined there.

const Makers := preload("res://src/core/makers.gd")
const SITE_PRICE := 15.0e6           ## the first office in another city
const SITE_GROWTH := 1.7             ## how much more every further one costs

static var _cache := {}

static func table(file: String) -> Variant:
	if not _cache.has(file):
		_cache[file] = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file))
		assert(_cache[file] != null, "Could not read data/%s.json" % file)
	return _cache[file]

static func hardware() -> Dictionary: return table("hardware")
static func decor() -> Dictionary: return table("decor")["items"]
static func comfort() -> Dictionary: return table("decor")["comfort"]
static func surfaces() -> Dictionary: return table("surfaces")
static func rooms() -> Array: return table("rooms")
static func services() -> Dictionary: return table("services")["services"]
static func paths() -> Dictionary: return table("services")["paths"]
static func leases() -> Array: return table("services")["leases"]
static func gigs() -> Array: return table("services")["gigs"]
static func internet() -> Array: return table("upgrades")["internet"]
static func upgrades() -> Dictionary: return table("upgrades")["upgrades"]
static func staff() -> Dictionary: return table("staff")
static func incidents() -> Dictionary: return table("incidents")
static func achievements() -> Array: return table("achievements")
static func specialties() -> Dictionary: return table("specialties")
static func events() -> Dictionary: return table("events")
static func seasons() -> Dictionary: return table("seasons")
static func rivals() -> Array: return table("rivals")
static func goals() -> Array: return table("goals")
static func sites() -> Dictionary: return table("sites")

## Everything that stands on the floor. Decor is furniture without room for hardware.
static func furniture() -> Dictionary:
	if not _cache.has("all_furniture"):
		var all: Dictionary = table("furniture").duplicate()
		for type in decor():
			all[type] = decor()[type].merged({"slots": 0, "accepts": []})
		_cache["all_furniture"] = all
	return _cache["all_furniture"]

static func is_decor(type: String) -> bool:
	return decor().has(type) or Makers.is_piece(type)

## Furniture of which there is only one joins the list when somebody first asks for it.
static func learn(type: String) -> void:
	if Makers.is_piece(type) and not furniture().has(type) and not Makers.info(type).is_empty(): furniture()[type] = Makers.info(type)

static func is_art(type: String) -> bool: return Makers.is_art(type)

## Is this a thing at all? For saves.
static func known(type: String) -> bool:
	if Makers.is_made(type): return not Makers.info(type).is_empty()
	return hardware().has(type) or furniture().has(type)

## Hardware and furniture share one inventory, so look the item up in both.
static func item(type: String) -> Dictionary:
	if Makers.is_made(type): return Makers.info(type)
	return hardware()[type] if hardware().has(type) else furniture()[type]

static func is_furniture(type: String) -> bool:
	learn(type)
	return furniture().has(type)
