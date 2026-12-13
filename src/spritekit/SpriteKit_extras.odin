#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import "base:intrinsics"
import "core:sync"
import CG "core:sys/darwin/CoreGraphics"
import ObjC "core:sys/darwin/ObjectiveC"
import NS "vendor:darwin/AppKit"

// Drives an SKScene via plain Odin callbacks without @(objc_implement).
// Kept alive by an associated object on the scene; the pointed-to struct must outlive the binding.
OdinSceneDelegate :: struct {
	update:              proc "c" (
		self: ^OdinSceneDelegate,
		current_time: NS.TimeInterval,
		scene: ^Scene,
	),
	didEvaluateActions:  proc "c" (self: ^OdinSceneDelegate, scene: ^Scene),
	didSimulatePhysics:  proc "c" (self: ^OdinSceneDelegate, scene: ^Scene),
	didApplyConstraints: proc "c" (self: ^OdinSceneDelegate, scene: ^Scene),
	didFinishUpdate:     proc "c" (self: ^OdinSceneDelegate, scene: ^Scene),
	user_data:           rawptr,
}

// Drives an SKView via plain Odin callbacks without @(objc_implement).
// Kept alive by an associated object on the view; the pointed-to struct must outlive the binding.
OdinViewDelegate :: struct {
	shouldRenderAtTime: proc "c" (
		self: ^OdinViewDelegate,
		view: ^View,
		time: NS.TimeInterval,
	) -> bool,
	user_data:          rawptr,
}

// Drives an SKPhysicsWorld's contactDelegate via plain Odin callbacks without @(objc_implement).
// Kept alive by an associated object on the physics world; the pointed-to struct must outlive the binding.
OdinPhysicsContactDelegate :: struct {
	didBeginContact: proc "c" (self: ^OdinPhysicsContactDelegate, contact: ^PhysicsContact),
	didEndContact:   proc "c" (self: ^OdinPhysicsContactDelegate, contact: ^PhysicsContact),
	user_data:       rawptr,
}

// Handles macOS NSResponder keyboard, mouse, and scroll events on an input-enabled SKScene
// created with Scene_allocInputScene. The pointed-to struct must outlive the binding.
OdinInputHandler :: struct {
	keyDown:           proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	keyUp:             proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	flagsChanged:      proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	mouseDown:         proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	mouseUp:           proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	mouseDragged:      proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	mouseMoved:        proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	rightMouseDown:    proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	rightMouseUp:      proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	rightMouseDragged: proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	otherMouseDown:    proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	otherMouseUp:      proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	otherMouseDragged: proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	scrollWheel:       proc "c" (self: ^OdinInputHandler, scene: ^Scene, event: ^NS.Event),
	user_data:         rawptr,
}

// Allocates and initializes an owned (+1) SKScene subclass that accepts first responder status
// and routes AppKit keyboard/mouse/scroll events to its attached OdinInputHandler.
Scene_allocInputScene :: proc "c" (size: CG.Size) -> ^Scene {
	cls := odin_input_scene_class()
	raw := intrinsics.objc_send(^Scene, (^NS.Object)(cls), "alloc")
	return raw->initWithSize(size)
}

@(objc_type = Scene, objc_name = "setOdinInputHandler")
Scene_setOdinInputHandler :: proc "c" (self: ^Scene, handler: ^OdinInputHandler) {
	box: ^NS.Object
	if handler != nil {
		box = (^NS.Object)(
			ObjC.class_createInstance(odin_input_box_class(), size_of(^OdinInputHandler)),
		)
		(^^OdinInputHandler)(ObjC.object_getIndexedIvars(box))^ = handler
	}
	ObjC.objc_setAssociatedObject(self, &odin_input_handler_key, box, .Retain)
	if box != nil {
		box->release()
	}
}

