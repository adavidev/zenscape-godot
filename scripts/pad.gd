extends RefCounted
## The gamepad's named actions and the device last used (docs/gamepad.md).
## Every pad read in the game goes through an action in the InputMap, named
## for what it does, so a remap (or Steam Input) moves it in one place; the
## keys a verb already had are in the same action where the code polls it
## (walking, flying), and stay with their own handlers elsewhere.
##
## `ensure` adds any action the project does not define yet, and gives the
## GUI's ui_accept and ui_cancel the pad's A and B, so focus, menus and
## popups take them. An action already in the InputMap (project.godot, or a
## remap) is left as it is.
##
## `note` is handed every input event (scripts/pad_input.gd, from the root
## window's `window_input`): a pad's press or a stick pushed past NOTICE makes
## the pad the device in use; a key, a click or the mouse moving makes it the
## keyboard and mouse again. Prompts read `using_pad` and listen on
## `hub.device_changed`; nothing has to be switched by hand.
##
## Feel lives here too: the sticks' dead zone (DEAD), a response curve for the
## cursor and the camera (`curve`), and a small rumble (`pulse`) that the
## Settings dialog's "Controller vibration" turns off (user://pad.cfg).

## Radial dead zone of the sticks, and the triggers'.
const DEAD := 0.18
const TRIGGER_DEAD := 0.1
## A stick or trigger must pass this to count as the pad being picked up.
const NOTICE := 0.45
## The mouse must move this many pixels at once to count as picked up; a
## pad's cursor moves the system pointer by its own events, marked PAD_DEVICE.
const MOUSE_NOTICE := 3.0
## The device id the cursor's synthesized pointer events carry, so they are
## not taken for the mouse.
const PAD_DEVICE := 0x5ad
const SETTINGS_PATH := "user://pad.cfg"

