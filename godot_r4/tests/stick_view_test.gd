## Right stick per view (course 1, the demo pilot, the stick full right): none in the in-car view; the hood view
## turned about its eye while the mirror is not shown (time attack); not while it shows (with "gp": a Grand Prix,
## the hood view from the start, the stick pushed once the mirror is on screen).
## godot --path godot_r4 -s res://tests/stick_view_test.gd -- [gp]
extends SceneTree

const TestExit := preload("res://tests/test_exit.gd")

const TestInput := preload("res://tests/test_input.gd")

var race: Race
var n := 0
var gp := false
var at := -1      # gp: the tick the mirror showed


func _initialize() -> void:
	gp = OS.get_cmdline_user_args().has("gp")
	race = Race.new()
	race.course_id = 1
	race.demo = true
	race.grand_prix = gp
	root.add_child(race)


func _physics_process(_delta: float) -> bool:
	n += 1
	if gp:
		race.chase_back = R4Camera.HOOD
		if at < 0 and race._mirror_shown:
			at = n
			TestInput.stick(1.0, 0.0)
		if at >= 0 and n == at + 40:
			print("hood (mirror %s): orbit yaw %d pitch %d" % [race._mirror_shown, race.cam.orbit_yaw,
					race.cam.orbit_pitch])
			TestInput.stick(0.0, 0.0)
			return TestExit.finish(self)
		return TestExit.end(self, n >= 3000)
	if n == 300:
		race.car.flags |= 0x100
		TestInput.stick(1.0, 0.0)
	if n == 340:
		print("in-car: orbit yaw %d pitch %d" % [race.cam.orbit_yaw, race.cam.orbit_pitch])
		race.car.flags &= ~0x100
		race.chase_back = R4Camera.HOOD
	if n == 380:
		var fwd := -race.camera.global_transform.basis.z
		var body := -(race.view.parts["body"] as Node3D).global_transform.basis.z
		print("hood (mirror %s): orbit yaw %d pitch %d  view vs body %.0f deg" % [race._mirror_shown,
				race.cam.orbit_yaw, race.cam.orbit_pitch, rad_to_deg(fwd.angle_to(body))])
		TestInput.stick(0.0, 0.0)
	return TestExit.end(self, n >= 400)