@(objc_type = Scene, objc_name = "odinInputHandler")
Scene_odinInputHandler :: proc "c" (self: ^Scene) -> ^OdinInputHandler {
	box := ObjC.objc_getAssociatedObject(self, &odin_input_handler_key)
	if box == nil || ObjC.object_getClass(box) != odin_input_box_class() {
		return nil
	}
	return (^^OdinInputHandler)(ObjC.object_getIndexedIvars(box))^
}

@(objc_type = Scene, objc_name = "setOdinDelegate")
Scene_setOdinDelegate :: proc "c" (self: ^Scene, delegate: ^OdinSceneDelegate) {
	obj: ^SceneDelegate
	if delegate != nil {
		obj = (^SceneDelegate)(
			ObjC.class_createInstance(odin_scene_delegate_class(), size_of(^OdinSceneDelegate)),
		)
		(^^OdinSceneDelegate)(ObjC.object_getIndexedIvars(obj))^ = delegate
	}
	// SKScene.delegate is weak; the association owns the Objective-C proxy object.
	ObjC.objc_setAssociatedObject(self, &odin_scene_delegate_key, obj, .Retain)
	if obj != nil {
		obj->release()
	}
	self->setDelegate(obj)
}

@(objc_type = Scene, objc_name = "odinDelegate")
Scene_odinDelegate :: proc "c" (self: ^Scene) -> ^OdinSceneDelegate {
	obj := (ObjC.id)(self->delegate())
	if obj == nil || ObjC.object_getClass(obj) != odin_scene_delegate_class() {
		return nil
	}
	return (^^OdinSceneDelegate)(ObjC.object_getIndexedIvars(obj))^
}

@(objc_type = View, objc_name = "setOdinDelegate")
View_setOdinDelegate :: proc "c" (self: ^View, delegate: ^OdinViewDelegate) {
	obj: ^ViewDelegate
	if delegate != nil {
		obj = (^ViewDelegate)(
			ObjC.class_createInstance(odin_view_delegate_class(), size_of(^OdinViewDelegate)),
		)
		(^^OdinViewDelegate)(ObjC.object_getIndexedIvars(obj))^ = delegate
	}
	// SKView.delegate is weak; the association owns the Objective-C proxy object.
	ObjC.objc_setAssociatedObject(self, &odin_view_delegate_key, obj, .Retain)
	if obj != nil {
		obj->release()
	}
	self->setDelegate(obj)
}

@(objc_type = View, objc_name = "odinDelegate")
View_odinDelegate :: proc "c" (self: ^View) -> ^OdinViewDelegate {
	obj := (ObjC.id)(self->delegate())
	if obj == nil || ObjC.object_getClass(obj) != odin_view_delegate_class() {
		return nil
	}
	return (^^OdinViewDelegate)(ObjC.object_getIndexedIvars(obj))^
}

@(objc_type = PhysicsWorld, objc_name = "setOdinContactDelegate")
PhysicsWorld_setOdinContactDelegate :: proc "c" (
	self: ^PhysicsWorld,
	delegate: ^OdinPhysicsContactDelegate,
) {
	obj: ^PhysicsContactDelegate
	if delegate != nil {
		obj = (^PhysicsContactDelegate)(
			ObjC.class_createInstance(
				odin_physics_contact_delegate_class(),
				size_of(^OdinPhysicsContactDelegate),
			),
		)
		(^^OdinPhysicsContactDelegate)(ObjC.object_getIndexedIvars(obj))^ = delegate
	}
	// SKPhysicsWorld.contactDelegate is non-retaining (assign); clear it before replacing the
	// associated object so contactDelegate never dangles.
	self->setContactDelegate(obj)
	ObjC.objc_setAssociatedObject(self, &odin_physics_contact_delegate_key, obj, .Retain)
	if obj != nil {
		obj->release()
	}
}

@(objc_type = PhysicsWorld, objc_name = "odinContactDelegate")
PhysicsWorld_odinContactDelegate :: proc "c" (self: ^PhysicsWorld) -> ^OdinPhysicsContactDelegate {
	obj := (ObjC.id)(self->contactDelegate())
	if obj == nil || ObjC.object_getClass(obj) != odin_physics_contact_delegate_class() {
		return nil
	}
	return (^^OdinPhysicsContactDelegate)(ObjC.object_getIndexedIvars(obj))^
}

