## OPTIONS > Wheel, the steering wheel (WheelInput): on / off (off: no wheel read, no force feedback, its helper not
## started; the rest of the tab hidden), which device (by default the first whose name looks like a wheel), its
## axes: each chosen by hand (an axis; the steering reversed) or detected by turning or pressing it (Detect: the axis that moves
## most in the next 3 s, the pedals not taking the steering's axis nor each other's; a pedal keeps its value at rest
## and pressed down), the wheel's own buttons (the next button pressed: the gears, Start, confirm, back, the view, the
## rear view, the menus' directions (by default the hat's d-pad buttons); WheelInput.buttons: a wheel's buttons have no
## pad's meaning); its rotation, 180 to 900 degrees (WheelInput.degrees: set in its driver where it can be, else
## made here; metadata `degrees`, its label `degrees_label`) and, when made here, the rotation its driver is set to
## (WheelInput.driver_degrees, 180 to 2520: metadata `driver_degrees`, its label `driver_degrees_label`). The force
## feedback: on / off,
## strength, its direction turned round, a push left / right to try it, the helper's state. Each axis's curve
## (WheelInput.steer_curve / pedal_curve), the steering's dead zone at the centre (steer_deadzone: metadata `curve`
## steer_dz), each pedal's dead zone (pedal_deadzone: sliders with the curves' metadata
## `curve` throttle_dz / brake_dz), each force effect's strength (ff_effects) and the pull's parts (pull_parts:
## metadata `pull_part`, labels `pull_part_label`), the minimum force (ff_min: metadata `ff_min`, its label
## `ff_min_label`), the end stops (ff_stops: metadata `ff_stops`, its label `ff_stops_label`). Live: the steering and
## pedals as the race reads them, and the device's raw axes and buttons held. `changed` saves the settings.
## The layout is scenes/wheel_tab.tscn (edited in the scene): %Enabled, %Body (the rest, hidden while off) with
## %Device, the axis rows (%SteeringAxis, %ThrottleAxis, %BrakeAxis: metadata `axis`; %SteeringReversed…:
## the steering's metadata `reversed`), the detect buttons (metadata `detect`: steer, throttle, brake, gear_up, gear_down,
## btn_ + a key of WheelInput.buttons), %Hint,
## the curves' sliders (metadata `curve`: steer, throttle, brake; their labels
## `curve_label`), %ForceFeedback, %GainLabel, %Gain, the effects' sliders (metadata `effect`: WheelInput.EFFECTS;
## their labels `effect_label`), %Invert, the push buttons (metadata `push`: -1..1),
## %Status, %Live, %Raw.
class_name WheelTab
extends VBoxContainer

signal changed

const DETECT_TIME := 3.0
const GEAR_TIME := 5.0
const AXES := 10
const MOVED := 0.15          # an axis moved that much at least (a 900-degree wheel turned 70 degrees)

const SCENE := "res://scenes/wheel_tab.tscn"

var _detect := ""            # "steer", "throttle", "brake", "gear_up", "gear_down"
var _t := 0.0
var _start := PackedFloat32Array()
var _lo := PackedFloat32Array()   # each axis's lowest and highest value during the detection
var _hi := PackedFloat32Array()
var _heard: Array[bool] = []      # each axis heard when it began (else its start read 0, not where it was)
var _held: Array[int] = []   # buttons held when the gear's detection began: not taken until let go
var _axis_boxes := {}        # "steer" / "throttle" / "brake" -> OptionButton
var _rev_boxes := {}         # "steer" -> its Reversed CheckBox
var _curves := {}            # "steer" / "throttle" / "brake" -> [its slider, its label]
var _effects := {}           # WheelInput.EFFECTS -> [its slider, its label]
var _parts := {}             # WheelInput.PULL_PARTS -> [its slider, its label]
var _min: Array = [null, null]   # the minimum force's slider, its label
var _stops: Array = [null, null] # the end stops' slider, its label
var _degrees: Array = [null, null] # the rotation's slider, its label
var _driver: Array = [null, null]  # the driver's rotation's slider, its label (shown when it is not set in the driver)
var _buttons := {}           # a detect button's key ("gear_up", "btn_start"...) -> the Button
const BUTTON_NAMES := {"gear_up": "Gear up", "gear_down": "Gear down", "btn_start": "Start / pause",
	"btn_accept": "Confirm", "btn_back": "Back", "btn_view": "View", "btn_rear": "Rear view", "btn_up": "Up (menus)",
	"btn_down": "Down (menus)", "btn_left": "Left (menus)", "btn_right": "Right (menus)",
	"btn_decals": "Decals (menus)", "btn_gearbox": "Gearbox (menus)", "btn_hud": "HUD on / off"}

