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
	A              = 0x00,
	S              = 0x01,
	D              = 0x02,
	F              = 0x03,
	H              = 0x04,
	G              = 0x05,
	Z              = 0x06,
	X              = 0x07,
	C              = 0x08,
	V              = 0x09,
	B              = 0x0B,
	Q              = 0x0C,
	W              = 0x0D,
	E              = 0x0E,
	R              = 0x0F,
	Y              = 0x10,
	T              = 0x11,
	Num_1          = 0x12,
	Num_2          = 0x13,
	Num_3          = 0x14,
	Num_4          = 0x15,
	Num_6          = 0x16,
	Num_5          = 0x17,
	Num_9          = 0x19,
	Num_7          = 0x1A,
	Num_8          = 0x1C,
	Num_0          = 0x1D,
	O              = 0x1F,
	U              = 0x20,
	I              = 0x22,
	P              = 0x23,
	Return         = 0x24,
	L              = 0x25,
	J              = 0x26,
	K              = 0x28,
	N              = 0x2D,
	M              = 0x2E,
	Tab            = 0x30,
	Space          = 0x31,
	Delete         = 0x33,
	Escape         = 0x35,
	Command        = 0x37,
	Shift          = 0x38,
	Option         = 0x3A,
	Control        = 0x3B,
	F5             = 0x60,
	F6             = 0x61,
	F7             = 0x62,
	F3             = 0x63,
	F8             = 0x64,
	F9             = 0x65,
	F11            = 0x67,
	F10            = 0x6D,
	F12            = 0x6F,
	Forward_Delete = 0x75,
	F4             = 0x76,
	F2             = 0x78,
	F1             = 0x7A,
	Left           = 0x7B,
	Right          = 0x7C,
	Down           = 0x7D,
	Up             = 0x7E,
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

// Optional lightweight state tracker for polling held keys and mouse position during on_update.
Input_State :: struct {
	keys_down:      [256]bool,
	mouse_position: Vec2,
	mouse_buttons:  bit_set[Mouse_Button],
}

input_state_record_key_down :: proc(st: ^Input_State, ev: Key_Event) {
	if st != nil && int(ev.key_code) < len(st.keys_down) {
		st.keys_down[ev.key_code] = true
	}
}

input_state_record_key_up :: proc(st: ^Input_State, ev: Key_Event) {
	if st != nil && int(ev.key_code) < len(st.keys_down) {
		st.keys_down[ev.key_code] = false
	}
}

input_state_record_mouse_down :: proc(st: ^Input_State, ev: Mouse_Event) {
	if st != nil {
		st.mouse_position = ev.position
		st.mouse_buttons += {ev.button}
	}
}

input_state_record_mouse_up :: proc(st: ^Input_State, ev: Mouse_Event) {
	if st != nil {
		st.mouse_position = ev.position
		st.mouse_buttons -= {ev.button}
	}
}

input_state_record_mouse_move :: proc(st: ^Input_State, ev: Mouse_Event) {
	if st != nil {
		st.mouse_position = ev.position
	}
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

input_is_mouse_down :: proc(st: ^Input_State, button: Mouse_Button) -> bool {
	if st == nil {
		return false
	}
	return button in st.mouse_buttons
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

@(private = "file")
Input_Bridge_Ivars :: struct {
	handler:   SK.OdinInputHandler,
	callbacks: Input_Callbacks,
	ctx:       Callback_Context,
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

@(private = "file")
mouse_event_from_ns :: proc(
	scene: ^SK.Scene,
	event: ^NS.Event,
	button: Mouse_Button,
) -> Mouse_Event {
	if event == nil {
		return Mouse_Event{button = button}
	}
	return Mouse_Event {
		position = cg_point_to_vec2(SK.Event_locationInNode(event, scene)),
		button = button,
		click_count = int(event->clickCount()),
		modifiers = event->modifierFlags(),
	}
}

@(private = "file")
scroll_event_from_ns :: proc(scene: ^SK.Scene, event: ^NS.Event) -> Scroll_Event {
	if event == nil {
		return {}
	}
	return Scroll_Event {
		position = cg_point_to_vec2(SK.Event_locationInNode(event, scene)),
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
	if ivars.callbacks.on_flags_changed != nil {
		context = callback_context_resolve(ivars.ctx)
		mods: Key_Modifiers
		if event != nil {
			mods = event->modifierFlags()
		}
		ivars.callbacks.on_flags_changed(
			Scene{node = Node{raw = raw_scene}},
			mods,
			ivars.callbacks.user_data,
		)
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
			mouse_event_from_ns(raw_scene, event, .Left),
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
			mouse_event_from_ns(raw_scene, event, .Left),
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
			mouse_event_from_ns(raw_scene, event, .Right),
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
			mouse_event_from_ns(raw_scene, event, btn),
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
