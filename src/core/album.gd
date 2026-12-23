extends RefCounted
## Pictures of a world's milestones. They live in a folder next to the save file, with one list file.

const LIST := "album.json"
const MOST := 60                  ## the oldest ordinary picture makes room for a new one
const SIZE := Vector2i(960, 540)

static var open_world := ""       ## the world whose album hangs on the walls right now, set by main.gd

static func folder(world_path: String) -> String:
	return world_path.get_basename() + "-album/"

## Oldest first: {file, day, text, keep}
static func pictures(world_path: String) -> Array:
	var path := folder(world_path) + LIST
	if world_path == "" or not FileAccess.file_exists(path):
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Array:
		return []
	return data.filter(func(p): return p is Dictionary and p.has_all(["file", "day", "text"]) and FileAccess.file_exists(folder(world_path) + str(p.file).get_file()))

## keep marks the big moments, which are never thrown out.
static func add(world_path: String, image: Image, day: int, text: String, keep := false) -> bool:
	if world_path == "" or image == null or image.is_empty():
		return false
	var dir := folder(world_path)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var list := pictures(world_path)
	var small := _middle(image)
	small.convert(Image.FORMAT_RGB8)
	small.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	var number := 1
	for p in list:
		number = maxi(number, int(str(p.file).get_basename().trim_prefix("picture-")) + 1)
	var file := "picture-%03d.jpg" % number
	if small.save_jpg(dir + file, 0.88) != OK:
		return false
	list.append({"file": file, "day": day, "text": text, "keep": keep})
	while list.size() > MOST:
		var old: Array = list.filter(func(p): return not p.get("keep", false))
		if old.is_empty(): old = list
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + str(old[0].file)))
		list.erase(old[0])
	return _write(world_path, list)

## The name of a picture as something to hang on the wall, see makers.gd. A framed picture is never thrown out.
static func framed(world_path: String, file: String) -> String:
	var list := pictures(world_path)
	for p in list:
		if p.file != file: continue
		p.keep = true
		_write(world_path, list)
		return "art:photo.%d.%d" % [int(file.get_basename().trim_prefix("picture-")), int(p.day)]
	return ""

static func _write(world_path: String, list: Array) -> bool:
	var f := FileAccess.open(folder(world_path) + LIST, FileAccess.WRITE)
	if f == null: return false
	f.store_string(JSON.stringify(list, "\t"))
	return true

static func load_picture(world_path: String, file: String) -> Texture2D:
	var image := Image.load_from_file(ProjectSettings.globalize_path(folder(world_path) + file.get_file()))
	return ImageTexture.create_from_image(image) if image else null

## Cuts the middle out in 16:9, so pictures from any window look alike.
static func _middle(image: Image) -> Image:
	var wide := float(image.get_width()) / image.get_height()
	var want := float(SIZE.x) / SIZE.y
	var w := image.get_width() if wide <= want else int(image.get_height() * want)
	var h := image.get_height() if wide >= want else int(image.get_width() / want)
	@warning_ignore("integer_division")
	return image.get_region(Rect2i((image.get_width() - w) / 2, (image.get_height() - h) / 2, w, h))
