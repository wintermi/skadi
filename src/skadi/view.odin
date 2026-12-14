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

View :: struct {
	raw: ^SK.View,
}

View_Callbacks :: struct {
	should_render: proc(view: View, time: f64, user_data: rawptr) -> bool,
	user_data:     rawptr,
}

view_create :: proc(frame: Rect) -> View {
	raw := SK.View.alloc()->initWithFrame(rect_to_cg(frame))
	return View{raw = raw}
}

// Releases an owned view handle. Associated callbacks stay attached until the underlying
// SKView is deallocated (or cleared explicitly with view_clear_callbacks).
view_destroy :: proc(v: ^View) {
	if v == nil || v.raw == nil {
		return
	}
	v.raw->release()
	v.raw = nil
}

view_present_scene :: proc(v: View, s: Scene) {
	if v.raw == nil {
		return
	}
	v.raw->presentScene(scene_raw(s))
}

view_present_scene_transition :: proc(v: View, s: Scene, t: Transition) {
	if v.raw == nil {
		return
	}
	if t.raw == nil {
		v.raw->presentScene(scene_raw(s))
		return
	}
	v.raw->presentScene(scene_raw(s), t.raw)
}

view_scene :: proc(v: View) -> (s: Scene, ok: bool) {
	if v.raw == nil {
		return {}, false
	}
	raw := v.raw->scene()
	if raw == nil {
		return {}, false
	}
	return Scene{node = Node{raw = raw}}, true
}

view_set_paused :: proc(v: View, paused: bool) {
	if v.raw == nil {
		return
	}
	v.raw->setPaused(paused)
}

view_paused :: proc(v: View) -> bool {
	if v.raw == nil {
		return false
	}
	return v.raw->isPaused()
}

view_set_shows_fps :: proc(v: View, show: bool) {
	if v.raw == nil {
		return
	}
	v.raw->setShowsFPS(show)
}

view_set_shows_node_count :: proc(v: View, show: bool) {
	if v.raw == nil {
		return
	}
	v.raw->setShowsNodeCount(show)
}

view_set_shows_draw_count :: proc(v: View, show: bool) {
	if v.raw == nil {
		return
	}
	v.raw->setShowsDrawCount(show)
}

view_set_shows_physics :: proc(v: View, show: bool) {
	if v.raw == nil {
		return
	}
	v.raw->setShowsPhysics(show)
}

view_set_shows_fields :: proc(v: View, show: bool) {
	if v.raw == nil {
		return
	}
	v.raw->setShowsFields(show)
}

view_set_ignores_sibling_order :: proc(v: View, ignore: bool) {
	if v.raw == nil {
		return
	}
	v.raw->setIgnoresSiblingOrder(ignore)
}

view_set_preferred_fps :: proc(v: View, fps: int) {
	if v.raw == nil {
		return
	}
	v.raw->setPreferredFramesPerSecond(NS.Integer(fps))
}

view_preferred_fps :: proc(v: View) -> int {
	if v.raw == nil {
		return 0
	}
	return int(v.raw->preferredFramesPerSecond())
}

view_set_allows_transparency :: proc(v: View, allow: bool) {
	if v.raw == nil {
		return
	}
	v.raw->setAllowsTransparency(allow)
}

view_convert_to_scene :: proc(v: View, point: Vec2, s: Scene) -> Vec2 {
	if v.raw == nil || s.raw == nil {
		return point
	}
	return cg_point_to_vec2(v.raw->convertPoint_toScene(vec2_to_cg_point(point), scene_raw(s)))
}

view_convert_from_scene :: proc(v: View, point: Vec2, s: Scene) -> Vec2 {
	if v.raw == nil || s.raw == nil {
		return point
	}
	return cg_point_to_vec2(v.raw->convertPoint_fromScene(vec2_to_cg_point(point), scene_raw(s)))
}

// Renders a node subtree into an owned SpriteKit texture. Release with texture_destroy.
view_render_to_texture :: proc(v: View, n: Node) -> (tex: Texture, ok: bool) {
	if v.raw == nil || n.raw == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := v.raw->textureFromNode(n.raw)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Texture{raw = raw}, true
}

// Renders a cropped region of a node subtree into an owned SpriteKit texture.
view_render_to_texture_crop :: proc(v: View, n: Node, crop: Rect) -> (tex: Texture, ok: bool) {
	if v.raw == nil ||
	   n.raw == nil ||
	   !is_finite(crop.x) ||
	   !is_finite(crop.y) ||
	   !is_positive_finite(crop.width) ||
	   !is_positive_finite(crop.height) {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := v.raw->textureFromNode(n.raw, rect_to_cg(crop))
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Texture{raw = raw}, true
}

view_set_callbacks :: proc(v: View, callbacks: View_Callbacks, cb_context := context) {
	if v.raw == nil {
		return
	}
	obj := (^SK.ViewDelegate)(
		ObjC.class_createInstance(view_callback_delegate_class(), size_of(View_Delegate_Ivars)),
	)
	ivars := (^View_Delegate_Ivars)(ObjC.object_getIndexedIvars(obj))
	ivars.callbacks = callbacks
	ivars.ctx = callback_context_capture(cb_context)

	ObjC.objc_setAssociatedObject(v.raw, &view_callback_key, obj, .Retain)
	obj->release()
	v.raw->setDelegate(obj)
}

view_clear_callbacks :: proc(v: View) {
	if v.raw == nil {
		return
	}
	v.raw->setDelegate(nil)
	ObjC.objc_setAssociatedObject(v.raw, &view_callback_key, nil, .Assign)
}

@(private = "file")
View_Delegate_Ivars :: struct {
	callbacks: View_Callbacks,
	ctx:       Callback_Context,
}

@(private = "file")
view_callback_key: u8

@(private = "file")
view_class_mutex: sync.Mutex

@(private = "file")
view_callback_delegate_class :: proc "c" () -> ObjC.Class {
	should_render :: proc "c" (
		self: ObjC.id,
		cmd: ObjC.SEL,
		raw_view: ^SK.View,
		time: NS.TimeInterval,
	) -> bool {
		ivars := (^View_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.should_render != nil {
			context = callback_context_resolve(ivars.ctx)
			return ivars.callbacks.should_render(
				View{raw = raw_view},
				f64(time),
				ivars.callbacks.user_data,
			)
		}
		return true
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&view_class_mutex)
	defer sync.mutex_unlock(&view_class_mutex)

	cls := ObjC.objc_lookUpClass("SkadiViewCallbackDelegate")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiViewCallbackDelegate",
			0,
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("view:shouldRenderAtTime:"),
			auto_cast should_render,
			"B@:@d",
		)
		if protocol := ObjC.objc_getProtocol("SKViewDelegate"); protocol != nil {
			ObjC.class_addProtocol(cls, protocol)
		}
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}
