#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

@(objc_class = "SKEffectNode", objc_superclass = Node)
EffectNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = EffectNode, objc_selector = "shouldCenterFilter", objc_name = "shouldCenterFilter")
	EffectNode_shouldCenterFilter :: proc(self: ^EffectNode) -> bool ---

	@(objc_type = EffectNode, objc_selector = "setShouldCenterFilter:", objc_name = "setShouldCenterFilter")
	EffectNode_setShouldCenterFilter :: proc(self: ^EffectNode, shouldCenterFilter: bool) ---

	@(objc_type = EffectNode, objc_selector = "shouldEnableEffects", objc_name = "shouldEnableEffects")
	EffectNode_shouldEnableEffects :: proc(self: ^EffectNode) -> bool ---

	@(objc_type = EffectNode, objc_selector = "setShouldEnableEffects:", objc_name = "setShouldEnableEffects")
	EffectNode_setShouldEnableEffects :: proc(self: ^EffectNode, shouldEnableEffects: bool) ---

	@(objc_type = EffectNode, objc_selector = "shouldRasterize", objc_name = "shouldRasterize")
	EffectNode_shouldRasterize :: proc(self: ^EffectNode) -> bool ---

	@(objc_type = EffectNode, objc_selector = "setShouldRasterize:", objc_name = "setShouldRasterize")
	EffectNode_setShouldRasterize :: proc(self: ^EffectNode, shouldRasterize: bool) ---

	@(objc_type = EffectNode, objc_selector = "blendMode", objc_name = "blendMode")
	EffectNode_blendMode :: proc(self: ^EffectNode) -> BlendMode ---

	@(objc_type = EffectNode, objc_selector = "setBlendMode:", objc_name = "setBlendMode")
	EffectNode_setBlendMode :: proc(self: ^EffectNode, blendMode: BlendMode) ---
}
