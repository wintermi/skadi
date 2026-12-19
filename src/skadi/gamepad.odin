#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import "base:runtime"
import cffi "core:c"
import "core:math"
import "core:strings"
import "core:sync"
import ObjC "core:sys/darwin/ObjectiveC"
import NS "vendor:darwin/AppKit"
import CH "vendor:darwin/CoreHaptics"
import GC "vendor:darwin/GameController"

MAX_GAMEPADS :: 4

Gamepad_Button :: enum u8 {
	South, // Xbox A / PlayStation Cross / Nintendo B
	East, // Xbox B / PlayStation Circle / Nintendo A
	West, // Xbox X / PlayStation Square / Nintendo Y
	North, // Xbox Y / PlayStation Triangle / Nintendo X
	DPad_Up,
	DPad_Down,
	DPad_Left,
	DPad_Right,
	Left_Shoulder,
	Right_Shoulder,
	Left_Trigger,
	Right_Trigger,
	Left_Thumb,
	Right_Thumb,
	Menu, // Start / Options / +
	Options, // View / Share / Create / -
	Home,
}

Gamepad_Buttons :: bit_set[Gamepad_Button;u32]

Gamepad_Glyph_Family :: enum {
	Generic,
	Xbox,
	PlayStation,
	Nintendo,
}

Input_Source :: enum {
	Keyboard_Mouse,
	Gamepad,
}

Deadzone_Mode :: enum {
	Radial,
	Axial,
}

Gamepad_Stick_Config :: struct {
	deadzone: f32,
	mode:     Deadzone_Mode,
}

Gamepad_Callbacks :: struct {
	on_connected:    proc(slot: int, glyph: Gamepad_Glyph_Family, name: string, user_data: rawptr),
	on_disconnected: proc(slot: int, user_data: rawptr),
	user_data:       rawptr,
}

Gamepad_Snapshot :: struct {
	connected:     bool,
	buttons:       Gamepad_Buttons,
	left_stick:    [2]f32, // Raw [-1, 1], +Y up.
	right_stick:   [2]f32,
	left_trigger:  f32, // [0, 1]
	right_trigger: f32, // [0, 1]
}

Gamepad_Slot :: struct {
	raw:                  ^GC.Controller,
	haptic_engine:        ^CH.HapticEngine,
	haptic_player:        ^CH.HapticPatternPlayer,
	connected:            bool,
	just_connected:       bool,
	just_disconnected:    bool,
	pending_connected:    bool,
	pending_disconnected: bool,
	glyph_family:         Gamepad_Glyph_Family,
	name:                 string,
	buttons_down:         Gamepad_Buttons,
	buttons_pressed:      Gamepad_Buttons,
	buttons_released:     Gamepad_Buttons,
	left_stick_raw:       [2]f32,
	right_stick_raw:      [2]f32,
	left_stick:           [2]f32,
	right_stick:          [2]f32,
	left_trigger:         f32,
	right_trigger:        f32,
}

Gamepad_Manager :: struct {
	lock:              sync.Mutex,
	slots:             [MAX_GAMEPADS]Gamepad_Slot,
	stick_config:      Gamepad_Stick_Config,
	trigger_deadzone:  f32,
	last_input_source: Input_Source,
	any_input_seen:    bool,
	callbacks:         Gamepad_Callbacks,
	cb_ctx:            Callback_Context,
	observer:          ^NS.Object,
	allocator:         runtime.Allocator,
}

// ===================================================================
// Deadzone & Classification Helpers
// ===================================================================

// Rescales raw stick coordinates [-1, 1] with either a radial or axial deadzone.
gamepad_apply_deadzone :: proc(
	raw: [2]f32,
	deadzone: f32,
	mode: Deadzone_Mode = .Radial,
) -> [2]f32 {
	if math.is_nan(raw.x) || math.is_nan(raw.y) || math.is_nan(deadzone) {
		return {}
	}
	dz := clamp(deadzone, 0, 1)
	if dz >= 1 {
		return {}
	}

	switch mode {
	case .Radial:
		mag := math.sqrt(raw.x * raw.x + raw.y * raw.y)
		if mag <= dz || mag <= 0 {
			return {}
		}
		scaled := clamp((mag - dz) / (1 - dz), 0, 1)
		inv := scaled / mag
		return {raw.x * inv, raw.y * inv}
	case .Axial:
		return {rescale_axis(raw.x, dz), rescale_axis(raw.y, dz)}
	}
	return {}
}

gamepad_apply_trigger_deadzone :: proc(raw: f32, deadzone: f32) -> f32 {
	if math.is_nan(raw) || math.is_nan(deadzone) {
		return 0
	}
	dz := clamp(deadzone, 0, 1)
	if dz >= 1 || raw <= dz {
		return 0
	}
	return clamp((raw - dz) / (1 - dz), 0, 1)
}

