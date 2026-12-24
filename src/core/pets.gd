extends RefCounted
## The pet that lives in the lab: a kind and a coat from data/pets.json, like {"kind": "dog", "coat": "shiba"}.
## It changes nothing in the rules. The texts in data/ talk about a cat, and speak() turns them into another animal.

const Content := preload("res://src/core/content.gd")

## Tables with texts about the pet. capital: also words like "Cat", which are names in the other tables.
const TEXTS := {"events": true, "achievements": true, "incidents": true, "chatter": true, "reviews": true, "decor": false, "surfaces": false}

static var _spoken := "cat"

static func kinds() -> Array:
	return Content.table("pets").kinds

static func default_pet() -> Dictionary:
	return Content.table("pets")["default"].duplicate()

static func kind(pet: Dictionary) -> Dictionary:
	for k in kinds(): if k.id == pet.get("kind"): return k
	return kinds()[0]

static func coat(pet: Dictionary) -> Dictionary:
	var coats: Array = kind(pet).coats
	for c in coats: if c.id == pet.get("coat"): return c
	return coats[0]

## A complete pet from anything, like a part of an old save.
static func clean(from: Variant) -> Dictionary:
	var pet: Dictionary = from if from is Dictionary else default_pet()
	return {"kind": kind(pet).id, "coat": coat(pet).id}

## A text about a cat, for another animal.
static func say(text: String, pet: Dictionary, capital := true) -> String:
	var k := kind(pet)
	if k.id == "cat" or not text.contains(" ") or not text.to_lower().contains("cat"): return text
	var word := RegEx.new()
	word.compile("\\b(cats|cat)\\b" if not capital else "\\b([Cc]ats|[Cc]at)\\b")
	var out := ""
	var from := 0
	for m in word.search_all(text):
		var old := m.get_string()
		var fresh: String = k.many if old.ends_with("s") else str(k.name).to_lower()
		out += text.substr(from, m.get_start() - from) + (fresh.capitalize() if old[0] == "C" else fresh)
		from = m.get_end()
	return (out + text.substr(from)).replace("It is purring", "It is " + k.sleeps)

## Changes every text in data/ to this pet. The tables stay the same objects, only the strings in them change.
static func speak(pet: Dictionary) -> void:
	if _spoken == pet.kind: return
	_spoken = pet.kind
	for file in TEXTS:
		var fresh: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file))
		_copy(fresh, Content.table(file), pet, TEXTS[file])

static func _copy(from: Variant, to: Variant, pet: Dictionary, capital: bool) -> void:
	for key in (from if from is Dictionary else range(from.size())):
		if from[key] is String: to[key] = say(from[key], pet, capital)
		elif from[key] is Dictionary or from[key] is Array: _copy(from[key], to[key], pet, capital)
