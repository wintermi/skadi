#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import NS "vendor:darwin/AppKit"

AttributeType :: enum NS.Integer {
	None             = 0,
	Float            = 1,
	VectorFloat2     = 2,
	VectorFloat3     = 3,
	VectorFloat4     = 4,
	HalfFloat        = 5,
	VectorHalfFloat2 = 6,
	VectorHalfFloat3 = 7,
	VectorHalfFloat4 = 8,
}

@(objc_class = "SKAttribute", objc_superclass = NS.Object)
Attribute :: struct {
	using _: NS.Object,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Attribute, objc_selector = "attributeWithName:type:", objc_name = "attributeWithName", objc_is_class_method = true)
	Attribute_attributeWithName :: proc(name: ^NS.String, type: AttributeType) -> instancetype ---

	@(objc_type = Attribute, objc_selector = "initWithName:type:", objc_name = "initWithName")
	Attribute_initWithName :: proc(self: ^Attribute, name: ^NS.String, type: AttributeType) -> instancetype ---

	@(objc_type = Attribute, objc_selector = "name", objc_name = "name")
	Attribute_name :: proc(self: ^Attribute) -> ^NS.String ---

	@(objc_type = Attribute, objc_selector = "type", objc_name = "type")
	Attribute_type :: proc(self: ^Attribute) -> AttributeType ---
}

@(objc_class = "SKAttributeValue", objc_superclass = NS.Object)
AttributeValue :: struct {
	using _: NS.Object,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = AttributeValue, objc_selector = "valueWithFloat:", objc_name = "valueWithFloat", objc_is_class_method = true)
	AttributeValue_valueWithFloat :: proc(value: f32) -> instancetype ---

	@(objc_type = AttributeValue, objc_selector = "valueWithVectorFloat2:", objc_name = "valueWithVectorFloat2", objc_is_class_method = true)
	AttributeValue_valueWithVectorFloat2 :: proc(value: vector_float2) -> instancetype ---

	@(objc_type = AttributeValue, objc_selector = "valueWithVectorFloat3:", objc_name = "valueWithVectorFloat3", objc_is_class_method = true)
	AttributeValue_valueWithVectorFloat3 :: proc(value: vector_float3) -> instancetype ---

	@(objc_type = AttributeValue, objc_selector = "valueWithVectorFloat4:", objc_name = "valueWithVectorFloat4", objc_is_class_method = true)
	AttributeValue_valueWithVectorFloat4 :: proc(value: vector_float4) -> instancetype ---

	@(objc_type = AttributeValue, objc_selector = "init", objc_name = "init")
	AttributeValue_init :: proc(self: ^AttributeValue) -> instancetype ---

	@(objc_type = AttributeValue, objc_selector = "floatValue", objc_name = "floatValue")
	AttributeValue_floatValue :: proc(self: ^AttributeValue) -> f32 ---

	@(objc_type = AttributeValue, objc_selector = "setFloatValue:", objc_name = "setFloatValue")
	AttributeValue_setFloatValue :: proc(self: ^AttributeValue, floatValue: f32) ---

	@(objc_type = AttributeValue, objc_selector = "vectorFloat2Value", objc_name = "vectorFloat2Value")
	AttributeValue_vectorFloat2Value :: proc(self: ^AttributeValue) -> vector_float2 ---

	@(objc_type = AttributeValue, objc_selector = "setVectorFloat2Value:", objc_name = "setVectorFloat2Value")
	AttributeValue_setVectorFloat2Value :: proc(self: ^AttributeValue, vectorFloat2Value: vector_float2) ---

	@(objc_type = AttributeValue, objc_selector = "vectorFloat3Value", objc_name = "vectorFloat3Value")
	AttributeValue_vectorFloat3Value :: proc(self: ^AttributeValue) -> vector_float3 ---

	@(objc_type = AttributeValue, objc_selector = "setVectorFloat3Value:", objc_name = "setVectorFloat3Value")
	AttributeValue_setVectorFloat3Value :: proc(self: ^AttributeValue, vectorFloat3Value: vector_float3) ---

	@(objc_type = AttributeValue, objc_selector = "vectorFloat4Value", objc_name = "vectorFloat4Value")
	AttributeValue_vectorFloat4Value :: proc(self: ^AttributeValue) -> vector_float4 ---

	@(objc_type = AttributeValue, objc_selector = "setVectorFloat4Value:", objc_name = "setVectorFloat4Value")
	AttributeValue_setVectorFloat4Value :: proc(self: ^AttributeValue, vectorFloat4Value: vector_float4) ---
}
