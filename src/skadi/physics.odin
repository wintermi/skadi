#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import "core:simd"
import "core:sync"
import CG "core:sys/darwin/CoreGraphics"
import ObjC "core:sys/darwin/ObjectiveC"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

PHYSICS_MASK_NONE :: u32(0)
PHYSICS_MASK_ALL :: max(u32)

// Returns a single-bit physics category mask (bit in 0..31), or 0 if out of range.
physics_category :: proc(bit: u32) -> u32 {
	if bit >= 32 {
		return 0
	}
	return u32(1) << bit
}

// ===================================================================
// Physics Body
// ===================================================================

Physics_Body :: struct {
	raw: ^SK.PhysicsBody,
}

#assert(size_of(Physics_Body) == size_of(NS.id))

physics_body_create_circle :: proc(
	radius: f64,
	center: Vec2 = {},
) -> (
	body: Physics_Body,
	ok: bool,
) {
	if !is_positive_finite(radius) {
		return {}, false
	}
	scoped_autoreleasepool()
	raw: ^SK.PhysicsBody
	if center.x != 0 || center.y != 0 {
		raw = SK.PhysicsBody.bodyWithCircleOfRadius(CG.Float(radius), vec2_to_cg_point(center))
	} else {
		raw = SK.PhysicsBody.bodyWithCircleOfRadius(CG.Float(radius))
	}
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Physics_Body{raw = raw}, true
}

physics_body_create_rect :: proc(size: Size, center: Vec2 = {}) -> (body: Physics_Body, ok: bool) {
	if !is_positive_finite(size.width) || !is_positive_finite(size.height) {
		return {}, false
	}
	scoped_autoreleasepool()
	raw: ^SK.PhysicsBody
	if center.x != 0 || center.y != 0 {
		raw = SK.PhysicsBody.bodyWithRectangleOfSize(size_to_cg(size), vec2_to_cg_point(center))
	} else {
		raw = SK.PhysicsBody.bodyWithRectangleOfSize(size_to_cg(size))
	}
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Physics_Body{raw = raw}, true
}

physics_body_create_edge :: proc(p1, p2: Vec2) -> Physics_Body {
	scoped_autoreleasepool()
	raw := SK.PhysicsBody.bodyWithEdgeFromPoint(vec2_to_cg_point(p1), vec2_to_cg_point(p2))
	if raw != nil {
		raw->retain()
	}
	return Physics_Body{raw = raw}
}

physics_body_create_edge_loop_rect :: proc(rect: Rect) -> Physics_Body {
	scoped_autoreleasepool()
	raw := SK.PhysicsBody.bodyWithEdgeLoopFromRect(rect_to_cg(rect))
	if raw != nil {
		raw->retain()
	}
	return Physics_Body{raw = raw}
}

physics_body_create_texture :: proc(
	tex: Texture,
	size: Size,
	alpha_threshold: f32 = 0,
) -> (
	body: Physics_Body,
	ok: bool,
) {
	if tex.raw == nil || !is_positive_finite(size.width) || !is_positive_finite(size.height) {
		return {}, false
	}
	scoped_autoreleasepool()
	raw: ^SK.PhysicsBody
	if alpha_threshold > 0 {
		raw = SK.PhysicsBody.bodyWithTexture(tex.raw, alpha_threshold, size_to_cg(size))
	} else {
		raw = SK.PhysicsBody.bodyWithTexture(tex.raw, size_to_cg(size))
	}
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Physics_Body{raw = raw}, true
}

physics_body_create_compound :: proc(bodies: []Physics_Body) -> (body: Physics_Body, ok: bool) {
	if len(bodies) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	arr := handles_to_ns_array(bodies)
	if arr == nil {
		return {}, false
	}
	raw := SK.PhysicsBody.bodyWithBodies(arr)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Physics_Body{raw = raw}, true
}

physics_body_retain :: proc(b: Physics_Body) -> Physics_Body {
	if b.raw != nil {
		b.raw->retain()
	}
	return b
}

