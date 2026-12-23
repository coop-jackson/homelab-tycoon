extends RefCounted
## The first four art style drafts. The player chose "cozy"; MOODS below holds its variations.
## Models are shared; a style changes color, light, shading and interface.
## Text colors in "ui" (text, muted, accent_text, good, bad) keep a contrast of 4.5 on both panel colors.

const LIST := [
	{
		"id": "cozy", "name": "Cozy Diorama", "text": "Soft edges, warm lamp light, a room you would like to live in.",
		"shading": "pbr", "bevel": 1.0, "shrink": 1, "roughness": 0.8, "led": 2.2,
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
	},
	{
		"id": "neon", "name": "Neon Night", "text": "Lights off, LEDs on. Your servers light the room.",
		"shading": "pbr", "bevel": 0.6, "shrink": 1, "roughness": 0.38, "led": 5.0,
		"bg_top": "#0a0818", "bg_bottom": "#05040d", "base": "#0e0b22",
		"sun": "#5a63ff", "sun_energy": 0.35, "ambient": "#4a3f9c", "ambient_energy": 0.42, "lamp": "#ff3fa4", "lamp_energy": 5.0,
		"glow": 1.1, "ssao": 1.5, "fog": 0.012, "exposure": 1.15,
		"colors": {
			"wall": "#3a3570", "wall2": "#332e66", "trim": "#5148a0", "floor": "#2b2850", "floor2": "#211e42", "concrete": "#35355c", "concrete2": "#28284a",
			"brick": "#46356e", "mortar": "#241c42", "wood": "#4a3a6e", "wood2": "#33284f", "metal": "#6b73a8", "metal2": "#3d4270", "dark": "#1b1a2e",
			"darker": "#100f1e", "plastic": "#8f8fc4", "accent": "#ff3fa4", "accent2": "#21e6ff", "fabric": "#38488f", "fabric2": "#6a4fb0",
			"leaf": "#2f8f7a", "soil": "#2b2238", "cat": "#55508a", "paper": "#7f78c0", "yellow": "#ffd34d",
			"led_ok": "#2bffb0", "led_busy": "#21e6ff", "led_bad": "#ff2a4d", "screen_bg": "#07061c", "screen_ink": "#38f0ff", "sky": "#241a66", "sky2": "#c22f9c", "rgb": "#ff3fa4"},
		"ui": {"panel": "#131129f2", "panel2": "#211d45", "border": "#4b43a6", "text": "#eceaff", "muted": "#9d97d6", "accent": "#21d4f0", "accent_text": "#21d4f0", "on_accent": "#07061c",
			"meter": "#21d4f0", "good": "#3df0a6", "bad": "#ff5470", "radius": 5, "border_w": 1, "shadow": 0, "font": "ChakraPetch-Medium", "bold": "ChakraPetch-Bold", "size": 17}
	},
	{
		"id": "comic", "name": "Ink & Pop", "text": "Black outlines, flat color and print dots, like a comic panel.",
		"shading": "toon", "bevel": 0.35, "shrink": 1, "roughness": 1.0, "led": 1.0,
		"bg_top": "#ffd23f", "bg_bottom": "#ffb52e", "base": "#ff7f3f",
		"sun": "#ffffff", "sun_energy": 1.0, "ambient": "#b9b4ff", "ambient_energy": 0.32, "lamp": "#ffe08a", "lamp_energy": 1.0,
		"glow": 0.0, "ssao": 0.0, "fog": 0.0, "exposure": 1.0,
		"colors": {
			"wall": "#7fd4e8", "wall2": "#6cc6dd", "trim": "#ffffff", "floor": "#f2a65e", "floor2": "#e8924a", "concrete": "#cfd3e6", "concrete2": "#bcc1d9",
			"brick": "#ee7a66", "mortar": "#ffd9c7", "wood": "#d9823f", "wood2": "#a95a2b", "metal": "#b4bfd9", "metal2": "#7684ad", "dark": "#3a3f63",
			"darker": "#272a47", "plastic": "#ffffff", "accent": "#ff4d5e", "accent2": "#2fb8a0", "fabric": "#5a6cf0", "fabric2": "#ffffff",
			"leaf": "#3ecb62", "soil": "#7a4a33", "cat": "#ff9d2e", "paper": "#fff6d6", "yellow": "#ffd93b",
			"led_ok": "#3dff86", "led_busy": "#4fe0ff", "led_bad": "#ff2222", "screen_bg": "#20244a", "screen_ink": "#7dffb0", "sky": "#fff0a8", "sky2": "#ff9ec2", "rgb": "#ff5fd0"},
		"ui": {"panel": "#ffffff", "panel2": "#ffe9a8", "border": "#17121f", "text": "#17121f", "muted": "#6a6478", "accent": "#d93e4e", "accent_text": "#bd3946", "on_accent": "#ffffff",
			"meter": "#249783", "good": "#107941", "bad": "#cf1d2d", "radius": 6, "border_w": 3, "shadow": 0, "font": "Nunito-ExtraBold", "bold": "Bangers-Regular", "size": 17}
	},
	{
		"id": "retro", "name": "Retro Pixel", "text": "Chunky pixels and few colors, like a lost 90s management game.",
		"shading": "pbr", "bevel": 0.0, "shrink": 3, "roughness": 1.0, "led": 1.3,
		"bg_top": "#2a3350", "bg_bottom": "#1b2138", "base": "#141a2e",
		"sun": "#fff1c9", "sun_energy": 1.35, "ambient": "#7f8fd0", "ambient_energy": 0.55, "lamp": "#ffc46b", "lamp_energy": 2.0,
		"glow": 0.0, "ssao": 0.0, "fog": 0.0, "exposure": 1.0,
		"colors": {
			"wall": "#8fa3b8", "wall2": "#7f93aa", "trim": "#d5dbe0", "floor": "#a8743f", "floor2": "#855a2f", "concrete": "#8d929c", "concrete2": "#757a86",
			"brick": "#a6543f", "mortar": "#6e4038", "wood": "#b07a3c", "wood2": "#7a4f26", "metal": "#98a2b0", "metal2": "#5c6675", "dark": "#2f3542",
			"darker": "#1c2029", "plastic": "#d8d2bd", "accent": "#d8452e", "accent2": "#2f8f6b", "fabric": "#3c5fa8", "fabric2": "#d8d2bd",
			"leaf": "#3f8f3a", "soil": "#4f3622", "cat": "#d88a3a", "paper": "#e4dcc0", "yellow": "#e8b52f",
			"led_ok": "#58ff6a", "led_busy": "#66d0ff", "led_bad": "#ff3020", "screen_bg": "#0a1c14", "screen_ink": "#58ff6a", "sky": "#a8dcff", "sky2": "#e8f4ff", "rgb": "#ff5fae"},
		"ui": {"panel": "#262d47", "panel2": "#39436a", "border": "#8c9ad0", "text": "#f2efdf", "muted": "#a9b2d6", "accent": "#e8b52f", "accent_text": "#e8b52f", "on_accent": "#1b2138",
			"meter": "#e8b52f", "good": "#7be07a", "bad": "#ff9585", "radius": 0, "border_w": 3, "shadow": 0, "font": "Jersey15-Regular", "bold": "Jersey15-Regular", "size": 22}
	},
]