@onready var _on: CheckBox = %Enabled
@onready var _body: Control = %Body          # everything under the on / off box
@onready var _device: OptionButton = %Device
@onready var _ff: CheckBox = %ForceFeedback
@onready var _gain: HSlider = %Gain
@onready var _gain_label: Label = %GainLabel
@onready var _invert: CheckBox = %Invert
@onready var _live: Label = %Live
@onready var _raw: Label = %Raw
@onready var _hint: Label = %Hint
@onready var _status: Label = %Status


static func make() -> WheelTab:
	return (load(SCENE) as PackedScene).instantiate()


func _ready() -> void:
	_on.toggled.connect(func(v: bool):
		WheelInput.enabled = v
		WheelInput.start()
		_body.visible = v
		if v and WheelInput.unset():
			_hint.text = "First time: press each Detect below (or choose the axes)."
		changed.emit())
	_device.item_selected.connect(func(i: int):
		WheelInput.device_name = "" if i == 0 else _device.get_item_text(i)
		WheelInput.start()
		changed.emit())
	Input.joy_connection_changed.connect(func(_d, _c): _devices())
	for b: Button in _body.find_children("*", "Button", true, false):
		if b.has_meta("detect"):
			var key := String(b.get_meta("detect"))
			if BUTTON_NAMES.has(key):
				_buttons[key] = b
			b.pressed.connect(func(): _begin(key))
		elif b.has_meta("push"):
			var f := float(b.get_meta("push"))
			b.pressed.connect(func():
				WheelInput.test_push(f)
				get_tree().create_timer(0.6).timeout.connect(func(): WheelInput.test_push(0.0)))
	for o: OptionButton in _body.find_children("*", "OptionButton", true, false):
		if not o.has_meta("axis"):
			continue
		var what := String(o.get_meta("axis"))
		_axis_boxes[what] = o
		o.add_item("None" if what != "steer" else "Axis 0", -1 if what != "steer" else 0)
		for a in AXES:
			if what != "steer" or a > 0:
				o.add_item("Axis %d" % a, a)
		o.item_selected.connect(func(i: int): _choose(what, o.get_item_id(i)))
	for c: CheckBox in _body.find_children("*", "CheckBox", true, false):
		if c.has_meta("reversed"):
			var what := String(c.get_meta("reversed"))
			_rev_boxes[what] = c
			c.toggled.connect(func(v: bool):
				WheelInput.steer_invert = v
				changed.emit())
	for l: Label in _body.find_children("*", "Label", true, false):
		if l.has_meta("curve_label"):
			_curves[String(l.get_meta("curve_label"))] = [null, l]
		elif l.has_meta("effect_label"):
			_effects[String(l.get_meta("effect_label"))] = [null, l]
		elif l.has_meta("ff_min_label"):
			_min[1] = l
		elif l.has_meta("ff_stops_label"):
			_stops[1] = l
		elif l.has_meta("degrees_label"):
			_degrees[1] = l
		elif l.has_meta("driver_degrees_label"):
			_driver[1] = l
		elif l.has_meta("pull_part_label"):
			_parts[String(l.get_meta("pull_part_label"))] = [null, l]

	for sl: HSlider in _body.find_children("*", "HSlider", true, false):
		if sl.has_meta("curve"):
			var what := String(sl.get_meta("curve"))
			_curves[what][0] = sl
			sl.value_changed.connect(func(v: float):
				if what == "steer":
					WheelInput.steer_curve = _exponent(v)
				elif what == "steer_dz":
					WheelInput.steer_deadzone = v
				elif what.ends_with("_dz"):
					WheelInput.pedal_deadzone[0 if what == "throttle_dz" else 1] = v
				else:
					WheelInput.pedal_curve[0 if what == "throttle" else 1] = _exponent(v)
				_labels()
				changed.emit())
		elif sl.has_meta("degrees"):
			_degrees[0] = sl
			sl.value_changed.connect(func(v: float):
				WheelInput.degrees = v
				WheelInput.apply_range()
				_labels()
				changed.emit())
		elif sl.has_meta("driver_degrees"):
			_driver[0] = sl
			sl.value_changed.connect(func(v: float):
				WheelInput.driver_degrees = v
				_labels()
				changed.emit())
		elif sl.has_meta("ff_stops"):
			_stops[0] = sl
			sl.value_changed.connect(func(v: float):
				WheelInput.ff_stops = v
				_labels()
				changed.emit())
		elif sl.has_meta("ff_min"):
			_min[0] = sl
			sl.value_changed.connect(func(v: float):
				WheelInput.ff_min = v
				_labels()
				changed.emit())
		elif sl.has_meta("pull_part"):
			var k := String(sl.get_meta("pull_part"))
			_parts[k][0] = sl
			sl.value_changed.connect(func(v: float):
				WheelInput.pull_parts[k] = v
				_labels()
				changed.emit())
		elif sl.has_meta("effect"):
			var e := String(sl.get_meta("effect"))
			_effects[e][0] = sl
			sl.value_changed.connect(func(v: float):
				WheelInput.ff_effects[e] = v
				_labels()
				changed.emit())
	_ff.toggled.connect(func(v: bool):
		WheelInput.ff_enabled = v
		WheelInput.start()
		changed.emit())
	_gain.value_changed.connect(func(v: float):
		WheelInput.ff_gain = v
		_labels()
		changed.emit())
	_invert.toggled.connect(func(v: bool):
		WheelInput.ff_invert = v
		changed.emit())
	refresh()


