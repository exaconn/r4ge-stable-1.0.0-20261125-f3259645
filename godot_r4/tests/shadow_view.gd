## Car shadows (OPTIONS > Video > Car shadows, CarView.shadow_style): a Grand Prix race on `--course=N` with the
## demo pilot, `--style=S` (0 game, 1 soft, 2 projected); at the ticks of `--shots=a,b,..` the race held and the
## player's car seen from its right and above (a camera of this test; --top: from straight above; --front: low, from its
## front left: the shadow must not darken the bumper nor the sills), the picture saved to
## user://shadow_<course>_<style>_<tick>.png (with a display); prints the player's shadow parameters.
## godot --path godot_r4 -s res://tests/shadow_view.gd -- --course=1 --style=2 --shots=200,400,700 [--car=0069] [--top|--front]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

var race: Race
var n := 0
var style := 2
var course := 1
var shots: Array[int] = [200, 400, 700]
var side: Camera3D
var hold := -1      # frames left before the held race's picture
var done := 0
var car := ""       # --car=ENTRY: the player's car (the race's default without)
var top := false    # --top: from straight above instead
var front := false  # --front: low, from its front left (the bumper and the sills over the shadow: never darkened)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--style="):
			style = int(a.substr(8))
		elif a.begins_with("--course="):
			course = int(a.substr(9))
		elif a.begins_with("--car="):
			car = a.substr(6)
		elif a == "--front":
			front = true
		elif a == "--top":
			top = true
		elif a.begins_with("--shots="):
			shots.clear()
			for s in a.substr(8).split(","):
				shots.append(int(s))
	CarView.shadow_style = style
	physics_interpolation = false
	race = Race.new()
	race.course_id = course
	race.demo = true
	race.grand_prix = true
	if car != "":
		race.car_entry = car
	root.add_child(race)
	side = Camera3D.new()
	side.fov = 50.0
	root.add_child(side)


func _process(_d: float) -> bool:
	if hold < 0:
		if race.process_mode != Node.PROCESS_MODE_DISABLED:
			n = race.frame
		if done < shots.size() and race.frame >= shots[done]:
			race.process_mode = Node.PROCESS_MODE_DISABLED
			var body := race.view.parts["body"] as Node3D
			var c := race.view.body_centre()
			var right := body.global_basis.x.normalized()
			var fwd := -body.global_basis.z.normalized()
			side.global_position = c + right * 4.5 - fwd * 2.0 + Vector3.UP * 3.0
			side.look_at(c - Vector3.UP * 0.3)
			if front:
				side.global_position = c - right * 3.0 + fwd * 4.0 + Vector3.UP * 0.9
				side.look_at(c - Vector3.UP * 0.2)
			if top:
				side.global_position = c + Vector3.UP * 9.0
				side.look_at(c, fwd)
			side.make_current()
			hold = 3
		return TestExit.end(self, done >= shots.size())
	hold -= 1
	if hold > 0:
		return false
	var sh := race.view.parts.get("shadow") as MeshInstance3D
	var vp: SubViewport = race.view._shadow_vp
	print("frame %d  style %d  strength %s  tyres %s  mask %s  map %s" % [race.frame, style,
			sh.get_instance_shader_parameter(&"strength") if sh else null,
			sh.get_instance_shader_parameter(&"tyres") if sh else null, vp.render_target_update_mode if vp else -1,
			sh.get_instance_shader_parameter(&"map_c") if sh else null])
	if vp and style == CarView.SHADOW_SOFT:
		_check_soft(sh, vp.get_texture().get_image())
	if vp and DisplayServer.get_name() != "headless":
		vp.get_texture().get_image().save_png(OS.get_user_data_dir() + "/shadow_mask_%d_%d.png" % [course, style])
	if DisplayServer.get_name() != "headless":
		root.get_viewport().get_texture().get_image().save_png(
				OS.get_user_data_dir() + "/shadow_%d_%d_%04d.png" % [course, style, race.frame])
	race.camera.make_current()
	race.process_mode = Node.PROCESS_MODE_INHERIT
	done += 1
	hold = -1
	return TestExit.end(self, done >= shots.size())


## The soft mask read as ps1_car_shadow_map.gdshader reads it: each triangle of the game's polygon covered at its
## centre (the wrong way round, the STARLIGHT's front wheel blocks fell on its narrow body's gap). Prints "mask
## orientation: ok" or the triangles missed.
func _check_soft(sh: MeshInstance3D, img: Image) -> void:
	var c: Vector4 = sh.get_instance_shader_parameter(&"map_c")
	var u: Vector3 = sh.get_instance_shader_parameter(&"map_u")
	var v: Vector3 = sh.get_instance_shader_parameter(&"map_v")
	var tri: PackedVector3Array = (race.view._shadow_poly as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var missed := 0
	for t in range(0, tri.size() - 2, 3):
		var r := (tri[t] + tri[t + 1] + tri[t + 2]) / 3.0 - Vector3(c.x, c.y, c.z)
		var uv := Vector2(r.dot(u), -r.dot(v)) / c.w + Vector2(0.5, 0.5)
		var px := Vector2i(clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1),
				clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1))
		if img.get_pixelv(px).a < 0.5:
			missed += 1
	print("mask orientation: ok" if missed == 0 else "mask orientation: %d triangles missed" % missed)
