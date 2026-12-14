#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import "base:runtime"
import "core:math"
import "core:sync"
import darwin "core:sys/darwin"
import CG "core:sys/darwin/CoreGraphics"
import ObjC "core:sys/darwin/ObjectiveC"
import NS "vendor:darwin/AppKit"

// ===================================================================
// Window & Display
// ===================================================================

Fullscreen_Behavior :: enum {
	Primary,
	Auxiliary,
	None,
}

Window_Callbacks :: struct {
	on_focus_changed:      proc(window: ^NS.Window, focused: bool, user_data: rawptr),
	on_resize:             proc(
		window: ^NS.Window,
		logical_size: Size,
		drawable_size: Size,
		user_data: rawptr,
	),
	on_fullscreen_changed: proc(window: ^NS.Window, fullscreen: bool, user_data: rawptr),
	on_should_close:       proc(window: ^NS.Window, user_data: rawptr) -> bool,
	user_data:             rawptr,
}

window_title :: proc(w: ^NS.Window, allocator := context.temp_allocator) -> string {
	if w == nil {
		return ""
	}
	return odin_string_from_ns(w->title(), allocator)
}

window_set_title :: proc(w: ^NS.Window, title: string) {
	if w == nil {
		return
	}
	ns := ns_string_from_odin(title)
	defer ns->release()
	w->setTitle(ns)
}

window_logical_size :: proc(w: ^NS.Window) -> Size {
	if w == nil {
		return {}
	}
	if cv := w->contentView(); cv != nil {
		return cg_to_size(cv->bounds().size)
	}
	return cg_to_size(w->contentRectForFrameRect(w->frame()).size)
}

window_set_content_size :: proc(w: ^NS.Window, size: Size) {
	if w == nil || !is_positive_finite(size.width) || !is_positive_finite(size.height) {
		return
	}
	w->setContentSize(size_to_cg(size))
}

window_content_min_size :: proc(w: ^NS.Window) -> Size {
	if w == nil {
		return {}
	}
	return cg_to_size(w->contentMinSize())
}

window_set_content_min_size :: proc(w: ^NS.Window, size: Size) {
	if w == nil ||
	   !is_finite(size.width) ||
	   !is_finite(size.height) ||
	   size.width < 0 ||
	   size.height < 0 {
		return
	}
	w->setContentMinSize(size_to_cg(size))
}

window_content_max_size :: proc(w: ^NS.Window) -> Size {
	if w == nil {
		return {}
	}
	return cg_to_size(w->contentMaxSize())
}

window_set_content_max_size :: proc(w: ^NS.Window, size: Size) {
	if w == nil || !is_positive_finite(size.width) || !is_positive_finite(size.height) {
		return
	}
	w->setContentMaxSize(size_to_cg(size))
}

window_backing_scale :: proc(w: ^NS.Window) -> f64 {
	if w == nil {
		return 1.0
	}
	scale := f64(w->backingScaleFactor())
	if !is_positive_finite(scale) {
		return 1.0
	}
	return scale
}

// Returns the content area's backing pixel size (logical size multiplied by Retina backing scale).
window_drawable_size :: proc(w: ^NS.Window) -> Size {
	if w == nil {
		return {}
	}
	logical := window_logical_size(w)
	backing := w->convertRectToBacking(NS.Rect{{0, 0}, size_to_cg(logical)})
	return cg_to_size(backing.size)
}

// Returns the maximum refresh rate (Hz) of the display hosting the window, falling back to the
// main screen and finally 60 Hz if unavailable.
window_refresh_rate :: proc(w: ^NS.Window) -> int {
	if w != nil {
		if screen := w->screen(); screen != nil {
			if fps := int(screen->maximumFramesPerSecond()); fps > 0 {
				return fps
			}
		}
	}
	if screen := NS.Screen.mainScreen(); screen != nil {
		if fps := int(screen->maximumFramesPerSecond()); fps > 0 {
			return fps
		}
	}
	return 60
}

