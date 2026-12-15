#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import "core:sync"
import ObjC "core:sys/darwin/ObjectiveC"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

// macOS hardware virtual key codes from Carbon HIToolbox Events.h (kVK_*).
Key_Code :: enum u16 {
	A               = 0x00,
	S               = 0x01,
	D               = 0x02,
	F               = 0x03,
	H               = 0x04,
	G               = 0x05,
	Z               = 0x06,
	X               = 0x07,
	C               = 0x08,
	V               = 0x09,
	B               = 0x0B,
	Q               = 0x0C,
	W               = 0x0D,
	E               = 0x0E,
	R               = 0x0F,
	Y               = 0x10,
	T               = 0x11,
	Num_1           = 0x12,
	Num_2           = 0x13,
	Num_3           = 0x14,
	Num_4           = 0x15,
	Num_6           = 0x16,
	Num_5           = 0x17,
	Equal           = 0x18,
	Num_9           = 0x19,
	Num_7           = 0x1A,
	Minus           = 0x1B,
	Num_8           = 0x1C,
	Num_0           = 0x1D,
	Right_Bracket   = 0x1E,
	O               = 0x1F,
	U               = 0x20,
	Left_Bracket    = 0x21,
	I               = 0x22,
	P               = 0x23,
	Return          = 0x24,
	L               = 0x25,
	J               = 0x26,
	Quote           = 0x27,
	K               = 0x28,
	Semicolon       = 0x29,
	Backslash       = 0x2A,
	Comma           = 0x2B,
	Slash           = 0x2C,
	N               = 0x2D,
	M               = 0x2E,
	Period          = 0x2F,
	Tab             = 0x30,
	Space           = 0x31,
	Grave           = 0x32,
	Delete          = 0x33,
	Escape          = 0x35,
	Right_Command   = 0x36,
	Command         = 0x37,
	Shift           = 0x38,
	Caps_Lock       = 0x39,
	Option          = 0x3A,
	Control         = 0x3B,
	Right_Shift     = 0x3C,
	Right_Option    = 0x3D,
	Right_Control   = 0x3E,
	Function        = 0x3F,
	Keypad_Decimal  = 0x41,
	Keypad_Multiply = 0x43,
	Keypad_Plus     = 0x45,
	Keypad_Clear    = 0x47,
	Keypad_Divide   = 0x4B,
	Keypad_Enter    = 0x4C,
	Keypad_Minus    = 0x4E,
	Keypad_Equals   = 0x51,
	Keypad_0        = 0x52,
	Keypad_1        = 0x53,
	Keypad_2        = 0x54,
	Keypad_3        = 0x55,
	Keypad_4        = 0x56,
	Keypad_5        = 0x57,
	Keypad_6        = 0x58,
	Keypad_7        = 0x59,
	Keypad_8        = 0x5B,
	Keypad_9        = 0x5C,
	F5              = 0x60,
	F6              = 0x61,
	F7              = 0x62,
	F3              = 0x63,
	F8              = 0x64,
	F9              = 0x65,
	F11             = 0x67,
	F10             = 0x6D,
	F12             = 0x6F,
	Home            = 0x73,
	Page_Up         = 0x74,
	Forward_Delete  = 0x75,
	F4              = 0x76,
	End             = 0x77,
	F2              = 0x78,
	Page_Down       = 0x79,
	F1              = 0x7A,
	Left            = 0x7B,
	Right           = 0x7C,
	Down            = 0x7D,
	Up              = 0x7E,
}

Key_Modifiers :: NS.EventModifierFlags

Key_Event :: struct {
	key:        Key_Code,
	key_code:   u16,
	characters: string, // Valid only for the duration of the callback; clone if storing.
	is_repeat:  bool,
	modifiers:  Key_Modifiers,
}

Mouse_Button :: enum int {
	Left   = 0,
	Right  = 1,
	Middle = 2,
	Other  = 3,
}

