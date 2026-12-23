extends RefCounted
## The data sheet of a machine, and the better parts for it. Used by the shop and by the page of a selected machine.

const Sim := preload("res://src/core/sim.gd")
const Content := preload("res://src/core/content.gd")

## Rows like "Memory   16 GB DDR4". Resting the mouse on one explains the word.
static func add_rows(drawer: Control, parent: Control, type: String) -> void:
	var k: RefCounted = drawer.k
	var words: Dictionary = Content.table("parts").words
	var list: Control = k.col(3)
	parent.add_child(list)
	for row in drawer.hud.sim.bench.sheet(type):
		var r: Control = k.row(8)
		r.tooltip_text = "%s: %s" % [row[0], words[row[0]]]
		r.mouse_filter = Control.MOUSE_FILTER_PASS
		list.add_child(r)
		var name: Label = k.label(row[0], -3, "muted")
		name.custom_minimum_size.x = 92
		name.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		r.add_child(name)
		var text: Label = k.label(row[1], -2, "good" if row[2] else "text", row[2], true)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(text)

## One line per part, with its price. A part goes into every machine of this kind.
static func add_parts(drawer: Control, type: String) -> void:
	var k: RefCounted = drawer.k
	var sim: Sim = drawer.hud.sim
	var parts: Dictionary = sim.bench.model(type).get("parts", {})
	if parts.is_empty(): return
	var many := sim.owned(type)
	drawer._heading("Better parts", "Fitted in %s, and in all you buy later." % ("the one you own" if many == 1 else "all %d you own" % many))
	for part in parts:
		var kind: Dictionary = sim.bench.kind(part)
		var v: Control = drawer._card()
		var head: Control = k.row(8)
		v.add_child(head)
		head.add_child(k.icon(kind.icon, 18, "accent"))
		head.add_child(k.label(kind.name, 0, "text", true))
		head.add_child(k.gap())
		var stage := sim.bench.stage(type, part)
		if sim.bench.most(type, part) > 1 and not sim.bench.has(type, part): head.add_child(k.label("%d of %d" % [stage, sim.bench.most(type, part)], -2, "accent" if stage > 0 else "muted", true))
		if sim.bench.has(type, part):
			head.add_child(k.chip("check", "Fitted", "good"))
			v.add_child(k.label(kind.text, -3, "muted", false, true))
			continue
		var price: float = sim.bench.price(type, part)
		var b: Button = k.button("$" + Sim.commas(price), func(): sim.bench.buy(type, part), "accent")
		drawer._afford(b, price)
		drawer.marks["part:%s:%s" % [type, part]] = b
		head.add_child(b)
		v.add_child(k.label("%s: %s" % [kind.row, parts[part][stage + 1]], -2, "text", false, true))
		v.add_child(k.label(kind.text if stage == 0 else "Another step: %s." % effect_text(sim, part, stage), -3, "muted", false, true))

## "+20% cores, +6% power" for a later stage.
static func effect_text(sim: Sim, part: String, stage: int) -> String:
	var names := {"cores": "cores", "tb": "storage", "gpu": "GPUs", "watts": "power", "heat": "heat", "net_boost": "effect on your internet plan"}
	var effect: Dictionary = sim.bench.kind(part).effect
	return ", ".join(effect.keys().map(func(key): return "%+d%% %s" % [roundi((effect[key] - 1.0) * 100.0 * Sim.Bench.STAGE_EFFECT[stage]), names[key]]))