physics_body_destroy :: proc(b: ^Physics_Body) {
	if b != nil && b.raw != nil {
		b.raw->release()
		b.raw = nil
	}
}

physics_body_node :: proc(b: Physics_Body) -> (n: Node, ok: bool) {
	if b.raw == nil {
		return {}, false
	}
	raw := b.raw->node()
	if raw == nil {
		return {}, false
	}
	return Node{raw = raw}, true
}

physics_body_is_dynamic :: proc(b: Physics_Body) -> bool {
	if b.raw == nil {
		return false
	}
	return b.raw->isDynamic()
}

physics_body_set_dynamic :: proc(b: Physics_Body, is_dynamic: bool) {
	if b.raw == nil {
		return
	}
	b.raw->setDynamic(is_dynamic)
}

physics_body_set_uses_precise_collision :: proc(b: Physics_Body, precise: bool) {
	if b.raw == nil {
		return
	}
	b.raw->setUsesPreciseCollisionDetection(precise)
}

physics_body_allows_rotation :: proc(b: Physics_Body) -> bool {
	if b.raw == nil {
		return false
	}
	return b.raw->allowsRotation()
}

physics_body_set_allows_rotation :: proc(b: Physics_Body, allow: bool) {
	if b.raw == nil {
		return
	}
	b.raw->setAllowsRotation(allow)
}

physics_body_set_pinned :: proc(b: Physics_Body, pinned: bool) {
	if b.raw == nil {
		return
	}
	b.raw->setPinned(pinned)
}

physics_body_is_resting :: proc(b: Physics_Body) -> bool {
	if b.raw == nil {
		return false
	}
	return b.raw->isResting()
}

physics_body_set_resting :: proc(b: Physics_Body, resting: bool) {
	if b.raw == nil {
		return
	}
	b.raw->setResting(resting)
}

physics_body_affected_by_gravity :: proc(b: Physics_Body) -> bool {
	if b.raw == nil {
		return false
	}
	return b.raw->affectedByGravity()
}

physics_body_set_affected_by_gravity :: proc(b: Physics_Body, affected: bool) {
	if b.raw == nil {
		return
	}
	b.raw->setAffectedByGravity(affected)
}

physics_body_friction :: proc(b: Physics_Body) -> f64 {
	if b.raw == nil {
		return 0
	}
	return f64(b.raw->friction())
}

physics_body_set_friction :: proc(b: Physics_Body, friction: f64) {
	if b.raw == nil {
		return
	}
	b.raw->setFriction(CG.Float(friction))
}

physics_body_restitution :: proc(b: Physics_Body) -> f64 {
	if b.raw == nil {
		return 0
	}
	return f64(b.raw->restitution())
}

physics_body_set_restitution :: proc(b: Physics_Body, restitution: f64) {
	if b.raw == nil {
		return
	}
	b.raw->setRestitution(CG.Float(restitution))
}

physics_body_charge :: proc(b: Physics_Body) -> f64 {
	if b.raw == nil {
		return 0
	}
	return f64(b.raw->charge())
}

physics_body_set_charge :: proc(b: Physics_Body, charge: f64) {
	if b.raw == nil {
		return
	}
	b.raw->setCharge(CG.Float(charge))
}

physics_body_linear_damping :: proc(b: Physics_Body) -> f64 {
	if b.raw == nil {
		return 0
	}
	return f64(b.raw->linearDamping())
}

physics_body_set_linear_damping :: proc(b: Physics_Body, damping: f64) {
	if b.raw == nil {
		return
	}
	b.raw->setLinearDamping(CG.Float(damping))
}

physics_body_angular_damping :: proc(b: Physics_Body) -> f64 {
	if b.raw == nil {
		return 0
	}
	return f64(b.raw->angularDamping())
}

physics_body_set_angular_damping :: proc(b: Physics_Body, damping: f64) {
	if b.raw == nil {
		return
	}
	b.raw->setAngularDamping(CG.Float(damping))
}

