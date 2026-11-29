## OPTIONS > Input, by player:
## - players 1 to 4: what the player plays with in the VS BATTLE (PlayerInputs: none by default,
##   the keyboard's W A S D or arrows, or a pad), and each one's own steering dead zone (the left stick while racing:
##   PadInput.steer_deadzones; player 1 drives the one-player races) and triggers' throttle and brake curves
##   (PadInput.trigger_curve) and max ranges (PadInput.trigger_range: the share of the travel that gives 255, for a
##   trigger stopping short of its end; made here under the curves), shown only with the modern layout (the classic
##   one has no analog throttle / brake), its
##   left stick as the neGcon (PadInput.stick_negcon: the neGcon's steering lock, an addition), and its pad layout in
##   the race (PadInput.layouts: classic cross / square the throttle / brake, L2 / R2 the gears; modern R2 / L2 the
##   throttle / brake, cross / square the gears; not the menus'), those shown only while the player plays with a pad
##   (not the keyboard alone,
##   nor a steering wheel: its own tab; players 3 and 4 only in a VS BATTLE of that many);
## - the menus: the stick's dead zone (one push = one step, PadInput.set_menu_deadzone);
## - the pads connected, live (_live, at its end): each one's name, whether Godot knows it as a pad, what the system says
##   of it (Input.get_joy_info: XInput, Steam Input, vendor and product), its six axes as Godot reads them, and for
##   player 1's the throttle and brake bytes its triggers give: what a pad that misbehaves on another machine sends
##   (a PS4 pad's throttle held at half on Windows).
## Saved with the settings (`changed`). The steering wheel has its own tab (WheelTab).
## The layout is scenes/input_tab.tscn (edited in the scene): per player %Choice1-4, %LayoutRow1-4 (%Layout1-4),
## %SteerLabel1-4, %Steer1-4, %Negcon1-4,
## %ThrottleLabel1-4, %Throttle1-4, %BrakeLabel1-4, %Brake1-4;
## %MenuLabel, %MenuDeadzone.
class_name InputTab
extends VBoxContainer

signal changed

const SCENE := "res://scenes/input_tab.tscn"

var _choice: Array[OptionButton] = []
var _steer: Array[HSlider] = []
var _steer_label: Array[Label] = []
var _layout: Array[OptionButton] = []
var _negcon: Array[CheckBox] = []
var _curve: Array = []          # per player 1 / 2: [[throttle slider, its label], [brake slider, its label]]
var _range: Array = []          # per player: [[throttle max range slider, its label], [brake's]] (made here)

var _live: Label                 # the pads connected, live (_update_live)
var _live_t := 0.0

@onready var _menu_dz: HSlider = %MenuDeadzone
@onready var _menu_label: Label = %MenuLabel