// Infers button glyph family from Apple GameController productCategory and vendorName strings.
gamepad_classify_glyph_family :: proc(
	product_category: string,
	vendor_name: string,
) -> Gamepad_Glyph_Family {
	has_any :: proc(haystack: string, needles: []string) -> bool {
		if len(haystack) == 0 {
			return false
		}
		lower := strings.to_lower(haystack, context.temp_allocator)
		for needle in needles {
			if strings.contains(lower, needle) {
				return true
			}
		}
		return false
	}

	ps_needles := [?]string{"dualsense", "dualshock", "playstation", "sony"}
	if has_any(product_category, ps_needles[:]) || has_any(vendor_name, ps_needles[:]) {
		return .PlayStation
	}

	xbox_needles := [?]string{"xbox", "microsoft"}
	if has_any(product_category, xbox_needles[:]) || has_any(vendor_name, xbox_needles[:]) {
		return .Xbox
	}

	nintendo_needles := [?]string{"nintendo", "switch", "joy-con", "joycon", "pro controller"}
	if has_any(product_category, nintendo_needles[:]) ||
	   has_any(vendor_name, nintendo_needles[:]) {
		return .Nintendo
	}

	return .Generic
}

// ===================================================================
// Lifecycle & Hot-Plug Management
// ===================================================================

