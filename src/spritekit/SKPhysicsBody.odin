#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKPhysicsBody", objc_superclass = NS.Object)
PhysicsBody :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = PhysicsBody, objc_selector = "bodyWithCircleOfRadius:", objc_name = "bodyWithCircleOfRadius_", objc_is_class_method = true)
	PhysicsBody_bodyWithCircleOfRadius_ :: proc(r: CG.Float) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithCircleOfRadius:center:", objc_name = "bodyWithCircleOfRadius_center", objc_is_class_method = true)
	PhysicsBody_bodyWithCircleOfRadius_center :: proc(r: CG.Float, center: CG.Point) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithRectangleOfSize:", objc_name = "bodyWithRectangleOfSize_", objc_is_class_method = true)
	PhysicsBody_bodyWithRectangleOfSize_ :: proc(s: CG.Size) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithRectangleOfSize:center:", objc_name = "bodyWithRectangleOfSize_center", objc_is_class_method = true)
	PhysicsBody_bodyWithRectangleOfSize_center :: proc(s: CG.Size, center: CG.Point) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithPolygonFromPath:", objc_name = "bodyWithPolygonFromPath", objc_is_class_method = true)
	PhysicsBody_bodyWithPolygonFromPath :: proc(path: CG.PathRef) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithEdgeFromPoint:toPoint:", objc_name = "bodyWithEdgeFromPoint", objc_is_class_method = true)
	PhysicsBody_bodyWithEdgeFromPoint :: proc(p1: CG.Point, p2: CG.Point) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithEdgeChainFromPath:", objc_name = "bodyWithEdgeChainFromPath", objc_is_class_method = true)
	PhysicsBody_bodyWithEdgeChainFromPath :: proc(path: CG.PathRef) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithEdgeLoopFromPath:", objc_name = "bodyWithEdgeLoopFromPath", objc_is_class_method = true)
	PhysicsBody_bodyWithEdgeLoopFromPath :: proc(path: CG.PathRef) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithEdgeLoopFromRect:", objc_name = "bodyWithEdgeLoopFromRect", objc_is_class_method = true)
	PhysicsBody_bodyWithEdgeLoopFromRect :: proc(rect: CG.Rect) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithTexture:size:", objc_name = "bodyWithTexture_size", objc_is_class_method = true)
	PhysicsBody_bodyWithTexture_size :: proc(texture: ^Texture, size: CG.Size) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithTexture:alphaThreshold:size:", objc_name = "bodyWithTexture_alphaThreshold_size", objc_is_class_method = true)
	PhysicsBody_bodyWithTexture_alphaThreshold_size :: proc(texture: ^Texture, alphaThreshold: f32, size: CG.Size) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "bodyWithBodies:", objc_name = "bodyWithBodies", objc_is_class_method = true)
	PhysicsBody_bodyWithBodies :: proc(bodies: ^NS.Array) -> ^PhysicsBody ---

	@(objc_type = PhysicsBody, objc_selector = "isDynamic", objc_name = "isDynamic")
	PhysicsBody_isDynamic :: proc(self: ^PhysicsBody) -> bool ---

	@(objc_type = PhysicsBody, objc_selector = "setDynamic:", objc_name = "setDynamic")
	PhysicsBody_setDynamic :: proc(self: ^PhysicsBody, is_dynamic: bool) ---

	@(objc_type = PhysicsBody, objc_selector = "usesPreciseCollisionDetection", objc_name = "usesPreciseCollisionDetection")
	PhysicsBody_usesPreciseCollisionDetection :: proc(self: ^PhysicsBody) -> bool ---

	@(objc_type = PhysicsBody, objc_selector = "setUsesPreciseCollisionDetection:", objc_name = "setUsesPreciseCollisionDetection")
	PhysicsBody_setUsesPreciseCollisionDetection :: proc(self: ^PhysicsBody, usesPreciseCollisionDetection: bool) ---

	@(objc_type = PhysicsBody, objc_selector = "allowsRotation", objc_name = "allowsRotation")
	PhysicsBody_allowsRotation :: proc(self: ^PhysicsBody) -> bool ---

	@(objc_type = PhysicsBody, objc_selector = "setAllowsRotation:", objc_name = "setAllowsRotation")
	PhysicsBody_setAllowsRotation :: proc(self: ^PhysicsBody, allowsRotation: bool) ---

	@(objc_type = PhysicsBody, objc_selector = "pinned", objc_name = "pinned")
	PhysicsBody_pinned :: proc(self: ^PhysicsBody) -> bool ---

	@(objc_type = PhysicsBody, objc_selector = "setPinned:", objc_name = "setPinned")
	PhysicsBody_setPinned :: proc(self: ^PhysicsBody, pinned: bool) ---

	@(objc_type = PhysicsBody, objc_selector = "isResting", objc_name = "isResting")
	PhysicsBody_isResting :: proc(self: ^PhysicsBody) -> bool ---

	@(objc_type = PhysicsBody, objc_selector = "setResting:", objc_name = "setResting")
	PhysicsBody_setResting :: proc(self: ^PhysicsBody, resting: bool) ---

	@(objc_type = PhysicsBody, objc_selector = "friction", objc_name = "friction")
	PhysicsBody_friction :: proc(self: ^PhysicsBody) -> CG.Float ---

	@(objc_type = PhysicsBody, objc_selector = "setFriction:", objc_name = "setFriction")
	PhysicsBody_setFriction :: proc(self: ^PhysicsBody, friction: CG.Float) ---

	@(objc_type = PhysicsBody, objc_selector = "charge", objc_name = "charge")
	PhysicsBody_charge :: proc(self: ^PhysicsBody) -> CG.Float ---

	@(objc_type = PhysicsBody, objc_selector = "setCharge:", objc_name = "setCharge")
	PhysicsBody_setCharge :: proc(self: ^PhysicsBody, charge: CG.Float) ---

	@(objc_type = PhysicsBody, objc_selector = "restitution", objc_name = "restitution")
	PhysicsBody_restitution :: proc(self: ^PhysicsBody) -> CG.Float ---

	@(objc_type = PhysicsBody, objc_selector = "setRestitution:", objc_name = "setRestitution")
	PhysicsBody_setRestitution :: proc(self: ^PhysicsBody, restitution: CG.Float) ---

	@(objc_type = PhysicsBody, objc_selector = "linearDamping", objc_name = "linearDamping")
	PhysicsBody_linearDamping :: proc(self: ^PhysicsBody) -> CG.Float ---

	@(objc_type = PhysicsBody, objc_selector = "setLinearDamping:", objc_name = "setLinearDamping")
	PhysicsBody_setLinearDamping :: proc(self: ^PhysicsBody, linearDamping: CG.Float) ---

	@(objc_type = PhysicsBody, objc_selector = "angularDamping", objc_name = "angularDamping")
	PhysicsBody_angularDamping :: proc(self: ^PhysicsBody) -> CG.Float ---

	@(objc_type = PhysicsBody, objc_selector = "setAngularDamping:", objc_name = "setAngularDamping")
	PhysicsBody_setAngularDamping :: proc(self: ^PhysicsBody, angularDamping: CG.Float) ---

	@(objc_type = PhysicsBody, objc_selector = "density", objc_name = "density")
	PhysicsBody_density :: proc(self: ^PhysicsBody) -> CG.Float ---

	@(objc_type = PhysicsBody, objc_selector = "setDensity:", objc_name = "setDensity")
	PhysicsBody_setDensity :: proc(self: ^PhysicsBody, density: CG.Float) ---

	@(objc_type = PhysicsBody, objc_selector = "mass", objc_name = "mass")
	PhysicsBody_mass :: proc(self: ^PhysicsBody) -> CG.Float ---

	@(objc_type = PhysicsBody, objc_selector = "setMass:", objc_name = "setMass")
	PhysicsBody_setMass :: proc(self: ^PhysicsBody, mass: CG.Float) ---

	@(objc_type = PhysicsBody, objc_selector = "area", objc_name = "area")
	PhysicsBody_area :: proc(self: ^PhysicsBody) -> CG.Float ---

	@(objc_type = PhysicsBody, objc_selector = "affectedByGravity", objc_name = "affectedByGravity")
	PhysicsBody_affectedByGravity :: proc(self: ^PhysicsBody) -> bool ---

	@(objc_type = PhysicsBody, objc_selector = "setAffectedByGravity:", objc_name = "setAffectedByGravity")
	PhysicsBody_setAffectedByGravity :: proc(self: ^PhysicsBody, affectedByGravity: bool) ---

	@(objc_type = PhysicsBody, objc_selector = "fieldBitMask", objc_name = "fieldBitMask")
	PhysicsBody_fieldBitMask :: proc(self: ^PhysicsBody) -> u32 ---

	@(objc_type = PhysicsBody, objc_selector = "setFieldBitMask:", objc_name = "setFieldBitMask")
	PhysicsBody_setFieldBitMask :: proc(self: ^PhysicsBody, fieldBitMask: u32) ---

	@(objc_type = PhysicsBody, objc_selector = "categoryBitMask", objc_name = "categoryBitMask")
	PhysicsBody_categoryBitMask :: proc(self: ^PhysicsBody) -> u32 ---

	@(objc_type = PhysicsBody, objc_selector = "setCategoryBitMask:", objc_name = "setCategoryBitMask")
	PhysicsBody_setCategoryBitMask :: proc(self: ^PhysicsBody, categoryBitMask: u32) ---

	@(objc_type = PhysicsBody, objc_selector = "collisionBitMask", objc_name = "collisionBitMask")
	PhysicsBody_collisionBitMask :: proc(self: ^PhysicsBody) -> u32 ---

	@(objc_type = PhysicsBody, objc_selector = "setCollisionBitMask:", objc_name = "setCollisionBitMask")
	PhysicsBody_setCollisionBitMask :: proc(self: ^PhysicsBody, collisionBitMask: u32) ---

	@(objc_type = PhysicsBody, objc_selector = "contactTestBitMask", objc_name = "contactTestBitMask")
	PhysicsBody_contactTestBitMask :: proc(self: ^PhysicsBody) -> u32 ---

	@(objc_type = PhysicsBody, objc_selector = "setContactTestBitMask:", objc_name = "setContactTestBitMask")
	PhysicsBody_setContactTestBitMask :: proc(self: ^PhysicsBody, contactTestBitMask: u32) ---

	@(objc_type = PhysicsBody, objc_selector = "joints", objc_name = "joints")
	PhysicsBody_joints :: proc(self: ^PhysicsBody) -> ^NS.Array ---

	@(objc_type = PhysicsBody, objc_selector = "node", objc_name = "node")
	PhysicsBody_node :: proc(self: ^PhysicsBody) -> ^Node ---

	@(objc_type = PhysicsBody, objc_selector = "velocity", objc_name = "velocity")
	PhysicsBody_velocity :: proc(self: ^PhysicsBody) -> CG.Vector ---

	@(objc_type = PhysicsBody, objc_selector = "setVelocity:", objc_name = "setVelocity")
	PhysicsBody_setVelocity :: proc(self: ^PhysicsBody, velocity: CG.Vector) ---

	@(objc_type = PhysicsBody, objc_selector = "angularVelocity", objc_name = "angularVelocity")
	PhysicsBody_angularVelocity :: proc(self: ^PhysicsBody) -> CG.Float ---

	@(objc_type = PhysicsBody, objc_selector = "setAngularVelocity:", objc_name = "setAngularVelocity")
	PhysicsBody_setAngularVelocity :: proc(self: ^PhysicsBody, angularVelocity: CG.Float) ---

	@(objc_type = PhysicsBody, objc_selector = "applyForce:", objc_name = "applyForce_")
	PhysicsBody_applyForce_ :: proc(self: ^PhysicsBody, force: CG.Vector) ---

	@(objc_type = PhysicsBody, objc_selector = "applyForce:atPoint:", objc_name = "applyForce_atPoint")
	PhysicsBody_applyForce_atPoint :: proc(self: ^PhysicsBody, force: CG.Vector, point: CG.Point) ---

	@(objc_type = PhysicsBody, objc_selector = "applyTorque:", objc_name = "applyTorque")
	PhysicsBody_applyTorque :: proc(self: ^PhysicsBody, torque: CG.Float) ---

	@(objc_type = PhysicsBody, objc_selector = "applyImpulse:", objc_name = "applyImpulse_")
	PhysicsBody_applyImpulse_ :: proc(self: ^PhysicsBody, impulse: CG.Vector) ---

	@(objc_type = PhysicsBody, objc_selector = "applyImpulse:atPoint:", objc_name = "applyImpulse_atPoint")
	PhysicsBody_applyImpulse_atPoint :: proc(self: ^PhysicsBody, impulse: CG.Vector, point: CG.Point) ---

	@(objc_type = PhysicsBody, objc_selector = "applyAngularImpulse:", objc_name = "applyAngularImpulse")
	PhysicsBody_applyAngularImpulse :: proc(self: ^PhysicsBody, impulse: CG.Float) ---

	@(objc_type = PhysicsBody, objc_selector = "allContactedBodies", objc_name = "allContactedBodies")
	PhysicsBody_allContactedBodies :: proc(self: ^PhysicsBody) -> ^NS.Array ---
}

