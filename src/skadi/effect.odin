#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import NS "vendor:darwin/AppKit"

import SK "../spritekit"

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