window_is_focused :: proc(w: ^NS.Window) -> bool {
	if w == nil {
		return false
	}
	return w->isKeyWindow()
}

window_is_fullscreen :: proc(w: ^NS.Window) -> bool {
	if w == nil {
		return false
	}
	return .FullScreen in w->styleMask()
}

window_fullscreen_behavior :: proc(w: ^NS.Window) -> Fullscreen_Behavior {
	if w == nil {
		return .None
	}
	return window_collection_behavior_kind(w->collectionBehavior())
}

window_set_fullscreen_behavior :: proc(w: ^NS.Window, behavior: Fullscreen_Behavior) {
	if w == nil {
		return
	}
	w->setCollectionBehavior(window_collection_behavior_apply(w->collectionBehavior(), behavior))
}

@(private)
window_collection_behavior_kind :: proc(
	behavior: NS.WindowCollectionBehavior,
) -> Fullscreen_Behavior {
	if .FullScreenPrimary in behavior {
		return .Primary
	}
	if .FullScreenAuxiliary in behavior {
		return .Auxiliary
	}
	return .None
}

@(private)
window_collection_behavior_apply :: proc(
	current: NS.WindowCollectionBehavior,
	behavior: Fullscreen_Behavior,
) -> NS.WindowCollectionBehavior {
	flags := current - {.FullScreenPrimary, .FullScreenAuxiliary, .FullScreenNone}
	switch behavior {
	case .Primary:
		flags += {.FullScreenPrimary}
	case .Auxiliary:
		flags += {.FullScreenAuxiliary}
	case .None:
		flags += {.FullScreenNone}
	}
	return flags
}

window_toggle_fullscreen :: proc(w: ^NS.Window) {
	if w == nil {
		return
	}
	// macOS requires FullScreenPrimary or FullScreenAuxiliary to enter a native Space.
	behavior := w->collectionBehavior()
	if !(.FullScreenPrimary in behavior || .FullScreenAuxiliary in behavior) {
		window_set_fullscreen_behavior(w, .Primary)
	}
	w->toggleFullScreen(nil)
}

window_set_fullscreen :: proc(w: ^NS.Window, fullscreen: bool) {
	if w == nil || window_is_fullscreen(w) == fullscreen {
		return
	}
	window_toggle_fullscreen(w)
}

window_is_borderless :: proc(w: ^NS.Window) -> bool {
	if w == nil {
		return false
	}
	return !(.Titled in w->styleMask())
}

// Switches between titled chrome and a borderless window while preserving resize capability.
// Ignored while the window is in a native full-screen Space.
window_set_borderless :: proc(w: ^NS.Window, borderless: bool) {
	if w == nil {
		return
	}
	mask := w->styleMask()
	updated := window_style_mask_apply_borderless(mask, borderless)
	if updated != mask {
		// Mutating NSWindow.styleMask resets firstResponder back to the window; preserve it so
		// keyboard events continue flowing to the scene view without requiring a mouse click.
		prev := w->firstResponder()
		w->setStyleMask(updated)
		target := prev
		if target == nil || target == (^NS.Responder)(w) {
			target = (^NS.Responder)(w->contentView())
		}
		if target != nil {
			w->makeFirstResponder(target)
		}
	}
}

@(private)
window_style_mask_apply_borderless :: proc(
	current: NS.WindowStyleMask,
	borderless: bool,
) -> NS.WindowStyleMask {
	if .FullScreen in current {
		return current
	}
	if borderless {
		return current - {.Titled, .Closable, .Miniaturizable}
	}
	return current + {.Titled, .Closable, .Miniaturizable}
}

@(private)
window_style_mask_for_config :: proc(
	resizable, borderless, fullscreen: bool,
) -> NS.WindowStyleMask {
	style: NS.WindowStyleMask
	if !borderless || fullscreen {
		style = {.Titled, .Closable, .Miniaturizable}
	}
	// macOS native Space full screen requires the Resizable style flag.
	if resizable || fullscreen {
		style += {.Resizable}
	}
	return style
}

