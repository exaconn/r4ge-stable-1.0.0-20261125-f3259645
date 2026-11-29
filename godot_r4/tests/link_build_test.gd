## The LINK BATTLE's build check (docs/review.md #15, #17), two instances (headless, real time): `--host` listens,
## `--guest` joins it by a host name (localhost: resolved off the main thread) and must connect; `--guest --other`
## joins with another build (NetLink.build_id set for the test) and must be refused with the two builds named.
## `--port=N` (24560 by default). The guest's exit code is the verdict.
## suite.txt: realtime headless link_build_test:-- --host & link_build_test:-- --guest
extends SceneTree

var link := NetLink.new()
var n := 0
var args := OS.get_cmdline_user_args()
var port := 24560
var result := ""


func _initialize() -> void:
	for a in args:
		if a.begins_with("--port="):
			port = int(a.substr(7))
	link.connected.connect(func(): result = "connected")
	link.disconnected.connect(func(r: String): result = "refused: " + r)
	if args.has("--host"):
		print("host on %d: %s, build %s" % [port, error_string(link.host_game(port, false)), NetLink.build_id()])
		return
	if args.has("--other"):
		NetLink._build = "other00"
		NetLink._build_read = true
	var err := link.join_game("localhost:%d" % port)
	print("guest, build %s: join localhost: %s, state %s" % [NetLink.build_id(), error_string(err), link.state])


func _process(_d: float) -> bool:
	n += 1
	link.poll()
	if args.has("--host"):
		if n >= 400:
			link.close()
			return true
		return false
	if result == "" and n < 300:
		return false
	var other := args.has("--other")
	var ok := result.contains("different version of the game") and result.contains("other00") if other \
			else result == "connected"
	print("%s guest%s: %s" % ["ok  " if ok else "FAIL", " with another build" if other else "", result])
	link.close()
	quit(0 if ok else 1)
	return false