## An action's events: ["key", physical keycode], ["button", JoyButton] or
## ["axis", JoyAxis, direction]. One table, read by `ensure`, the prompts and
## docs/gamepad.md.
const ACTIONS := {
	# Walking and flying: WASD or the arrows, or the left stick.
	"move_left":[["key",KEY_A],["key",KEY_LEFT],["axis",JOY_AXIS_LEFT_X,-1.0]],
	"move_right":[["key",KEY_D],["key",KEY_RIGHT],["axis",JOY_AXIS_LEFT_X,1.0]],
	"move_forward":[["key",KEY_W],["key",KEY_UP],["axis",JOY_AXIS_LEFT_Y,-1.0]],
	"move_back":[["key",KEY_S],["key",KEY_DOWN],["axis",JOY_AXIS_LEFT_Y,1.0]],
	# The right stick looks: round the walker's eyes, the plane, the build
	# view's orbit and photo mode's.
	"look_left":[["axis",JOY_AXIS_RIGHT_X,-1.0]],
	"look_right":[["axis",JOY_AXIS_RIGHT_X,1.0]],
	"look_up":[["axis",JOY_AXIS_RIGHT_Y,-1.0]],
	"look_down":[["axis",JOY_AXIS_RIGHT_Y,1.0]],
	"walk_jump":[["key",KEY_SPACE],["button",JOY_BUTTON_A]],
	# On foot, held: crouch; crouched at a run, Jump is the long jump.
	"walk_crouch":[["key",KEY_SHIFT],["key",KEY_C],["axis",JOY_AXIS_TRIGGER_LEFT,1.0]],
	# On foot, held: sneak, the stick eased to a quiet pace; on the pad the
	# stick eased does it.
	"walk_sneak":[["key",KEY_CTRL],["key",KEY_ALT]],
	# On foot, pressed in the air: the twirl.
	"walk_twirl":[["key",KEY_X],["button",JOY_BUTTON_X]],
	# On foot, pressed: spend the flow charge as an updraft (scripts/updraft.gd).
	"walk_wind":[["key",KEY_Q],["button",JOY_BUTTON_RIGHT_SHOULDER]],
	# On foot, pressed: lift the treasure in reach, or set down the one
	# carried (scripts/carry/carry_host.gd).
	"walk_carry":[["key",KEY_E],["button",JOY_BUTTON_B]],
	# On foot, pressed: the loot bag off, on, dragged or let go
	# (scripts/carry/loot_bag.gd).
	"walk_bag":[["key",KEY_F],["button",JOY_BUTTON_DPAD_DOWN]],
	# On foot by the loot bag on the ground, pressed: shove it (on a slope
	# it rolls away downhill).
	"walk_shove":[["key",KEY_V],["button",JOY_BUTTON_DPAD_RIGHT]],
	# In the rope study (studies/rope_study.gd), pressed: his full moveset on
	# or off (the reduced one: walk, run, jump, slide).
	"walk_moveset":[["key",KEY_M],["button",JOY_BUTTON_DPAD_LEFT]],
	# In the rope study, pressed: reel the rope in (a caught hook flicked
	# free first; scripts/rope/climb_rope.gd).
	"walk_reel":[["key",KEY_F],["button",JOY_BUTTON_DPAD_DOWN]],
	# In the rope study, pressed with the hook caught: tug it to seat it (or
	# see it slip). Shares E / B with walk_carry; the room has no carry.
	"walk_tug":[["key",KEY_E],["button",JOY_BUTTON_B]],
	# In the greed run (studies/crag_reach_greed.gd), pressed: the bag or
	# the rope in hand (their keys clash: E, F, the throw).
	"walk_tool":[["key",KEY_H],["button",JOY_BUTTON_DPAD_UP]],
	# On foot with the loot bag on his back, held: aim a throw (a reticle
	# where it lands); released, it's thrown there. RT is free on the ground
	# (it's the dive in a fall, the zoom in the telescope).
	"walk_throw":[["mouse",MOUSE_BUTTON_LEFT],["key",KEY_T],["axis",JOY_AXIS_TRIGGER_RIGHT,1.0]],
	# On foot with the spade (scripts/dig/dig.gd), pressed: dig.
	"walk_dig":[["key",KEY_G],["button",JOY_BUTTON_Y]],
	# At a cannon (scripts/cannon/cannon_field.gd): Jump (A) starts operating
	# it from outside and fires a keg; these climb into the barrel (to launch
	# yourself), step away or climb back out, and set the power.
	"cannon_climb":[["key",KEY_F],["button",JOY_BUTTON_Y]],
	"cannon_leave":[["key",KEY_E],["button",JOY_BUTTON_B]],
	"cannon_power_up":[["key",KEY_PERIOD],["button",JOY_BUTTON_DPAD_RIGHT],["button",JOY_BUTTON_DPAD_UP]],
	"cannon_power_down":[["key",KEY_COMMA],["button",JOY_BUTTON_DPAD_LEFT],["button",JOY_BUTTON_DPAD_DOWN]],
	# On foot on the ground, held: the telescope up (scripts/telescope.gd).
	"telescope":[["mouse",MOUSE_BUTTON_RIGHT],["button",JOY_BUTTON_LEFT_SHOULDER]],
	"eye_leave":[["button",JOY_BUTTON_B],["button",JOY_BUTTON_BACK]],
	# Boost: Space, or the pad's right trigger (the south face rolls).
	"fly_boost":[["key",KEY_SPACE],["axis",JOY_AXIS_TRIGGER_RIGHT,1.0]],
	# In flight, pressed: a barrel roll on one press, toward the side leant
	# to, else the bank (endless flight's `roll_button`). Space stays boost,
	# so the keyboard's is Z (the burrower study's own Space is its own).
	"fly_roll":[["key",KEY_Z],["button",JOY_BUTTON_A]],
	"fly_brake":[["key",KEY_SHIFT],["axis",JOY_AXIS_TRIGGER_LEFT,1.0]],
	"fly_lean_left":[["button",JOY_BUTTON_LEFT_SHOULDER]],
	"fly_lean_right":[["button",JOY_BUTTON_RIGHT_SHOULDER]],
	"fly_land":[["button",JOY_BUTTON_Y]],
	"fly_glide":[["key",KEY_V],["button",JOY_BUTTON_LEFT_STICK]],
	# In endless flight, held: the surge, spending the near misses' meter
	# (scripts/endless/near_miss.gd). X is free in flight (eject went with
	# the walker).
	"fly_surge":[["key",KEY_B],["button",JOY_BUTTON_X]],
	# In endless flight, pressed: the next pace preset (scripts/flight_pace.gd).
	# The d-pad's right is free in flight (the walker's shove went with him).
	"fly_freestyle":[["key",KEY_U],["button",JOY_BUTTON_DPAD_DOWN]],
	"fly_retry":[["key",KEY_I],["button",JOY_BUTTON_DPAD_LEFT]],
	"fly_pace":[["key",KEY_P],["button",JOY_BUTTON_DPAD_RIGHT]],
	"fly_camera":[["button",JOY_BUTTON_RIGHT_STICK]],
	# In endless flight, held on a bracketed traffic plane: challenge it to
	# a race; pressed in the race, call it off (scripts/endless/rival_race.gd).
	# R3 is free there (fly_camera's first-person view is the isles').
	"fly_challenge":[["key",KEY_TAB],["button",JOY_BUTTON_RIGHT_STICK]],
	# In flight, pressed: open the cargo bag and let its load fall (the
	# home isle's drop pass, scripts/home/drop_pass.gd).
	"fly_drop":[["key",KEY_E],["button",JOY_BUTTON_B]],
	# Out of the plane: X on both (falling, Jump opens the sail).
	"fly_eject":[["key",KEY_X],["button",JOY_BUTTON_X]],
	# Falling out of the plane: the right trigger tucks and dives.
	"dive_tuck":[["axis",JOY_AXIS_TRIGGER_RIGHT,1.0]],
	# The telescope's zoom (scripts/telescope.gd).
	"zoom_in":[["axis",JOY_AXIS_TRIGGER_RIGHT,1.0]],
	"zoom_out":[["axis",JOY_AXIS_TRIGGER_LEFT,1.0]],
	"step_in":[["button",JOY_BUTTON_BACK]],
	"photo":[["button",JOY_BUTTON_LEFT_STICK]],
	"menu":[["button",JOY_BUTTON_START]],
	# In endless flight, pressed: the map page (scripts/endless/ui/map_page.gd).
	# View is free in flight (step_in and eye_leave are the walker's).
	"map":[["key",KEY_M],["button",JOY_BUTTON_BACK]],
	# The menus' selection on the left stick, read as steps with a repeat
	# (scripts/endless/ui/stick_steps.gd); the d-pad and the keys are the GUI's ui_*.
	"menu_left":[["axis",JOY_AXIS_LEFT_X,-1.0]],
	"menu_right":[["axis",JOY_AXIS_LEFT_X,1.0]],
	"menu_up":[["axis",JOY_AXIS_LEFT_Y,-1.0]],
	"menu_down":[["axis",JOY_AXIS_LEFT_Y,1.0]],
	# The studies' cameras back to their default (the aqueduct isle's).
	"camera_reset":[["button",JOY_BUTTON_RIGHT_STICK]],
}
## Glyph ids, by joypad button and by axis direction, for the prompts
## (scripts/pad_prompt.gd draws them).
const BUTTON_GLYPHS := {JOY_BUTTON_A:"A",JOY_BUTTON_B:"B",JOY_BUTTON_X:"X",JOY_BUTTON_Y:"Y",
	JOY_BUTTON_LEFT_SHOULDER:"LB",JOY_BUTTON_RIGHT_SHOULDER:"RB",JOY_BUTTON_LEFT_STICK:"L3",JOY_BUTTON_RIGHT_STICK:"R3",
	JOY_BUTTON_BACK:"VIEW",JOY_BUTTON_START:"MENU",JOY_BUTTON_DPAD_UP:"UP",JOY_BUTTON_DPAD_DOWN:"DOWN",
	JOY_BUTTON_DPAD_LEFT:"LEFT",JOY_BUTTON_DPAD_RIGHT:"RIGHT"}