// Allocates a Gamepad_Manager, subscribes to GameController connect/disconnect notifications,
// and slots any already-connected controllers. Release with gamepad_manager_destroy.
gamepad_manager_create :: proc(
	callbacks := Gamepad_Callbacks{},
	allocator := context.allocator,
) -> ^Gamepad_Manager {
	scoped_autoreleasepool()

	mgr := new(Gamepad_Manager, allocator)
	mgr.stick_config = Gamepad_Stick_Config {
		deadzone = 0.2,
		mode     = .Radial,
	}
	mgr.trigger_deadzone = 0.05
	mgr.callbacks = callbacks
	mgr.cb_ctx = callback_context_capture(context)
	mgr.allocator = allocator

	// Register NSNotificationCenter observer for controller hot-plug events.
	obs := (^NS.Object)(
		ObjC.class_createInstance(gamepad_observer_class(), size_of(Gamepad_Observer_Ivars)),
	)
	ivars := (^Gamepad_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
	ivars.mgr = mgr
	mgr.observer = obs

	center := NS.NotificationCenter.defaultCenter()
	center->addObserver(
		obs,
		intrinsics.objc_find_selector("controllerDidConnect:"),
		GC.ControllerDidConnectNotification,
		nil,
	)
	center->addObserver(
		obs,
		intrinsics.objc_find_selector("controllerDidDisconnect:"),
		GC.ControllerDidDisconnectNotification,
		nil,
	)

	// Attach any controllers already connected before manager creation.
	if existing := GC.Controller.controllers(); existing != nil {
		count := existing->count()
		for i in 0 ..< count {
			ctrl := (^GC.Controller)(existing->objectAtIndex(i))
			gamepad_manager_attach(mgr, ctrl)
		}
	}

	return mgr
}

gamepad_manager_destroy :: proc(mgr_ptr: ^^Gamepad_Manager) {
	if mgr_ptr == nil || mgr_ptr^ == nil {
		return
	}
	scoped_autoreleasepool()
	mgr := mgr_ptr^
	mgr_ptr^ = nil

	if mgr.observer != nil {
		NS.NotificationCenter.defaultCenter()->removeObserver(mgr.observer)
		// Prevent new dispatches and wait for in-flight callbacks on other threads without
		// deadlocking when called reentrantly from inside a callback on the current thread.
		ivars := (^Gamepad_Observer_Ivars)(ObjC.object_getIndexedIvars(mgr.observer))
		self_depth := gamepad_observer_reentrant_depth(ObjC.id(mgr.observer))
		sync.mutex_lock(&ivars.lock)
		ivars.mgr = nil
		for ivars.in_flight > self_depth {
			sync.cond_wait(&ivars.cond, &ivars.lock)
		}
		sync.mutex_unlock(&ivars.lock)
		mgr.observer->release()
		mgr.observer = nil
	}

	sync.mutex_lock(&mgr.lock)
	for &slot in mgr.slots {
		gamepad_slot_clear(&slot, mgr.allocator)
	}
	sync.mutex_unlock(&mgr.lock)

	free(mgr, mgr.allocator)
}

gamepad_manager_set_stick_config :: proc(mgr: ^Gamepad_Manager, config: Gamepad_Stick_Config) {
	if mgr == nil {
		return
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	mgr.stick_config = config
}

gamepad_manager_set_trigger_deadzone :: proc(mgr: ^Gamepad_Manager, deadzone: f32) {
	if mgr == nil {
		return
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	mgr.trigger_deadzone = clamp(deadzone, 0, 1)
}

// Polls all connected controllers once per frame, updating button edges, deadzone-filtered axes,
// connect/disconnect edge flags, and last-used input source.
gamepad_manager_poll :: proc(mgr: ^Gamepad_Manager) {
	if mgr == nil {
		return
	}
	scoped_autoreleasepool()
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)

	any_connected := false
	for &slot in mgr.slots {
		slot.just_connected = slot.pending_connected
		slot.just_disconnected = slot.pending_disconnected
		slot.pending_connected = false
		slot.pending_disconnected = false

		if !slot.connected || slot.raw == nil {
			slot.buttons_pressed = {}
			slot.buttons_released = {}
			slot.buttons_down = {}
			slot.left_stick_raw = {}
			slot.right_stick_raw = {}
			slot.left_stick = {}
			slot.right_stick = {}
			slot.left_trigger = 0
			slot.right_trigger = 0
			continue
		}

		any_connected = true
		snap := read_controller_snapshot(slot.raw)
		gamepad_slot_apply_snapshot(&slot, snap, mgr.stick_config, mgr.trigger_deadzone)
		if slot_has_activity(&slot) {
			mgr.last_input_source = .Gamepad
			mgr.any_input_seen = true
		}
	}

	// Before any input occurs, default prompt style to Gamepad if one is attached.
	if !mgr.any_input_seen {
		mgr.last_input_source = .Gamepad if any_connected else .Keyboard_Mouse
	}
}

// Minimum per-frame mouse delta (in points) required to switch input source back to Keyboard_Mouse,
// avoiding accidental switching from sub-pixel sensor micro-jitter.
GAMEPAD_MOUSE_MOVE_THRESHOLD :: f64(1.0)

// Updates last_input_source to Keyboard_Mouse whenever keyboard or mouse activity occurred.
gamepad_manager_sync_input_source :: proc(mgr: ^Gamepad_Manager, input: ^Input_State) {
	if mgr == nil || input == nil {
		return
	}
	dx := input.mouse_delta.x
	dy := input.mouse_delta.y
	mouse_moved :=
		is_finite(dx) &&
		is_finite(dy) &&
		dx * dx + dy * dy >= GAMEPAD_MOUSE_MOVE_THRESHOLD * GAMEPAD_MOUSE_MOVE_THRESHOLD
	active :=
		input.any_key_pressed ||
		input.mouse_buttons_pressed != {} ||
		input.scroll_delta != {} ||
		mouse_moved
	if active {
		gamepad_manager_notify_keyboard_or_mouse(mgr)
	}
}

gamepad_manager_notify_keyboard_or_mouse :: proc(mgr: ^Gamepad_Manager) {
	if mgr == nil {
		return
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	mgr.last_input_source = .Keyboard_Mouse
	mgr.any_input_seen = true
}

// ===================================================================
// Queries
// ===================================================================

gamepad_is_connected :: proc(mgr: ^Gamepad_Manager, slot := 0) -> bool {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return false
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].connected
}

gamepad_connected_count :: proc(mgr: ^Gamepad_Manager) -> int {
	if mgr == nil {
		return 0
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	n := 0
	for &s in mgr.slots {
		if s.connected {
			n += 1
		}
	}
	return n
}

gamepad_was_connected :: proc(mgr: ^Gamepad_Manager, slot := 0) -> bool {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return false
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].just_connected
}

gamepad_was_disconnected :: proc(mgr: ^Gamepad_Manager, slot := 0) -> bool {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return false
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].just_disconnected
}

gamepad_is_button_down :: proc(mgr: ^Gamepad_Manager, button: Gamepad_Button, slot := 0) -> bool {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return false
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return button in mgr.slots[slot].buttons_down
}

gamepad_is_button_pressed :: proc(
	mgr: ^Gamepad_Manager,
	button: Gamepad_Button,
	slot := 0,
) -> bool {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return false
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return button in mgr.slots[slot].buttons_pressed
}

gamepad_is_button_released :: proc(
	mgr: ^Gamepad_Manager,
	button: Gamepad_Button,
	slot := 0,
) -> bool {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return false
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return button in mgr.slots[slot].buttons_released
}

gamepad_any_button_pressed :: proc(mgr: ^Gamepad_Manager, slot := 0) -> bool {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return false
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].buttons_pressed != {}
}

gamepad_left_stick :: proc(mgr: ^Gamepad_Manager, slot := 0) -> [2]f32 {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return {}
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].left_stick
}

