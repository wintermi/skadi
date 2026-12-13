#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import "base:intrinsics"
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
	return cls
}
