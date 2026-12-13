#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKSpriteNode", objc_superclass = Node)
SpriteNode :: struct {
	using _: Node,
	using _: Warpable,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = SpriteNode, objc_selector = "spriteNodeWithTexture:size:", objc_name = "spriteNodeWithTexture_size", objc_is_class_method = true)
	SpriteNode_spriteNodeWithTexture_size :: proc(texture: ^Texture, size: CG.Size) -> instancetype ---

	@(objc_type = SpriteNode, objc_selector = "spriteNodeWithTexture:", objc_name = "spriteNodeWithTexture_", objc_is_class_method = true)
	SpriteNode_spriteNodeWithTexture_ :: proc(texture: ^Texture) -> instancetype ---

	@(objc_type = SpriteNode, objc_selector = "spriteNodeWithTexture:normalMap:", objc_name = "spriteNodeWithTexture_normalMap", objc_is_class_method = true)
	SpriteNode_spriteNodeWithTexture_normalMap :: proc(texture: ^Texture, normalMap: ^Texture) -> instancetype ---

	@(objc_type = SpriteNode, objc_selector = "spriteNodeWithImageNamed:", objc_name = "spriteNodeWithImageNamed_", objc_is_class_method = true)
	SpriteNode_spriteNodeWithImageNamed_ :: proc(name: ^NS.String) -> instancetype ---

	@(objc_type = SpriteNode, objc_selector = "spriteNodeWithImageNamed:normalMapped:", objc_name = "spriteNodeWithImageNamed_normalMapped", objc_is_class_method = true)
	SpriteNode_spriteNodeWithImageNamed_normalMapped :: proc(name: ^NS.String, generateNormalMap: bool) -> instancetype ---

	@(objc_type = SpriteNode, objc_selector = "spriteNodeWithColor:size:", objc_name = "spriteNodeWithColor", objc_is_class_method = true)
	SpriteNode_spriteNodeWithColor :: proc(color: ^Color, size: CG.Size) -> instancetype ---

	@(objc_type = SpriteNode, objc_selector = "initWithTexture:color:size:", objc_name = "initWithTexture_color_size")
	SpriteNode_initWithTexture_color_size :: proc(self: ^SpriteNode, texture: ^Texture, color: ^Color, size: CG.Size) -> instancetype ---

	@(objc_type = SpriteNode, objc_selector = "initWithTexture:", objc_name = "initWithTexture_")
	SpriteNode_initWithTexture_ :: proc(self: ^SpriteNode, texture: ^Texture) -> instancetype ---

	@(objc_type = SpriteNode, objc_selector = "initWithImageNamed:", objc_name = "initWithImageNamed")
	SpriteNode_initWithImageNamed :: proc(self: ^SpriteNode, name: ^NS.String) -> instancetype ---

	@(objc_type = SpriteNode, objc_selector = "initWithColor:size:", objc_name = "initWithColor")
	SpriteNode_initWithColor :: proc(self: ^SpriteNode, color: ^Color, size: CG.Size) -> instancetype ---

	@(objc_type = SpriteNode, objc_selector = "texture", objc_name = "texture")
	SpriteNode_texture :: proc(self: ^SpriteNode) -> ^Texture ---

	@(objc_type = SpriteNode, objc_selector = "setTexture:", objc_name = "setTexture")
	SpriteNode_setTexture :: proc(self: ^SpriteNode, texture: ^Texture) ---

	@(objc_type = SpriteNode, objc_selector = "normalTexture", objc_name = "normalTexture")
	SpriteNode_normalTexture :: proc(self: ^SpriteNode) -> ^Texture ---

	@(objc_type = SpriteNode, objc_selector = "setNormalTexture:", objc_name = "setNormalTexture")
	SpriteNode_setNormalTexture :: proc(self: ^SpriteNode, normalTexture: ^Texture) ---

	@(objc_type = SpriteNode, objc_selector = "lightingBitMask", objc_name = "lightingBitMask")
	SpriteNode_lightingBitMask :: proc(self: ^SpriteNode) -> u32 ---

	@(objc_type = SpriteNode, objc_selector = "setLightingBitMask:", objc_name = "setLightingBitMask")
	SpriteNode_setLightingBitMask :: proc(self: ^SpriteNode, lightingBitMask: u32) ---

	@(objc_type = SpriteNode, objc_selector = "shadowCastBitMask", objc_name = "shadowCastBitMask")
	SpriteNode_shadowCastBitMask :: proc(self: ^SpriteNode) -> u32 ---

	@(objc_type = SpriteNode, objc_selector = "setShadowCastBitMask:", objc_name = "setShadowCastBitMask")
	SpriteNode_setShadowCastBitMask :: proc(self: ^SpriteNode, shadowCastBitMask: u32) ---

	@(objc_type = SpriteNode, objc_selector = "shadowedBitMask", objc_name = "shadowedBitMask")
	SpriteNode_shadowedBitMask :: proc(self: ^SpriteNode) -> u32 ---

	@(objc_type = SpriteNode, objc_selector = "setShadowedBitMask:", objc_name = "setShadowedBitMask")
	SpriteNode_setShadowedBitMask :: proc(self: ^SpriteNode, shadowedBitMask: u32) ---

	@(objc_type = SpriteNode, objc_selector = "centerRect", objc_name = "centerRect")
	SpriteNode_centerRect :: proc(self: ^SpriteNode) -> CG.Rect ---

	@(objc_type = SpriteNode, objc_selector = "setCenterRect:", objc_name = "setCenterRect")
	SpriteNode_setCenterRect :: proc(self: ^SpriteNode, centerRect: CG.Rect) ---

	@(objc_type = SpriteNode, objc_selector = "colorBlendFactor", objc_name = "colorBlendFactor")
	SpriteNode_colorBlendFactor :: proc(self: ^SpriteNode) -> CG.Float ---

	@(objc_type = SpriteNode, objc_selector = "setColorBlendFactor:", objc_name = "setColorBlendFactor")
	SpriteNode_setColorBlendFactor :: proc(self: ^SpriteNode, colorBlendFactor: CG.Float) ---

	@(objc_type = SpriteNode, objc_selector = "color", objc_name = "color")
	SpriteNode_color :: proc(self: ^SpriteNode) -> ^Color ---

	@(objc_type = SpriteNode, objc_selector = "setColor:", objc_name = "setColor")
	SpriteNode_setColor :: proc(self: ^SpriteNode, color: ^Color) ---

	@(objc_type = SpriteNode, objc_selector = "blendMode", objc_name = "blendMode")
	SpriteNode_blendMode :: proc(self: ^SpriteNode) -> BlendMode ---

	@(objc_type = SpriteNode, objc_selector = "setBlendMode:", objc_name = "setBlendMode")
	SpriteNode_setBlendMode :: proc(self: ^SpriteNode, blendMode: BlendMode) ---

	@(objc_type = SpriteNode, objc_selector = "anchorPoint", objc_name = "anchorPoint")
	SpriteNode_anchorPoint :: proc(self: ^SpriteNode) -> CG.Point ---

	@(objc_type = SpriteNode, objc_selector = "setAnchorPoint:", objc_name = "setAnchorPoint")
	SpriteNode_setAnchorPoint :: proc(self: ^SpriteNode, anchorPoint: CG.Point) ---

	@(objc_type = SpriteNode, objc_selector = "size", objc_name = "size")
	SpriteNode_size :: proc(self: ^SpriteNode) -> CG.Size ---

	@(objc_type = SpriteNode, objc_selector = "setSize:", objc_name = "setSize")
	SpriteNode_setSize :: proc(self: ^SpriteNode, size: CG.Size) ---

	@(objc_type = SpriteNode, objc_selector = "scaleToSize:", objc_name = "scaleToSize")
	SpriteNode_scaleToSize :: proc(self: ^SpriteNode, size: CG.Size) ---

	@(objc_type = SpriteNode, objc_selector = "shader", objc_name = "shader")
	SpriteNode_shader :: proc(self: ^SpriteNode) -> ^Shader ---

	@(objc_type = SpriteNode, objc_selector = "setShader:", objc_name = "setShader")
	SpriteNode_setShader :: proc(self: ^SpriteNode, shader: ^Shader) ---

	@(objc_type = SpriteNode, objc_selector = "attributeValues", objc_name = "attributeValues")
	SpriteNode_attributeValues :: proc(self: ^SpriteNode) -> ^NS.Dictionary ---

	@(objc_type = SpriteNode, objc_selector = "setAttributeValues:", objc_name = "setAttributeValues")
	SpriteNode_setAttributeValues :: proc(self: ^SpriteNode, attributeValues: ^NS.Dictionary) ---

	@(objc_type = SpriteNode, objc_selector = "valueForAttributeNamed:", objc_name = "valueForAttributeNamed")
	SpriteNode_valueForAttributeNamed :: proc(self: ^SpriteNode, key: ^NS.String) -> ^AttributeValue ---

	@(objc_type = SpriteNode, objc_selector = "setValue:forAttributeNamed:", objc_name = "setValue")
	SpriteNode_setValue :: proc(self: ^SpriteNode, value: ^AttributeValue, key: ^NS.String) ---
}

@(objc_type = SpriteNode, objc_name = "spriteNodeWithTexture", objc_is_class_method = true)
SpriteNode_spriteNodeWithTexture :: proc {
	SpriteNode_spriteNodeWithTexture_size,
	SpriteNode_spriteNodeWithTexture_,
	SpriteNode_spriteNodeWithTexture_normalMap,
}

@(objc_type = SpriteNode, objc_name = "spriteNodeWithImageNamed", objc_is_class_method = true)
SpriteNode_spriteNodeWithImageNamed :: proc {
	SpriteNode_spriteNodeWithImageNamed_,
	SpriteNode_spriteNodeWithImageNamed_normalMapped,
}

@(objc_type = SpriteNode, objc_name = "initWithTexture")
SpriteNode_initWithTexture :: proc {
	SpriteNode_initWithTexture_color_size,
	SpriteNode_initWithTexture_,
}
