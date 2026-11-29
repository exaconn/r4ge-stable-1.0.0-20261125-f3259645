## Course switch: race on course 1, back to the menu, race on course 3 (menu course 2). The course materials share
## their names (VRAM tpage / CLUT) between courses, so course 3 must not reuse course 1's textures. Each check once
## the race is built (Main adds it after loading its music: its sky set); the sky shown too (the main menu's
## demonstration, on its own course, shares the material cache).
## godot --path godot_r4 -s res://tests/course_switch_test.gd
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var n := 0
var main: Node
var fails := 0
var step := 0
var wait := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


## The race on `course` built: its world's materials and its sky's textures all of that course.
func _built(course: int) -> bool:
	var race: Race = main.get("_race")
	return race != null and race.is_inside_tree() and race.course_id == course and race.sky != null


func _check(course: int) -> void:
	var race: Race = main.get("_race")
	var dir := "res://data/courses/course_%04d/" % course   # course_NNNN_tex/ and course_NNNN_sky_tex/
	var bad := 0
	for key: String in Race._ps1_cache:
		var tex: Texture2D = (Race._ps1_cache[key] as ShaderMaterial).get_shader_parameter("page")
		if tex and not tex.resource_path.begins_with(dir):
			bad += 1
			print("  %s -> %s" % [key, tex.resource_path])
	var sky_bad := 0
	for mi in race.sky.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		for i in m.get_surface_count():
			var sm := m.surface_get_material(i) as ShaderMaterial
			var t: Texture2D = sm.get_shader_parameter("page") if sm else null
			if t and not t.resource_path.begins_with(dir):
				sky_bad += 1
	print("course %d (tick %d): %d materials, %d with another course's texture; sky: %d of another course" % [course,
			n, Race._ps1_cache.size(), bad, sky_bad])
	fails += bad + sky_bad


func _physics_process(_delta: float) -> bool:
	n += 1
	match step:
		0:
			if n == 5:
				main.get("_menu").course.select(0)
				main.call("_start")
				step = 1
		1:
			if _built(1):
				wait += 1
				if wait == 30:
					_check(1)
					main.call("_back")
					wait = 0
					step = 2
		2:
			wait += 1
			if wait == 10:
				main.get("_menu").course.select(1)
				main.call("_start")
				wait = 0
				step = 3
		3:
			if _built(3):
				wait += 1
				if wait == 30:
					_check(3)
					print("PASS" if fails == 0 else "FAIL")
					return TestExit.finish(self, 0 if fails == 0 else 1)
	if n > 3000:
		print("FAIL (a race not built in time, step %d)" % step)
		return TestExit.finish(self, 1)
	return false
