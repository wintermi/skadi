#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import CG "core:sys/darwin/CoreGraphics"

import SK "../spritekit"

Light :: struct {
	using node: Node,
}

light_raw :: proc(l: Light) -> ^SK.LightNode {
	return (^SK.LightNode)(l.raw)
}

light_create :: proc() -> Light {
	return Light{node = Node{raw = SK.LightNode.alloc()->init()}}
}

light_enabled :: proc(l: Light) -> bool {
	if l.raw == nil {
		return false
	}
	return light_raw(l)->isEnabled()
}

light_set_enabled :: proc(l: Light, enabled: bool) {
	if l.raw == nil {
		return
	}
	light_raw(l)->setEnabled(enabled)
}

light_color :: proc(l: Light) -> Color {
	if l.raw == nil {
		return COLOR_CLEAR
	}
	scoped_autoreleasepool()
	return color_from_ns(light_raw(l)->lightColor())
}

light_set_color :: proc(l: Light, color: Color) {
	if l.raw == nil {
		return
	}
	scoped_autoreleasepool()
	light_raw(l)->setLightColor(color_to_ns(color))
}

light_ambient_color :: proc(l: Light) -> Color {
	if l.raw == nil {
		return COLOR_CLEAR
	}
	scoped_autoreleasepool()
	return color_from_ns(light_raw(l)->ambientColor())
}

light_set_ambient_color :: proc(l: Light, color: Color) {
	if l.raw == nil {
		return
	}
	scoped_autoreleasepool()
	light_raw(l)->setAmbientColor(color_to_ns(color))
}

light_shadow_color :: proc(l: Light) -> Color {
	if l.raw == nil {
		return COLOR_CLEAR
	}
	scoped_autoreleasepool()
	return color_from_ns(light_raw(l)->shadowColor())
}

light_set_shadow_color :: proc(l: Light, color: Color) {
	if l.raw == nil {
		return
	}
	scoped_autoreleasepool()
	light_raw(l)->setShadowColor(color_to_ns(color))
}

light_falloff :: proc(l: Light) -> f64 {
	if l.raw == nil {
		return 0
	}
	return f64(light_raw(l)->falloff())
}

light_set_falloff :: proc(l: Light, falloff: f64) {
	if l.raw == nil {
		return
	}
	light_raw(l)->setFalloff(CG.Float(falloff))
}

light_category_mask :: proc(l: Light) -> u32 {
	if l.raw == nil {
		return 0
	}
	return light_raw(l)->categoryBitMask()
}

light_set_category_mask :: proc(l: Light, mask: u32) {
	if l.raw == nil {
		return
	}
	light_raw(l)->setCategoryBitMask(mask)
}
