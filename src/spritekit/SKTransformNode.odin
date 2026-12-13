#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"

@(objc_class = "SKTransformNode", objc_superclass = Node)
TransformNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = TransformNode, objc_selector = "xRotation", objc_name = "xRotation")
	TransformNode_xRotation :: proc(self: ^TransformNode) -> CG.Float ---

	@(objc_type = TransformNode, objc_selector = "setXRotation:", objc_name = "setXRotation")
	TransformNode_setXRotation :: proc(self: ^TransformNode, xRotation: CG.Float) ---

	@(objc_type = TransformNode, objc_selector = "yRotation", objc_name = "yRotation")
	TransformNode_yRotation :: proc(self: ^TransformNode) -> CG.Float ---

	@(objc_type = TransformNode, objc_selector = "setYRotation:", objc_name = "setYRotation")
	TransformNode_setYRotation :: proc(self: ^TransformNode, yRotation: CG.Float) ---

	@(objc_type = TransformNode, objc_selector = "eulerAngles", objc_name = "eulerAngles")
	TransformNode_eulerAngles :: proc(self: ^TransformNode) -> vector_float3 ---

	@(objc_type = TransformNode, objc_selector = "setEulerAngles:", objc_name = "setEulerAngles")
	TransformNode_setEulerAngles :: proc(self: ^TransformNode, euler: vector_float3) ---

	@(objc_type = TransformNode, objc_selector = "rotationMatrix", objc_name = "rotationMatrix")
	TransformNode_rotationMatrix :: proc(self: ^TransformNode) -> matrix_float3x3 ---

	@(objc_type = TransformNode, objc_selector = "setRotationMatrix:", objc_name = "setRotationMatrix")
	TransformNode_setRotationMatrix :: proc(self: ^TransformNode, rotationMatrix: matrix_float3x3) ---

	@(objc_type = TransformNode, objc_selector = "quaternion", objc_name = "quaternion")
	TransformNode_quaternion :: proc(self: ^TransformNode) -> simd_quatf ---

	@(objc_type = TransformNode, objc_selector = "setQuaternion:", objc_name = "setQuaternion")
	TransformNode_setQuaternion :: proc(self: ^TransformNode, quaternion: simd_quatf) ---
}
