extends RefCounted
## Paintings, and furniture of which there is only one. The name of a thing says how it looks: "art:10.380.5.l.2" is
## painting style 10 with seed 38.0, colors 5, size l and frame 2. So nothing else has to be saved, and there is no end
## of them. The drawing is done by shaders/art.gdshaderinc and src/world/pieces.gd.

const TABLE := "res://data/art.json"
const STYLES := 20
const SCALE := [1.0, 2.0, 4.0, 22.0, 80.0, 250.0]       ## what things cost in later rooms

static var _data := {}
static var _known := {}

static func data() -> Dictionary:
	if _data.is_empty(): _data = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	return _data

static func is_art(type: String) -> bool: return type.begins_with("art:")
static func is_piece(type: String) -> bool: return type.begins_with("piece:")
static func is_made(type: String) -> bool: return is_art(type) or is_piece(type)

## Everything about a painting or a piece, or {} when the name makes no sense.
static func info(type: String) -> Dictionary:
	if not _known.has(type): _known[type] = _art(type) if is_art(type) else _piece(type)
	return _known[type]

static func _dice(type: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(type)
	return r

static func _one(r: RandomNumberGenerator, list: Array) -> Variant: return list[r.randi() % list.size()]

static func _art(type: String) -> Dictionary:
	var p := type.trim_prefix("art:").split(".")
	if p[0] == "photo": return _photo(p)
	if p[0] == "neon": return _neon(p)
	if p.size() < 5 or not data().sizes.has(p[3]) or not int(p[0]) in range(STYLES) or not int(p[2]) in range(data().palettes.size()): return {}
	var size: Dictionary = data().sizes[p[3]]
	var out := {"art": true, "style": int(p[0]), "seed": float(p[1]) / 10.0, "pal": int(p[2]), "w": size.w, "h": size.h, "size_name": size.name, "frame": clampi(int(p[4]), 0, 4), "tier": 1, "slots": 0, "form": "art"}
	for c in data().collection + data().gifts:
		if type == "art:" + c.id:
			out.merge({"name": c.name, "by": c.by, "blurb": c.blurb, "price": float(c.price), "comfort": 2 if c.price < 200 else (4 if c.price < 5000 else 7)})
			return out
	var rank := clampi(int(p[5]) if p.size() > 5 else 0, 0, 2)
	var where := clampi(int(p[6]) if p.size() > 6 else 0, 0, 5)
	var r := _dice(type)
	var noun: String = _one(r, data().nouns[p[0]])
	var first: String = _one(r, data().first)
	out.name = [("%s %s" % [first, noun]), ("%s No. %d" % [noun, r.randi_range(2, 90)]), ("The %s %s" % [first, noun]), ("%s at %d a.m." % [noun, r.randi_range(1, 5)])][r.randi() % 4]
	out.merge({"by": _one(r, data().makers), "rank": rank, "one": true, "price": _nice(size.price * data().ranks[rank].price * SCALE[where] * r.randf_range(0.85, 1.2)), "comfort": int(data().ranks[rank].comfort)})
	out.blurb = "Oil on canvas, by %s. There is only one." % out.by
	return out

## A picture from the album in a frame: "art:photo.7.12" is picture 7, taken on day 12. See album.gd.
static func _photo(p: PackedStringArray) -> Dictionary:
	if p.size() != 3 or int(p[1]) <= 0: return {}
	var size: Dictionary = data().photo
	return {"art": true, "photo": "picture-%03d.jpg" % int(p[1]), "name": "Day %d" % int(p[2]), "by": "Your album", "blurb": "You were there.", "price": float(size.price), "comfort": int(size.comfort),
		"w": size.w, "h": size.h, "frame": 1, "one": true, "tier": 1, "slots": 0, "form": "art"}

## A neon sign with the words of the player: "art:neon.pink.48656c6c6f". The words are written as numbers, so they can hold anything.
static func _neon(p: PackedStringArray) -> Dictionary:
	if p.size() != 3 or not p[2].is_valid_hex_number(): return {}
	var words := p[2].hex_decode().get_string_from_utf8()
	if words == "" or words.length() > data().neon.most: return {}
	return {"art": true, "neon": p[1], "words": words, "name": words, "by": "Neon sign", "blurb": "Your words.", "price": float(data().neon.price), "comfort": int(data().neon.comfort),
		"w": 0.24 + words.length() * 0.145, "h": 0.36, "frame": 4, "one": true, "tier": 1, "slots": 0, "form": "art"}

static func neon(words: String, color: String) -> String:
	return "art:neon.%s.%s" % [color, words.strip_edges().left(int(data().neon.most)).to_utf8_buffer().hex_encode()]

static func _piece(type: String) -> Dictionary:
	var p := type.trim_prefix("piece:").split(".")
	if p.size() < 4 or not data().kinds.has(p[0]): return {}
	var kind: Dictionary = data().kinds[p[0]]
	var r := _dice(type)
	var rank := clampi(int(p[2]), 0, 2)
	var out := {"kind": p[0], "seed": int(p[1]), "rank": rank, "one": true, "size": [1, 1], "height": kind.height, "tier": 1, "slots": 0, "accepts": [],
		"name": "%s %s" % [_one(r, data().first), _one(r, kind.names)], "by": _one(r, data().makers), "comfort": int(data().ranks[rank].comfort),
		"price": _nice(kind.price * data().ranks[rank].price * SCALE[clampi(int(p[3]), 0, 5)] * r.randf_range(0.85, 1.2))}
	out.blurb = "%s Made by %s, once." % [_one(r, kind.blurbs), out.by]
	if kind.has("watts"): out.watts = kind.watts
	if kind.get("flat", false):
		out.flat = true
		out.size = [[2, 1], [2, 2], [3, 2], [2, 2]][r.randi() % 4]
	return out

## 137 becomes 135, 48213 becomes 48000.
static func _nice(v: float) -> float:
	var step := pow(10.0, floorf(log(maxf(v, 10.0)) / log(10.0)) - 1.0) * 5.0
	return maxf(5.0, snappedf(v, step))

## Something new. where: how far the lab has come, from 0 to 5.
static func new_art(r: RandomNumberGenerator, where: int) -> String:
	var rank := 2 if r.randf() < 0.06 else (1 if r.randf() < 0.25 else 0)
	var size: String = ["s", "q", "m", "m", "w", "w", "l", "x"][r.randi() % 8]
	return "art:%d.%d.%d.%s.%d.%d.%d" % [r.randi() % STYLES, r.randi_range(100, 9999), r.randi() % data().palettes.size(), size, 2 if rank == 2 else [0, 1, 1, 3, 4][r.randi() % 5], rank, where]

static func new_piece(r: RandomNumberGenerator, where: int) -> String:
	var rank := 2 if r.randf() < 0.06 else (1 if r.randf() < 0.25 else 0)
	return "piece:%s.%d.%d.%d" % [data().kinds.keys()[r.randi() % data().kinds.size()], r.randi_range(1, 99999), rank, where]