// Attaches Odin lifecycle callbacks to an NSWindow via an associated NSWindowDelegate.
// The callbacks struct is copied, so stack literals are safe.
window_set_callbacks :: proc(w: ^NS.Window, callbacks: Window_Callbacks, cb_context := context) {
	if w == nil {
		return
	}
	obj := window_delegate_create(w, callbacks, cb_context)
	ObjC.objc_setAssociatedObject(w, &window_callback_key, obj, .Retain)
	obj->release()
	w->setDelegate(obj)
}

@(private)
window_delegate_create :: proc(
	w: ^NS.Window,
	callbacks: Window_Callbacks,
	cb_context: runtime.Context,
) -> ^NS.WindowDelegate {
	obj := (^NS.WindowDelegate)(
		ObjC.class_createInstance(
			window_callback_delegate_class(),
			size_of(Window_Delegate_Ivars),
		),
	)
	ivars := (^Window_Delegate_Ivars)(ObjC.object_getIndexedIvars(obj))
	ivars.window = w
	ivars.callbacks = callbacks
	ivars.ctx = callback_context_capture(cb_context)
	return obj
}

window_clear_callbacks :: proc(w: ^NS.Window) {
	if w == nil {
		return
	}
	w->setDelegate(nil)
	ObjC.objc_setAssociatedObject(w, &window_callback_key, nil, .Assign)
}

// ===================================================================
// Focus-Safe Cursor Policy
// ===================================================================

// Tracks desired vs. OS-applied cursor visibility and confinement so NSCursor.hide/unhide
// calls stay strictly balanced and automatically release on focus loss or shutdown.
Cursor_Hooks :: struct {
	set_hidden:   proc(hidden: bool, user_data: rawptr),
	set_confined: proc(confined: bool, user_data: rawptr),
	user_data:    rawptr,
}

Cursor_State :: struct {
	hidden_wanted:    bool,
	hidden_applied:   bool,
	confined_wanted:  bool,
	confined_applied: bool,
	focused:          bool,
	hooks:            Cursor_Hooks,
}

cursor_state_set_hidden :: proc(st: ^Cursor_State, hidden: bool) {
	if st == nil {
		return
	}
	st.hidden_wanted = hidden
	cursor_state_sync(st)
}

cursor_state_set_confined :: proc(st: ^Cursor_State, confined: bool) {
	if st == nil {
		return
	}
	st.confined_wanted = confined
	cursor_state_sync(st)
}

cursor_state_set_focused :: proc(st: ^Cursor_State, focused: bool) {
	if st == nil {
		return
	}
	st.focused = focused
	cursor_state_sync(st)
}

// Releases any active cursor hide/confinement unconditionally (call before termination).
cursor_state_restore :: proc(st: ^Cursor_State) {
	if st == nil {
		return
	}
	st.focused = false
	cursor_state_sync(st)
}

cursor_state_sync :: proc(st: ^Cursor_State) {
	if st == nil {
		return
	}
	want_hidden := st.focused && st.hidden_wanted
	if want_hidden != st.hidden_applied {
		if st.hooks.set_hidden != nil {
			st.hooks.set_hidden(want_hidden, st.hooks.user_data)
		} else if want_hidden {
			NS.Cursor.hide()
		} else {
			NS.Cursor.unhide()
		}
		st.hidden_applied = want_hidden
	}

	want_confined := st.focused && st.confined_wanted
	if want_confined != st.confined_applied {
		if st.hooks.set_confined != nil {
			st.hooks.set_confined(want_confined, st.hooks.user_data)
		} else {
			// Disassociate cursor movement from the on-screen pointer while confined.
			CG.AssociateMouseAndMouseCursorPosition(darwin.boolean_t(!want_confined))
		}
		st.confined_applied = want_confined
	}
}

