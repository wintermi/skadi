#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import SK "../spritekit"

Region :: struct {
	raw: ^SK.Region,
}

region_create_infinite :: proc() -> Region {
	scoped_autoreleasepool()
	raw := SK.Region.infiniteRegion()
	if raw != nil {
		raw->retain()
	}
	return Region{raw = raw}
}

region_create_circle :: proc(radius: f32) -> (r: Region, ok: bool) {
	if !is_positive_finite(f64(radius)) {
		return {}, false
	}
	raw := SK.Region.alloc()->initWithRadius(radius)
	if raw == nil {
		return {}, false
	}
	return Region{raw = raw}, true
}

region_create_rect :: proc(size: Size) -> (r: Region, ok: bool) {
	if !is_positive_finite(size.width) || !is_positive_finite(size.height) {
		return {}, false
	}
	raw := SK.Region.alloc()->initWithSize(size_to_cg(size))
	if raw == nil {
		return {}, false
	}
	return Region{raw = raw}, true
}

region_inverse :: proc(r: Region) -> Region {
	if r.raw == nil {
		return {}
	}
	scoped_autoreleasepool()
	inv := r.raw->inverseRegion()
	if inv != nil {
		inv->retain()
	}
	return Region{raw = inv}
}

region_union :: proc(a, b: Region) -> Region {
	if a.raw == nil || b.raw == nil {
		return {}
	}
	scoped_autoreleasepool()
	out := a.raw->regionByUnionWithRegion(b.raw)
	if out != nil {
		out->retain()
	}
	return Region{raw = out}
}

region_difference :: proc(a, b: Region) -> Region {
	if a.raw == nil || b.raw == nil {
		return {}
	}
	scoped_autoreleasepool()
	out := a.raw->regionByDifferenceFromRegion(b.raw)
	if out != nil {
		out->retain()
	}
	return Region{raw = out}
}

region_intersection :: proc(a, b: Region) -> Region {
	if a.raw == nil || b.raw == nil {
		return {}
	}
	scoped_autoreleasepool()
	out := a.raw->regionByIntersectionWithRegion(b.raw)
	if out != nil {
		out->retain()
	}
	return Region{raw = out}
}

region_contains_point :: proc(r: Region, point: Vec2) -> bool {
	if r.raw == nil {
		return false
	}
	return r.raw->containsPoint(vec2_to_cg_point(point))
}

region_retain :: proc(r: Region) -> Region {
	if r.raw != nil {
		r.raw->retain()
	}
	return r
}

region_destroy :: proc(r: ^Region) {
	if r != nil && r.raw != nil {
		r.raw->release()
		r.raw = nil
	}
}
