## The lounge's demonstration switch (Main._lounge_next): the time of each part (debug, not in the suite): the new
## race built (_lounge_next: Race._ready inside add_child) and the next frames' lengths. Several switches in a row.
## godot --path godot_r4 -s res://tests/lounge_switch_cost.gd -- --homeshot --shotframe=999999
extends SceneTree

var main: Node
var n := 0
var last_us := 0
var switches := 0
var watch := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	n += 1
	var now := Time.get_ticks_usec()
	var dt := (now - last_us) / 1000.0
	last_us = now
	if watch > 0:
		watch -= 1
		if dt > 25.0:
			print("   frame +%d: %.0f ms" % [12 - watch, dt])
	if n > 200 and n % 240 == 0 and main.get("_lounge_vp") != null:
		var t0 := Time.get_ticks_usec()
		main.call("_lounge_next")
		print("switch %d: _lounge_next %.0f ms" % [switches, (Time.get_ticks_usec() - t0) / 1000.0])
		switches += 1
		watch = 12
		last_us = Time.get_ticks_usec()
	return switches >= 4 and watch == 0
