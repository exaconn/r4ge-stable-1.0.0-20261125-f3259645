## Every 3D shader of the game (shaders/*.gdshader) drawn once, unseen, while the title screen plays: the GPU driver
## compiles each when it is first drawn and Godot keeps the result in its shader cache (user://shader_cache), so the
## first race or menu that shows one finds it ready instead of compiling it while loading (about half a second on the
## first race with an empty cache; more with Direct3D 12). With the cache full it only reads it back. Not in the game.
## An autoload (ShaderWarmup), gone once done.
extends SubViewport

const DIR := "res://shaders/"
const FRAMES := 3                  # drawn this many frames (the compilations finish on the render thread), then gone

var _left := FRAMES
var _t0 := 0


func _init() -> void:
	size = Vector2i(64, 64)
	own_world_3d = true
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 4)
	add_child(cam)
	var shaders := Array(DirAccess.get_files_at(DIR)).filter(func(f: String): return f.ends_with(".gdshader"))
	for i in shaders.size():
		var sh: Shader = load(DIR + shaders[i])
		if sh == null or sh.get_mode() != Shader.MODE_SPATIAL:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = sh
		var quad := MeshInstance3D.new()
		quad.mesh = QuadMesh.new()
		quad.material_override = mat
		quad.position = Vector3(-1.5 + (i % 6) * 0.6, -1.0 + (i / 6) * 0.6, 0)
		add_child(quad)


func _ready() -> void:
	# the same antialiasing as the game's views (the shaders' pipelines are made for it): read once the main scene
	# has set the window's (its _ready comes after the autoloads')
	(func(): msaa_3d = get_tree().root.msaa_3d).call_deferred()
	_t0 = Time.get_ticks_msec()


func _process(_delta: float) -> void:
	_left -= 1
	if _left < 0:
		print_verbose("ShaderWarmup: %d ms" % (Time.get_ticks_msec() - _t0))
		queue_free()
