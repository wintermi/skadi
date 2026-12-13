#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

FieldForceEvaluator :: ^Objc_Block(
	proc "c" (
		position: vector_float3,
		velocity: vector_float3,
		mass: f32,
		charge: f32,
		deltaTime: NS.TimeInterval,
	) -> vector_float3,
)

@(objc_class = "SKFieldNode", objc_superclass = Node)
FieldNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = FieldNode, objc_selector = "region", objc_name = "region")
	FieldNode_region :: proc(self: ^FieldNode) -> ^Region ---

	@(objc_type = FieldNode, objc_selector = "setRegion:", objc_name = "setRegion")
	FieldNode_setRegion :: proc(self: ^FieldNode, region: ^Region) ---

	@(objc_type = FieldNode, objc_selector = "strength", objc_name = "strength")
	FieldNode_strength :: proc(self: ^FieldNode) -> f32 ---

	@(objc_type = FieldNode, objc_selector = "setStrength:", objc_name = "setStrength")
	FieldNode_setStrength :: proc(self: ^FieldNode, strength: f32) ---

	@(objc_type = FieldNode, objc_selector = "falloff", objc_name = "falloff")
	FieldNode_falloff :: proc(self: ^FieldNode) -> f32 ---

	@(objc_type = FieldNode, objc_selector = "setFalloff:", objc_name = "setFalloff")
	FieldNode_setFalloff :: proc(self: ^FieldNode, falloff: f32) ---

	@(objc_type = FieldNode, objc_selector = "minimumRadius", objc_name = "minimumRadius")
	FieldNode_minimumRadius :: proc(self: ^FieldNode) -> f32 ---

	@(objc_type = FieldNode, objc_selector = "setMinimumRadius:", objc_name = "setMinimumRadius")
	FieldNode_setMinimumRadius :: proc(self: ^FieldNode, minimumRadius: f32) ---

	@(objc_type = FieldNode, objc_selector = "isEnabled", objc_name = "isEnabled")
	FieldNode_isEnabled :: proc(self: ^FieldNode) -> bool ---

	@(objc_type = FieldNode, objc_selector = "setEnabled:", objc_name = "setEnabled")
	FieldNode_setEnabled :: proc(self: ^FieldNode, enabled: bool) ---

	@(objc_type = FieldNode, objc_selector = "isExclusive", objc_name = "isExclusive")
	FieldNode_isExclusive :: proc(self: ^FieldNode) -> bool ---

	@(objc_type = FieldNode, objc_selector = "setExclusive:", objc_name = "setExclusive")
	FieldNode_setExclusive :: proc(self: ^FieldNode, exclusive: bool) ---

	@(objc_type = FieldNode, objc_selector = "categoryBitMask", objc_name = "categoryBitMask")
	FieldNode_categoryBitMask :: proc(self: ^FieldNode) -> u32 ---

	@(objc_type = FieldNode, objc_selector = "setCategoryBitMask:", objc_name = "setCategoryBitMask")
	FieldNode_setCategoryBitMask :: proc(self: ^FieldNode, categoryBitMask: u32) ---

	@(objc_type = FieldNode, objc_selector = "direction", objc_name = "direction")
	FieldNode_direction :: proc(self: ^FieldNode) -> vector_float3 ---

	@(objc_type = FieldNode, objc_selector = "setDirection:", objc_name = "setDirection")
	FieldNode_setDirection :: proc(self: ^FieldNode, direction: vector_float3) ---

	@(objc_type = FieldNode, objc_selector = "smoothness", objc_name = "smoothness")
	FieldNode_smoothness :: proc(self: ^FieldNode) -> f32 ---

	@(objc_type = FieldNode, objc_selector = "setSmoothness:", objc_name = "setSmoothness")
	FieldNode_setSmoothness :: proc(self: ^FieldNode, smoothness: f32) ---

	@(objc_type = FieldNode, objc_selector = "animationSpeed", objc_name = "animationSpeed")
	FieldNode_animationSpeed :: proc(self: ^FieldNode) -> f32 ---

	@(objc_type = FieldNode, objc_selector = "setAnimationSpeed:", objc_name = "setAnimationSpeed")
	FieldNode_setAnimationSpeed :: proc(self: ^FieldNode, animationSpeed: f32) ---

	@(objc_type = FieldNode, objc_selector = "texture", objc_name = "texture")
	FieldNode_texture :: proc(self: ^FieldNode) -> ^Texture ---

	@(objc_type = FieldNode, objc_selector = "setTexture:", objc_name = "setTexture")
	FieldNode_setTexture :: proc(self: ^FieldNode, texture: ^Texture) ---

	@(objc_type = FieldNode, objc_selector = "dragField", objc_name = "dragField", objc_is_class_method = true)
	FieldNode_dragField :: proc() -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "vortexField", objc_name = "vortexField", objc_is_class_method = true)
	FieldNode_vortexField :: proc() -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "radialGravityField", objc_name = "radialGravityField", objc_is_class_method = true)
	FieldNode_radialGravityField :: proc() -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "linearGravityFieldWithVector:", objc_name = "linearGravityFieldWithVector", objc_is_class_method = true)
	FieldNode_linearGravityFieldWithVector :: proc(direction: vector_float3) -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "velocityFieldWithVector:", objc_name = "velocityFieldWithVector", objc_is_class_method = true)
	FieldNode_velocityFieldWithVector :: proc(direction: vector_float3) -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "velocityFieldWithTexture:", objc_name = "velocityFieldWithTexture", objc_is_class_method = true)
	FieldNode_velocityFieldWithTexture :: proc(velocityTexture: ^Texture) -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "noiseFieldWithSmoothness:animationSpeed:", objc_name = "noiseFieldWithSmoothness", objc_is_class_method = true)
	FieldNode_noiseFieldWithSmoothness :: proc(smoothness: CG.Float, speed: CG.Float) -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "turbulenceFieldWithSmoothness:animationSpeed:", objc_name = "turbulenceFieldWithSmoothness", objc_is_class_method = true)
	FieldNode_turbulenceFieldWithSmoothness :: proc(smoothness: CG.Float, speed: CG.Float) -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "springField", objc_name = "springField", objc_is_class_method = true)
	FieldNode_springField :: proc() -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "electricField", objc_name = "electricField", objc_is_class_method = true)
	FieldNode_electricField :: proc() -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "magneticField", objc_name = "magneticField", objc_is_class_method = true)
	FieldNode_magneticField :: proc() -> ^FieldNode ---

	@(objc_type = FieldNode, objc_selector = "customFieldWithEvaluationBlock:", objc_name = "customFieldWithEvaluationBlock", objc_is_class_method = true)
	FieldNode_customFieldWithEvaluationBlock :: proc(block: FieldForceEvaluator) -> ^FieldNode ---
}