physics_body_density :: proc(b: Physics_Body) -> f64 {
	if b.raw == nil {
		return 0
	}
	return f64(b.raw->density())
}

physics_body_set_density :: proc(b: Physics_Body, density: f64) {
	if b.raw == nil {
		return
	}
	b.raw->setDensity(CG.Float(density))
}

physics_body_mass :: proc(b: Physics_Body) -> f64 {
	if b.raw == nil {
		return 0
	}
	return f64(b.raw->mass())
}

physics_body_set_mass :: proc(b: Physics_Body, mass: f64) {
	if b.raw == nil {
		return
	}
	b.raw->setMass(CG.Float(mass))
}

physics_body_area :: proc(b: Physics_Body) -> f64 {
	if b.raw == nil {
		return 0
	}
	return f64(b.raw->area())
}

physics_body_category_mask :: proc(b: Physics_Body) -> u32 {
	if b.raw == nil {
		return 0
	}
	return b.raw->categoryBitMask()
}

physics_body_set_category_mask :: proc(b: Physics_Body, mask: u32) {
	if b.raw == nil {
		return
	}
	b.raw->setCategoryBitMask(mask)
}

physics_body_collision_mask :: proc(b: Physics_Body) -> u32 {
	if b.raw == nil {
		return 0
	}
	return b.raw->collisionBitMask()
}

physics_body_set_collision_mask :: proc(b: Physics_Body, mask: u32) {
	if b.raw == nil {
		return
	}
	b.raw->setCollisionBitMask(mask)
}

physics_body_contact_mask :: proc(b: Physics_Body) -> u32 {
	if b.raw == nil {
		return 0
	}
	return b.raw->contactTestBitMask()
}

physics_body_set_contact_mask :: proc(b: Physics_Body, mask: u32) {
	if b.raw == nil {
		return
	}
	b.raw->setContactTestBitMask(mask)
}

physics_body_field_mask :: proc(b: Physics_Body) -> u32 {
	if b.raw == nil {
		return 0
	}
	return b.raw->fieldBitMask()
}

physics_body_set_field_mask :: proc(b: Physics_Body, mask: u32) {
	if b.raw == nil {
		return
	}
	b.raw->setFieldBitMask(mask)
}

physics_body_velocity :: proc(b: Physics_Body) -> Vec2 {
	if b.raw == nil {
		return {}
	}
	return cg_vector_to_vec2(b.raw->velocity())
}

physics_body_set_velocity :: proc(b: Physics_Body, velocity: Vec2) {
	if b.raw == nil {
		return
	}
	b.raw->setVelocity(vec2_to_cg_vector(velocity))
}

physics_body_angular_velocity :: proc(b: Physics_Body) -> f64 {
	if b.raw == nil {
		return 0
	}
	return f64(b.raw->angularVelocity())
}

physics_body_set_angular_velocity :: proc(b: Physics_Body, rad_per_sec: f64) {
	if b.raw == nil {
		return
	}
	b.raw->setAngularVelocity(CG.Float(rad_per_sec))
}

physics_body_apply_force :: proc(b: Physics_Body, force: Vec2) {
	if b.raw == nil {
		return
	}
	b.raw->applyForce(vec2_to_cg_vector(force))
}

physics_body_apply_force_at :: proc(b: Physics_Body, force: Vec2, point: Vec2) {
	if b.raw == nil {
		return
	}
	b.raw->applyForce(vec2_to_cg_vector(force), vec2_to_cg_point(point))
}

physics_body_apply_torque :: proc(b: Physics_Body, torque: f64) {
	if b.raw == nil {
		return
	}
	b.raw->applyTorque(CG.Float(torque))
}

physics_body_apply_impulse :: proc(b: Physics_Body, impulse: Vec2) {
	if b.raw == nil {
		return
	}
	b.raw->applyImpulse(vec2_to_cg_vector(impulse))
}