## An axis chosen by hand (a pedal: let go of it, its rest is read now, pressed down going to the other end).
func _choose(what: String, a: int) -> void:
	if what == "steer":
		WheelInput.steer_axis = maxi(a, 0)
	else:
		if a >= 0 and not WheelInput.heard(a):
			_hint.text = "Axis %d has given no value yet: press that pedal once, let go, then choose it again" % a
		WheelInput.set_pedal(0 if what == "throttle" else 1, a)
	changed.emit()


func _labels() -> void:
	_gain_label.text = "Force feedback strength: %d %%" % int(WheelInput.ff_gain * 100.0)
	const CURVE_NAMES := {"steer": "Steering", "throttle": "Throttle", "brake": "Brake"}
	for what: String in _curves:
		var c := _curve(what)
		if what == "steer_dz":
			(_curves[what][1] as Label).text = "Steering deadzone: %d %% of the steering" % int(roundf(c * 100.0))
			continue
		if what.ends_with("_dz"):
			(_curves[what][1] as Label).text = "%s deadzone: %d %% of its travel" % [
					"Throttle" if what == "throttle_dz" else "Brake", int(roundf(c * 100.0))]
			continue
		(_curves[what][1] as Label).text = "%s curve: %.2f (%s)" % [CURVE_NAMES[what], c, "linear" if is_equal_approx(c, 1.0)
				else "quicker" if c > 1.0
				else ("finer near the centre" if what == "steer" else "finer at the start of the travel")]
	const EFFECT_NAMES := {"pull": "Pull to the centre (all of it)", "kerb": "Rumble strips",
			"hit": "Hits", "hold": "Held when stopped"}
	for e: String in _effects:
		(_effects[e][1] as Label).text = "%s: %d %%" % [EFFECT_NAMES[e], int(roundf(float(WheelInput.ff_effects[e]) * 100.0))]
	const PART_NAMES := {"centre": "Centring (by speed)", "brake": "Braking's share (lightens it)",
			"drift": "Drift's softening", "jitter": "Jitter of a strong pull"}
	if _degrees[1]:
		var g := WheelInput.degrees if WheelInput.hw_range else minf(WheelInput.degrees, WheelInput.driver_degrees)
		(_degrees[1] as Label).text = "Wheel rotation: %d degrees, %d each way (%s)" % [int(g), int(g / 2.0),
				"driver" if WheelInput.hw_range else "software"]
	if _driver[1]:
		(_driver[1] as Label).text = "Rotation set in the wheel's driver (its own software): %d degrees" % int(WheelInput.driver_degrees)
		for c: Control in [_driver[0], _driver[1]]:
			c.visible = not WheelInput.hw_range
	if _stops[1]:
		(_stops[1] as Label).text = "End stops: %d %%" % int(roundf(WheelInput.ff_stops * 100.0))
	if _min[1]:
		(_min[1] as Label).text = "Minimum force: %d %%" % int(roundf(WheelInput.ff_min * 100.0))
	for k: String in _parts:
		(_parts[k][1] as Label).text = "    %s: %d %%" % [PART_NAMES[k], int(roundf(float(WheelInput.pull_parts[k]) * 100.0))]
	for key: String in _buttons:
		var b := _bound(key)
		(_buttons[key] as Button).text = "%s: %s" % [BUTTON_NAMES[key], WheelInput.button_label(b)]


