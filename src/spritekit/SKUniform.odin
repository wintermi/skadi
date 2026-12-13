#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import NS "vendor:darwin/AppKit"

UniformType :: enum NS.Integer {
	None         = 0,
	Float        = 1,
	FloatVector2 = 2,
	FloatVector3 = 3,
	FloatVector4 = 4,
	FloatMatrix2 = 5,
	FloatMatrix3 = 6,
	FloatMatrix4 = 7,
	Texture      = 8,
}

@(objc_class = "SKUniform", objc_superclass = NS.Object)
Uniform :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Uniform, objc_selector = "uniformWithName:", objc_name = "uniformWithName_", objc_is_class_method = true)
	Uniform_uniformWithName_ :: proc(name: ^NS.String) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "uniformWithName:texture:", objc_name = "uniformWithName_texture", objc_is_class_method = true)
	Uniform_uniformWithName_texture :: proc(name: ^NS.String, texture: ^Texture) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "uniformWithName:float:", objc_name = "uniformWithName_float", objc_is_class_method = true)
	Uniform_uniformWithName_float :: proc(name: ^NS.String, value: f32) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "uniformWithName:vectorFloat2:", objc_name = "uniformWithName_vectorFloat2", objc_is_class_method = true)
	Uniform_uniformWithName_vectorFloat2 :: proc(name: ^NS.String, value: vector_float2) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "uniformWithName:vectorFloat3:", objc_name = "uniformWithName_vectorFloat3", objc_is_class_method = true)
	Uniform_uniformWithName_vectorFloat3 :: proc(name: ^NS.String, value: vector_float3) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "uniformWithName:vectorFloat4:", objc_name = "uniformWithName_vectorFloat4", objc_is_class_method = true)
	Uniform_uniformWithName_vectorFloat4 :: proc(name: ^NS.String, value: vector_float4) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "uniformWithName:matrixFloat2x2:", objc_name = "uniformWithName_matrixFloat2x2", objc_is_class_method = true)
	Uniform_uniformWithName_matrixFloat2x2 :: proc(name: ^NS.String, value: matrix_float2x2) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "uniformWithName:matrixFloat3x3:", objc_name = "uniformWithName_matrixFloat3x3", objc_is_class_method = true)
	Uniform_uniformWithName_matrixFloat3x3 :: proc(name: ^NS.String, value: matrix_float3x3) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "uniformWithName:matrixFloat4x4:", objc_name = "uniformWithName_matrixFloat4x4", objc_is_class_method = true)
	Uniform_uniformWithName_matrixFloat4x4 :: proc(name: ^NS.String, value: matrix_float4x4) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "initWithName:", objc_name = "initWithName_")
	Uniform_initWithName_ :: proc(self: ^Uniform, name: ^NS.String) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "initWithName:texture:", objc_name = "initWithName_texture")
	Uniform_initWithName_texture :: proc(self: ^Uniform, name: ^NS.String, texture: ^Texture) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "initWithName:float:", objc_name = "initWithName_float")
	Uniform_initWithName_float :: proc(self: ^Uniform, name: ^NS.String, value: f32) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "initWithName:vectorFloat2:", objc_name = "initWithName_vectorFloat2")
	Uniform_initWithName_vectorFloat2 :: proc(self: ^Uniform, name: ^NS.String, value: vector_float2) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "initWithName:vectorFloat3:", objc_name = "initWithName_vectorFloat3")
	Uniform_initWithName_vectorFloat3 :: proc(self: ^Uniform, name: ^NS.String, value: vector_float3) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "initWithName:vectorFloat4:", objc_name = "initWithName_vectorFloat4")
	Uniform_initWithName_vectorFloat4 :: proc(self: ^Uniform, name: ^NS.String, value: vector_float4) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "initWithName:matrixFloat2x2:", objc_name = "initWithName_matrixFloat2x2")
	Uniform_initWithName_matrixFloat2x2 :: proc(self: ^Uniform, name: ^NS.String, value: matrix_float2x2) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "initWithName:matrixFloat3x3:", objc_name = "initWithName_matrixFloat3x3")
	Uniform_initWithName_matrixFloat3x3 :: proc(self: ^Uniform, name: ^NS.String, value: matrix_float3x3) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "initWithName:matrixFloat4x4:", objc_name = "initWithName_matrixFloat4x4")
	Uniform_initWithName_matrixFloat4x4 :: proc(self: ^Uniform, name: ^NS.String, value: matrix_float4x4) -> instancetype ---

	@(objc_type = Uniform, objc_selector = "name", objc_name = "name")
	Uniform_name :: proc(self: ^Uniform) -> ^NS.String ---

	@(objc_type = Uniform, objc_selector = "uniformType", objc_name = "uniformType")
	Uniform_uniformType :: proc(self: ^Uniform) -> UniformType ---

	@(objc_type = Uniform, objc_selector = "textureValue", objc_name = "textureValue")
	Uniform_textureValue :: proc(self: ^Uniform) -> ^Texture ---

	@(objc_type = Uniform, objc_selector = "setTextureValue:", objc_name = "setTextureValue")
	Uniform_setTextureValue :: proc(self: ^Uniform, textureValue: ^Texture) ---

	@(objc_type = Uniform, objc_selector = "floatValue", objc_name = "floatValue")
	Uniform_floatValue :: proc(self: ^Uniform) -> f32 ---

	@(objc_type = Uniform, objc_selector = "setFloatValue:", objc_name = "setFloatValue")
	Uniform_setFloatValue :: proc(self: ^Uniform, floatValue: f32) ---

	@(objc_type = Uniform, objc_selector = "vectorFloat2Value", objc_name = "vectorFloat2Value")
	Uniform_vectorFloat2Value :: proc(self: ^Uniform) -> vector_float2 ---

	@(objc_type = Uniform, objc_selector = "setVectorFloat2Value:", objc_name = "setVectorFloat2Value")
	Uniform_setVectorFloat2Value :: proc(self: ^Uniform, vectorFloat2Value: vector_float2) ---

	@(objc_type = Uniform, objc_selector = "vectorFloat3Value", objc_name = "vectorFloat3Value")
	Uniform_vectorFloat3Value :: proc(self: ^Uniform) -> vector_float3 ---

	@(objc_type = Uniform, objc_selector = "setVectorFloat3Value:", objc_name = "setVectorFloat3Value")
	Uniform_setVectorFloat3Value :: proc(self: ^Uniform, vectorFloat3Value: vector_float3) ---

	@(objc_type = Uniform, objc_selector = "vectorFloat4Value", objc_name = "vectorFloat4Value")
	Uniform_vectorFloat4Value :: proc(self: ^Uniform) -> vector_float4 ---

	@(objc_type = Uniform, objc_selector = "setVectorFloat4Value:", objc_name = "setVectorFloat4Value")
	Uniform_setVectorFloat4Value :: proc(self: ^Uniform, vectorFloat4Value: vector_float4) ---

	@(objc_type = Uniform, objc_selector = "matrixFloat2x2Value", objc_name = "matrixFloat2x2Value")
	Uniform_matrixFloat2x2Value :: proc(self: ^Uniform) -> matrix_float2x2 ---

	@(objc_type = Uniform, objc_selector = "setMatrixFloat2x2Value:", objc_name = "setMatrixFloat2x2Value")
	Uniform_setMatrixFloat2x2Value :: proc(self: ^Uniform, matrixFloat2x2Value: matrix_float2x2) ---

	@(objc_type = Uniform, objc_selector = "matrixFloat3x3Value", objc_name = "matrixFloat3x3Value")
	Uniform_matrixFloat3x3Value :: proc(self: ^Uniform) -> matrix_float3x3 ---

	@(objc_type = Uniform, objc_selector = "setMatrixFloat3x3Value:", objc_name = "setMatrixFloat3x3Value")
	Uniform_setMatrixFloat3x3Value :: proc(self: ^Uniform, matrixFloat3x3Value: matrix_float3x3) ---

	@(objc_type = Uniform, objc_selector = "matrixFloat4x4Value", objc_name = "matrixFloat4x4Value")
	Uniform_matrixFloat4x4Value :: proc(self: ^Uniform) -> matrix_float4x4 ---

	@(objc_type = Uniform, objc_selector = "setMatrixFloat4x4Value:", objc_name = "setMatrixFloat4x4Value")
	Uniform_setMatrixFloat4x4Value :: proc(self: ^Uniform, matrixFloat4x4Value: matrix_float4x4) ---
}