## Moods of the cozy diorama. Each one lists only what differs from "cozy".
const MOODS := [
	{"id": "cozy", "name": "Golden Hour", "text": "Late sun through the window, dust in the air, lamp already on.",
		"beam": 8.0, "beam_color": "#ffb866", "fog": 0.02, "motes": true, "fairy": true, "dof": 0.045, "vignette": 0.32, "gain": "#fffaf0", "saturation": 1.05,
		"lamp_energy": 1.1, "sun_energy": 0.9},
	{"id": "cozy_rain", "name": "Rainy Evening", "text": "Rain outside, warm lamps inside, and your LEDs doing their thing.",
		"rain": true, "fairy": true, "dof": 0.045, "vignette": 0.42, "gain": "#f4f6ff", "saturation": 1.05, "window": 3, "glow": 0.9, "led": 4.0,
		"bg_top": "#3d5266", "bg_bottom": "#1f2c3d", "base": "#26364a",
		"sun": "#8fb0e0", "sun_energy": 0.32, "ambient": "#6f8fc0", "ambient_energy": 0.42, "lamp": "#ffa552", "lamp_energy": 2.7,
		"colors": {"wall": "#d9c8b4", "wall2": "#cdb9a4", "trim": "#e6dccb", "sky": "#6d86a8", "sky2": "#2e3f5c", "far": "#1d2940", "fairy": "#ffc878", "screen_bg": "#0d1b24"},
		"ui": {"panel": "#2a3646", "panel2": "#364658", "border": "#4a5d73", "text": "#f6ead8", "muted": "#b3bdc9", "accent": "#e8935a", "accent_text": "#f2ab78", "on_accent": "#2a1a10",
			"meter": "#74b8b0", "good": "#8fd39b", "bad": "#ff9a85"}},
	{"id": "cozy_morning", "name": "Fresh Morning", "text": "Pale wood, clean light and the first coffee.",
		"beam": 5.0, "beam_color": "#fff0cc", "fog": 0.012, "motes": true, "dof": 0.04, "vignette": 0.14, "gain": "#ffffff", "saturation": 0.98,
		"bg_top": "#d3e6df", "bg_bottom": "#a9cdc6", "base": "#a9c9c2",
		"sun": "#fff6e6", "sun_energy": 1.05, "ambient": "#d3e2ee", "ambient_energy": 0.62, "lamp": "#ffe2b8", "lamp_energy": 0.5, "glow": 0.25,
		"colors": {"wall": "#f0efe8", "wall2": "#e4ebe2", "trim": "#ffffff", "floor": "#dcb98d", "floor2": "#cda678", "wood": "#d9b385", "wood2": "#b98f62",
			"fabric": "#8fb8a8", "fabric2": "#fbf4e8", "accent": "#ec8f78", "accent2": "#5fae9f", "yellow": "#f2c766", "brick": "#d9a08a", "mortar": "#c08a76", "concrete": "#cbc9c0", "concrete2": "#b8b6ad",
			"sky": "#f4fbff", "sky2": "#a9daf0", "far": "#8dbb95"},
		"ui": {"panel": "#ffffff", "panel2": "#eef4f0", "border": "#d5e2dc", "text": "#2f3d3a", "muted": "#5f706b", "accent": "#c4573f", "accent_text": "#a9462f", "on_accent": "#ffffff",
			"meter": "#3f9183", "good": "#2c7a4b", "bad": "#b83b2b"}},
	{"id": "cozy_clay", "name": "Clay Toybox", "text": "Everything looks shaped by hand, thumbprints included.",
		"bevel": 3.2, "clay": 0.34, "roughness": 0.92, "dof": 0.06, "vignette": 0.2, "gain": "#fffaf6", "saturation": 1.08,
		"bg_top": "#f0b9a0", "bg_bottom": "#dd9580", "base": "#d58d78",
		"sun": "#fff0dc", "sun_energy": 1.3, "ambient": "#e6cfe0", "ambient_energy": 0.6, "lamp": "#ffc68a", "lamp_energy": 1.0, "glow": 0.3, "ssao": 3.0,
		"colors": {"wall": "#8fc1b5", "wall2": "#85b8ac", "trim": "#fbeedd", "floor": "#e2a868", "floor2": "#d99a58", "wood": "#d98f55", "wood2": "#b86f42", "metal": "#a9b4c4", "metal2": "#7d8aa0",
			"dark": "#4b4d68", "darker": "#383a54", "plastic": "#fff4e6", "fabric": "#e8735f", "fabric2": "#fff0dc", "accent": "#f0803f", "accent2": "#3f9fa0", "yellow": "#f6c244", "leaf": "#6fb35a",
			"brick": "#d9806a", "mortar": "#c26d5a", "concrete": "#c9bfb8", "concrete2": "#b9aea7", "sky": "#ffeec2", "sky2": "#8fd0e6", "far": "#7fbf78"},
		"ui": {"panel": "#fff6ec", "panel2": "#fbe3d0", "border": "#efc4a8", "text": "#4a3038", "muted": "#7d5c60", "accent": "#c0503a", "accent_text": "#a8432f", "on_accent": "#ffffff",
			"meter": "#3f8f90", "good": "#35784a", "bad": "#b5342c", "radius": 20}},
]

## Weather for the "auto" setting: a new mood every few days, never the same twice in a row.
const SPELL_DAYS := 5
const WEATHER := ["cozy_morning", "cozy", "cozy_rain", "cozy", "cozy_morning", "cozy_rain", "cozy_morning", "cozy_rain"]

static func weather(day: int) -> String:
	@warning_ignore("integer_division")
	return WEATHER[((day - 1) / SPELL_DAYS) % WEATHER.size()]

static var _built := {}

static func by_id(id: String) -> Dictionary:
	if _built.is_empty():
		for m in MOODS:
			var s: Dictionary = LIST[0].duplicate(true)
			for key in m:
				if m[key] is Dictionary: s[key].merge(m[key], true)
				else: s[key] = m[key]
			_built[m.id] = s
	if _built.has(id):
		return _built[id]
	for s in LIST:
		if s.id == id:
			return s
	return _built["cozy"]
