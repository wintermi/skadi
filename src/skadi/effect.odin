#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import cffi "core:c"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Core_Image_Filter :: struct {
	raw: ^NS.CIFilter,
}

// Creates an owned Core Image filter by name (e.g. "CIGaussianBlur", "CIBloom").
ci_filter_create :: proc(name: string) -> (f: Core_Image_Filter, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	cls := intrinsics.objc_find_class("CIFilter")
	if cls == nil {
		return {}, false
	}
	ns_name := ns_string_from_odin(name)
	defer ns_name->release()

	raw := intrinsics.objc_send(^NS.CIFilter, (^NS.Object)(cls), "filterWithName:", ns_name)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Core_Image_Filter{raw = raw}, true
}

ci_filter_destroy :: proc(f: ^Core_Image_Filter) {
	if f == nil || f.raw == nil {
		return
	}
	f.raw->release()
	f.raw = nil
}

// Sets a numeric input parameter on a Core Image filter (e.g. "inputRadius", "inputIntensity").
// Returns false if the filter does not declare `key` in its inputKeys (avoiding NSUnknownKeyException).
ci_filter_set_float :: proc(f: Core_Image_Filter, key: string, value: f64) -> bool {
	if f.raw == nil || len(key) == 0 || !is_finite(value) {
		return false
	}
	scoped_autoreleasepool()
	ns_key := ns_string_from_odin(key)
	defer ns_key->release()

	input_keys := intrinsics.objc_send(^NS.Array, f.raw, "inputKeys")
	if input_keys == nil ||
	   !intrinsics.objc_send(bool, input_keys, "containsObject:", (^NS.Object)(ns_key)) {
		return false
	}

	num := NS.Number.numberWithDouble(cffi.double(value))
	intrinsics.objc_send(nil, f.raw, "setValue:forKey:", (^NS.Object)(num), ns_key)
	return true
}

Effect :: struct {
	using node: Node,
}

effect_raw :: proc(e: Effect) -> ^SK.EffectNode {
	return (^SK.EffectNode)(e.raw)
}

effect_create :: proc() -> Effect {
	return Effect{node = Node{raw = SK.EffectNode.alloc()->init()}}
}

effect_enabled :: proc(e: Effect) -> bool {
	if e.raw == nil {
		return false
	}
	return effect_raw(e)->shouldEnableEffects()
}

effect_set_enabled :: proc(e: Effect, enabled: bool) {
	if e.raw == nil {
		return
	}
	effect_raw(e)->setShouldEnableEffects(enabled)
}

effect_rasterize :: proc(e: Effect) -> bool {
	if e.raw == nil {
		return false
	}
	return effect_raw(e)->shouldRasterize()
}

effect_set_rasterize :: proc(e: Effect, rasterize: bool) {
	if e.raw == nil {
		return
	}
	effect_raw(e)->setShouldRasterize(rasterize)
}

effect_set_blend_mode :: proc(e: Effect, mode: Blend_Mode) {
	if e.raw == nil {
		return
	}
	effect_raw(e)->setBlendMode(mode)
}

effect_shader :: proc(e: Effect) -> (sh: Shader, ok: bool) {
	if e.raw == nil {
		return {}, false
	}
	raw := effect_raw(e)->shader()
	if raw == nil {
		return {}, false
	}
	return Shader{raw = raw}, true
}

effect_set_shader :: proc(e: Effect, sh: Shader) {
	if e.raw == nil {
		return
	}
	effect_raw(e)->setShader(sh.raw)
}

effect_set_attribute_value :: proc(e: Effect, name: string, val: Attribute_Value) {
	if e.raw == nil || len(name) == 0 || val.raw == nil {
		return
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	effect_raw(e)->setValue(val.raw, ns)
}

effect_set_warp :: proc(e: Effect, grid: Warp_Grid) {
	if e.raw == nil {
		return
	}
	effect_raw(e)->setWarpGeometry(grid.raw)
}

effect_set_subdivision_levels :: proc(e: Effect, levels: int) {
	if e.raw == nil {
		return
	}
	effect_raw(e)->setSubdivisionLevels(NS.Integer(levels))
}

effect_set_filter :: proc(e: Effect, f: Core_Image_Filter) {
	if e.raw == nil {
		return
	}
	effect_raw(e)->setFilter(f.raw)
}

effect_clear_filter :: proc(e: Effect) {
	if e.raw == nil {
		return
	}
	effect_raw(e)->setFilter(nil)
}