gamepad_left_stick_raw :: proc(mgr: ^Gamepad_Manager, slot := 0) -> [2]f32 {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return {}
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].left_stick_raw
}

gamepad_right_stick :: proc(mgr: ^Gamepad_Manager, slot := 0) -> [2]f32 {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return {}
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].right_stick
}

gamepad_right_stick_raw :: proc(mgr: ^Gamepad_Manager, slot := 0) -> [2]f32 {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return {}
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].right_stick_raw
}

gamepad_left_trigger :: proc(mgr: ^Gamepad_Manager, slot := 0) -> f32 {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return 0
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].left_trigger
}

gamepad_right_trigger :: proc(mgr: ^Gamepad_Manager, slot := 0) -> f32 {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return 0
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].right_trigger
}

gamepad_glyph_family :: proc(mgr: ^Gamepad_Manager, slot := 0) -> Gamepad_Glyph_Family {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return .Generic
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.slots[slot].glyph_family
}

gamepad_name :: proc(
	mgr: ^Gamepad_Manager,
	slot := 0,
	allocator := context.temp_allocator,
) -> string {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return ""
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	if len(mgr.slots[slot].name) == 0 {
		return ""
	}
	return strings.clone(mgr.slots[slot].name, allocator)
}

gamepad_last_input_source :: proc(mgr: ^Gamepad_Manager) -> Input_Source {
	if mgr == nil {
		return .Keyboard_Mouse
	}
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)
	return mgr.last_input_source
}

// ===================================================================
// Controller Haptics / Rumble (CoreHaptics)
// ===================================================================

// Plays a continuous rumble pulse on the controller in `slot` via CoreHaptics.
// `intensity` and `sharpness` are clamped to [0, 1]; `duration` is in seconds.
gamepad_rumble :: proc(
	mgr: ^Gamepad_Manager,
	intensity: f32,
	sharpness: f32,
	duration: f64,
	slot := 0,
) -> bool {
	if mgr == nil ||
	   slot < 0 ||
	   slot >= MAX_GAMEPADS ||
	   !is_positive_finite(duration) ||
	   math.is_nan(intensity) ||
	   math.is_nan(sharpness) {
		return false
	}
	clamped_intensity := clamp(intensity, 0, 1)
	if clamped_intensity <= 0 {
		return false
	}
	clamped_sharpness := clamp(sharpness, 0, 1)

	scoped_autoreleasepool()
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)

	s := &mgr.slots[slot]
	if !s.connected || s.raw == nil {
		return false
	}

	engine := s.haptic_engine
	if engine == nil {
		haptics := s.raw->haptics()
		if haptics == nil {
			return false
		}
		raw_engine := (^CH.HapticEngine)(
			haptics->createEngineWithLocality(GC.HapticsLocalityDefault),
		)
		if raw_engine == nil {
			return false
		}
		raw_engine->retain()
		raw_engine->setAutoShutdownEnabled(true)
		s.haptic_engine = raw_engine
		engine = raw_engine
	}

	if started, _ := engine->startAndReturnError(); !started {
		return false
	}

	p_intensity := CH.HapticEventParameter.alloc()->initWithParameterID(
		CH.HapticEventParameterIDHapticIntensity,
		cffi.float(clamped_intensity),
	)
	defer p_intensity->release()

	p_sharpness := CH.HapticEventParameter.alloc()->initWithParameterID(
		CH.HapticEventParameterIDHapticSharpness,
		cffi.float(clamped_sharpness),
	)
	defer p_sharpness->release()

	params := [2]NS.id{p_intensity, p_sharpness}
	params_arr := NS.Array.arrayWithObjects(&params[0], 2)

	event := CH.HapticEvent.alloc()->initWithEventType(
		CH.HapticEventTypeHapticContinuous,
		params_arr,
		0,
		NS.TimeInterval(duration),
	)
	defer event->release()

	events := [1]NS.id{event}
	events_arr := NS.Array.arrayWithObjects(&events[0], 1)

	pattern, pat_err := CH.HapticPattern.alloc()->initWithEvents_parameters(
		events_arr,
		NS.Array.array(),
	)
	if pattern == nil || pat_err != nil {
		if pattern != nil {
			pattern->release()
		}
		return false
	}
	defer pattern->release()

	player, ply_err := engine->createPlayerWithPattern(pattern)
	if player == nil || ply_err != nil {
		return false
	}

	// Stop and release any previous active player before starting the replacement.
	if s.haptic_player != nil {
		_, _ = s.haptic_player->stopAtTime(0)
		s.haptic_player->release()
		s.haptic_player = nil
	}

	ok, start_err := player->startAtTime(0)
	if !ok || start_err != nil {
		return false
	}
	// Retain player so continuous rumble outlives the scoped autorelease pool.
	player->retain()
	s.haptic_player = player
	return true
}