Mouse_Event :: struct {
	position:    Vec2, // Scene-space coordinates.
	delta:       Vec2, // Relative motion in points (+X right, +Y up); populated on move/drag.
	button:      Mouse_Button,
	click_count: int,
	modifiers:   Key_Modifiers,
}

Scroll_Event :: struct {
	position:           Vec2, // Scene-space coordinates.
	delta:              Vec2,
	has_precise_deltas: bool,
	modifiers:          Key_Modifiers,
}

Input_Callbacks :: struct {
	on_key_down:      proc(scene: Scene, ev: Key_Event, user_data: rawptr),
	on_key_up:        proc(scene: Scene, ev: Key_Event, user_data: rawptr),
	on_flags_changed: proc(scene: Scene, modifiers: Key_Modifiers, user_data: rawptr),
	on_mouse_down:    proc(scene: Scene, ev: Mouse_Event, user_data: rawptr),
	on_mouse_up:      proc(scene: Scene, ev: Mouse_Event, user_data: rawptr),
	on_mouse_moved:   proc(scene: Scene, ev: Mouse_Event, user_data: rawptr),
	on_mouse_dragged: proc(scene: Scene, ev: Mouse_Event, user_data: rawptr),
	on_scroll:        proc(scene: Scene, ev: Scroll_Event, user_data: rawptr),
	user_data:        rawptr,
}

INPUT_CHAR_QUEUE_CAP :: 64

// Tracks held keys/mouse buttons, per-frame edge transitions, scroll deltas, and typed text.
// Call input_end_frame at the end of each update step, and input_reset on window focus loss.
Input_State :: struct {
	keys_down:              [256]bool,
	keys_pressed:           [256]bool,
	keys_released:          [256]bool,
	any_key_pressed:        bool,
	mouse_position:         Vec2,
	mouse_delta:            Vec2,
	mouse_buttons:          bit_set[Mouse_Button],
	mouse_buttons_pressed:  bit_set[Mouse_Button],
	mouse_buttons_released: bit_set[Mouse_Button],
	scroll_delta:           Vec2,
	char_queue:             [INPUT_CHAR_QUEUE_CAP]rune,
	char_head:              int,
	char_count:             int,
}

input_state_record_key_down :: proc(st: ^Input_State, ev: Key_Event) {
	if st == nil {
		return
	}
	if int(ev.key_code) < len(st.keys_down) {
		if !ev.is_repeat && !st.keys_down[ev.key_code] {
			st.keys_pressed[ev.key_code] = true
			st.any_key_pressed = true
		}
		st.keys_down[ev.key_code] = true
	}
	// Skip shortcut chords (Cmd/Ctrl) and non-printable / Apple function-key PUA runes.
	if !(.Command in ev.modifiers || .Control in ev.modifiers) {
		for r in ev.characters {
			if is_printable_text_rune(r) {
				input_push_char(st, r)
			}
		}
	}
}

input_state_record_key_up :: proc(st: ^Input_State, ev: Key_Event) {
	if st != nil && int(ev.key_code) < len(st.keys_down) {
		if st.keys_down[ev.key_code] {
			st.keys_released[ev.key_code] = true
		}
		st.keys_down[ev.key_code] = false
	}
}

// Records a modifier key transition from AppKit's flagsChanged event into Input_State.
input_state_record_flags_changed :: proc(
	st: ^Input_State,
	key_code: u16,
	modifiers: Key_Modifiers,
) {
	if st == nil || int(key_code) >= len(st.keys_down) {
		return
	}
	flag, ok := modifier_flag_for_key_code(key_code)
	if !ok {
		return
	}
	is_down := modifier_key_next_state(key_code, flag, modifiers, st.keys_down[key_code])
	ev := Key_Event {
		key       = Key_Code(key_code),
		key_code  = key_code,
		modifiers = modifiers,
	}
	if is_down {
		input_state_record_key_down(st, ev)
	} else {
		input_state_record_key_up(st, ev)
		if !(flag in modifiers) {
			if sibling, has_sib := modifier_sibling_key_code(key_code);
			   has_sib && int(sibling) < len(st.keys_down) && st.keys_down[sibling] {
				input_state_record_key_up(
					st,
					Key_Event{key = Key_Code(sibling), key_code = sibling, modifiers = modifiers},
				)
			}
		}
	}
}