physics_body_apply_impulse_at :: proc(b: Physics_Body, impulse: Vec2, point: Vec2) {
	if b.raw == nil {
		return
	}
	b.raw->applyImpulse(vec2_to_cg_vector(impulse), vec2_to_cg_point(point))
}

physics_body_apply_angular_impulse :: proc(b: Physics_Body, impulse: f64) {
	if b.raw == nil {
		return
	}
	b.raw->applyAngularImpulse(CG.Float(impulse))
}

// ===================================================================
// Physics Contact
// ===================================================================

Physics_Contact :: struct {
	body_a:            Physics_Body,
	body_b:            Physics_Body,
	point:             Vec2,
	normal:            Vec2,
	collision_impulse: f64,
}

Physics_Contact_Callbacks :: struct {
	on_begin:  proc(contact: Physics_Contact, user_data: rawptr),
	on_end:    proc(contact: Physics_Contact, user_data: rawptr),
	user_data: rawptr,
}

// Matches a contact against two category masks regardless of whether body_a or body_b came first,
// returning the bodies ordered as (matching cat_a, matching cat_b).
physics_contact_match :: proc(
	c: Physics_Contact,
	cat_a, cat_b: u32,
) -> (
	first: Physics_Body,
	second: Physics_Body,
	ok: bool,
) {
	if c.body_a.raw == nil || c.body_b.raw == nil {
		return {}, {}, false
	}
	mask_a := physics_body_category_mask(c.body_a)
	mask_b := physics_body_category_mask(c.body_b)
	if (mask_a & cat_a) != 0 && (mask_b & cat_b) != 0 {
		return c.body_a, c.body_b, true
	}
	if (mask_b & cat_a) != 0 && (mask_a & cat_b) != 0 {
		return c.body_b, c.body_a, true
	}
	return {}, {}, false
}

// ===================================================================
// Physics Joints
// ===================================================================

Physics_Joint :: struct {
	raw: ^SK.PhysicsJoint,
}

Physics_Joint_Pin :: struct {
	using joint: Physics_Joint,
}

Physics_Joint_Spring :: struct {
	using joint: Physics_Joint,
}

Physics_Joint_Fixed :: struct {
	using joint: Physics_Joint,
}

Physics_Joint_Sliding :: struct {
	using joint: Physics_Joint,
}

Physics_Joint_Limit :: struct {
	using joint: Physics_Joint,
}

physics_joint_retain :: proc(j: Physics_Joint) -> Physics_Joint {
	if j.raw != nil {
		j.raw->retain()
	}
	return j
}

physics_joint_destroy :: proc(j: ^Physics_Joint) {
	if j != nil && j.raw != nil {
		j.raw->release()
		j.raw = nil
	}
}

physics_joint_reaction_force :: proc(j: Physics_Joint) -> Vec2 {
	if j.raw == nil {
		return {}
	}
	return cg_vector_to_vec2(j.raw->reactionForce())
}

physics_joint_reaction_torque :: proc(j: Physics_Joint) -> f64 {
	if j.raw == nil {
		return 0
	}
	return f64(j.raw->reactionTorque())
}

physics_joint_pin_raw :: proc(j: Physics_Joint_Pin) -> ^SK.PhysicsJointPin {
	return (^SK.PhysicsJointPin)(j.raw)
}