gamepad_rumble_stop :: proc(mgr: ^Gamepad_Manager, slot := 0) {
	if mgr == nil || slot < 0 || slot >= MAX_GAMEPADS {
		return
	}
	scoped_autoreleasepool()
	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)

	s := &mgr.slots[slot]
	if s.haptic_player != nil {
		_, _ = s.haptic_player->stopAtTime(0)
		s.haptic_player->release()
		s.haptic_player = nil
	}
}

// ===================================================================
// Internal Helpers & Notification Observer
// ===================================================================

@(private = "file")
rescale_axis :: proc(v: f32, dz: f32) -> f32 {
	a := math.abs(v)
	if a <= dz {
		return 0
	}
	return math.sign(v) * clamp((a - dz) / (1 - dz), 0, 1)
}

@(private)
gamepad_slot_apply_snapshot :: proc(
	slot: ^Gamepad_Slot,
	snap: Gamepad_Snapshot,
	stick_cfg: Gamepad_Stick_Config,
	trigger_dz: f32,
) {
	prev := slot.buttons_down
	slot.buttons_down = snap.buttons
	slot.buttons_pressed = snap.buttons &~ prev
	slot.buttons_released = prev &~ snap.buttons
	slot.left_stick_raw = snap.left_stick
	slot.right_stick_raw = snap.right_stick
	slot.left_stick = gamepad_apply_deadzone(snap.left_stick, stick_cfg.deadzone, stick_cfg.mode)
	slot.right_stick = gamepad_apply_deadzone(snap.right_stick, stick_cfg.deadzone, stick_cfg.mode)
	slot.left_trigger = gamepad_apply_trigger_deadzone(snap.left_trigger, trigger_dz)
	slot.right_trigger = gamepad_apply_trigger_deadzone(snap.right_trigger, trigger_dz)
}

@(private = "file")
slot_has_activity :: proc(slot: ^Gamepad_Slot) -> bool {
	ACTIVITY_THRESHOLD :: f32(0.25)
	if slot.buttons_pressed != {} {
		return true
	}
	if max(math.abs(slot.left_stick.x), math.abs(slot.left_stick.y)) > ACTIVITY_THRESHOLD {
		return true
	}
	if max(math.abs(slot.right_stick.x), math.abs(slot.right_stick.y)) > ACTIVITY_THRESHOLD {
		return true
	}
	if max(slot.left_trigger, slot.right_trigger) > ACTIVITY_THRESHOLD {
		return true
	}
	return false
}

@(private = "file")
gamepad_slot_clear :: proc(slot: ^Gamepad_Slot, allocator: runtime.Allocator) {
	if slot.haptic_player != nil {
		_, _ = slot.haptic_player->stopAtTime(0)
		slot.haptic_player->release()
		slot.haptic_player = nil
	}
	if slot.haptic_engine != nil {
		slot.haptic_engine->stopWithCompletionHandler(nil)
		slot.haptic_engine->release()
		slot.haptic_engine = nil
	}
	if slot.raw != nil {
		slot.raw->release()
		slot.raw = nil
	}
	if len(slot.name) > 0 {
		delete(slot.name, allocator)
		slot.name = ""
	}
	slot.connected = false
	slot.glyph_family = .Generic
	slot.buttons_down = {}
	slot.buttons_pressed = {}
	slot.buttons_released = {}
	slot.left_stick_raw = {}
	slot.right_stick_raw = {}
	slot.left_stick = {}
	slot.right_stick = {}
	slot.left_trigger = 0
	slot.right_trigger = 0
}

@(private = "file")
detect_controller_glyph_family :: proc(ctrl: ^GC.Controller) -> Gamepad_Glyph_Family {
	if ctrl == nil {
		return .Generic
	}
	if ext := ctrl->extendedGamepad(); ext != nil {
		if ds := ObjC.objc_lookUpClass("GCDualSenseGamepad"); ds != nil && ext->isKindOfClass(ds) {
			return .PlayStation
		}
		if d4 := ObjC.objc_lookUpClass("GCDualShockGamepad"); d4 != nil && ext->isKindOfClass(d4) {
			return .PlayStation
		}
		if xb := ObjC.objc_lookUpClass("GCXboxGamepad"); xb != nil && ext->isKindOfClass(xb) {
			return .Xbox
		}
	}
	category := odin_string_from_ns(ctrl->productCategory(), context.temp_allocator)
	vendor := odin_string_from_ns(ctrl->vendorName(), context.temp_allocator)
	return gamepad_classify_glyph_family(category, vendor)
}