const AXIS_GLYPHS := {JOY_AXIS_LEFT_X:"LS",JOY_AXIS_LEFT_Y:"LS",JOY_AXIS_RIGHT_X:"RS",JOY_AXIS_RIGHT_Y:"RS",
	JOY_AXIS_TRIGGER_LEFT:"LT",JOY_AXIS_TRIGGER_RIGHT:"RT"}
## Every glyph id a prompt may name directly, as "{A}" or "{LS}".
const GLYPHS := ["A","B","X","Y","LB","RB","LT","RT","LS","RS","L3","R3","VIEW","MENU","UP","DOWN","LEFT","RIGHT","DPAD"]

## Tells the prompts the device changed.
class Hub extends RefCounted:
	signal device_changed(pad: bool)

static var hub := Hub.new()
static var _pad := false
static var _vibration: Variant = null

## True while the pad was the last device used.
static func using_pad() -> bool:
	return _pad

static func set_pad(pad: bool) -> void:
	if pad == _pad: return
	_pad = pad
	hub.device_changed.emit(pad)

## Adds the actions the project does not define yet, and the pad's A and B to
## the GUI's accept and cancel. Safe to call any number of times.
static func ensure() -> void:
	for action: String in ACTIONS:
		if InputMap.has_action(action): continue
		InputMap.add_action(action,DEAD if action.begins_with("cursor_") or action.begins_with("look_") or action.begins_with("move_") else 0.5)
		for spec: Array in ACTIONS[action]: InputMap.action_add_event(action,_event(spec))
	_add_pad("ui_accept",JOY_BUTTON_A)
	_add_pad("ui_cancel",JOY_BUTTON_B)
	# Triggers and moves fire at a light press.
	for action: String in ["fly_boost","fly_brake","dive_tuck","zoom_in","zoom_out"]:
		InputMap.action_set_deadzone(action,TRIGGER_DEAD)
	for action: String in ["move_left","move_right","move_forward","move_back"]:
		InputMap.action_set_deadzone(action,0.15)