## The wheel's button bound for a detect key (-1 none).
func _bound(key: String) -> int:
	if key.begins_with("gear"):
		return int(WheelInput.gear_buttons[0 if key == "gear_up" else 1])
	return int(WheelInput.buttons.get(key.substr(4), -1))


func _bind(key: String, b: int) -> void:
	if key.begins_with("gear"):
		WheelInput.gear_buttons[0 if key == "gear_up" else 1] = b
	else:
		WheelInput.buttons[key.substr(4)] = b
	WheelInput.sync_buttons(true)


## A curve's slider value: 0 to 2, 1 linear, higher quicker (the exponent 2 ^ (1 - value): 2 to 0.5); the pedals'
## dead zones as they are.
func _curve(what: String) -> float:
	match what:
		"steer":
			return _slider(WheelInput.steer_curve)
		"steer_dz":
			return WheelInput.steer_deadzone
		"throttle_dz":
			return float(WheelInput.pedal_deadzone[0])
		"brake_dz":
			return float(WheelInput.pedal_deadzone[1])
	return _slider(float(WheelInput.pedal_curve[0 if what == "throttle" else 1]))


static func _exponent(v: float) -> float:
	return PadInput.curve_exponent(v)


static func _slider(exponent: float) -> float:
	return PadInput.curve_slider(exponent)


## (Not while its list is open: once it closes; the list left as it is when the same: InputTab._items.)
func _devices() -> void:
	var pm := _device.get_popup()
	if pm.visible:
		if not pm.popup_hide.is_connected(_devices_later):
			pm.popup_hide.connect(_devices_later, CONNECT_ONE_SHOT)
		return
	var names: Array[String] = ["Automatic (the first steering wheel)"]
	for d in Input.get_connected_joypads():
		# (the pads Godot knows as such left out: WheelInput.can_be_wheel; a name once, two wheels alike being one)
		if WheelInput.can_be_wheel(d) and not names.has(Input.get_joy_name(d)):
			names.append(Input.get_joy_name(d))
	var same := _device.item_count == names.size()
	for i in _device.item_count if same else 0:
		same = same and _device.get_item_text(i) == names[i]
	if not same:
		_device.clear()
		for t in names:
			_device.add_item(t)
	_device.select(0)
	for i in range(1, _device.item_count):
		if _device.get_item_text(i) == WheelInput.device_name:
			_device.select(i)


func _devices_later() -> void:
	_devices.call_deferred()


## The axis rows as the settings have them.
func _axes_shown() -> void:
	var cur := {"steer": WheelInput.steer_axis, "throttle": WheelInput.pedal_axis[0], "brake": WheelInput.pedal_axis[1]}
	for what: String in _axis_boxes:
		var o: OptionButton = _axis_boxes[what]
		o.select(maxi(o.get_item_index(cur[what]), 0))
	(_rev_boxes["steer"] as CheckBox).set_pressed_no_signal(WheelInput.steer_invert)


## The settings read back (Main._load_settings).
func refresh() -> void:
	_on.set_pressed_no_signal(WheelInput.enabled)
	_body.visible = WheelInput.enabled
	_ff.set_pressed_no_signal(WheelInput.ff_enabled)
	_invert.set_pressed_no_signal(WheelInput.ff_invert)
	_gain.set_value_no_signal(WheelInput.ff_gain)
	for what: String in _curves:
		(_curves[what][0] as HSlider).set_value_no_signal(_curve(what))
	for e: String in _effects:
		(_effects[e][0] as HSlider).set_value_no_signal(float(WheelInput.ff_effects[e]))
	for k: String in _parts:
		(_parts[k][0] as HSlider).set_value_no_signal(float(WheelInput.pull_parts[k]))
	if _min[0]:
		(_min[0] as HSlider).set_value_no_signal(WheelInput.ff_min)
	if _stops[0]:
		(_stops[0] as HSlider).set_value_no_signal(WheelInput.ff_stops)
	if _degrees[0]:
		(_degrees[0] as HSlider).set_value_no_signal(WheelInput.degrees)
	if _driver[0]:
		(_driver[0] as HSlider).set_value_no_signal(WheelInput.driver_degrees)
	_devices()
	_axes_shown()
	_labels()


