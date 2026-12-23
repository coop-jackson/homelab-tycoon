extends RefCounted
## How the world looks. A look is a room design (colors, shapes, decoration) plus a light (sun,
## weather, backdrop and interface colors). Its id is "design+light", for example "loft+rain".
## Text colors in "ui" (text, muted, accent_text, good, bad) keep a contrast of 4.5 on both panel colors.

## What every look starts from.
const BASE := {
	"bevel": 1.0, "roughness": 0.8, "led": 2.2,
	"bg_top": "#6f9a98", "bg_bottom": "#4d7478", "base": "#3f6166",
	"sun": "#ffd9a8", "sun_energy": 1.25, "ambient": "#a9c4d6", "ambient_energy": 0.55, "lamp": "#ffb066", "lamp_energy": 1.6,
	"glow": 0.5, "ssao": 2.0, "fog": 0.0, "exposure": 1.0,
	"colors": {
		"wall": "#e6d3b3", "wall2": "#ddc7a2", "trim": "#f6ecd9", "floor": "#b9824f", "floor2": "#9c6a3e", "concrete": "#a8a196", "concrete2": "#8f897f",
		"brick": "#b0705a", "mortar": "#8a5c4e", "wood": "#c08a55", "wood2": "#8f5f38", "metal": "#8c949c", "metal2": "#5d656e", "dark": "#33373f",
		"darker": "#22252b", "plastic": "#e9e6df", "accent": "#e0734f", "accent2": "#3f8f8a", "fabric": "#4f7f8c", "fabric2": "#e8dcc6",
		"leaf": "#5f9a52", "soil": "#5b4232", "cat": "#e39a4a", "paper": "#f3e9d2", "yellow": "#edb84a",
		"led_ok": "#5dff9a", "led_busy": "#6fd0ff", "led_bad": "#ff4a3a", "screen_bg": "#12242a", "screen_ink": "#8dffc0", "sky": "#ffe3b0", "sky2": "#ff9f68", "far": "#a8705a", "fairy": "#ffd28a", "rgb": "#ff8a5c"},
	"ui": {"panel": "#fbf6ec", "panel2": "#f0e6d3", "border": "#d9c7a6", "text": "#3b3330", "muted": "#71665c", "accent": "#bf5736", "accent_text": "#a74d2f", "on_accent": "#ffffff",
		"meter": "#3f8f8a", "good": "#337445", "bad": "#b83b2b", "radius": 14, "border_w": 0, "shadow": 10, "font": "Nunito-SemiBold", "bold": "Nunito-ExtraBold", "size": 17}
}

## Room designs to choose from when a world begins. "light" is the one that suits it best.
const ROOMS := [
	{"id": "study", "name": "Warm Study", "text": "Honey wood, a striped rug and a desk that has seen things.", "light": "golden", "decor": "study"},
	{"id": "den", "name": "Rainy Den", "text": "Dark wood, records on the wall, and a moon that never sets.", "light": "rain", "decor": "den",
		"colors": {"wall": "#cdbba9", "wall2": "#c0ad9b", "trim": "#e6dccb", "floor": "#94623e", "floor2": "#7a4e31", "wood": "#a26b43", "wood2": "#734a30",
			"fabric": "#46607f", "fabric2": "#e3d3bd", "accent": "#c9573c", "accent2": "#3d7f8c", "brick": "#9c6250", "mortar": "#774f44", "concrete": "#9b938a", "concrete2": "#847d75"}},
	{"id": "loft", "name": "Fresh Loft", "text": "Pale wood, clean walls and plants that are doing great.", "light": "morning", "decor": "loft",
		"colors": {"wall": "#f0efe8", "wall2": "#e4ebe2", "trim": "#ffffff", "floor": "#dcb98d", "floor2": "#cda678", "wood": "#d9b385", "wood2": "#b98f62",
			"fabric": "#8fb8a8", "fabric2": "#fbf4e8", "accent": "#ec8f78", "accent2": "#5fae9f", "yellow": "#f2c766", "brick": "#d9a08a", "mortar": "#c08a76", "concrete": "#cbc9c0", "concrete2": "#b8b6ad"}},
	{"id": "toybox", "name": "Clay Toybox", "text": "Everything looks shaped by hand, thumbprints included.", "light": "soft", "decor": "toybox",
		"bevel": 3.2, "clay": 0.34, "roughness": 0.92, "ssao": 3.0,
		"colors": {"wall": "#8fc1b5", "wall2": "#85b8ac", "trim": "#fbeedd", "floor": "#e2a868", "floor2": "#d99a58", "wood": "#d98f55", "wood2": "#b86f42", "metal": "#a9b4c4", "metal2": "#7d8aa0",
			"dark": "#4b4d68", "darker": "#383a54", "plastic": "#fff4e6", "fabric": "#e8735f", "fabric2": "#fff0dc", "accent": "#f0803f", "accent2": "#3f9fa0", "yellow": "#f6c244", "leaf": "#6fb35a",
			"brick": "#d9806a", "mortar": "#c26d5a", "concrete": "#c9bfb8", "concrete2": "#b9aea7"}},
]

