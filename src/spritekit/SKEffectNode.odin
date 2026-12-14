#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import NS "vendor:darwin/AppKit"

@(objc_class = "SKEffectNode", objc_superclass = Node)
EffectNode :: struct {
	using _: Node,
	using _: Warpable,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = EffectNode, objc_selector = "filter", objc_name = "filter")
	EffectNode_filter :: proc(self: ^EffectNode) -> ^NS.CIFilter ---

	@(objc_type = EffectNode, objc_selector = "setFilter:", objc_name = "setFilter")
	EffectNode_setFilter :: proc(self: ^EffectNode, filter: ^NS.CIFilter) ---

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

	@(objc_type = EffectNode, objc_selector = "shader", objc_name = "shader")
	EffectNode_shader :: proc(self: ^EffectNode) -> ^Shader ---

	@(objc_type = EffectNode, objc_selector = "setShader:", objc_name = "setShader")
	EffectNode_setShader :: proc(self: ^EffectNode, shader: ^Shader) ---

	@(objc_type = EffectNode, objc_selector = "attributeValues", objc_name = "attributeValues")
	EffectNode_attributeValues :: proc(self: ^EffectNode) -> ^NS.Dictionary ---

	@(objc_type = EffectNode, objc_selector = "setAttributeValues:", objc_name = "setAttributeValues")
	EffectNode_setAttributeValues :: proc(self: ^EffectNode, attributeValues: ^NS.Dictionary) ---

	@(objc_type = EffectNode, objc_selector = "valueForAttributeNamed:", objc_name = "valueForAttributeNamed")
	EffectNode_valueForAttributeNamed :: proc(self: ^EffectNode, key: ^NS.String) -> ^AttributeValue ---

	@(objc_type = EffectNode, objc_selector = "setValue:forAttributeNamed:", objc_name = "setValue")
	EffectNode_setValue :: proc(self: ^EffectNode, value: ^AttributeValue, key: ^NS.String) ---
}