input_state_record_mouse_down :: proc(st: ^Input_State, ev: Mouse_Event) {
	if st != nil {
		st.mouse_position = ev.position
		if !(ev.button in st.mouse_buttons) {
			st.mouse_buttons_pressed += {ev.button}
		}
		st.mouse_buttons += {ev.button}
	}
}

input_state_record_mouse_up :: proc(st: ^Input_State, ev: Mouse_Event) {
	if st != nil {
		st.mouse_position = ev.position
		if ev.button in st.mouse_buttons {
			st.mouse_buttons_released += {ev.button}
		}
		st.mouse_buttons -= {ev.button}
	}
}

input_state_record_mouse_move :: proc(st: ^Input_State, ev: Mouse_Event) {
	if st != nil {
		st.mouse_position = ev.position
		st.mouse_delta += ev.delta
	}
}

input_state_record_scroll :: proc(st: ^Input_State, ev: Scroll_Event) {
	if st != nil {
		st.mouse_position = ev.position
		st.scroll_delta += ev.delta
	}
}

// Clears per-frame edge transitions, scroll deltas, and unconsumed text characters.
input_end_frame :: proc(st: ^Input_State) {
	if st == nil {
		return
	}
	st.keys_pressed = {}
	st.keys_released = {}
	st.any_key_pressed = false
	st.mouse_buttons_pressed = {}
	st.mouse_buttons_released = {}
	st.mouse_delta = {}
	st.scroll_delta = {}
	st.char_head = 0
	st.char_count = 0
}

// Clears all held keys, mouse buttons, edges, and queued text (call on window focus loss).
input_reset :: proc(st: ^Input_State) {
	if st == nil {
		return
	}
	pos := st.mouse_position
	st^ = {}
	st.mouse_position = pos
}

input_is_key_down :: proc(st: ^Input_State, key: Key_Code) -> bool {
	if st == nil {
		return false
	}
	idx := int(u16(key))
	if idx >= len(st.keys_down) {
		return false
	}
	return st.keys_down[idx]
}

input_is_key_pressed :: proc(st: ^Input_State, key: Key_Code) -> bool {
	if st == nil {
		return false
	}
	idx := int(u16(key))
	if idx >= len(st.keys_pressed) {
		return false
	}
	return st.keys_pressed[idx]
}

input_is_key_released :: proc(st: ^Input_State, key: Key_Code) -> bool {
	if st == nil {
		return false
	}
	idx := int(u16(key))
	if idx >= len(st.keys_released) {
		return false
	}
	return st.keys_released[idx]
}

input_any_key_pressed :: proc(st: ^Input_State) -> bool {
	if st == nil {
		return false
	}
	return st.any_key_pressed
}

input_is_mouse_down :: proc(st: ^Input_State, button: Mouse_Button) -> bool {
	if st == nil {
		return false
	}
	return button in st.mouse_buttons
}

input_is_mouse_pressed :: proc(st: ^Input_State, button: Mouse_Button) -> bool {
	if st == nil {
		return false
	}
	return button in st.mouse_buttons_pressed
}

input_is_mouse_released :: proc(st: ^Input_State, button: Mouse_Button) -> bool {
	if st == nil {
		return false
	}
	return button in st.mouse_buttons_released
}

input_mouse_delta :: proc(st: ^Input_State) -> Vec2 {
	if st == nil {
		return {}
	}
	return st.mouse_delta
}

input_pop_char :: proc(st: ^Input_State) -> (r: rune, ok: bool) {
	if st == nil || st.char_count <= 0 {
		return 0, false
	}
	r = st.char_queue[st.char_head]
	st.char_head = (st.char_head + 1) % INPUT_CHAR_QUEUE_CAP
	st.char_count -= 1
	return r, true
}

input_clear_chars :: proc(st: ^Input_State) {
	if st == nil {
		return
	}
	st.char_head = 0
	st.char_count = 0
}