const LIGHTS := [
	{"id": "golden", "name": "Golden Hour", "text": "Late sun through the window, dust in the air, lamp already on.",
		"beam": 8.0, "beam_color": "#ffb866", "fog": 0.02, "motes": true, "fairy": true, "dof": 0.045, "vignette": 0.32, "gain": "#fffaf0", "saturation": 1.05,
		"lamp_energy": 1.1, "sun_energy": 0.9},
	{"id": "rain", "name": "Rainy Evening", "text": "Rain outside, warm lamps inside, and your LEDs doing their thing.",
		"rain": true, "fairy": true, "dof": 0.045, "vignette": 0.42, "gain": "#f4f6ff", "saturation": 1.05, "window": 3, "glow": 0.9, "led": 4.0,
		"bg_top": "#3d5266", "bg_bottom": "#1f2c3d", "base": "#26364a",
		"sun": "#8fb0e0", "sun_energy": 0.32, "ambient": "#6f8fc0", "ambient_energy": 0.42, "lamp": "#ffa552", "lamp_energy": 2.7,
		"colors": {"sky": "#6d86a8", "sky2": "#2e3f5c", "far": "#1d2940", "fairy": "#ffc878", "screen_bg": "#0d1b24"},
		"ui": {"panel": "#2a3646", "panel2": "#364658", "border": "#4a5d73", "text": "#f6ead8", "muted": "#b3bdc9", "accent": "#e8935a", "accent_text": "#f2ab78", "on_accent": "#2a1a10",
			"meter": "#74b8b0", "good": "#8fd39b", "bad": "#ff9a85"}},
	{"id": "morning", "name": "Fresh Morning", "text": "Clean light and the first coffee.",
		"beam": 5.0, "beam_color": "#fff0cc", "fog": 0.012, "motes": true, "dof": 0.04, "vignette": 0.14, "gain": "#ffffff", "saturation": 0.98,
		"bg_top": "#d3e6df", "bg_bottom": "#a9cdc6", "base": "#a9c9c2",
		"sun": "#fff6e6", "sun_energy": 1.05, "ambient": "#d3e2ee", "ambient_energy": 0.62, "lamp": "#ffe2b8", "lamp_energy": 0.5, "glow": 0.25,
		"colors": {"sky": "#f4fbff", "sky2": "#a9daf0", "far": "#8dbb95"},
		"ui": {"panel": "#ffffff", "panel2": "#eef4f0", "border": "#d5e2dc", "text": "#2f3d3a", "muted": "#5f706b", "accent": "#c4573f", "accent_text": "#a9462f", "on_accent": "#ffffff",
			"meter": "#3f9183", "good": "#2c7a4b", "bad": "#b83b2b"}},
	{"id": "soft", "name": "Rosy Afternoon", "text": "Soft light without hard edges, like a photo studio for toys.",
		"dof": 0.06, "vignette": 0.2, "gain": "#fffaf6", "saturation": 1.08,
		"bg_top": "#f0b9a0", "bg_bottom": "#dd9580", "base": "#d58d78",
		"sun": "#fff0dc", "sun_energy": 1.3, "ambient": "#e6cfe0", "ambient_energy": 0.6, "lamp": "#ffc68a", "lamp_energy": 1.0, "glow": 0.3,
		"colors": {"sky": "#ffeec2", "sky2": "#8fd0e6", "far": "#7fbf78"},
		"ui": {"panel": "#fff6ec", "panel2": "#fbe3d0", "border": "#efc4a8", "text": "#4a3038", "muted": "#7d5c60", "accent": "#c0503a", "accent_text": "#a8432f", "on_accent": "#ffffff",
			"meter": "#3f8f90", "good": "#35784a", "bad": "#b5342c", "radius": 20}},
	{"id": "leaves", "name": "Autumn Breeze", "text": "Low sun, orange leaves, and tea instead of coffee.",
		"beam": 6.5, "beam_color": "#ffb163", "fog": 0.016, "motes": true, "fairy": true, "leaves": true, "dof": 0.045, "vignette": 0.3, "gain": "#fff6ea", "saturation": 1.08,
		"bg_top": "#d09a66", "bg_bottom": "#96603f", "base": "#8a583c",
		"sun": "#ffcb92", "sun_energy": 0.95, "ambient": "#d9bba4", "ambient_energy": 0.52, "lamp": "#ffab5c", "lamp_energy": 1.3,
		"colors": {"sky": "#ffe0ac", "sky2": "#e8955c", "far": "#8c5936", "fairy": "#ffcf85"},
		"ui": {"panel": "#fcf4e6", "panel2": "#f3e3ca", "border": "#dcc09a", "text": "#40302a", "muted": "#735f50", "accent": "#b04e27", "accent_text": "#9a4423", "on_accent": "#ffffff",
			"meter": "#5f7f3f", "good": "#3f7038", "bad": "#ab3325"}},
	{"id": "snow", "name": "Snowy Night", "text": "Quiet outside, warm inside, and free cooling through the window.",
		"snow": true, "fairy": true, "dof": 0.045, "vignette": 0.26, "gain": "#f8faff", "saturation": 1.04, "window": 3, "glow": 0.8, "led": 3.4,
		"bg_top": "#5f7aa8", "bg_bottom": "#33476b", "base": "#465d86",
		"sun": "#a6bfe8", "sun_energy": 0.45, "ambient": "#8199c8", "ambient_energy": 0.46, "lamp": "#ffa858", "lamp_energy": 2.6,
		"colors": {"sky": "#8ea4cc", "sky2": "#33456b", "far": "#26365a", "fairy": "#ffcf85", "screen_bg": "#0d1b24"},
		"ui": {"panel": "#f5f8fd", "panel2": "#e3ebf6", "border": "#c2cfe4", "text": "#27344a", "muted": "#56657f", "accent": "#b5453a", "accent_text": "#a33d33", "on_accent": "#ffffff",
			"meter": "#3c74a6", "good": "#2a7450", "bad": "#b02c2c"}},
]

