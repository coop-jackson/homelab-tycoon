extends RefCounted
## The interface designs to choose from. "ui" replaces parts of the mood's own interface colors and fonts.
## How each design arranges the screen is in layouts.gd.

const LIST := [
	{"id": "cards", "name": "Floating Cards", "text": "Soft cards around the room, tabs at the bottom.", "ui": {}},
	{"id": "os", "name": "Lab OS", "text": "Your home lab's own desktop, with windows and a taskbar.",
		"ui": {"radius": 9}},
	{"id": "notebook", "name": "Notebook", "text": "Paper, sticky notes and index tabs along the edge.",
		"ui": {"panel": "#fcf5e3", "panel2": "#fffdf6", "border": "#dcccA6", "text": "#38322c", "muted": "#6c6154", "accent": "#b9502f", "accent_text": "#a2452a", "on_accent": "#ffffff",
			"meter": "#4b83a0", "good": "#33703f", "bad": "#a8301f", "note": "#ffe58c", "alert": "#ffcfc0", "radius": 4, "border_w": 0, "shadow": 8,
			"font": "PatrickHand-Regular", "bold": "PatrickHand-Regular", "size": 20}},
	{"id": "slim", "name": "Slim Bar", "text": "One bar on top, icons on the side, and the whole room in view.",
		"ui": {"radius": 11}},
]

static func by_id(id: String) -> Dictionary:
	for d in LIST:
		if d.id == id:
			return d
	return LIST[0]
