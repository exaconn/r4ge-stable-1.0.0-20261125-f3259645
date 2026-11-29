## The Grand Prix's Game Over and the pages' wait (with display): a season (DRT Assoluto) on its first race's page,
## B twice gives it up: the wait (MenuWait, the R logo turning: captured gp_wait_logo.png at its frame 30, then
## gp_wait_logo_2.png at 44), the Game Over (captured gp_over.png at its frame 90, the music mood logged), A from its
## frame 64: it fades out and the menu goes back (`back`). Then out of chances: the Game Over with the committee's
## letter (captured gp_over_letter.png).
## godot --path godot_r4 -s res://tests/gp_over_test.gd
extends SceneTree

const TestInput := preload("res://tests/test_input.gd")

var gp: GrandPrixMenu
var n := 0
var step := 0
var backs := 0


func _initialize() -> void:
	PadInput.setup_actions()
	gp = GrandPrixMenu.make()
	root.add_child(gp)
	gp.back.connect(func(): backs += 1)
	gp.music_changed.connect(func(m: String, _f: float): print("music ", m))
	gp.season = GpSeason.new(0, 1)


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OS.get_user_data_dir() + "/" + name)


func _process(_delta: float) -> bool:
	n += 1
	var w: MenuWait = gp.get("_wait")
	var over: GpGameOver = gp.get("_over")
	if n == 2:
		gp.call("_show_now", GrandPrixMenu.Page.RACE)
	match step:
		0:
			if n == 20 or n == 26:
				TestInput.pad(JOY_BUTTON_B)
			if gp.waiting():
				step = 1
		1:
			if w.t >= 30:
				_shot("gp_wait_logo.png")
				step = 2
		2:
			if w.t >= 44:
				_shot("gp_wait_logo_2.png")
				step = 3
		3:
			if over and over.t >= 90 and not gp.waiting():
				_shot("gp_over.png")
				print("page ", GrandPrixMenu.Page.keys()[gp.page], "  letter ", over.letter)
				TestInput.pad(JOY_BUTTON_A)
				step = 4
		4:
			if backs > 0:
				print("back after the Game Over, frame ", n)
				# out of chances: four tries used
				gp.season = GpSeason.new(0, 1)
				for i in 4:
					gp.season.record(8, 1 << 30, [])
				print("retired ", gp.season.retired())
				gp.call("_show_now", GrandPrixMenu.Page.OVER)
				step = 5
		5:
			if over and over.t >= 90:
				_shot("gp_over_letter.png")
				print("letter ", over.letter)
				return true
	if n > 2000:
		print("timeout at step ", step)
		return true
	return false