@(private = "file")
odin_scene_delegate_key: u8

@(private = "file")
odin_view_delegate_key: u8

@(private = "file")
odin_physics_contact_delegate_key: u8

@(private = "file")
odin_input_handler_key: u8

@(private = "file")
class_reg_mutex: sync.Mutex

@(private = "file")
odin_scene_delegate_class :: proc "c" () -> ObjC.Class {
	update :: proc "c" (
		self: ObjC.id,
		cmd: ObjC.SEL,
		current_time: NS.TimeInterval,
		scene: ^Scene,
	) {
		del := (^^OdinSceneDelegate)(ObjC.object_getIndexedIvars(self))^
		if del != nil && del.update != nil {
			del->update(current_time, scene)
		}
	}
	did_evaluate :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, scene: ^Scene) {
		del := (^^OdinSceneDelegate)(ObjC.object_getIndexedIvars(self))^
		if del != nil && del.didEvaluateActions != nil {
			del->didEvaluateActions(scene)
		}
	}
	did_simulate :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, scene: ^Scene) {
		del := (^^OdinSceneDelegate)(ObjC.object_getIndexedIvars(self))^
		if del != nil && del.didSimulatePhysics != nil {
			del->didSimulatePhysics(scene)
		}
	}
	did_constraints :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, scene: ^Scene) {
		del := (^^OdinSceneDelegate)(ObjC.object_getIndexedIvars(self))^
		if del != nil && del.didApplyConstraints != nil {
			del->didApplyConstraints(scene)
		}
	}
	did_finish :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, scene: ^Scene) {
		del := (^^OdinSceneDelegate)(ObjC.object_getIndexedIvars(self))^
		if del != nil && del.didFinishUpdate != nil {
			del->didFinishUpdate(scene)
		}
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&class_reg_mutex)
	defer sync.mutex_unlock(&class_reg_mutex)

	cls := ObjC.objc_lookUpClass("SkadiSKSceneDelegate")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiSKSceneDelegate",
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

@(private = "file")
odin_view_delegate_class :: proc "c" () -> ObjC.Class {
	should_render :: proc "c" (
		self: ObjC.id,
		cmd: ObjC.SEL,
		view: ^View,
		time: NS.TimeInterval,
	) -> bool {
		del := (^^OdinViewDelegate)(ObjC.object_getIndexedIvars(self))^
		if del != nil && del.shouldRenderAtTime != nil {
			return del->shouldRenderAtTime(view, time)
		}
		return true
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&class_reg_mutex)
	defer sync.mutex_unlock(&class_reg_mutex)

	cls := ObjC.objc_lookUpClass("SkadiSKViewDelegate")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiSKViewDelegate",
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

@(private = "file")
odin_physics_contact_delegate_class :: proc "c" () -> ObjC.Class {
	did_begin :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, contact: ^PhysicsContact) {
		del := (^^OdinPhysicsContactDelegate)(ObjC.object_getIndexedIvars(self))^
		if del != nil && del.didBeginContact != nil {
			del->didBeginContact(contact)
		}
	}
	did_end :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, contact: ^PhysicsContact) {
		del := (^^OdinPhysicsContactDelegate)(ObjC.object_getIndexedIvars(self))^
		if del != nil && del.didEndContact != nil {
			del->didEndContact(contact)
		}
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&class_reg_mutex)
	defer sync.mutex_unlock(&class_reg_mutex)

	cls := ObjC.objc_lookUpClass("SkadiSKPhysicsContactDelegate")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiSKPhysicsContactDelegate",
			0,
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("didBeginContact:"),
			auto_cast did_begin,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("didEndContact:"),
			auto_cast did_end,
			"v@:@",
		)
		if protocol := ObjC.objc_getProtocol("SKPhysicsContactDelegate"); protocol != nil {
			ObjC.class_addProtocol(cls, protocol)
		}
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}

