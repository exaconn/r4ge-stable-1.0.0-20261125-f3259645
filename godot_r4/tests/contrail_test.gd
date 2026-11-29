## The planes' trails (ActorEffects; with display): a demo race on course `--course=N` (9: WONDERHILL's airliner,
## actor 4, its contrail; 1 / 3 / 13: the fighters' smoke) run until actor `--actor=K` is shown with its trail grown,
## then a camera of the test's own beside the trail: a picture with the trails as here (trail_<course>_new.png:
## ActorEffects.trail_improved) and one as the game draws them (trail_<course>_old.png).
## `--points`: the distances between the trail's first positions printed.
## godot --path godot_r4 -s res://tests/contrail_test.gd -- [--course=N] [--actor=K] [--points]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var shot_at := -1
var course_id := 9
var actor := 4
var cam: Camera3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--course="):
			course_id = int(a.substr(9))
		elif a.begins_with("--actor="):
			actor = int(a.substr(8))
	race = Race.new()
	race.course_id = course_id
	race.demo = true
	root.add_child(race)


func _save(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)
	print("saved ", name, " at tick ", race.frame)


func _process(_d: float) -> bool:
	n += 1
	if race.actors == null or race.actors.actors.size() <= actor:
		return n > 40000
	var ac: CourseActors.Actor = race.actors.actors[actor]
	var style := int(race.actors.recs[actor][3])
	if shot_at < 0:
		if ac.active == 1 and ac.anim % 100 != 0 and ac.timer > (300 if style % 10 == 3 else 60):
			# the camera beside the trail's first half, looking at it from below
			var fx := race.actors.effects
			var base := 0 if style % 10 == 3 else (style / 10) * ActorEffects.SMOKE
			var far := ActorEffects._world8(fx._tget(base + (16 if style % 10 == 3 else 10)))
			var a := ac.node.global_position
			var mid := (a + far) * 0.5
			var along := far - a
			var side := Vector3(-along.z, 0, along.x).normalized()
			cam = Camera3D.new()
			cam.far = 20000.0
			race.add_child(cam)
			cam.global_position = mid + side * maxf(along.length() * 0.45, 25.0) + Vector3.DOWN * along.length() * 0.15
			cam.look_at(mid)
			cam.make_current()
			print("actor %d style %d at %s, trail %.0f long, camera %.0f away" % [actor, style, a, along.length(),
					cam.global_position.distance_to(mid)])
			shot_at = n
	elif n == shot_at + 3:
		if OS.get_cmdline_user_args().has("--points"):
			var fx := race.actors.effects
			var base := 0 if style % 10 == 3 else (style / 10) * ActorEffects.SMOKE
			var prev := ac.node.global_position
			var out := []
			for k in range(1, 12):
				var q := ActorEffects._world8(fx._tget(base + k))
				out.append("%.1f" % q.distance_to(prev))
				prev = q
			print("points apart (m): ", out)
		_save("trail_%d_new.png" % course_id)
		ActorEffects.trail_improved = false
	elif n == shot_at + 6:
		_save("trail_%d_old.png" % course_id)
		ActorEffects.trail_improved = true
		return TestExit.finish(self)
	return n > 40000