// ===================================================================
// Virtual Canvas Framing (Aspect-Fit + Full Bleed)
// ===================================================================

// Describes how a fixed logical canvas (e.g. 1920x1080) fits centered inside a viewport of
// any aspect ratio while exposing the full visible bleed region in canvas coordinates.
Canvas_Fit :: struct {
	canvas_size:   Size,
	viewport_size: Size,
	scale:         f64,
	offset:        Vec2,
	visible_rect:  Rect,
}

canvas_fit :: proc(canvas_size: Size, viewport_size: Size) -> (fit: Canvas_Fit, ok: bool) {
	if !is_positive_finite(canvas_size.width) ||
	   !is_positive_finite(canvas_size.height) ||
	   !is_positive_finite(viewport_size.width) ||
	   !is_positive_finite(viewport_size.height) {
		return {}, false
	}

	scale := min(
		viewport_size.width / canvas_size.width,
		viewport_size.height / canvas_size.height,
	)
	offset := Vec2 {
		math.round((viewport_size.width - canvas_size.width * scale) * 0.5),
		math.round((viewport_size.height - canvas_size.height * scale) * 0.5),
	}
	visible := Rect {
		x      = -offset.x / scale,
		y      = -offset.y / scale,
		width  = viewport_size.width / scale,
		height = viewport_size.height / scale,
	}

	return Canvas_Fit {
			canvas_size = canvas_size,
			viewport_size = viewport_size,
			scale = scale,
			offset = offset,
			visible_rect = visible,
		},
		true
}

canvas_to_viewport :: proc(fit: Canvas_Fit, point: Vec2) -> Vec2 {
	return Vec2{fit.offset.x + point.x * fit.scale, fit.offset.y + point.y * fit.scale}
}

viewport_to_canvas :: proc(fit: Canvas_Fit, point: Vec2) -> Vec2 {
	if !is_positive_finite(fit.scale) {
		return {}
	}
	return Vec2{(point.x - fit.offset.x) / fit.scale, (point.y - fit.offset.y) / fit.scale}
}

// Configures a scene and its camera so the logical canvas [0..canvas_size] fits centered inside
// viewport_size while content outside the canvas bleeds seamlessly to the window edges.
camera_fit_canvas :: proc(
	cam: Camera,
	scene: Scene,
	canvas_size: Size,
	viewport_size: Size,
) -> (
	fit: Canvas_Fit,
	ok: bool,
) {
	fit, ok = canvas_fit(canvas_size, viewport_size)
	if !ok {
		return {}, false
	}
	if scene.raw != nil {
		scene_set_size(scene, viewport_size)
	}
	if cam.raw != nil {
		node_set_position(cam, Vec2{canvas_size.width * 0.5, canvas_size.height * 0.5})
		node_set_scale(cam, 1.0 / fit.scale)
	}
	return fit, true
}

// ===================================================================
// Internal NSWindowDelegate Bridge
// ===================================================================

@(private = "file")
Window_Delegate_Ivars :: struct {
	window:    ^NS.Window,
	callbacks: Window_Callbacks,
	ctx:       Callback_Context,
}

@(private = "file")
window_callback_key: u8

@(private = "file")
window_class_mutex: sync.Mutex

@(private = "file")
host_window_class_mutex: sync.Mutex

// Allocates a SkadiWindow (NSWindow subclass that still accepts key/main focus when borderless).
@(private)
window_alloc_host :: proc(frame: NS.Rect, style: NS.WindowStyleMask) -> ^NS.Window {
	cls := host_window_class()
	raw := intrinsics.objc_send(^NS.Window, (^NS.Object)(cls), "alloc")
	return raw->initWithContentRect(frame, style, .Buffered, false)
}