@(private = "file")
read_controller_snapshot :: proc(ctrl: ^GC.Controller) -> (snap: Gamepad_Snapshot) {
	if ctrl == nil {
		return {}
	}
	snap.connected = true

	btn_pressed :: proc(b: ^GC.ControllerButtonInput) -> bool {
		return b != nil && b->isPressed()
	}

	if ext := ctrl->extendedGamepad(); ext != nil {
		if btn_pressed(ext->buttonA()) {
			snap.buttons += {.South}
		}
		if btn_pressed(ext->buttonB()) {
			snap.buttons += {.East}
		}
		if btn_pressed(ext->buttonX()) {
			snap.buttons += {.West}
		}
		if btn_pressed(ext->buttonY()) {
			snap.buttons += {.North}
		}
		if btn_pressed(ext->leftShoulder()) {
			snap.buttons += {.Left_Shoulder}
		}
		if btn_pressed(ext->rightShoulder()) {
			snap.buttons += {.Right_Shoulder}
		}
		if lt := ext->leftTrigger(); lt != nil {
			snap.left_trigger = f32(lt->value())
			if lt->isPressed() {
				snap.buttons += {.Left_Trigger}
			}
		}
		if rt := ext->rightTrigger(); rt != nil {
			snap.right_trigger = f32(rt->value())
			if rt->isPressed() {
				snap.buttons += {.Right_Trigger}
			}
		}
		if btn_pressed(ext->leftThumbstickButton()) {
			snap.buttons += {.Left_Thumb}
		}
		if btn_pressed(ext->rightThumbstickButton()) {
			snap.buttons += {.Right_Thumb}
		}
		if btn_pressed(ext->buttonMenu()) {
			snap.buttons += {.Menu}
		}
		if btn_pressed(ext->buttonOptions()) {
			snap.buttons += {.Options}
		}
		if btn_pressed(ext->buttonHome()) {
			snap.buttons += {.Home}
		}
		if dpad := ext->dpad(); dpad != nil {
			if btn_pressed(dpad->up()) {
				snap.buttons += {.DPad_Up}
			}
			if btn_pressed(dpad->down()) {
				snap.buttons += {.DPad_Down}
			}
			if btn_pressed(dpad->left()) {
				snap.buttons += {.DPad_Left}
			}
			if btn_pressed(dpad->right()) {
				snap.buttons += {.DPad_Right}
			}
		}
		if ls := ext->leftThumbstick(); ls != nil {
			if x := ls->xAxis(); x != nil {
				snap.left_stick.x = f32(x->value())
			}
			if y := ls->yAxis(); y != nil {
				snap.left_stick.y = f32(y->value())
			}
		}
		if rs := ext->rightThumbstick(); rs != nil {
			if x := rs->xAxis(); x != nil {
				snap.right_stick.x = f32(x->value())
			}
			if y := rs->yAxis(); y != nil {
				snap.right_stick.y = f32(y->value())
			}
		}
		return snap
	}

	if micro := ctrl->microGamepad(); micro != nil {
		if btn_pressed(micro->buttonA()) {
			snap.buttons += {.South}
		}
		if btn_pressed(micro->buttonX()) {
			snap.buttons += {.West}
		}
		if btn_pressed(micro->buttonMenu()) {
			snap.buttons += {.Menu}
		}
		if dpad := micro->dpad(); dpad != nil {
			if btn_pressed(dpad->up()) {
				snap.buttons += {.DPad_Up}
			}
			if btn_pressed(dpad->down()) {
				snap.buttons += {.DPad_Down}
			}
			if btn_pressed(dpad->left()) {
				snap.buttons += {.DPad_Left}
			}
			if btn_pressed(dpad->right()) {
				snap.buttons += {.DPad_Right}
			}
			if x := dpad->xAxis(); x != nil {
				snap.left_stick.x = f32(x->value())
			}
			if y := dpad->yAxis(); y != nil {
				snap.left_stick.y = f32(y->value())
			}
		}
	}
	return snap
}

@(private = "file")
Gamepad_Connect_Dispatch :: struct {
	cb:    proc(slot: int, glyph: Gamepad_Glyph_Family, name: string, user_data: rawptr),
	user:  rawptr,
	slot:  int,
	glyph: Gamepad_Glyph_Family,
	name:  string,
}

@(private = "file")
Gamepad_Disconnect_Dispatch :: struct {
	cb:   proc(slot: int, user_data: rawptr),
	user: rawptr,
	slot: int,
}

