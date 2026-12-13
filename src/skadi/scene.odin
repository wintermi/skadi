#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import "core:sync"
import ObjC "core:sys/darwin/ObjectiveC"
import AV "vendor:darwin/AVFoundation"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Scene :: struct {
	using node: Node,
}

Scene_Callbacks :: struct {
	on_update:            proc(scene: Scene, current_time: f64, user_data: rawptr),
	on_evaluate_actions:  proc(scene: Scene, user_data: rawptr),
	on_simulate_physics:  proc(scene: Scene, user_data: rawptr),
	on_apply_constraints: proc(scene: Scene, user_data: rawptr),
	on_finish_update:     proc(scene: Scene, user_data: rawptr),
	user_data:            rawptr,
}

scene_raw :: proc(s: Scene) -> ^SK.Scene {
	return (^SK.Scene)(s.raw)
}

scene_create :: proc(size: Size) -> Scene {
	raw := SK.Scene_allocInputScene(size_to_cg(size))
	return Scene{node = Node{raw = raw}}
}

// Releases an owned scene handle. Associated callbacks stay attached until the underlying
// SKScene is deallocated (or cleared explicitly with scene_clear_callbacks).
scene_destroy :: proc(s: ^Scene) {
	node_destroy(s)
}

scene_size :: proc(s: Scene) -> Size {
	if s.raw == nil {
		return {}
	}
	return cg_to_size(scene_raw(s)->size())
}

scene_set_size :: proc(s: Scene, size: Size) {
	if s.raw == nil {
		return
	}
	scene_raw(s)->setSize(size_to_cg(size))
}

scene_scale_mode :: proc(s: Scene) -> Scale_Mode {
	if s.raw == nil {
		return .Fill
	}
	return scene_raw(s)->scaleMode()
}

scene_set_scale_mode :: proc(s: Scene, mode: Scale_Mode) {
	if s.raw == nil {
		return
	}
	scene_raw(s)->setScaleMode(mode)
}

scene_anchor_point :: proc(s: Scene) -> Vec2 {
	if s.raw == nil {
		return {}
	}
	return cg_point_to_vec2(scene_raw(s)->anchorPoint())
}

scene_set_anchor_point :: proc(s: Scene, anchor: Vec2) {
	if s.raw == nil {
		return
	}
	scene_raw(s)->setAnchorPoint(vec2_to_cg_point(anchor))
}

scene_background_color :: proc(s: Scene) -> Color {
	if s.raw == nil {
		return COLOR_CLEAR
	}
	scoped_autoreleasepool()
	return color_from_ns(scene_raw(s)->backgroundColor())
}

scene_set_background_color :: proc(s: Scene, color: Color) {
	if s.raw == nil {
		return
	}
	scoped_autoreleasepool()
	scene_raw(s)->setBackgroundColor(color_to_ns(color))
}

scene_camera :: proc(s: Scene) -> (cam: Camera, ok: bool) {
	if s.raw == nil {
		return {}, false
	}
	raw := scene_raw(s)->camera()
	if raw == nil {
		return {}, false
	}
	return Camera{node = Node{raw = raw}}, true
}

scene_set_camera :: proc(s: Scene, cam: Camera) {
	if s.raw == nil {
		return
	}
	scene_raw(s)->setCamera(camera_raw(cam))
}

scene_physics_world :: proc(s: Scene) -> Physics_World {
	if s.raw == nil {
		return {}
	}
	return Physics_World{raw = scene_raw(s)->physicsWorld()}
}

scene_listener :: proc(s: Scene) -> (listener: Node, ok: bool) {
	if s.raw == nil {
		return {}, false
	}
	raw := scene_raw(s)->listener()
	if raw == nil {
		return {}, false
	}
	return Node{raw = raw}, true
}

scene_set_listener :: proc(s: Scene, listener: Node) {
	if s.raw == nil {
		return
	}
	scene_raw(s)->setListener(listener.raw)
}

scene_audio_engine :: proc(s: Scene) -> ^AV.AudioEngine {
	if s.raw == nil {
		return nil
	}
	return scene_raw(s)->audioEngine()
}

scene_convert_from_view :: proc(s: Scene, point: Vec2) -> Vec2 {
	if s.raw == nil {
		return point
	}
	return cg_point_to_vec2(scene_raw(s)->convertPointFromView(vec2_to_cg_point(point)))
}

