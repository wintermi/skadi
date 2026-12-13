#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKPhysicsContact", objc_superclass = NS.Object)
PhysicsContact :: struct {
	using _: NS.Object,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = PhysicsContact, objc_selector = "bodyA", objc_name = "bodyA")
	PhysicsContact_bodyA :: proc(self: ^PhysicsContact) -> ^PhysicsBody ---

	@(objc_type = PhysicsContact, objc_selector = "bodyB", objc_name = "bodyB")
	PhysicsContact_bodyB :: proc(self: ^PhysicsContact) -> ^PhysicsBody ---

	@(objc_type = PhysicsContact, objc_selector = "contactPoint", objc_name = "contactPoint")
	PhysicsContact_contactPoint :: proc(self: ^PhysicsContact) -> CG.Point ---

	@(objc_type = PhysicsContact, objc_selector = "contactNormal", objc_name = "contactNormal")
	PhysicsContact_contactNormal :: proc(self: ^PhysicsContact) -> CG.Vector ---

	@(objc_type = PhysicsContact, objc_selector = "collisionImpulse", objc_name = "collisionImpulse")
	PhysicsContact_collisionImpulse :: proc(self: ^PhysicsContact) -> CG.Float ---
}
