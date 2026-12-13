#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import "base:intrinsics"
import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKPhysicsContactDelegate")
PhysicsContactDelegate :: struct {
	using _: intrinsics.objc_object,
	using _: NS.ObjectProtocol,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = PhysicsContactDelegate, objc_selector = "didBeginContact:", objc_name = "didBeginContact")
	PhysicsContactDelegate_didBeginContact :: proc(self: ^PhysicsContactDelegate, contact: ^PhysicsContact) ---

	@(objc_type = PhysicsContactDelegate, objc_selector = "didEndContact:", objc_name = "didEndContact")
	PhysicsContactDelegate_didEndContact :: proc(self: ^PhysicsContactDelegate, contact: ^PhysicsContact) ---
}

@(objc_class = "SKPhysicsWorld", objc_superclass = NS.Object)
PhysicsWorld :: struct {
	using _: NS.Object,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = PhysicsWorld, objc_selector = "gravity", objc_name = "gravity")
	PhysicsWorld_gravity :: proc(self: ^PhysicsWorld) -> CG.Vector ---

	@(objc_type = PhysicsWorld, objc_selector = "setGravity:", objc_name = "setGravity")
	PhysicsWorld_setGravity :: proc(self: ^PhysicsWorld, gravity: CG.Vector) ---

	@(objc_type = PhysicsWorld, objc_selector = "speed", objc_name = "speed")
	PhysicsWorld_speed :: proc(self: ^PhysicsWorld) -> CG.Float ---

	@(objc_type = PhysicsWorld, objc_selector = "setSpeed:", objc_name = "setSpeed")
	PhysicsWorld_setSpeed :: proc(self: ^PhysicsWorld, speed: CG.Float) ---

	@(objc_type = PhysicsWorld, objc_selector = "contactDelegate", objc_name = "contactDelegate")
	PhysicsWorld_contactDelegate :: proc(self: ^PhysicsWorld) -> ^PhysicsContactDelegate ---

	@(objc_type = PhysicsWorld, objc_selector = "setContactDelegate:", objc_name = "setContactDelegate")
	PhysicsWorld_setContactDelegate :: proc(self: ^PhysicsWorld, contactDelegate: ^PhysicsContactDelegate) ---

	@(objc_type = PhysicsWorld, objc_selector = "addJoint:", objc_name = "addJoint")
	PhysicsWorld_addJoint :: proc(self: ^PhysicsWorld, joint: ^PhysicsJoint) ---

	@(objc_type = PhysicsWorld, objc_selector = "removeJoint:", objc_name = "removeJoint")
	PhysicsWorld_removeJoint :: proc(self: ^PhysicsWorld, joint: ^PhysicsJoint) ---

	@(objc_type = PhysicsWorld, objc_selector = "removeAllJoints", objc_name = "removeAllJoints")
	PhysicsWorld_removeAllJoints :: proc(self: ^PhysicsWorld) ---

	@(objc_type = PhysicsWorld, objc_selector = "sampleFieldsAt:", objc_name = "sampleFieldsAt")
	PhysicsWorld_sampleFieldsAt :: proc(self: ^PhysicsWorld, position: vector_float3) -> vector_float3 ---

	@(objc_type = PhysicsWorld, objc_selector = "bodyAtPoint:", objc_name = "bodyAtPoint")
	PhysicsWorld_bodyAtPoint :: proc(self: ^PhysicsWorld, point: CG.Point) -> ^PhysicsBody ---

	@(objc_type = PhysicsWorld, objc_selector = "bodyInRect:", objc_name = "bodyInRect")
	PhysicsWorld_bodyInRect :: proc(self: ^PhysicsWorld, rect: CG.Rect) -> ^PhysicsBody ---

	@(objc_type = PhysicsWorld, objc_selector = "bodyAlongRayStart:end:", objc_name = "bodyAlongRayStart")
	PhysicsWorld_bodyAlongRayStart :: proc(self: ^PhysicsWorld, start: CG.Point, end: CG.Point) -> ^PhysicsBody ---

	@(objc_type = PhysicsWorld, objc_selector = "enumerateBodiesAtPoint:usingBlock:", objc_name = "enumerateBodiesAtPoint")
	PhysicsWorld_enumerateBodiesAtPoint :: proc(self: ^PhysicsWorld, point: CG.Point, block: ^Objc_Block(proc "c" (body: ^PhysicsBody, stop: ^bool))) ---

	@(objc_type = PhysicsWorld, objc_selector = "enumerateBodiesInRect:usingBlock:", objc_name = "enumerateBodiesInRect")
	PhysicsWorld_enumerateBodiesInRect :: proc(self: ^PhysicsWorld, rect: CG.Rect, block: ^Objc_Block(proc "c" (body: ^PhysicsBody, stop: ^bool))) ---

	@(objc_type = PhysicsWorld, objc_selector = "enumerateBodiesAlongRayStart:end:usingBlock:", objc_name = "enumerateBodiesAlongRayStart")
	PhysicsWorld_enumerateBodiesAlongRayStart :: proc(self: ^PhysicsWorld, start: CG.Point, end: CG.Point, block: ^Objc_Block(proc "c" (body: ^PhysicsBody, point: CG.Point, normal: CG.Vector, stop: ^bool))) ---
}
