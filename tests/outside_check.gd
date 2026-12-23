extends RefCounted
## Checks for the surroundings of the rooms, used by run_tests.gd.

const Outside := preload("res://src/world/outside.gd")
const Kit := preload("res://src/world/kit.gd")
const Styles := preload("res://src/world/styles.gd")
const Content := preload("res://src/core/content.gd")

## Just enough of world.gd: a camera and the point it looks at.
class Eye extends Node:
	var camera := Node3D.new()
	var focus := Vector3.ZERO

static func make(eye: Node, room: Dictionary, look := "study+golden", season := "summer", quality := "high") -> Node3D:
	var style := Styles.by_id(look)
	return Outside.build(eye, Kit.new(style), style, season, room, quality)

## Turns the camera around the room and returns the worst number of points that cover the room, with the
## angle. Every point of the scenery is thrown onto the floor, away from the camera.
static func covered(o: Node3D, eye: Eye, room: Dictionary, step := 3) -> Array:
	var size := Vector2(room.size[0], room.size[1])
	var inside := Rect2(Vector2.ZERO, size).grow(-0.25)
	eye.focus = Vector3(size.x / 2.0, 0.75, size.y / 2.0)
	var points := []
	for mi: MeshInstance3D in o.find_children("*", "MeshInstance3D", false, false):
		if mi.material_override != o._solid or mi.mesh.get_surface_count() == 0: continue
		var all: Array = mi.mesh.surface_get_arrays(0)
		points.append([all[Mesh.ARRAY_VERTEX], all[Mesh.ARRAY_TEX_UV]])
	var worst := [0, "", {}]
	for pitch: float in [0.3, 0.62, 1.35]:
		for yaw in 8:
			var a := yaw * PI / 4.0
			var dist := 6.4 + maxf(size.x, size.y) * 1.35
			eye.camera.position = eye.focus + Vector3(sin(a) * cos(pitch), sin(pitch), cos(a) * cos(pitch)) * dist
			o._look(10.0)
			o._look(10.0)
			var c := eye.camera.position
			var bad := 0
			var who := {}
			for part in points:
				var v: PackedVector3Array = part[0]
				var uv: PackedVector2Array = part[1]
				for i in range(0, v.size(), step):
					var y := v[i].y
					if y < 0.12 or y > c.y - 0.1: continue
					var k := c.y / (c.y - y)
					if not inside.has_point(Vector2(c.x + (v[i].x - c.x) * k, c.z + (v[i].z - c.z) * k)): continue
					var thing := int(uv[i].x)
					if thing > 0 and o.shown(thing) < 0.5: continue
					if thing == 0 and room.id == "basement" and o.block_at(v[i].x, v[i].z) < 0.5: continue     # The shader cuts the street here.
					bad += 1
					who[thing] = v[i]
			if bad > worst[0]: worst = [bad, "pitch %.2f yaw %d" % [pitch, yaw], who]
	return worst
