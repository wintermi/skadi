#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKPhysicsJoint", objc_superclass = NS.Object)
PhysicsJoint :: struct {
	using _: NS.Object,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = PhysicsJoint, objc_selector = "bodyA", objc_name = "bodyA")
	PhysicsJoint_bodyA :: proc(self: ^PhysicsJoint) -> ^PhysicsBody ---

	@(objc_type = PhysicsJoint, objc_selector = "setBodyA:", objc_name = "setBodyA")
	PhysicsJoint_setBodyA :: proc(self: ^PhysicsJoint, bodyA: ^PhysicsBody) ---

	@(objc_type = PhysicsJoint, objc_selector = "bodyB", objc_name = "bodyB")
	PhysicsJoint_bodyB :: proc(self: ^PhysicsJoint) -> ^PhysicsBody ---

	@(objc_type = PhysicsJoint, objc_selector = "setBodyB:", objc_name = "setBodyB")
	PhysicsJoint_setBodyB :: proc(self: ^PhysicsJoint, bodyB: ^PhysicsBody) ---

	@(objc_type = PhysicsJoint, objc_selector = "reactionForce", objc_name = "reactionForce")
	PhysicsJoint_reactionForce :: proc(self: ^PhysicsJoint) -> CG.Vector ---

	@(objc_type = PhysicsJoint, objc_selector = "reactionTorque", objc_name = "reactionTorque")
	PhysicsJoint_reactionTorque :: proc(self: ^PhysicsJoint) -> CG.Float ---
}

@(objc_class = "SKPhysicsJointPin", objc_superclass = PhysicsJoint)
PhysicsJointPin :: struct {
	using _: PhysicsJoint,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = PhysicsJointPin, objc_selector = "jointWithBodyA:bodyB:anchor:", objc_name = "jointWithBodyA", objc_is_class_method = true)
	PhysicsJointPin_jointWithBodyA :: proc(bodyA: ^PhysicsBody, bodyB: ^PhysicsBody, anchor: CG.Point) -> ^PhysicsJointPin ---

	@(objc_type = PhysicsJointPin, objc_selector = "shouldEnableLimits", objc_name = "shouldEnableLimits")
	PhysicsJointPin_shouldEnableLimits :: proc(self: ^PhysicsJointPin) -> bool ---

	@(objc_type = PhysicsJointPin, objc_selector = "setShouldEnableLimits:", objc_name = "setShouldEnableLimits")
	PhysicsJointPin_setShouldEnableLimits :: proc(self: ^PhysicsJointPin, shouldEnableLimits: bool) ---

	@(objc_type = PhysicsJointPin, objc_selector = "lowerAngleLimit", objc_name = "lowerAngleLimit")
	PhysicsJointPin_lowerAngleLimit :: proc(self: ^PhysicsJointPin) -> CG.Float ---

	@(objc_type = PhysicsJointPin, objc_selector = "setLowerAngleLimit:", objc_name = "setLowerAngleLimit")
	PhysicsJointPin_setLowerAngleLimit :: proc(self: ^PhysicsJointPin, lowerAngleLimit: CG.Float) ---

	@(objc_type = PhysicsJointPin, objc_selector = "upperAngleLimit", objc_name = "upperAngleLimit")
	PhysicsJointPin_upperAngleLimit :: proc(self: ^PhysicsJointPin) -> CG.Float ---

	@(objc_type = PhysicsJointPin, objc_selector = "setUpperAngleLimit:", objc_name = "setUpperAngleLimit")
	PhysicsJointPin_setUpperAngleLimit :: proc(self: ^PhysicsJointPin, upperAngleLimit: CG.Float) ---

	@(objc_type = PhysicsJointPin, objc_selector = "frictionTorque", objc_name = "frictionTorque")
	PhysicsJointPin_frictionTorque :: proc(self: ^PhysicsJointPin) -> CG.Float ---

	@(objc_type = PhysicsJointPin, objc_selector = "setFrictionTorque:", objc_name = "setFrictionTorque")
	PhysicsJointPin_setFrictionTorque :: proc(self: ^PhysicsJointPin, frictionTorque: CG.Float) ---

	@(objc_type = PhysicsJointPin, objc_selector = "rotationSpeed", objc_name = "rotationSpeed")
	PhysicsJointPin_rotationSpeed :: proc(self: ^PhysicsJointPin) -> CG.Float ---

	@(objc_type = PhysicsJointPin, objc_selector = "setRotationSpeed:", objc_name = "setRotationSpeed")
	PhysicsJointPin_setRotationSpeed :: proc(self: ^PhysicsJointPin, rotationSpeed: CG.Float) ---
}