static func make() -> InputTab:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	for k in 4:
		var n := k + 1
		var o: OptionButton = get_node("%%Choice%d" % n)
		o.clip_text = true   # (a long device name cut, not widening the tab)
		o.fit_to_longest_item = false
		o.item_selected.connect(func(i: int):
			PlayerInputs.choice[k] = String(o.get_item_metadata(i))
			if k == 0:
				PlayerInputs.auto_pad = false   # (chosen: no pad taken for them any more)
			_labels()
			changed.emit())
		_choice.append(o)
		var lo: OptionButton = get_node("%%Layout%d" % n)
		lo.clip_text = true
		lo.fit_to_longest_item = false
		lo.add_item("Classic: cross / square throttle / brake, L2 / R2 gears")
		lo.add_item("Modern: R2 / L2 throttle / brake, cross / square gears")
		lo.select(maxi(PadInput.LAYOUTS.find(PadInput.layouts[k]), 0))
		lo.item_selected.connect(func(i: int):
			PadInput.layouts[k] = PadInput.LAYOUTS[i]
			_labels()
			changed.emit())
		_layout.append(lo)
		_steer_label.append(get_node("%%SteerLabel%d" % n))
		var s: HSlider = get_node("%%Steer%d" % n)
		s.set_value_no_signal(float(PadInput.steer_deadzones[k]))
		s.value_changed.connect(func(v: float):
			PadInput.steer_deadzones[k] = v
			_labels()
			changed.emit())
		_steer.append(s)
		var ng: CheckBox = get_node("%%Negcon%d" % n)
		ng.set_pressed_no_signal(bool(PadInput.stick_negcon[k]))
		ng.toggled.connect(func(on: bool):
			PadInput.stick_negcon[k] = on
			changed.emit())
		_negcon.append(ng)
		var pair := []
		for c in 2:
			var nm := "Throttle" if c == 0 else "Brake"
			var sl: HSlider = get_node("%%%s%d" % [nm, n])
			sl.value_changed.connect(func(v: float):
				PadInput.trigger_curve[k][c] = PadInput.curve_exponent(v)
				_labels()
				changed.emit())
			pair.append([sl, get_node("%%%sLabel%d" % [nm, n])])
		_curve.append(pair)
		# each trigger's max range under the curves, made from the brake curve's row (not in the scene)
		var rp := []
		var at := (pair[1][0] as HSlider).get_index()
		for c in 2:
			var lb := (pair[1][1] as Label).duplicate(0) as Label
			var sl := (pair[1][0] as HSlider).duplicate(0) as HSlider
			lb.unique_name_in_owner = false
			sl.unique_name_in_owner = false
			lb.name = "%sRangeLabel%d" % ["Throttle" if c == 0 else "Brake", n]
			sl.name = "%sRange%d" % ["Throttle" if c == 0 else "Brake", n]
			sl.min_value = PadInput.RANGE_MIN
			sl.max_value = 1.0
			sl.step = 0.01
			sl.set_value_no_signal(float(PadInput.trigger_range[k][c]))
			sl.value_changed.connect(func(v: float):
				PadInput.trigger_range[k][c] = v
				_labels()
				changed.emit())
			add_child(lb)
			move_child(lb, at + 1)
			add_child(sl)
			move_child(sl, at + 2)
			at += 2
			rp.append([sl, lb])
		_range.append(rp)
	# the sliders at their own width (400), not the frame's
	for sl: Node in find_children("*", "HSlider", true, false):
		(sl as HSlider).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_menu_dz.set_value_no_signal(PadInput.menu_deadzone)
	_menu_dz.value_changed.connect(func(v: float):
		PadInput.set_menu_deadzone(v)
		_labels()
		changed.emit())
	Input.joy_connection_changed.connect(func(_d, _c): _items())
	_items()
	# (a section as Menus: its title's look copied, a line under it)
	var head := get_node("Menus") as Label
	var title := head.duplicate() as Label
	title.text = "Pads connected"
	add_child(title)
	var hint := Label.new()
	hint.text = "What the game reads, live (a capture of it helps with a pad that misbehaves)"
	hint.add_theme_color_override("font_color", Color(1, 0.94, 0.74, 1))
	add_child(hint)
	_live = Label.new()
	var mono := SystemFont.new()   # (the numbers in columns, as PerfOverlay's)
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "Menlo", "monospace"])
	_live.add_theme_font_override("font", mono)
	_live.add_theme_font_size_override("font_size", 14)
	# (wrapped: a pad's line is long, and unwrapped it widened the whole tab past the frame, the sliders with it)
	_live.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	add_child(_live)


func _process(delta: float) -> void:
	if _live == null or not is_visible_in_tree():
		return
	_live_t -= delta
	if _live_t > 0.0:
		return
	_live_t = 0.1
	_update_live()


## Each pad connected: its name and Godot's knowledge of it, the system's details, its axes (left stick X Y, right
## stick X Y, left and right triggers: 0 at rest, 1 pressed down), and player 1's throttle and brake bytes.
func _update_live() -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		_live.text = "No pad connected."
		return
	var p1 := PadInput.solo_pads()
	var lines: Array[String] = []
	for d in pads:
		lines.append_array(pad_lines(d, d in p1))
	_live.text = "\n".join(lines)


## Device d's lines (`player1`: with its throttle and brake bytes).
func pad_lines(d: int, player1: bool) -> Array[String]:
	var lines: Array[String] = []
	var info := Input.get_joy_info(d)
	var keys: Array[String] = []
	for k in ["xinput_index", "steam_input_index", "vendor_id", "product_id", "raw_name"]:
		if info.has(k):
			var v: Variant = info[k]
			keys.append("%s %s" % [k, ("%04x" % int(v)) if k.ends_with("_id") else str(v)])
	lines.append("%s%s  (%s%s)" % [PlayerInputs.device_name(d), "  [player 1]" if player1 else "",
			"known as a pad" if Input.is_joy_known(d) else "not known as a pad",
			(", " + ", ".join(keys)) if not keys.is_empty() else ""])
	var ax: Array[String] = []
	for a in 6:
		ax.append("%+.2f" % Input.get_joy_axis(d, a as JoyAxis))
	lines.append("    sticks L %s %s  R %s %s   triggers L %s  R %s" % ax)
	if player1:
		var lt := Input.get_joy_axis(d, JOY_AXIS_TRIGGER_LEFT)
		var rt := Input.get_joy_axis(d, JOY_AXIS_TRIGGER_RIGHT)
		lines.append("    throttle %d / 255, brake %d / 255 (%s layout%s)" % [PadInput.trigger_byte(rt, 0, 0),
				PadInput.trigger_byte(lt, 0, 1), PadInput.layouts[0],
				"" if PadInput.layouts[0] == "modern" else ": the triggers are the gears, not the throttle"])
	return lines


