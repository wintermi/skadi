#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

// ===================================================================
// Range
// ===================================================================

Range :: struct {
	raw: ^SK.Range,
}

range_create :: proc(lower, upper: f64) -> Range {
	raw := SK.Range.alloc()->initWithLowerLimit(CG.Float(lower), CG.Float(upper))
	return Range{raw = raw}
}

range_create_lower :: proc(lower: f64) -> Range {
	scoped_autoreleasepool()
	raw := SK.Range.rangeWithLowerLimit(CG.Float(lower))
	if raw != nil {
		raw->retain()
	}
	return Range{raw = raw}
}

range_create_upper :: proc(upper: f64) -> Range {
	scoped_autoreleasepool()
	raw := SK.Range.rangeWithUpperLimit(CG.Float(upper))
	if raw != nil {
		raw->retain()
	}
	return Range{raw = raw}
}

range_create_constant :: proc(value: f64) -> Range {
	scoped_autoreleasepool()
	raw := SK.Range.rangeWithConstantValue(CG.Float(value))
	if raw != nil {
		raw->retain()
	}
	return Range{raw = raw}
}

range_create_variance :: proc(value, variance: f64) -> Range {
	scoped_autoreleasepool()
	raw := SK.Range.rangeWithValue(CG.Float(value), CG.Float(variance))
	if raw != nil {
		raw->retain()
	}
	return Range{raw = raw}
}

range_create_unlimited :: proc() -> Range {
	scoped_autoreleasepool()
	raw := SK.Range.rangeWithNoLimits()
	if raw != nil {
		raw->retain()
	}
	return Range{raw = raw}
}

range_destroy :: proc(r: ^Range) {
	if r != nil && r.raw != nil {
		r.raw->release()
		r.raw = nil
	}
}

range_limits :: proc(r: Range) -> (lower, upper: f64) {
	if r.raw == nil {
		return 0, 0
	}
	return f64(r.raw->lowerLimit()), f64(r.raw->upperLimit())
}

// ===================================================================
// Constraint
// ===================================================================

Constraint :: struct {
	raw: ^SK.Constraint,
}

#assert(size_of(Constraint) == size_of(NS.id))

constraint_create_position_x :: proc(x: Range) -> (c: Constraint, ok: bool) {
	if x.raw == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Constraint.positionX(x.raw)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Constraint{raw = raw}, true
}

constraint_create_position_y :: proc(y: Range) -> (c: Constraint, ok: bool) {
	if y.raw == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Constraint.positionY(y.raw)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Constraint{raw = raw}, true
}

constraint_create_position_xy :: proc(x, y: Range) -> (c: Constraint, ok: bool) {
	if x.raw == nil || y.raw == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Constraint.positionX(x.raw, y.raw)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Constraint{raw = raw}, true
}

constraint_create_distance_to_node :: proc(
	dist: Range,
	target: Node,
) -> (
	c: Constraint,
	ok: bool,
) {
	if dist.raw == nil || target.raw == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Constraint.distance(dist.raw, target.raw)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Constraint{raw = raw}, true
}

constraint_create_distance_to_point :: proc(
	dist: Range,
	point: Vec2,
) -> (
	c: Constraint,
	ok: bool,
) {
	if dist.raw == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Constraint.distance(dist.raw, vec2_to_cg_point(point))
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Constraint{raw = raw}, true
}

constraint_create_z_rotation :: proc(rot: Range) -> (c: Constraint, ok: bool) {
	if rot.raw == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Constraint.zRotation(rot.raw)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Constraint{raw = raw}, true
}

constraint_create_orient_to_node :: proc(
	target: Node,
	offset: Range,
) -> (
	c: Constraint,
	ok: bool,
) {
	if target.raw == nil || offset.raw == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Constraint.orientToNode(target.raw, offset.raw)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Constraint{raw = raw}, true
}

constraint_create_orient_to_point :: proc(
	point: Vec2,
	offset: Range,
) -> (
	c: Constraint,
	ok: bool,
) {
	if offset.raw == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Constraint.orientToPoint(vec2_to_cg_point(point), offset.raw)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Constraint{raw = raw}, true
}

constraint_destroy :: proc(c: ^Constraint) {
	if c != nil && c.raw != nil {
		c.raw->release()
		c.raw = nil
	}
}

constraint_set_enabled :: proc(c: Constraint, enabled: bool) {
	if c.raw == nil {
		return
	}
	c.raw->setEnabled(enabled)
}

constraint_enabled :: proc(c: Constraint) -> bool {
	if c.raw == nil {
		return false
	}
	return c.raw->enabled()
}

constraint_set_reference_node :: proc(c: Constraint, ref: Node) {
	if c.raw == nil {
		return
	}
	c.raw->setReferenceNode(ref.raw)
}

// ===================================================================
// Reach Constraints (Inverse Kinematics)
// ===================================================================

Reach_Constraints :: struct {
	raw: ^SK.ReachConstraints,
}

reach_constraints_create :: proc(lower_rad, upper_rad: f64) -> Reach_Constraints {
	raw := SK.ReachConstraints.alloc()->initWithLowerAngleLimit(
		CG.Float(lower_rad),
		CG.Float(upper_rad),
	)
	return Reach_Constraints{raw = raw}
}

reach_constraints_destroy :: proc(rc: ^Reach_Constraints) {
	if rc != nil && rc.raw != nil {
		rc.raw->release()
		rc.raw = nil
	}
}

reach_constraints_limits :: proc(rc: Reach_Constraints) -> (lower_rad, upper_rad: f64) {
	if rc.raw == nil {
		return 0, 0
	}
	return f64(rc.raw->lowerAngleLimit()), f64(rc.raw->upperAngleLimit())
}

@(private)
constraints_to_ns_array :: proc(constraints: []Constraint) -> ^NS.Array {
	if len(constraints) == 0 {
		return nil
	}
	has_nil := false
	for c in constraints {
		if c.raw == nil {
			has_nil = true
			break
		}
	}
	if !has_nil {
		return NS.Array.arrayWithObjects(
			(^NS.id)(raw_data(constraints)),
			NS.UInteger(len(constraints)),
		)
	}
	filtered := make([dynamic]NS.id, 0, len(constraints), context.temp_allocator)
	for c in constraints {
		if c.raw != nil {
			append(&filtered, (NS.id)(c.raw))
		}
	}
	if len(filtered) == 0 {
		return nil
	}
	return NS.Array.arrayWithObjects(raw_data(filtered), NS.UInteger(len(filtered)))
}
