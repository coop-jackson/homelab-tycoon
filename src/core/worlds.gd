extends RefCounted
## The list of saved worlds. Every world is one file in user://worlds/, with a backup next to it.

const Content := preload("res://src/core/content.gd")
const Album := preload("res://src/core/album.gd")

const FOLDER := "user://worlds/"
const REMOVED := "user://worlds/removed/"

static func _absolute(path: String) -> String:
	return ProjectSettings.globalize_path(path)

## Newest first: {path, name, room, day, money, saved_at, readable}
static func list() -> Array:
	var out := []
	var seen := {}
	if not DirAccess.dir_exists_absolute(_absolute(FOLDER)):
		return out
	for file in DirAccess.get_files_at(FOLDER):
		# A world whose main file is gone can still be opened from its backup.
		var path := FOLDER + file.trim_suffix(".bak")
		if not path.ends_with(".json") or "-damaged-" in path or seen.has(path):
			continue
		seen[path] = true
		var data := _read(path)
		if data.is_empty():
			data = _read(path + ".bak")
		var about: Variant = data.get("world", {})
		var room := clampi(int(data.get("room", 0)), 0, Content.rooms().size() - 1)
		out.append({"path": path, "name": str(about.get("name", "My homelab")) if about is Dictionary else "My homelab", "room": Content.rooms()[room].name,
			"day": int(float(data.get("hours", 0.0)) / 24.0) + 1, "money": float(data.get("money", 0.0)), "saved_at": float(data.get("saved_at", 0.0)), "readable": not data.is_empty()})
	out.sort_custom(func(a, b): return a.saved_at > b.saved_at)
	return out

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	return json.data if json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary else {}

## A free file name made from the world's name.
static func new_path(name: String) -> String:
	DirAccess.make_dir_recursive_absolute(_absolute(FOLDER))
	var base := ""
	for c in name.to_lower():
		base += c if c in "abcdefghijklmnopqrstuvwxyz0123456789" else "-"
	base = base.lstrip("-").rstrip("-").left(40)
	if base == "":
		base = "world"
	var path := FOLDER + base + ".json"
	var n := 2
	while FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
		path = "%s%s-%d.json" % [FOLDER, base, n]
		n += 1
	return path

## Removed worlds are moved to a folder, not erased, so a wrong click can be undone by hand.
static func remove(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(_absolute(REMOVED))
	for ending in ["", ".bak"]:
		if FileAccess.file_exists(path + ending):
			DirAccess.rename_absolute(_absolute(path + ending), _absolute("%s%s-%d.json%s" % [REMOVED, path.get_file().get_basename(), int(Time.get_unix_time_from_system()), ending]))
	var album := Album.folder(path)
	if DirAccess.dir_exists_absolute(_absolute(album)):
		DirAccess.rename_absolute(_absolute(album), _absolute("%s%s-%d-album" % [REMOVED, path.get_file().get_basename(), int(Time.get_unix_time_from_system())]))

## Before version 0.3 there was a single save.
static func adopt_old_save() -> void:
	var old := "user://save.json"
	if not FileAccess.file_exists(old) and not FileAccess.file_exists(old + ".bak"):
		return
	var path := new_path("My homelab")
	for ending in ["", ".bak"]:
		if FileAccess.file_exists(old + ending):
			DirAccess.rename_absolute(_absolute(old + ending), _absolute(path + ending))