physics_joint_pin_create :: proc(
	body_a, body_b: Physics_Body,
	anchor: Vec2,
) -> (
	joint: Physics_Joint_Pin,
	ok: bool,
) {
	if body_a.raw == nil || body_b.raw == nil || body_a.raw == body_b.raw {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.PhysicsJointPin.jointWithBodyA(body_a.raw, body_b.raw, vec2_to_cg_point(anchor))
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Physics_Joint_Pin{joint = Physics_Joint{raw = raw}}, true
}

physics_joint_pin_set_limits :: proc(
	j: Physics_Joint_Pin,
	enabled: bool,
	lower_rad, upper_rad: f64,
) {
	if j.raw == nil {
		return
	}
	r := physics_joint_pin_raw(j)
	r->setShouldEnableLimits(enabled)
	r->setLowerAngleLimit(CG.Float(lower_rad))
	r->setUpperAngleLimit(CG.Float(upper_rad))
}

physics_joint_pin_set_friction_torque :: proc(j: Physics_Joint_Pin, torque: f64) {
	if j.raw == nil {
		return
	}
	physics_joint_pin_raw(j)->setFrictionTorque(CG.Float(torque))
}

physics_joint_pin_set_rotation_speed :: proc(j: Physics_Joint_Pin, rad_per_sec: f64) {
	if j.raw == nil {
		return
	}
	physics_joint_pin_raw(j)->setRotationSpeed(CG.Float(rad_per_sec))
}

physics_joint_spring_raw :: proc(j: Physics_Joint_Spring) -> ^SK.PhysicsJointSpring {
	return (^SK.PhysicsJointSpring)(j.raw)
}

physics_joint_spring_create :: proc(
	body_a, body_b: Physics_Body,
	anchor_a, anchor_b: Vec2,
) -> (
	joint: Physics_Joint_Spring,
	ok: bool,
) {
	if body_a.raw == nil || body_b.raw == nil || body_a.raw == body_b.raw {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.PhysicsJointSpring.jointWithBodyA(
		body_a.raw,
		body_b.raw,
		vec2_to_cg_point(anchor_a),
		vec2_to_cg_point(anchor_b),
	)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Physics_Joint_Spring{joint = Physics_Joint{raw = raw}}, true
}

physics_joint_spring_set_damping :: proc(j: Physics_Joint_Spring, damping: f64) {
	if j.raw == nil {
		return
	}
	physics_joint_spring_raw(j)->setDamping(CG.Float(damping))
}

physics_joint_spring_set_frequency :: proc(j: Physics_Joint_Spring, hz: f64) {
	if j.raw == nil {
		return
	}
	physics_joint_spring_raw(j)->setFrequency(CG.Float(hz))
}

physics_joint_fixed_create :: proc(
	body_a, body_b: Physics_Body,
	anchor: Vec2,
) -> (
	joint: Physics_Joint_Fixed,
	ok: bool,
) {
	if body_a.raw == nil || body_b.raw == nil || body_a.raw == body_b.raw {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.PhysicsJointFixed.jointWithBodyA(body_a.raw, body_b.raw, vec2_to_cg_point(anchor))
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Physics_Joint_Fixed{joint = Physics_Joint{raw = raw}}, true
}

physics_joint_sliding_raw :: proc(j: Physics_Joint_Sliding) -> ^SK.PhysicsJointSliding {
	return (^SK.PhysicsJointSliding)(j.raw)
}

physics_joint_sliding_create :: proc(
	body_a, body_b: Physics_Body,
	anchor: Vec2,
	axis: Vec2,
) -> (
	joint: Physics_Joint_Sliding,
	ok: bool,
) {
	if body_a.raw == nil || body_b.raw == nil || body_a.raw == body_b.raw {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.PhysicsJointSliding.jointWithBodyA(
		body_a.raw,
		body_b.raw,
		vec2_to_cg_point(anchor),
		vec2_to_cg_vector(axis),
	)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Physics_Joint_Sliding{joint = Physics_Joint{raw = raw}}, true
}

physics_joint_sliding_set_limits :: proc(
	j: Physics_Joint_Sliding,
	enabled: bool,
	lower, upper: f64,
) {
	if j.raw == nil {
		return
	}
	r := physics_joint_sliding_raw(j)
	r->setShouldEnableLimits(enabled)
	r->setLowerDistanceLimit(CG.Float(lower))
	r->setUpperDistanceLimit(CG.Float(upper))
}

physics_joint_limit_raw :: proc(j: Physics_Joint_Limit) -> ^SK.PhysicsJointLimit {
	return (^SK.PhysicsJointLimit)(j.raw)
}

physics_joint_limit_create :: proc(
	body_a, body_b: Physics_Body,
	anchor_a, anchor_b: Vec2,
) -> (
	joint: Physics_Joint_Limit,
	ok: bool,
) {
	if body_a.raw == nil || body_b.raw == nil || body_a.raw == body_b.raw {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.PhysicsJointLimit.jointWithBodyA(
		body_a.raw,
		body_b.raw,
		vec2_to_cg_point(anchor_a),
		vec2_to_cg_point(anchor_b),
	)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Physics_Joint_Limit{joint = Physics_Joint{raw = raw}}, true
}

physics_joint_limit_set_max_length :: proc(j: Physics_Joint_Limit, length: f64) {
	if j.raw == nil {
		return
	}
	physics_joint_limit_raw(j)->setMaxLength(CG.Float(length))
}

// ===================================================================
// Physics World
// ===================================================================

// Borrowed handle to a Scene's SKPhysicsWorld.
Physics_World :: struct {
	raw: ^SK.PhysicsWorld,
}

physics_world_gravity :: proc(w: Physics_World) -> Vec2 {
	if w.raw == nil {
		return {}
	}
	return cg_vector_to_vec2(w.raw->gravity())
}

physics_world_set_gravity :: proc(w: Physics_World, gravity: Vec2) {
	if w.raw == nil {
		return
	}
	w.raw->setGravity(vec2_to_cg_vector(gravity))
}

physics_world_speed :: proc(w: Physics_World) -> f64 {
	if w.raw == nil {
		return 0
	}
	return f64(w.raw->speed())
}

physics_world_set_speed :: proc(w: Physics_World, speed: f64) {
	if w.raw == nil {
		return
	}
	w.raw->setSpeed(CG.Float(speed))
}

// No-op unless both distinct joint bodies belong to w's scene and the joint is not already
// added; SpriteKit aborts or throws on addJoint: otherwise.
physics_world_add_joint :: proc(w: Physics_World, j: Physics_Joint) {
	if w.raw == nil || j.raw == nil {
		return
	}
	a := j.raw->bodyA()
	b := j.raw->bodyB()
	if a == nil || b == nil || a == b {
		return
	}
	in_world :: proc(body: ^SK.PhysicsBody, world: ^SK.PhysicsWorld) -> bool {
		n := body->node()
		if n == nil {
			return false
		}
		s := n->scene()
		return s != nil && s->physicsWorld() == world
	}
	if !in_world(a, w.raw) || !in_world(b, w.raw) {
		return
	}
	scoped_autoreleasepool()
	if joints := a->joints(); joints != nil {
		count := joints->count()
		for i in 0 ..< count {
			if rawptr(joints->objectAtIndex(i)) == rawptr(j.raw) {
				return
			}
		}
	}
	w.raw->addJoint(j.raw)
}

physics_world_remove_joint :: proc(w: Physics_World, j: Physics_Joint) {
	if w.raw == nil || j.raw == nil {
		return
	}
	w.raw->removeJoint(j.raw)
}

physics_world_remove_all_joints :: proc(w: Physics_World) {
	if w.raw == nil {
		return
	}
	w.raw->removeAllJoints()
}

physics_world_body_at_point :: proc(
	w: Physics_World,
	point: Vec2,
) -> (
	body: Physics_Body,
	ok: bool,
) {
	if w.raw == nil {
		return {}, false
	}
	raw := w.raw->bodyAtPoint(vec2_to_cg_point(point))
	if raw == nil {
		return {}, false
	}
	return Physics_Body{raw = raw}, true
}

physics_world_body_in_rect :: proc(
	w: Physics_World,
	rect: Rect,
) -> (
	body: Physics_Body,
	ok: bool,
) {
	if w.raw == nil {
		return {}, false
	}
	raw := w.raw->bodyInRect(rect_to_cg(rect))
	if raw == nil {
		return {}, false
	}
	return Physics_Body{raw = raw}, true
}

physics_world_body_along_ray :: proc(
	w: Physics_World,
	start, end: Vec2,
) -> (
	body: Physics_Body,
	ok: bool,
) {
	if w.raw == nil {
		return {}, false
	}
	raw := w.raw->bodyAlongRayStart(vec2_to_cg_point(start), vec2_to_cg_point(end))
	if raw == nil {
		return {}, false
	}
	return Physics_Body{raw = raw}, true
}

physics_world_sample_fields_at :: proc(w: Physics_World, position: Vec2) -> Vec2 {
	if w.raw == nil {
		return {}
	}
	res := w.raw->sampleFieldsAt(SK.vector_float3{f32(position.x), f32(position.y), 0, 0})
	return Vec2{f64(simd.extract(res, 0)), f64(simd.extract(res, 1))}
}

// Attaches Odin contact callbacks to the physics world. Safe to pass a stack literal.
physics_world_set_contact_callbacks :: proc(
	w: Physics_World,
	callbacks: Physics_Contact_Callbacks,
	cb_context := context,
) {
	if w.raw == nil {
		return
	}
	obj := (^SK.PhysicsContactDelegate)(
		ObjC.class_createInstance(
			physics_contact_delegate_class(),
			size_of(Physics_Contact_Delegate_Ivars),
		),
	)
	ivars := (^Physics_Contact_Delegate_Ivars)(ObjC.object_getIndexedIvars(obj))
	ivars.callbacks = callbacks
	ivars.ctx = callback_context_capture(cb_context)

	// Set contactDelegate before replacing the associated object so the assign property never dangles.
	w.raw->setContactDelegate(obj)
	ObjC.objc_setAssociatedObject(w.raw, &physics_contact_callback_key, obj, .Retain)
	obj->release()
}

physics_world_clear_contact_callbacks :: proc(w: Physics_World) {
	if w.raw == nil {
		return
	}
	w.raw->setContactDelegate(nil)
	ObjC.objc_setAssociatedObject(w.raw, &physics_contact_callback_key, nil, .Assign)
}

@(private = "file")
Physics_Contact_Delegate_Ivars :: struct {
	callbacks: Physics_Contact_Callbacks,
	ctx:       Callback_Context,
}

@(private = "file")
physics_contact_callback_key: u8

@(private = "file")
physics_class_mutex: sync.Mutex

@(private = "file")
contact_from_raw :: proc(raw: ^SK.PhysicsContact) -> Physics_Contact {
	if raw == nil {
		return {}
	}
	return Physics_Contact {
		body_a = Physics_Body{raw = raw->bodyA()},
		body_b = Physics_Body{raw = raw->bodyB()},
		point = cg_point_to_vec2(raw->contactPoint()),
		normal = cg_vector_to_vec2(raw->contactNormal()),
		collision_impulse = f64(raw->collisionImpulse()),
	}
}

@(private = "file")
physics_contact_delegate_class :: proc "c" () -> ObjC.Class {
	did_begin :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, raw_contact: ^SK.PhysicsContact) {
		ivars := (^Physics_Contact_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_begin != nil {
			context = callback_context_resolve(ivars.ctx)
			ivars.callbacks.on_begin(contact_from_raw(raw_contact), ivars.callbacks.user_data)
		}
	}
	did_end :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, raw_contact: ^SK.PhysicsContact) {
		ivars := (^Physics_Contact_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.callbacks.on_end != nil {
			context = callback_context_resolve(ivars.ctx)
			ivars.callbacks.on_end(contact_from_raw(raw_contact), ivars.callbacks.user_data)
		}
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&physics_class_mutex)
	defer sync.mutex_unlock(&physics_class_mutex)

	cls := ObjC.objc_lookUpClass("SkadiPhysicsContactCallbackDelegate")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiPhysicsContactCallbackDelegate",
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

@(private)
cg_vector_to_vec2 :: proc(v: CG.Vector) -> Vec2 {
	return Vec2{f64(v.dx), f64(v.dy)}
}