@(private = "file")
is_printable_text_rune :: proc(r: rune) -> bool {
	if r < 0x20 || r == 0x7F {
		return false
	}
	// macOS AppKit encodes arrow/function/navigation keys in Unicode PUA 0xF700..0xF8FF.
	if r >= 0xF700 && r <= 0xF8FF {
		return false
	}
	return true
}

@(private = "file")
input_push_char :: proc(st: ^Input_State, r: rune) {
	if st.char_count >= INPUT_CHAR_QUEUE_CAP {
		// Drop the oldest rune when full so recent typing is preserved.
		st.char_head = (st.char_head + 1) % INPUT_CHAR_QUEUE_CAP
		st.char_count -= 1
	}
	tail := (st.char_head + st.char_count) % INPUT_CHAR_QUEUE_CAP
	st.char_queue[tail] = r
	st.char_count += 1
}

// Attaches Odin keyboard, mouse, and scroll callbacks to a scene created with scene_create.
// The callbacks struct is copied into an associated Objective-C bridge object, so stack literals are safe.
scene_set_input_callbacks :: proc(s: Scene, callbacks: Input_Callbacks, cb_context := context) {
	if s.raw == nil {
		return
	}
	raw_scene := scene_raw(s)

	box := (^NS.Object)(
		ObjC.class_createInstance(input_bridge_class(), size_of(Input_Bridge_Ivars)),
	)
	ivars := (^Input_Bridge_Ivars)(ObjC.object_getIndexedIvars(box))
	ivars.self_obj = box
	ivars.callbacks = callbacks
	ivars.ctx = callback_context_capture(cb_context)
	ivars.handler = SK.OdinInputHandler {
		keyDown           = bridge_key_down,
		keyUp             = bridge_key_up,
		flagsChanged      = bridge_flags_changed,
		mouseDown         = bridge_left_mouse_down,
		mouseUp           = bridge_left_mouse_up,
		mouseDragged      = bridge_left_mouse_dragged,
		mouseMoved        = bridge_mouse_moved,
		rightMouseDown    = bridge_right_mouse_down,
		rightMouseUp      = bridge_right_mouse_up,
		rightMouseDragged = bridge_right_mouse_dragged,
		otherMouseDown    = bridge_other_mouse_down,
		otherMouseUp      = bridge_other_mouse_up,
		otherMouseDragged = bridge_other_mouse_dragged,
		scrollWheel       = bridge_scroll_wheel,
		user_data         = ivars,
	}

	raw_scene->setOdinInputHandler(&ivars.handler)
	ObjC.objc_setAssociatedObject(raw_scene, &input_bridge_key, box, .Retain)
	box->release()
}

scene_clear_input_callbacks :: proc(s: Scene) {
	if s.raw == nil {
		return
	}
	raw_scene := scene_raw(s)
	raw_scene->setOdinInputHandler(nil)
	ObjC.objc_setAssociatedObject(raw_scene, &input_bridge_key, nil, .Assign)
}

// Clears cached modifier key state on the scene's input bridge. Called automatically by App on
// window focus loss; call alongside input_reset when managing windows directly.
scene_reset_input_modifiers :: proc(s: Scene) {
	if s.raw == nil {
		return
	}
	box := ObjC.objc_getAssociatedObject(scene_raw(s), &input_bridge_key)
	if box == nil || ObjC.object_getClass(box) != input_bridge_class() {
		return
	}
	ivars := (^Input_Bridge_Ivars)(ObjC.object_getIndexedIvars(box))
	ivars.mod_down = {}
}

@(private = "file")
Input_Bridge_Ivars :: struct {
	self_obj:  ^NS.Object,
	handler:   SK.OdinInputHandler,
	callbacks: Input_Callbacks,
	ctx:       Callback_Context,
	mod_down:  [256]bool,
}