@(private = "file")
gamepad_manager_attach_state :: proc(
	mgr: ^Gamepad_Manager,
	ctrl: ^GC.Controller,
) -> (
	slot_idx: int,
	attached: bool,
	dispatch: Gamepad_Connect_Dispatch,
) {
	if mgr == nil || ctrl == nil {
		return -1, false, {}
	}
	scoped_autoreleasepool()

	glyph := detect_controller_glyph_family(ctrl)
	raw_name := odin_string_from_ns(ctrl->vendorName(), context.temp_allocator)
	if len(raw_name) == 0 {
		raw_name = odin_string_from_ns(ctrl->productCategory(), context.temp_allocator)
	}
	if len(raw_name) == 0 {
		raw_name = "Controller"
	}

	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)

	for &s in mgr.slots {
		if s.connected && s.raw == ctrl {
			return -1, false, {}
		}
	}

	slot_idx = -1
	for i in 0 ..< MAX_GAMEPADS {
		if !mgr.slots[i].connected {
			slot_idx = i
			break
		}
	}
	if slot_idx < 0 {
		return -1, false, {}
	}

	ctrl->retain()
	if !ctrl->isSnapshot() {
		ctrl->setPlayerIndex(GC.ControllerPlayerIndex(slot_idx))
	}

	s := &mgr.slots[slot_idx]
	gamepad_slot_clear(s, mgr.allocator)
	s.raw = ctrl
	s.connected = true
	s.pending_connected = true
	s.glyph_family = glyph
	s.name = strings.clone(raw_name, mgr.allocator)
	if !mgr.any_input_seen {
		mgr.last_input_source = .Gamepad
	}
	dispatch = Gamepad_Connect_Dispatch {
		cb    = mgr.callbacks.on_connected,
		user  = mgr.callbacks.user_data,
		slot  = slot_idx,
		glyph = glyph,
		name  = raw_name,
	}
	return slot_idx, true, dispatch
}

@(private)
gamepad_manager_attach :: proc(
	mgr: ^Gamepad_Manager,
	ctrl: ^GC.Controller,
) -> (
	slot_idx: int,
	attached: bool,
) {
	dispatch: Gamepad_Connect_Dispatch
	slot_idx, attached, dispatch = gamepad_manager_attach_state(mgr, ctrl)
	if attached && dispatch.cb != nil {
		dispatch.cb(dispatch.slot, dispatch.glyph, dispatch.name, dispatch.user)
	}
	return slot_idx, attached
}

@(private = "file")
gamepad_manager_detach_state :: proc(
	mgr: ^Gamepad_Manager,
	ctrl: ^GC.Controller,
) -> (
	slot_idx: int,
	detached: bool,
	dispatch: Gamepad_Disconnect_Dispatch,
) {
	if mgr == nil || ctrl == nil {
		return -1, false, {}
	}
	scoped_autoreleasepool()

	sync.mutex_lock(&mgr.lock)
	defer sync.mutex_unlock(&mgr.lock)

	slot_idx = -1
	for i in 0 ..< MAX_GAMEPADS {
		if mgr.slots[i].connected && mgr.slots[i].raw == ctrl {
			slot_idx = i
			break
		}
	}
	if slot_idx < 0 {
		return -1, false, {}
	}

	s := &mgr.slots[slot_idx]
	gamepad_slot_clear(s, mgr.allocator)
	s.pending_disconnected = true

	// If no controllers remain and no input has been recorded yet, revert default to Keyboard_Mouse.
	if !mgr.any_input_seen {
		any_left := false
		for &other in mgr.slots {
			if other.connected {
				any_left = true
				break
			}
		}
		if !any_left {
			mgr.last_input_source = .Keyboard_Mouse
		}
	}
	dispatch = Gamepad_Disconnect_Dispatch {
		cb   = mgr.callbacks.on_disconnected,
		user = mgr.callbacks.user_data,
		slot = slot_idx,
	}
	return slot_idx, true, dispatch
}

@(private)
gamepad_manager_detach :: proc(
	mgr: ^Gamepad_Manager,
	ctrl: ^GC.Controller,
) -> (
	slot_idx: int,
	detached: bool,
) {
	dispatch: Gamepad_Disconnect_Dispatch
	slot_idx, detached, dispatch = gamepad_manager_detach_state(mgr, ctrl)
	if detached && dispatch.cb != nil {
		dispatch.cb(dispatch.slot, dispatch.user)
	}
	return slot_idx, detached
}

@(private = "file")
Gamepad_Observer_Ivars :: struct {
	lock:      sync.Mutex,
	cond:      sync.Cond,
	mgr:       ^Gamepad_Manager,
	in_flight: int,
}

@(private = "file")
Gamepad_Dispatch_Frame :: struct {
	observer: ObjC.id,
	prev:     ^Gamepad_Dispatch_Frame,
}

