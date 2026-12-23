extends RefCounted
## What people look like. A look is a small dictionary of ids from data/looks.json, like
## {"skin": "honey", "hair": "bun", "hair_color": "copper", ...}. The options are plain data.

const Content := preload("res://src/core/content.gd")

## Which list of colors each color part of a look picks from.
const PALETTES := {"skin": "skin", "hair_color": "hair", "hat_color": "cloth", "top_color": "cloth", "bottom_color": "cloth", "shoes": "cloth", "extra_color": "cloth"}

## How often a random person has one of these at all.
const OFTEN := {"hat": 0.35, "glasses": 0.4, "beard": 0.3, "extra": 0.5}

static func data() -> Dictionary:
	return Content.table("looks")

static func default_look() -> Dictionary:
	return data()["default"].duplicate()

## The options of one part, each with id and name. Colors also have "color".
static func options(part: String) -> Array:
	return data().colors[PALETTES[part]] if PALETTES.has(part) else data().shapes[part]

## The position of the chosen option. Unknown ids count as the default.
static func index_of(look: Dictionary, part: String) -> int:
	for id in [look.get(part), data()["default"][part]]:
		var list := options(part)
		for i in list.size():
			if id is String and list[i].id == id:
				return i
	return 0

static func option(look: Dictionary, part: String) -> Dictionary:
	return options(part)[index_of(look, part)]

static func color(look: Dictionary, part: String) -> Color:
	return Color(option(look, part).color)

## Some clothes are rewards. earned lists the ids of the awards someone has, in any world.
static func is_open(part: String, id: String, earned: Array) -> bool:
	for o in options(part):
		if o.id == id: return not o.has("earn") or o.earn in earned
	return false

## What an award adds to the wardrobe: a list of options.
static func rewards(award: String) -> Array:
	var out := []
	for part in data().shapes:
		out += options(part).filter(func(o): return o.get("earn", "") == award)
	return out

## The same look without anything that is not earned yet.
static func only_earned(look: Dictionary, earned: Array) -> Dictionary:
	var out := look.duplicate()
	for part in data().shapes:
		if not is_open(part, look[part], earned): out[part] = data()["default"][part]
	return out

## A complete look from anything, like a part of an old save. What is missing or unknown becomes the default.
static func clean(from: Variant) -> Dictionary:
	var look: Dictionary = from if from is Dictionary else {}
	var out := {}
	for part in data()["default"]:
		out[part] = option(look, part).id
	return out

## A new person in clothes that go together. The same seed gives the same person. 0 is a surprise.
static func random_look(seed_value := 0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if seed_value != 0: rng.seed = seed_value
	else: rng.randomize()
	var look := {}
	for part in data()["default"]:
		if part == "footwear": continue      # Comes last, so that older employees keep their faces.
		var list := options(part).filter(func(o): return not o.has("earn"))
		look[part] = list[rng.randi() % list.size()].id
	# Fun hair colors, hats and beards are nicer when not everybody has them.
	if option(look, "hair_color").get("fun", false) and rng.randf() < 0.55:
		look.hair_color = options("hair_color")[rng.randi() % 7].id
	for part in OFTEN:
		if rng.randf() > OFTEN[part]:
			look[part] = "none"
	if look.hair == "hijab":
		look.beard = "none"
		look.hat = "none"
	look.merge(data().outfits[rng.randi() % data().outfits.size()], true)
	look.footwear = options("footwear")[rng.randi() % options("footwear").size()].id if rng.randf() < 0.35 else "sneakers"
	return look

## Somebody who comes to visit. The first one can be special, like the teacher of a class. size: 1 is a grown-up.
static func guest(kind: String, number: int, seed_value: int) -> Dictionary:
	var list: Array = data().guests[kind]
	var one: Dictionary = list[number] if number < list.size() else list[1 + (number - 1) % (list.size() - 1)] if list.size() > 1 else list[0]
	var look := random_look(hash("%s %d %d" % [kind, number, seed_value]) + 1)
	look.merge(one.get("look", {}), true)
	if one.get("size", 1.0) < 0.85:
		# Children have neither gray hair nor none at all.
		if look.hair_color in ["silver", "platinum"]: look.hair_color = "chestnut"
		if look.hair in ["bald", "shaved"]: look.hair = "short"
	return {"look": clean(look), "size": float(one.get("size", 1.0))}

## An employee: always the same person for the same job, dressed for it.
static func crew_look(job: String, number := 0) -> Dictionary:
	var look := random_look(hash("%s %d" % [job, number]) + 1)
	look.merge(data().crew.get(job, {}), true)
	return clean(look)
