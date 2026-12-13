#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"

@(objc_class = "SKLightNode", objc_superclass = Node)
LightNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = LightNode, objc_selector = "isEnabled", objc_name = "isEnabled")
	LightNode_isEnabled :: proc(self: ^LightNode) -> bool ---

	@(objc_type = LightNode, objc_selector = "setEnabled:", objc_name = "setEnabled")
	LightNode_setEnabled :: proc(self: ^LightNode, enabled: bool) ---

	@(objc_type = LightNode, objc_selector = "lightColor", objc_name = "lightColor")
	LightNode_lightColor :: proc(self: ^LightNode) -> ^Color ---

	@(objc_type = LightNode, objc_selector = "setLightColor:", objc_name = "setLightColor")
	LightNode_setLightColor :: proc(self: ^LightNode, lightColor: ^Color) ---

	@(objc_type = LightNode, objc_selector = "ambientColor", objc_name = "ambientColor")
	LightNode_ambientColor :: proc(self: ^LightNode) -> ^Color ---

	@(objc_type = LightNode, objc_selector = "setAmbientColor:", objc_name = "setAmbientColor")
	LightNode_setAmbientColor :: proc(self: ^LightNode, ambientColor: ^Color) ---

	@(objc_type = LightNode, objc_selector = "shadowColor", objc_name = "shadowColor")
	LightNode_shadowColor :: proc(self: ^LightNode) -> ^Color ---

	@(objc_type = LightNode, objc_selector = "setShadowColor:", objc_name = "setShadowColor")
	LightNode_setShadowColor :: proc(self: ^LightNode, shadowColor: ^Color) ---

	@(objc_type = LightNode, objc_selector = "falloff", objc_name = "falloff")
	LightNode_falloff :: proc(self: ^LightNode) -> CG.Float ---

	@(objc_type = LightNode, objc_selector = "setFalloff:", objc_name = "setFalloff")
	LightNode_setFalloff :: proc(self: ^LightNode, falloff: CG.Float) ---

	@(objc_type = LightNode, objc_selector = "categoryBitMask", objc_name = "categoryBitMask")
	LightNode_categoryBitMask :: proc(self: ^LightNode) -> u32 ---

	@(objc_type = LightNode, objc_selector = "setCategoryBitMask:", objc_name = "setCategoryBitMask")
	LightNode_setCategoryBitMask :: proc(self: ^LightNode, categoryBitMask: u32) ---
}