@(private = "file")
odin_input_box_class :: proc "c" () -> ObjC.Class {
	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&class_reg_mutex)
	defer sync.mutex_unlock(&class_reg_mutex)

	cls := ObjC.objc_lookUpClass("SkadiSKInputHandlerBox")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiSKInputHandlerBox",
			0,
		)
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}

@(private = "file")
odin_input_scene_class :: proc "c" () -> ObjC.Class {
	get_handler :: proc "c" (self: ObjC.id) -> ^OdinInputHandler {
		box := ObjC.objc_getAssociatedObject(self, &odin_input_handler_key)
		if box == nil {
			return nil
		}
		return (^^OdinInputHandler)(ObjC.object_getIndexedIvars(box))^
	}

	accepts_first_responder :: proc "c" (self: ObjC.id, cmd: ObjC.SEL) -> bool {
		return true
	}
	on_key_down :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.keyDown != nil {
			h->keyDown((^Scene)(self), event)
		}
	}
	on_key_up :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.keyUp != nil {
			h->keyUp((^Scene)(self), event)
		}
	}
	on_flags_changed :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.flagsChanged != nil {
			h->flagsChanged((^Scene)(self), event)
		}
	}
	on_mouse_down :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.mouseDown != nil {
			h->mouseDown((^Scene)(self), event)
		}
	}
	on_mouse_up :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.mouseUp != nil {
			h->mouseUp((^Scene)(self), event)
		}
	}
	on_mouse_dragged :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.mouseDragged != nil {
			h->mouseDragged((^Scene)(self), event)
		}
	}
	on_mouse_moved :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.mouseMoved != nil {
			h->mouseMoved((^Scene)(self), event)
		}
	}
	on_right_mouse_down :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.rightMouseDown != nil {
			h->rightMouseDown((^Scene)(self), event)
		}
	}
	on_right_mouse_up :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.rightMouseUp != nil {
			h->rightMouseUp((^Scene)(self), event)
		}
	}
	on_right_mouse_dragged :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.rightMouseDragged != nil {
			h->rightMouseDragged((^Scene)(self), event)
		}
	}
	on_other_mouse_down :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.otherMouseDown != nil {
			h->otherMouseDown((^Scene)(self), event)
		}
	}
	on_other_mouse_up :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.otherMouseUp != nil {
			h->otherMouseUp((^Scene)(self), event)
		}
	}
	on_other_mouse_dragged :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.otherMouseDragged != nil {
			h->otherMouseDragged((^Scene)(self), event)
		}
	}
	on_scroll_wheel :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if h := get_handler(self); h != nil && h.scrollWheel != nil {
			h->scrollWheel((^Scene)(self), event)
		}
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&class_reg_mutex)
	defer sync.mutex_unlock(&class_reg_mutex)

	cls := ObjC.objc_lookUpClass("SkadiSKInputScene")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("SKScene"),
			"SkadiSKInputScene",
			0,
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("acceptsFirstResponder"),
			auto_cast accepts_first_responder,
			"B@:",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("keyDown:"),
			auto_cast on_key_down,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("keyUp:"),
			auto_cast on_key_up,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("flagsChanged:"),
			auto_cast on_flags_changed,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("mouseDown:"),
			auto_cast on_mouse_down,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("mouseUp:"),
			auto_cast on_mouse_up,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("mouseDragged:"),
			auto_cast on_mouse_dragged,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("mouseMoved:"),
			auto_cast on_mouse_moved,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("rightMouseDown:"),
			auto_cast on_right_mouse_down,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("rightMouseUp:"),
			auto_cast on_right_mouse_up,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("rightMouseDragged:"),
			auto_cast on_right_mouse_dragged,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("otherMouseDown:"),
			auto_cast on_other_mouse_down,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("otherMouseUp:"),
			auto_cast on_other_mouse_up,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("otherMouseDragged:"),
			auto_cast on_other_mouse_dragged,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("scrollWheel:"),
			auto_cast on_scroll_wheel,
			"v@:@",
		)
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}