scene_convert_to_view :: proc(s: Scene, point: Vec2) -> Vec2 {
	if s.raw == nil {
		return point
	}
	return cg_point_to_vec2(scene_raw(s)->convertPointToView(vec2_to_cg_point(point)))
}

// Attaches Odin lifecycle callbacks to the scene. The callbacks struct is copied into the
// associated Objective-C delegate object, so passing a stack literal is safe.
scene_set_callbacks :: proc(s: Scene, callbacks: Scene_Callbacks, cb_context := context) {
	if s.raw == nil {
		return
	}
	raw_scene := scene_raw(s)
	obj := (^SK.SceneDelegate)(
		ObjC.class_createInstance(scene_callback_delegate_class(), size_of(Scene_Delegate_Ivars)),
	)
	ivars := (^Scene_Delegate_Ivars)(ObjC.object_getIndexedIvars(obj))
	ivars.callbacks = callbacks
	ivars.ctx = callback_context_capture(cb_context)

	ObjC.objc_setAssociatedObject(raw_scene, &scene_callback_key, obj, .Retain)
	obj->release()
	raw_scene->setDelegate(obj)
}

scene_clear_callbacks :: proc(s: Scene) {
	if s.raw == nil {
		return
	}
	raw_scene := scene_raw(s)
	raw_scene->setDelegate(nil)
	ObjC.objc_setAssociatedObject(raw_scene, &scene_callback_key, nil, .Assign)
}

@(private = "file")
Scene_Delegate_Ivars :: struct {
	callbacks: Scene_Callbacks,
	ctx:       Callback_Context,
}

@(private = "file")
scene_callback_key: u8

@(private = "file")
scene_class_mutex: sync.Mutex

@(private = "file")
scene_callback_delegate_class :: proc "c" () -> ObjC.Class {
	update :: proc "c" (
		self: ObjC.id,
		cmd: ObjC.SEL,
		current_time: NS.TimeInterval,
		raw_scene: ^SK.Scene,
	) {
		ivars := (^Scene_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_update != nil {
			context = callback_context_resolve(ivars.ctx)
			ivars.callbacks.on_update(
				Scene{node = Node{raw = raw_scene}},
				f64(current_time),
				ivars.callbacks.user_data,
			)
		}
	}
	did_evaluate :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, raw_scene: ^SK.Scene) {
		ivars := (^Scene_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_evaluate_actions != nil {
			context = callback_context_resolve(ivars.ctx)
			ivars.callbacks.on_evaluate_actions(
				Scene{node = Node{raw = raw_scene}},
				ivars.callbacks.user_data,
			)
		}
	}
	did_simulate :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, raw_scene: ^SK.Scene) {
		ivars := (^Scene_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_simulate_physics != nil {
			context = callback_context_resolve(ivars.ctx)
			ivars.callbacks.on_simulate_physics(
				Scene{node = Node{raw = raw_scene}},
				ivars.callbacks.user_data,
			)
		}
	}
	did_constraints :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, raw_scene: ^SK.Scene) {
		ivars := (^Scene_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_apply_constraints != nil {
			context = callback_context_resolve(ivars.ctx)
			ivars.callbacks.on_apply_constraints(
				Scene{node = Node{raw = raw_scene}},
				ivars.callbacks.user_data,
			)
		}
	}
	did_finish :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, raw_scene: ^SK.Scene) {
		ivars := (^Scene_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_finish_update != nil {
			context = callback_context_resolve(ivars.ctx)
			ivars.callbacks.on_finish_update(
				Scene{node = Node{raw = raw_scene}},
				ivars.callbacks.user_data,
			)
		}
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&scene_class_mutex)
	defer sync.mutex_unlock(&scene_class_mutex)

	cls := ObjC.objc_lookUpClass("SkadiSceneCallbackDelegate")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiSceneCallbackDelegate",
			0,
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("update:forScene:"),
			auto_cast update,
			"v@:d@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("didEvaluateActionsForScene:"),
			auto_cast did_evaluate,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("didSimulatePhysicsForScene:"),
			auto_cast did_simulate,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("didApplyConstraintsForScene:"),
			auto_cast did_constraints,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("didFinishUpdateForScene:"),
			auto_cast did_finish,
			"v@:@",
		)
		if protocol := ObjC.objc_getProtocol("SKSceneDelegate"); protocol != nil {
			ObjC.class_addProtocol(cls, protocol)
		}
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}
