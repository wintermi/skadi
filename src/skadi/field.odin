#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "core:simd"
import CG "core:sys/darwin/CoreGraphics"

import SK "../spritekit"

Field :: struct {
	using node: Node,
}

field_raw :: proc(f: Field) -> ^SK.FieldNode {
	return (^SK.FieldNode)(f.raw)
}

field_create_drag :: proc() -> Field {
	scoped_autoreleasepool()
	raw := SK.FieldNode.dragField()
	if raw != nil {
		raw->retain()
	}
	return Field{node = Node{raw = raw}}
}

field_create_vortex :: proc() -> Field {
	scoped_autoreleasepool()
	raw := SK.FieldNode.vortexField()
	if raw != nil {
		raw->retain()
	}
	return Field{node = Node{raw = raw}}
}

field_create_radial_gravity :: proc() -> Field {
	scoped_autoreleasepool()
	raw := SK.FieldNode.radialGravityField()
	if raw != nil {
		raw->retain()
	}
	return Field{node = Node{raw = raw}}
}

field_create_linear_gravity :: proc(direction: Vec2) -> Field {
	scoped_autoreleasepool()
	raw := SK.FieldNode.linearGravityFieldWithVector(
		SK.vector_float3{f32(direction.x), f32(direction.y), 0, 0},
	)
	if raw != nil {
		raw->retain()
	}
	return Field{node = Node{raw = raw}}
}

field_create_velocity :: proc(direction: Vec2) -> Field {
	scoped_autoreleasepool()
	raw := SK.FieldNode.velocityFieldWithVector(
		SK.vector_float3{f32(direction.x), f32(direction.y), 0, 0},
	)
	if raw != nil {
		raw->retain()
	}
	return Field{node = Node{raw = raw}}
}

field_create_spring :: proc() -> Field {
	scoped_autoreleasepool()
	raw := SK.FieldNode.springField()
	if raw != nil {
		raw->retain()
	}
	return Field{node = Node{raw = raw}}
}

field_create_electric :: proc() -> Field {
	scoped_autoreleasepool()
	raw := SK.FieldNode.electricField()
	if raw != nil {
		raw->retain()
	}
	return Field{node = Node{raw = raw}}
}

field_create_magnetic :: proc() -> Field {
	scoped_autoreleasepool()
	raw := SK.FieldNode.magneticField()
	if raw != nil {
		raw->retain()
	}
	return Field{node = Node{raw = raw}}
}

field_create_noise :: proc(smoothness, animation_speed: f64) -> Field {
	scoped_autoreleasepool()
	raw := SK.FieldNode.noiseFieldWithSmoothness(CG.Float(smoothness), CG.Float(animation_speed))
	if raw != nil {
		raw->retain()
	}
	return Field{node = Node{raw = raw}}
}

field_create_turbulence :: proc(smoothness, animation_speed: f64) -> Field {
	scoped_autoreleasepool()
	raw := SK.FieldNode.turbulenceFieldWithSmoothness(
		CG.Float(smoothness),
		CG.Float(animation_speed),
	)
	if raw != nil {
		raw->retain()
	}
	return Field{node = Node{raw = raw}}
}

field_strength :: proc(f: Field) -> f32 {
	if f.raw == nil {
		return 0
	}
	return field_raw(f)->strength()
}

field_set_strength :: proc(f: Field, strength: f32) {
	if f.raw == nil {
		return
	}
	field_raw(f)->setStrength(strength)
}

field_falloff :: proc(f: Field) -> f32 {
	if f.raw == nil {
		return 0
	}
	return field_raw(f)->falloff()
}

field_set_falloff :: proc(f: Field, falloff: f32) {
	if f.raw == nil {
		return
	}
	field_raw(f)->setFalloff(falloff)
}

field_minimum_radius :: proc(f: Field) -> f32 {
	if f.raw == nil {
		return 0
	}
	return field_raw(f)->minimumRadius()
}

field_set_minimum_radius :: proc(f: Field, radius: f32) {
	if f.raw == nil {
		return
	}
	field_raw(f)->setMinimumRadius(radius)
}

field_enabled :: proc(f: Field) -> bool {
	if f.raw == nil {
		return false
	}
	return field_raw(f)->isEnabled()
}

field_set_enabled :: proc(f: Field, enabled: bool) {
	if f.raw == nil {
		return
	}
	field_raw(f)->setEnabled(enabled)
}

field_set_exclusive :: proc(f: Field, exclusive: bool) {
	if f.raw == nil {
		return
	}
	field_raw(f)->setExclusive(exclusive)
}

field_category_mask :: proc(f: Field) -> u32 {
	if f.raw == nil {
		return 0
	}
	return field_raw(f)->categoryBitMask()
}

field_set_category_mask :: proc(f: Field, mask: u32) {
	if f.raw == nil {
		return
	}
	field_raw(f)->setCategoryBitMask(mask)
}

field_direction :: proc(f: Field) -> Vec2 {
	if f.raw == nil {
		return {}
	}
	dir := field_raw(f)->direction()
	return Vec2{f64(simd.extract(dir, 0)), f64(simd.extract(dir, 1))}
}

field_set_direction :: proc(f: Field, dir: Vec2) {
	if f.raw == nil {
		return
	}
	field_raw(f)->setDirection(SK.vector_float3{f32(dir.x), f32(dir.y), 0, 0})
}

field_set_region :: proc(f: Field, r: Region) {
	if f.raw == nil {
		return
	}
	field_raw(f)->setRegion(r.raw)
}