@(private)
host_window_class :: proc "c" () -> ObjC.Class {
	always_yes :: proc "c" (self: ObjC.id, cmd: ObjC.SEL) -> bool {
		return true
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&host_window_class_mutex)
	defer sync.mutex_unlock(&host_window_class_mutex)

	cls := ObjC.objc_lookUpClass("SkadiWindow")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(intrinsics.objc_find_class("NSWindow"), "SkadiWindow", 0)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("canBecomeKeyWindow"),
			auto_cast always_yes,
			"B@:",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("canBecomeMainWindow"),
			auto_cast always_yes,
			"B@:",
		)
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}

@(private = "file")
window_from_notification :: proc "c" (
	ivars: ^Window_Delegate_Ivars,
	notification: ^NS.Notification,
) -> ^NS.Window {
	if notification != nil {
		if obj := notification->object(); obj != nil {
			return (^NS.Window)(obj)
		}
	}
	return ivars.window
}

@(private = "file")
window_callback_delegate_class :: proc "c" () -> ObjC.Class {
	did_become_key :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, notification: ^NS.Notification) {
		ivars := (^Window_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_focus_changed != nil {
			context = callback_context_resolve(ivars.ctx)
			w := window_from_notification(ivars, notification)
			ivars.callbacks.on_focus_changed(w, true, ivars.callbacks.user_data)
		}
	}
	did_resign_key :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, notification: ^NS.Notification) {
		ivars := (^Window_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_focus_changed != nil {
			context = callback_context_resolve(ivars.ctx)
			w := window_from_notification(ivars, notification)
			ivars.callbacks.on_focus_changed(w, false, ivars.callbacks.user_data)
		}
	}
	did_resize :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, notification: ^NS.Notification) {
		ivars := (^Window_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_resize != nil {
			context = callback_context_resolve(ivars.ctx)
			w := window_from_notification(ivars, notification)
			ivars.callbacks.on_resize(
				w,
				window_logical_size(w),
				window_drawable_size(w),
				ivars.callbacks.user_data,
			)
		}
	}
	did_enter_fullscreen :: proc "c" (
		self: ObjC.id,
		cmd: ObjC.SEL,
		notification: ^NS.Notification,
	) {
		ivars := (^Window_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_fullscreen_changed != nil {
			context = callback_context_resolve(ivars.ctx)
			w := window_from_notification(ivars, notification)
			ivars.callbacks.on_fullscreen_changed(w, true, ivars.callbacks.user_data)
		}
	}
	did_exit_fullscreen :: proc "c" (
		self: ObjC.id,
		cmd: ObjC.SEL,
		notification: ^NS.Notification,
	) {
		ivars := (^Window_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_fullscreen_changed != nil {
			context = callback_context_resolve(ivars.ctx)
			w := window_from_notification(ivars, notification)
			ivars.callbacks.on_fullscreen_changed(w, false, ivars.callbacks.user_data)
		}
	}
	should_close :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, sender: ^NS.Window) -> bool {
		ivars := (^Window_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_should_close != nil {
			context = callback_context_resolve(ivars.ctx)
			w := sender if sender != nil else ivars.window
			return ivars.callbacks.on_should_close(w, ivars.callbacks.user_data)
		}
		return true
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&window_class_mutex)
	defer sync.mutex_unlock(&window_class_mutex)

	cls := ObjC.objc_lookUpClass("SkadiWindowCallbackDelegate")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiWindowCallbackDelegate",
			0,
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("windowDidBecomeKey:"),
			auto_cast did_become_key,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("windowDidResignKey:"),
			auto_cast did_resign_key,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("windowDidResize:"),
			auto_cast did_resize,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("windowDidChangeBackingProperties:"),
			auto_cast did_resize,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("windowDidEnterFullScreen:"),
			auto_cast did_enter_fullscreen,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("windowDidExitFullScreen:"),
			auto_cast did_exit_fullscreen,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("windowShouldClose:"),
			auto_cast should_close,
			"B@:@",
		)
		if protocol := ObjC.objc_getProtocol("NSWindowDelegate"); protocol != nil {
			ObjC.class_addProtocol(cls, protocol)
		}
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}