## The choices: none, the keyboards, each device connected now (by its name: PlayerInputs.device_choice; a
## wheel as one), and the player's own device when not connected. Never while one of the lists is open (done once it
## closes), and a list left as it is when its choices are the same.
func _items() -> void:
	for o in _choice:
		var pm := o.get_popup()
		if pm.visible:
			if not pm.popup_hide.is_connected(_items_later):
				pm.popup_hide.connect(_items_later, CONNECT_ONE_SHOT)
			return
	var devs: Array[String] = []
	for d in Input.get_connected_joypads():
		devs.append(PlayerInputs.device_choice(d))
	for k in 4:
		var o := _choice[k]
		var cur := String(PlayerInputs.choice[k])
		var cur_dev := PlayerInputs.choice_device(cur) if PlayerInputs.is_device(cur) else -1
		var list: Array[String] = ["none", "keys1", "keys2"]
		list.append_array(devs)
		var sel := list.find(cur)
		if sel < 0 and cur_dev >= 0:
			sel = list.find(PlayerInputs.device_choice(cur_dev))   # (the old "padN")
		if sel < 0 and PlayerInputs.is_device(cur):
			list.append(cur)                                       # (not connected)
			sel = list.size() - 1
		var same := o.item_count == list.size()
		for i in o.item_count if same else 0:
			same = same and String(o.get_item_metadata(i)) == list[i] and o.get_item_text(i) == PlayerInputs.choice_name(list[i])
		if not same:
			o.clear()
			for c: String in list:
				o.add_item(PlayerInputs.choice_name(c))
				o.set_item_metadata(o.item_count - 1, c)
		o.select(maxi(sel, 0))
	_labels()


func _items_later() -> void:
	_items.call_deferred()


func _labels() -> void:
	for k in 4:
		_steer_label[k].text = "Steering dead zone (left stick while racing%s): %.2f" % [
				", one-player races too" if k == 0 else "", float(PadInput.steer_deadzones[k])]
	_menu_label.text = "Stick dead zone in the menus (one push = one step): %.2f" % PadInput.menu_deadzone
	var inputs := PlayerInputs.resolve()
	for k in 4:
		for c in 2:
			var v := PadInput.curve_slider(float(PadInput.trigger_curve[k][c]))
			(_curve[k][c][1] as Label).text = "%s curve (%s trigger): %.2f (%s)" % ["Throttle" if c == 0 else "Brake",
					"right" if c == 0 else "left", v, "linear" if is_equal_approx(v, 1.0) else "quicker" if v > 1.0
					else "finer at the start of the travel"]
			var r := float(PadInput.trigger_range[k][c])
			(_range[k][c][1] as Label).text = "%s max range (%s trigger): %d %% (%s)" % [
					"Throttle" if c == 0 else "Brake", "right" if c == 0 else "left", roundi(r * 100.0),
					"its whole travel for 255" if is_equal_approx(r, 1.0)
					else "255 from %d %% of its travel: for a trigger that stops short" % roundi(r * 100.0)]
		# the pad's settings only with a pad (not the keyboard alone, nor the wheel)
		# (player 1: the one-player races' pads; the others: their VS BATTLE input)
		var pad := false
		if k == 0:
			pad = not PadInput.solo_pads().is_empty()
		else:
			var dev := int(inputs[k][0]) if k < inputs.size() else -1
			pad = dev >= 0 and not WheelInput.owns(dev)
		for c: Control in [_layout[k].get_parent(), _steer[k], _steer_label[k], _negcon[k]]:
			c.visible = pad
		# the triggers' curves only with the modern layout (the classic one: cross / square, no analog throttle)
		var modern: bool = PadInput.layouts[k] == "modern"
		for c: Control in [_curve[k][0][0], _curve[k][0][1], _curve[k][1][0], _curve[k][1][1], _range[k][0][0],
				_range[k][0][1], _range[k][1][0], _range[k][1][1]]:
			c.visible = pad and modern


## The settings read back (Main._load_settings).
func refresh() -> void:
	for k in 4:
		_layout[k].select(maxi(PadInput.LAYOUTS.find(PadInput.layouts[k]), 0))
		_steer[k].set_value_no_signal(float(PadInput.steer_deadzones[k]))
		_negcon[k].set_pressed_no_signal(bool(PadInput.stick_negcon[k]))
		for c in 2:
			(_curve[k][c][0] as HSlider).set_value_no_signal(PadInput.curve_slider(float(PadInput.trigger_curve[k][c])))
			(_range[k][c][0] as HSlider).set_value_no_signal(float(PadInput.trigger_range[k][c]))
	_menu_dz.set_value_no_signal(PadInput.menu_deadzone)
	_items()