## Weather for the "auto" setting: a new light every few days, to fit the season. A new world keeps
## the light of its room for the first days.
const SPELL_DAYS := 5
const WEATHER := {"spring": ["morning", "rain", "soft"], "summer": ["golden", "morning", "golden"], "autumn": ["leaves", "rain", "leaves"], "winter": ["snow", "morning", "snow"]}

static func weather(day: int, season: String, room: String) -> String:
	if day <= SPELL_DAYS:
		return entry(ROOMS, room).light
	var spells: Array = WEATHER[season]
	@warning_ignore("integer_division")
	return spells[((day - 1) / SPELL_DAYS) % spells.size()]

static var _built := {}

static func entry(list: Array, id: String) -> Dictionary:
	for e in list:
		if e.id == id:
			return e
	return list[0]

static func by_id(id: String) -> Dictionary:
	if not _built.has(id):
		var room := entry(ROOMS, id.get_slice("+", 0))
		var light := entry(LIGHTS, id.get_slice("+", 1))
		var s: Dictionary = BASE.duplicate(true)
		for part in [light, room]:
			for key in part:
				if part[key] is Dictionary: s[key].merge(part[key], true)
				else: s[key] = part[key]
		s.id = "%s+%s" % [room.id, light.id]
		_built[id] = s
	return _built[id]