func _begin(what: String) -> void:
	_detect = what
	_t = GEAR_TIME if BUTTON_NAMES.has(what) else DETECT_TIME
	_held.clear()
	for b in range(128) + range(WheelInput.RAW + 11, WheelInput.RAW + 15):
		if WheelInput.button(b):
			_held.append(b)
	_start.resize(AXES)
	_lo.resize(AXES)
	_hi.resize(AXES)
	_heard.resize(AXES)
	for a in AXES:
		_start[a] = WheelInput.axis(a)
		_lo[a] = _start[a]
		_hi[a] = _start[a]
		_heard[a] = WheelInput.heard(a)


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not WheelInput.enabled:
		return
	WheelInput.poll()
	var d := WheelInput.device()
	if _detect != "":
		_t -= delta
		if BUTTON_NAMES.has(_detect):
			_hint.text = "Press the wheel's button for %s... (%.0f s)" % [String(BUTTON_NAMES[_detect]).to_lower(), ceilf(_t)]
			# (the d-pad and buttons 11-14 told apart by the helper: RAW + 11..14 the wheel's own, WheelInput.split)
			var bs: Array = range(128)
			if WheelInput.split():
				bs.append_array(range(WheelInput.RAW + 11, WheelInput.RAW + 15))
			for b: int in bs:
				if _held.has(b):
					if not WheelInput.button(b):
						_held.erase(b)
				elif WheelInput.button(b):
					_bind(_detect, b)
					_finish(WheelInput.button_label(b))
					return
			if _t <= 0.0:
				_finish("no button pressed (kept: %d)" % _bound(_detect))
		else:
			_hint.text = "%s... (%.0f s)" % ["Turn the wheel to the right" if _detect == "steer" else
					"Press the %s pedal all the way down, then let go" % _detect, ceilf(_t)]
			for a in AXES:
				var v := WheelInput.axis(a)
				_lo[a] = minf(_lo[a], v)
				_hi[a] = maxf(_hi[a], v)
			if _t <= 0.0:
				_end_axes()
	var thr := WheelInput.pedal(0)
	var brk := WheelInput.pedal(1)
	_live.text = "Live: steering %+.2f (axis %d%s)   ·   throttle %d %% (axis %d)   ·   brake %d %% (axis %d)   ·   gears: buttons %d / %d" % [
			WheelInput.steering(), WheelInput.steer_axis, ", reversed" if WheelInput.steer_invert else "",
			int(thr * 100.0), WheelInput.pedal_axis[0], int(brk * 100.0), WheelInput.pedal_axis[1],
			WheelInput.gear_buttons[0], WheelInput.gear_buttons[1]]
	var axes := PackedStringArray()
	for a in AXES:
		axes.append("%d: %+.2f" % [a, WheelInput.axis(a)])
	var held := PackedStringArray()
	for b in 128:
		if WheelInput.button(b):
			held.append(str(b))
	_raw.text = "Device's axes   %s\nButtons held: %s" % ["   ".join(axes), ", ".join(held) if held.size() else "none"]
	_status.text = ("No device" if d < 0 else "Device: %s" % WheelInput.device_label()) + "   ·   " + WheelInput.status


func _end_axes() -> void:
	# a pedal does not take the steering's axis, nor the brake the throttle's
	var taken: Array[int] = []
	if _detect != "steer":
		taken.append(WheelInput.steer_axis)
	if _detect == "brake":
		taken.append(WheelInput.pedal_axis[0])
	var best := -1
	var most := MOVED
	for a in AXES:
		var m := _hi[a] - _lo[a]
		if m > most and not taken.has(a):
			most = m
			best = a
	if best < 0:
		_finish("nothing moved (kept as it was)")
		return
	var rev := false
	if _detect == "steer":
		# the centre reads 0 heard or not: turned right, the way it went furthest from it
		rev = _start[best] - _lo[best] > _hi[best] - _start[best]
		WheelInput.steer_axis = best
		WheelInput.steer_invert = rev
	else:
		# its rest: where it was, or where it was let go when it was not heard yet (it read 0 before); pressed
		# down: the end furthest from it
		var k := 0 if _detect == "throttle" else 1
		var rest := _start[best] if _heard[best] else WheelInput.axis(best)
		var full := _lo[best] if rest - _lo[best] > _hi[best] - rest else _hi[best]
		rev = full < rest
		WheelInput.pedal_axis[k] = best
		WheelInput.pedal_rest[k] = rest
		WheelInput.pedal_full[k] = full
	_finish("axis %d%s" % [best, ", reversed" if rev else ""])


func _finish(found: String) -> void:
	_hint.text = "%s: %s" % [BUTTON_NAMES.get(_detect, _detect.replace("_", " ").capitalize()), found]
	_detect = ""
	_axes_shown()
	_labels()
	changed.emit()