@(private = "file")
modifier_flag_for_key_code :: proc(key_code: u16) -> (flag: NS.EventModifierFlag, ok: bool) {
	#partial switch Key_Code(key_code) {
	case .Shift, .Right_Shift:
		return .Shift, true
	case .Control, .Right_Control:
		return .Control, true
	case .Option, .Right_Option:
		return .Option, true
	case .Command, .Right_Command:
		return .Command, true
	case .Caps_Lock:
		return .CapsLock, true
	case .Function:
		return .Function, true
	}
	return {}, false
}

@(private = "file")
modifier_sibling_key_code :: proc(key_code: u16) -> (sibling: u16, ok: bool) {
	#partial switch Key_Code(key_code) {
	case .Shift:
		return u16(Key_Code.Right_Shift), true
	case .Right_Shift:
		return u16(Key_Code.Shift), true
	case .Control:
		return u16(Key_Code.Right_Control), true
	case .Right_Control:
		return u16(Key_Code.Control), true
	case .Option:
		return u16(Key_Code.Right_Option), true
	case .Right_Option:
		return u16(Key_Code.Option), true
	case .Command:
		return u16(Key_Code.Right_Command), true
	case .Right_Command:
		return u16(Key_Code.Command), true
	}
	return 0, false
}

@(private = "file")
modifier_clear_flag_keys :: proc(mod_down: ^[256]bool, flag: NS.EventModifierFlag) {
	#partial switch flag {
	case .Shift:
		mod_down[u16(Key_Code.Shift)] = false
		mod_down[u16(Key_Code.Right_Shift)] = false
	case .Control:
		mod_down[u16(Key_Code.Control)] = false
		mod_down[u16(Key_Code.Right_Control)] = false
	case .Option:
		mod_down[u16(Key_Code.Option)] = false
		mod_down[u16(Key_Code.Right_Option)] = false
	case .Command:
		mod_down[u16(Key_Code.Command)] = false
		mod_down[u16(Key_Code.Right_Command)] = false
	case .CapsLock:
		mod_down[u16(Key_Code.Caps_Lock)] = false
	case .Function:
		mod_down[u16(Key_Code.Function)] = false
	}
}

@(private = "file")
modifier_key_next_state :: proc(
	key_code: u16,
	flag: NS.EventModifierFlag,
	modifiers: Key_Modifiers,
	was_down: bool,
) -> bool {
	if Key_Code(key_code) == .Caps_Lock {
		return flag in modifiers
	}
	if !(flag in modifiers) {
		return false
	}
	// If the flag bit is still set while this specific key was already down, a sibling key
	// (e.g. Right Shift while Left Shift was released) is keeping the bit active.
	return !was_down
}

@(private = "file")
input_bridge_key: u8

@(private = "file")
input_class_mutex: sync.Mutex

@(private = "file")
input_bridge_class :: proc "c" () -> ObjC.Class {
	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&input_class_mutex)
	defer sync.mutex_unlock(&input_class_mutex)

	cls := ObjC.objc_lookUpClass("SkadiInputCallbackBridge")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiInputCallbackBridge",
			0,
		)
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}

@(private = "file")
key_event_from_ns :: proc(event: ^NS.Event) -> Key_Event {
	if event == nil {
		return {}
	}
	code := u16(event->keyCode())
	chars := ""
	if ns_chars := event->characters(); ns_chars != nil {
		chars = ns_chars->odinString()
	}
	return Key_Event {
		key = Key_Code(code),
		key_code = code,
		characters = chars,
		is_repeat = event->isARepeat(),
		modifiers = event->modifierFlags(),
	}
}

@(private = "file")
mouse_button_from_number :: proc(number: int) -> Mouse_Button {
	switch number {
	case 0:
		return .Left
	case 1:
		return .Right
	case 2:
		return .Middle
	case:
		return .Other
	}
}