static func _add_pad(action: String, button: JoyButton) -> void:
	if not InputMap.has_action(action): return
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton and event.button_index == button: return
	var pad := InputEventJoypadButton.new()
	pad.button_index = button
	pad.device = -1
	InputMap.action_add_event(action,pad)

static func _event(spec: Array) -> InputEvent:
	match str(spec[0]):
		"key":
			var key := InputEventKey.new()
			key.physical_keycode = spec[1]
			return key
		"button":
			var button := InputEventJoypadButton.new()
			button.button_index = spec[1]
			button.device = -1
			return button
		"mouse":
			var click := InputEventMouseButton.new()
			click.button_index = spec[1]
			click.device = -1
			return click
	var motion := InputEventJoypadMotion.new()
	motion.axis = spec[1]
	motion.axis_value = float(spec[2])
	motion.device = -1
	return motion

## Notes which device an event came from.
static func note(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if event.pressed: set_pad(true)
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) >= NOTICE: set_pad(true)
	elif event is InputEventKey:
		if event.pressed and event.device != PAD_DEVICE: set_pad(false)
	elif event is InputEventMouseButton:
		if event.device != PAD_DEVICE and event.pressed: set_pad(false)
	elif event is InputEventMouseMotion:
		if event.device != PAD_DEVICE and event.relative.length() >= MOUSE_NOTICE: set_pad(false)
	elif event is InputEventGesture:
		set_pad(false)

## True for a pad event that presses `action` (not an echo).
static func pressed(event: InputEvent, action: StringName) -> bool:
	return (event is InputEventJoypadButton or event is InputEventJoypadMotion) and event.is_action_pressed(action)

static func released(event: InputEvent, action: StringName) -> bool:
	return (event is InputEventJoypadButton or event is InputEventJoypadMotion) and event.is_action_released(action)

## A stick's vector from four actions, past the radial dead zone and rescaled
## from it, so the push starts at nothing.
static func stick(left: StringName, right: StringName, up: StringName, down: StringName) -> Vector2:
	var raw := Vector2(Input.get_action_raw_strength(right)-Input.get_action_raw_strength(left),
		Input.get_action_raw_strength(down)-Input.get_action_raw_strength(up))
	var length := raw.length()
	if length <= DEAD: return Vector2.ZERO
	return raw/length*minf((length-DEAD)/(1.0-DEAD),1.0)

## A soft response: small pushes are fine, a full push is full speed.
static func curve(v: Vector2, power := 1.8) -> Vector2:
	var length := v.length()
	if length <= 0.0: return Vector2.ZERO
	return v/length*pow(length,power)

## A trigger's pull past its dead zone, 0..1.
static func trigger(action: StringName) -> float:
	var raw := Input.get_action_raw_strength(action)
	return clampf((raw-TRIGGER_DEAD)/(1.0-TRIGGER_DEAD),0.0,1.0)

# --- Prompts ------------------------------------------------------------------------

## The glyph id of `action`'s first pad binding ("A", "LT", "LS"...), or "".
static func glyph(action: StringName) -> String:
	if not InputMap.has_action(action): return ""
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton: return str(BUTTON_GLYPHS.get(event.button_index,""))
		if event is InputEventJoypadMotion: return str(AXIS_GLYPHS.get(event.axis,""))
	return ""

## `keys` with the keyboard and mouse, `pad` with the pad.
static func pick(keys: String, pad: String) -> String:
	return pad if _pad else keys

# --- Vibration -------------------------------------------------------------------------

static func vibration() -> bool:
	if _vibration == null:
		var config := ConfigFile.new()
		_vibration = config.load(SETTINGS_PATH) != OK or bool(config.get_value("pad","vibration",true))
	return bool(_vibration)

static func set_vibration(on: bool) -> void:
	_vibration = on
	var config := ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("pad","vibration",on)
	config.save(SETTINGS_PATH)

## A small rumble on the pads in use: `weak` and `strong` motors 0..1 for
## `seconds`. Nothing while the keyboard and mouse are in hand, or with
## vibration off.
static var pulses := 0
static func pulse(weak: float, strong: float, seconds: float) -> void:
	if not _pad or not vibration(): return
	pulses += 1
	for device: int in Input.get_connected_joypads():
		Input.start_joy_vibration(device,weak,strong,seconds)