@(objc_class = "SKPhysicsJointSpring", objc_superclass = PhysicsJoint)
PhysicsJointSpring :: struct {
	using _: PhysicsJoint,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = PhysicsJointSpring, objc_selector = "jointWithBodyA:bodyB:anchorA:anchorB:", objc_name = "jointWithBodyA", objc_is_class_method = true)
	PhysicsJointSpring_jointWithBodyA :: proc(bodyA: ^PhysicsBody, bodyB: ^PhysicsBody, anchorA: CG.Point, anchorB: CG.Point) -> ^PhysicsJointSpring ---

	@(objc_type = PhysicsJointSpring, objc_selector = "damping", objc_name = "damping")
	PhysicsJointSpring_damping :: proc(self: ^PhysicsJointSpring) -> CG.Float ---

	@(objc_type = PhysicsJointSpring, objc_selector = "setDamping:", objc_name = "setDamping")
	PhysicsJointSpring_setDamping :: proc(self: ^PhysicsJointSpring, damping: CG.Float) ---

	@(objc_type = PhysicsJointSpring, objc_selector = "frequency", objc_name = "frequency")
	PhysicsJointSpring_frequency :: proc(self: ^PhysicsJointSpring) -> CG.Float ---

	@(objc_type = PhysicsJointSpring, objc_selector = "setFrequency:", objc_name = "setFrequency")
	PhysicsJointSpring_setFrequency :: proc(self: ^PhysicsJointSpring, frequency: CG.Float) ---
}

@(objc_class = "SKPhysicsJointFixed", objc_superclass = PhysicsJoint)
PhysicsJointFixed :: struct {
	using _: PhysicsJoint,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = PhysicsJointFixed, objc_selector = "jointWithBodyA:bodyB:anchor:", objc_name = "jointWithBodyA", objc_is_class_method = true)
	PhysicsJointFixed_jointWithBodyA :: proc(bodyA: ^PhysicsBody, bodyB: ^PhysicsBody, anchor: CG.Point) -> ^PhysicsJointFixed ---
}

@(objc_class = "SKPhysicsJointSliding", objc_superclass = PhysicsJoint)
PhysicsJointSliding :: struct {
	using _: PhysicsJoint,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = PhysicsJointSliding, objc_selector = "jointWithBodyA:bodyB:anchor:axis:", objc_name = "jointWithBodyA", objc_is_class_method = true)
	PhysicsJointSliding_jointWithBodyA :: proc(bodyA: ^PhysicsBody, bodyB: ^PhysicsBody, anchor: CG.Point, axis: CG.Vector) -> ^PhysicsJointSliding ---

	@(objc_type = PhysicsJointSliding, objc_selector = "shouldEnableLimits", objc_name = "shouldEnableLimits")
	PhysicsJointSliding_shouldEnableLimits :: proc(self: ^PhysicsJointSliding) -> bool ---

	@(objc_type = PhysicsJointSliding, objc_selector = "setShouldEnableLimits:", objc_name = "setShouldEnableLimits")
	PhysicsJointSliding_setShouldEnableLimits :: proc(self: ^PhysicsJointSliding, shouldEnableLimits: bool) ---

	@(objc_type = PhysicsJointSliding, objc_selector = "lowerDistanceLimit", objc_name = "lowerDistanceLimit")
	PhysicsJointSliding_lowerDistanceLimit :: proc(self: ^PhysicsJointSliding) -> CG.Float ---

	@(objc_type = PhysicsJointSliding, objc_selector = "setLowerDistanceLimit:", objc_name = "setLowerDistanceLimit")
	PhysicsJointSliding_setLowerDistanceLimit :: proc(self: ^PhysicsJointSliding, lowerDistanceLimit: CG.Float) ---

	@(objc_type = PhysicsJointSliding, objc_selector = "upperDistanceLimit", objc_name = "upperDistanceLimit")
	PhysicsJointSliding_upperDistanceLimit :: proc(self: ^PhysicsJointSliding) -> CG.Float ---

	@(objc_type = PhysicsJointSliding, objc_selector = "setUpperDistanceLimit:", objc_name = "setUpperDistanceLimit")
	PhysicsJointSliding_setUpperDistanceLimit :: proc(self: ^PhysicsJointSliding, upperDistanceLimit: CG.Float) ---
}

@(objc_class = "SKPhysicsJointLimit", objc_superclass = PhysicsJoint)
PhysicsJointLimit :: struct {
	using _: PhysicsJoint,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = PhysicsJointLimit, objc_selector = "jointWithBodyA:bodyB:anchorA:anchorB:", objc_name = "jointWithBodyA", objc_is_class_method = true)
	PhysicsJointLimit_jointWithBodyA :: proc(bodyA: ^PhysicsBody, bodyB: ^PhysicsBody, anchorA: CG.Point, anchorB: CG.Point) -> ^PhysicsJointLimit ---

	@(objc_type = PhysicsJointLimit, objc_selector = "maxLength", objc_name = "maxLength")
	PhysicsJointLimit_maxLength :: proc(self: ^PhysicsJointLimit) -> CG.Float ---

	@(objc_type = PhysicsJointLimit, objc_selector = "setMaxLength:", objc_name = "setMaxLength")
	PhysicsJointLimit_setMaxLength :: proc(self: ^PhysicsJointLimit, maxLength: CG.Float) ---
}