// Maps normalized viewport coordinates (0..1 bottom-left, Y up) into scene space accounting for
// scene scaleMode, anchorPoint, and any active SKCameraNode (position, scale, zRotation).
@(private)
scene_point_from_normalized_viewport :: proc(
	scene: Scene,
	norm: Vec2,
	viewport_size: Size,
) -> Vec2 {
	if scene.raw == nil {
		return {}
	}
	sc_size := scene_size(scene)
	if !is_positive_finite(sc_size.width) || !is_positive_finite(sc_size.height) {
		return {}
	}
	vis := scene_visible_extent(sc_size, scene_scale_mode(scene), viewport_size)
	if cam, has_cam := scene_camera(scene); has_cam {
		local := Vec2{(norm.x - 0.5) * vis.width, (norm.y - 0.5) * vis.height}
		return camera_local_to_scene(cam, scene, local)
	}
	anchor := scene_anchor_point(scene)
	center_x := (0.5 - anchor.x) * sc_size.width
	center_y := (0.5 - anchor.y) * sc_size.height
	return Vec2{center_x + (norm.x - 0.5) * vis.width, center_y + (norm.y - 0.5) * vis.height}
}

@(private = "file")
event_location_in_scene :: proc(scene: ^SK.Scene, event: ^NS.Event) -> Vec2 {
	if scene == nil || event == nil {
		return {}
	}
	if scene->view() != nil {
		return cg_point_to_vec2(SK.Event_locationInNode(event, scene))
	}
	// Under SKRenderer / MTKView, scene.view is nil; map window coordinates into scene space
	// applying scaleMode and any attached SKCameraNode to match SKView's locationInNode:.
	win := event->window()
	if win == nil {
		return cg_point_to_vec2(event->locationInWindow())
	}
	cv := win->contentView()
	if cv == nil {
		return cg_point_to_vec2(event->locationInWindow())
	}
	local := cv->convertPoint_fromView(event->locationInWindow(), nil)
	bounds := cv->bounds().size
	if bounds.width <= 0 || bounds.height <= 0 {
		return cg_point_to_vec2(local)
	}
	norm := Vec2{f64(local.x) / f64(bounds.width), f64(local.y) / f64(bounds.height)}
	return scene_point_from_normalized_viewport(
		Scene{node = Node{raw = scene}},
		norm,
		Size{f64(bounds.width), f64(bounds.height)},
	)
}

@(private = "file")
mouse_event_from_ns :: proc(
	scene: ^SK.Scene,
	event: ^NS.Event,
	button: Mouse_Button,
	include_delta := false,
	include_click_count := true,
) -> Mouse_Event {
	if event == nil {
		return Mouse_Event{button = button}
	}
	delta: Vec2
	if include_delta {
		// AppKit deltaY is Y-down; negate to match Skadi's Y-up scene coordinates.
		delta = Vec2{f64(event->deltaX()), -f64(event->deltaY())}
	}
	clicks := int(event->clickCount()) if include_click_count else 0
	return Mouse_Event {
		position = event_location_in_scene(scene, event),
		delta = delta,
		button = button,
		click_count = clicks,
		modifiers = event->modifierFlags(),
	}
}

@(private = "file")
scroll_event_from_ns :: proc(scene: ^SK.Scene, event: ^NS.Event) -> Scroll_Event {
	if event == nil {
		return {}
	}
	return Scroll_Event {
		position = event_location_in_scene(scene, event),
		delta = Vec2{f64(event->scrollingDeltaX()), f64(event->scrollingDeltaY())},
		has_precise_deltas = event->hasPreciseScrollingDeltas(),
		modifiers = event->modifierFlags(),
	}
}