@(objc_type = PhysicsBody, objc_name = "bodyWithCircleOfRadius", objc_is_class_method = true)
PhysicsBody_bodyWithCircleOfRadius :: proc {
	PhysicsBody_bodyWithCircleOfRadius_,
	PhysicsBody_bodyWithCircleOfRadius_center,
}

@(objc_type = PhysicsBody, objc_name = "bodyWithRectangleOfSize", objc_is_class_method = true)
PhysicsBody_bodyWithRectangleOfSize :: proc {
	PhysicsBody_bodyWithRectangleOfSize_,
	PhysicsBody_bodyWithRectangleOfSize_center,
}

@(objc_type = PhysicsBody, objc_name = "bodyWithTexture", objc_is_class_method = true)
PhysicsBody_bodyWithTexture :: proc {
	PhysicsBody_bodyWithTexture_size,
	PhysicsBody_bodyWithTexture_alphaThreshold_size,
}

@(objc_type = PhysicsBody, objc_name = "applyForce")
PhysicsBody_applyForce :: proc {
	PhysicsBody_applyForce_,
	PhysicsBody_applyForce_atPoint,
}

@(objc_type = PhysicsBody, objc_name = "applyImpulse")
PhysicsBody_applyImpulse :: proc {
	PhysicsBody_applyImpulse_,
	PhysicsBody_applyImpulse_atPoint,
}