@(private = "file", thread_local)
gamepad_active_dispatch: ^Gamepad_Dispatch_Frame

@(private = "file")
gamepad_observer_reentrant_depth :: proc(observer: ObjC.id) -> int {
	depth := 0
	for frame := gamepad_active_dispatch; frame != nil; frame = frame.prev {
		if frame.observer == observer {
			depth += 1
		}
	}
	return depth
}

@(private)
gamepad_observer_is_invalidated :: proc(observer: ^NS.Object) -> bool {
	if observer == nil {
		return true
	}
	ivars := (^Gamepad_Observer_Ivars)(ObjC.object_getIndexedIvars(observer))
	sync.mutex_lock(&ivars.lock)
	defer sync.mutex_unlock(&ivars.lock)
	return ivars.mgr == nil
}

@(private = "file")
gamepad_observer_mutex: sync.Mutex

@(private = "file")
gamepad_observer_class :: proc "c" () -> ObjC.Class {
	on_connect :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, notification: ^NS.Notification) {
		if self == nil {
			return
		}
		obs := (^NS.Object)(self)
		obs->retain()
		defer obs->release()

		ivars := (^Gamepad_Observer_Ivars)(ObjC.object_getIndexedIvars(self))
		cb_ctx: Callback_Context
		dispatch: Gamepad_Connect_Dispatch
		attached := false
		{
			sync.mutex_lock(&ivars.lock)
			defer sync.mutex_unlock(&ivars.lock)
			if ivars.mgr == nil || notification == nil {
				return
			}
			cb_ctx = ivars.mgr.cb_ctx
			context = callback_context_resolve(cb_ctx)
			if ctrl := (^GC.Controller)(notification->object()); ctrl != nil {
				_, attached, dispatch = gamepad_manager_attach_state(ivars.mgr, ctrl)
			}
			if attached && dispatch.cb != nil {
				ivars.in_flight += 1
			}
		}
		// Invoke user callback after releasing ivars.lock so it can query or destroy the manager,
		// while keeping in_flight > 0 so cross-thread destruction waits for completion.
		if attached && dispatch.cb != nil {
			defer {
				sync.mutex_lock(&ivars.lock)
				ivars.in_flight -= 1
				sync.cond_broadcast(&ivars.cond)
				sync.mutex_unlock(&ivars.lock)
			}
			frame := Gamepad_Dispatch_Frame {
				observer = self,
				prev     = gamepad_active_dispatch,
			}
			gamepad_active_dispatch = &frame
			defer gamepad_active_dispatch = frame.prev

			context = callback_context_resolve(cb_ctx)
			dispatch.cb(dispatch.slot, dispatch.glyph, dispatch.name, dispatch.user)
		}
	}
	on_disconnect :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, notification: ^NS.Notification) {
		if self == nil {
			return
		}
		obs := (^NS.Object)(self)
		obs->retain()
		defer obs->release()

		ivars := (^Gamepad_Observer_Ivars)(ObjC.object_getIndexedIvars(self))
		cb_ctx: Callback_Context
		dispatch: Gamepad_Disconnect_Dispatch
		detached := false
		{
			sync.mutex_lock(&ivars.lock)
			defer sync.mutex_unlock(&ivars.lock)
			if ivars.mgr == nil || notification == nil {
				return
			}
			cb_ctx = ivars.mgr.cb_ctx
			context = callback_context_resolve(cb_ctx)
			if ctrl := (^GC.Controller)(notification->object()); ctrl != nil {
				_, detached, dispatch = gamepad_manager_detach_state(ivars.mgr, ctrl)
			}
			if detached && dispatch.cb != nil {
				ivars.in_flight += 1
			}
		}
		if detached && dispatch.cb != nil {
			defer {
				sync.mutex_lock(&ivars.lock)
				ivars.in_flight -= 1
				sync.cond_broadcast(&ivars.cond)
				sync.mutex_unlock(&ivars.lock)
			}
			frame := Gamepad_Dispatch_Frame {
				observer = self,
				prev     = gamepad_active_dispatch,
			}
			gamepad_active_dispatch = &frame
			defer gamepad_active_dispatch = frame.prev

			context = callback_context_resolve(cb_ctx)
			dispatch.cb(dispatch.slot, dispatch.user)
		}
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&gamepad_observer_mutex)
	defer sync.mutex_unlock(&gamepad_observer_mutex)

	cls := ObjC.objc_lookUpClass("SkadiGamepadNotificationObserver")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiGamepadNotificationObserver",
			0,
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("controllerDidConnect:"),
			auto_cast on_connect,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("controllerDidDisconnect:"),
			auto_cast on_disconnect,
			"v@:@",
		)
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}