@(private = "file")
bridge_key_down :: proc "c" (h: ^SK.OdinInputHandler, raw_scene: ^SK.Scene, event: ^NS.Event) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_key_down != nil {
		context = callback_context_resolve(ivars.ctx)
		ivars.callbacks.on_key_down(
			Scene{node = Node{raw = raw_scene}},
			key_event_from_ns(event),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_key_up :: proc "c" (h: ^SK.OdinInputHandler, raw_scene: ^SK.Scene, event: ^NS.Event) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_key_up != nil {
		context = callback_context_resolve(ivars.ctx)
		ivars.callbacks.on_key_up(
			Scene{node = Node{raw = raw_scene}},
			key_event_from_ns(event),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_flags_changed :: proc "c" (
	h: ^SK.OdinInputHandler,
	raw_scene: ^SK.Scene,
	event: ^NS.Event,
) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	box := ivars.self_obj
	if box != nil {
		box->retain()
	}
	defer if box != nil {
		box->release()
	}
	if raw_scene != nil {
		raw_scene->retain()
	}
	defer if raw_scene != nil {
		raw_scene->release()
	}
	context = callback_context_resolve(ivars.ctx)
	mods: Key_Modifiers
	if event != nil {
		mods = event->modifierFlags()
	}
	scene := Scene {
		node = Node{raw = raw_scene},
	}
	if ivars.callbacks.on_flags_changed != nil {
		ivars.callbacks.on_flags_changed(scene, mods, ivars.callbacks.user_data)
	}
	// Stop if on_flags_changed cleared or replaced this scene's input callbacks.
	if raw_scene == nil ||
	   ObjC.objc_getAssociatedObject(raw_scene, &input_bridge_key) != ObjC.id(box) {
		return
	}
	// AppKit delivers modifier keys exclusively via flagsChanged; synthesize key down/up so
	// Input_State tracks Shift/Control/Option/Command/Caps_Lock/Function consistently.
	if event != nil {
		code := u16(event->keyCode())
		if int(code) < len(ivars.mod_down) {
			if flag, ok := modifier_flag_for_key_code(code); ok {
				was_down := ivars.mod_down[code]
				is_down := modifier_key_next_state(code, flag, mods, was_down)
				sibling, has_sib := modifier_sibling_key_code(code)
				release_sibling := false
				if !(flag in mods) {
					if has_sib && int(sibling) < len(ivars.mod_down) && ivars.mod_down[sibling] {
						release_sibling = true
					}
					modifier_clear_flag_keys(&ivars.mod_down, flag)
				}
				if is_down != was_down {
					ivars.mod_down[code] = is_down
					ev := Key_Event {
						key       = Key_Code(code),
						key_code  = code,
						modifiers = mods,
					}
					if is_down {
						if ivars.callbacks.on_key_down != nil {
							ivars.callbacks.on_key_down(scene, ev, ivars.callbacks.user_data)
						}
					} else if ivars.callbacks.on_key_up != nil {
						ivars.callbacks.on_key_up(scene, ev, ivars.callbacks.user_data)
					}
				}
				if release_sibling &&
				   ivars.callbacks.on_key_up != nil &&
				   ObjC.objc_getAssociatedObject(raw_scene, &input_bridge_key) == ObjC.id(box) {
					sib_ev := Key_Event {
						key       = Key_Code(sibling),
						key_code  = sibling,
						modifiers = mods,
					}
					ivars.callbacks.on_key_up(scene, sib_ev, ivars.callbacks.user_data)
				}
			}
		}
	}
}

@(private = "file")
bridge_left_mouse_down :: proc "c" (
	h: ^SK.OdinInputHandler,
	raw_scene: ^SK.Scene,
	event: ^NS.Event,
) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_mouse_down != nil {
		context = callback_context_resolve(ivars.ctx)
		ivars.callbacks.on_mouse_down(
			Scene{node = Node{raw = raw_scene}},
			mouse_event_from_ns(raw_scene, event, .Left),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_left_mouse_up :: proc "c" (
	h: ^SK.OdinInputHandler,
	raw_scene: ^SK.Scene,
	event: ^NS.Event,
) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_mouse_up != nil {
		context = callback_context_resolve(ivars.ctx)
		ivars.callbacks.on_mouse_up(
			Scene{node = Node{raw = raw_scene}},
			mouse_event_from_ns(raw_scene, event, .Left),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_left_mouse_dragged :: proc "c" (
	h: ^SK.OdinInputHandler,
	raw_scene: ^SK.Scene,
	event: ^NS.Event,
) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_mouse_dragged != nil {
		context = callback_context_resolve(ivars.ctx)
		ivars.callbacks.on_mouse_dragged(
			Scene{node = Node{raw = raw_scene}},
			mouse_event_from_ns(raw_scene, event, .Left, include_delta = true),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_mouse_moved :: proc "c" (h: ^SK.OdinInputHandler, raw_scene: ^SK.Scene, event: ^NS.Event) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_mouse_moved != nil {
		context = callback_context_resolve(ivars.ctx)
		ivars.callbacks.on_mouse_moved(
			Scene{node = Node{raw = raw_scene}},
			mouse_event_from_ns(
				raw_scene,
				event,
				.Left,
				include_delta = true,
				include_click_count = false,
			),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_right_mouse_down :: proc "c" (
	h: ^SK.OdinInputHandler,
	raw_scene: ^SK.Scene,
	event: ^NS.Event,
) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_mouse_down != nil {
		context = callback_context_resolve(ivars.ctx)
		ivars.callbacks.on_mouse_down(
			Scene{node = Node{raw = raw_scene}},
			mouse_event_from_ns(raw_scene, event, .Right),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_right_mouse_up :: proc "c" (
	h: ^SK.OdinInputHandler,
	raw_scene: ^SK.Scene,
	event: ^NS.Event,
) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_mouse_up != nil {
		context = callback_context_resolve(ivars.ctx)
		ivars.callbacks.on_mouse_up(
			Scene{node = Node{raw = raw_scene}},
			mouse_event_from_ns(raw_scene, event, .Right),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_right_mouse_dragged :: proc "c" (
	h: ^SK.OdinInputHandler,
	raw_scene: ^SK.Scene,
	event: ^NS.Event,
) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_mouse_dragged != nil {
		context = callback_context_resolve(ivars.ctx)
		ivars.callbacks.on_mouse_dragged(
			Scene{node = Node{raw = raw_scene}},
			mouse_event_from_ns(raw_scene, event, .Right, include_delta = true),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_other_mouse_down :: proc "c" (
	h: ^SK.OdinInputHandler,
	raw_scene: ^SK.Scene,
	event: ^NS.Event,
) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_mouse_down != nil {
		context = callback_context_resolve(ivars.ctx)
		btn := Mouse_Button.Middle
		if event != nil {
			btn = mouse_button_from_number(int(event->buttonNumber()))
		}
		ivars.callbacks.on_mouse_down(
			Scene{node = Node{raw = raw_scene}},
			mouse_event_from_ns(raw_scene, event, btn),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_other_mouse_up :: proc "c" (
	h: ^SK.OdinInputHandler,
	raw_scene: ^SK.Scene,
	event: ^NS.Event,
) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_mouse_up != nil {
		context = callback_context_resolve(ivars.ctx)
		btn := Mouse_Button.Middle
		if event != nil {
			btn = mouse_button_from_number(int(event->buttonNumber()))
		}
		ivars.callbacks.on_mouse_up(
			Scene{node = Node{raw = raw_scene}},
			mouse_event_from_ns(raw_scene, event, btn),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_other_mouse_dragged :: proc "c" (
	h: ^SK.OdinInputHandler,
	raw_scene: ^SK.Scene,
	event: ^NS.Event,
) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_mouse_dragged != nil {
		context = callback_context_resolve(ivars.ctx)
		btn := Mouse_Button.Middle
		if event != nil {
			btn = mouse_button_from_number(int(event->buttonNumber()))
		}
		ivars.callbacks.on_mouse_dragged(
			Scene{node = Node{raw = raw_scene}},
			mouse_event_from_ns(raw_scene, event, btn, include_delta = true),
			ivars.callbacks.user_data,
		)
	}
}

@(private = "file")
bridge_scroll_wheel :: proc "c" (h: ^SK.OdinInputHandler, raw_scene: ^SK.Scene, event: ^NS.Event) {
	ivars := (^Input_Bridge_Ivars)(h.user_data)
	if ivars.callbacks.on_scroll != nil {
		context = callback_context_resolve(ivars.ctx)
		ivars.callbacks.on_scroll(
			Scene{node = Node{raw = raw_scene}},
			scroll_event_from_ns(raw_scene, event),
			ivars.callbacks.user_data,
		)
	}
}
