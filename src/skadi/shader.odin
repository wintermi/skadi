#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "core:simd"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Uniform_Type :: SK.UniformType
Attribute_Type :: SK.AttributeType

// ===================================================================
// Uniform
// ===================================================================

Uniform :: struct {
	raw: ^SK.Uniform,
}

#assert(size_of(Uniform) == size_of(NS.id))

uniform_create_float :: proc(name: string, value: f32) -> (u: Uniform, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.Uniform.alloc()->initWithName_float(ns, value)
	if raw == nil {
		return {}, false
	}
	return Uniform{raw = raw}, true
}

uniform_create_vec2 :: proc(name: string, value: [2]f32) -> (u: Uniform, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.Uniform.alloc()->initWithName_vectorFloat2(ns, SK.vector_float2{value.x, value.y})
	if raw == nil {
		return {}, false
	}
	return Uniform{raw = raw}, true
}

uniform_create_vec3 :: proc(name: string, value: [3]f32) -> (u: Uniform, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.Uniform.alloc()->initWithName_vectorFloat3(
	ns,
	SK.vector_float3{value.x, value.y, value.z, 0},
	)
	if raw == nil {
		return {}, false
	}
	return Uniform{raw = raw}, true
}

uniform_create_vec4 :: proc(name: string, value: [4]f32) -> (u: Uniform, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.Uniform.alloc()->initWithName_vectorFloat4(
	ns,
	SK.vector_float4{value.x, value.y, value.z, value.w},
	)
	if raw == nil {
		return {}, false
	}
	return Uniform{raw = raw}, true
}

uniform_create_color :: proc(name: string, color: Color) -> (u: Uniform, ok: bool) {
	return uniform_create_vec4(
		name,
		[4]f32{f32(color.r), f32(color.g), f32(color.b), f32(color.a)},
	)
}

uniform_create_mat4 :: proc(name: string, columns: [4][4]f32) -> (u: Uniform, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	mat := SK.matrix_float4x4 {
		columns = {
			SK.vector_float4{columns[0][0], columns[0][1], columns[0][2], columns[0][3]},
			SK.vector_float4{columns[1][0], columns[1][1], columns[1][2], columns[1][3]},
			SK.vector_float4{columns[2][0], columns[2][1], columns[2][2], columns[2][3]},
			SK.vector_float4{columns[3][0], columns[3][1], columns[3][2], columns[3][3]},
		},
	}
	raw := SK.Uniform.alloc()->initWithName_matrixFloat4x4(ns, mat)
	if raw == nil {
		return {}, false
	}
	return Uniform{raw = raw}, true
}

uniform_create_texture :: proc(name: string, tex: Texture) -> (u: Uniform, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.Uniform.alloc()->initWithName_texture(ns, tex.raw)
	if raw == nil {
		return {}, false
	}
	return Uniform{raw = raw}, true
}

uniform_retain :: proc(u: Uniform) -> Uniform {
	if u.raw != nil {
		u.raw->retain()
	}
	return u
}

uniform_destroy :: proc(u: ^Uniform) {
	if u != nil && u.raw != nil {
		u.raw->release()
		u.raw = nil
	}
}

uniform_name :: proc(u: Uniform, allocator := context.temp_allocator) -> string {
	if u.raw == nil {
		return ""
	}
	return odin_string_from_ns(u.raw->name(), allocator)
}

uniform_type :: proc(u: Uniform) -> Uniform_Type {
	if u.raw == nil {
		return .None
	}
	return u.raw->uniformType()
}

uniform_float :: proc(u: Uniform) -> f32 {
	if u.raw == nil {
		return 0
	}
	return u.raw->floatValue()
}

uniform_set_float :: proc(u: Uniform, value: f32) {
	if u.raw == nil {
		return
	}
	u.raw->setFloatValue(value)
}

uniform_vec2 :: proc(u: Uniform) -> [2]f32 {
	if u.raw == nil {
		return {}
	}
	v := u.raw->vectorFloat2Value()
	return [2]f32{simd.extract(v, 0), simd.extract(v, 1)}
}

uniform_set_vec2 :: proc(u: Uniform, value: [2]f32) {
	if u.raw == nil {
		return
	}
	u.raw->setVectorFloat2Value(SK.vector_float2{value.x, value.y})
}

uniform_vec3 :: proc(u: Uniform) -> [3]f32 {
	if u.raw == nil {
		return {}
	}
	v := u.raw->vectorFloat3Value()
	return [3]f32{simd.extract(v, 0), simd.extract(v, 1), simd.extract(v, 2)}
}

uniform_set_vec3 :: proc(u: Uniform, value: [3]f32) {
	if u.raw == nil {
		return
	}
	u.raw->setVectorFloat3Value(SK.vector_float3{value.x, value.y, value.z, 0})
}

uniform_vec4 :: proc(u: Uniform) -> [4]f32 {
	if u.raw == nil {
		return {}
	}
	v := u.raw->vectorFloat4Value()
	return [4]f32{simd.extract(v, 0), simd.extract(v, 1), simd.extract(v, 2), simd.extract(v, 3)}
}

uniform_set_vec4 :: proc(u: Uniform, value: [4]f32) {
	if u.raw == nil {
		return
	}
	u.raw->setVectorFloat4Value(SK.vector_float4{value.x, value.y, value.z, value.w})
}

uniform_set_texture :: proc(u: Uniform, tex: Texture) {
	if u.raw == nil {
		return
	}
	u.raw->setTextureValue(tex.raw)
}

// ===================================================================
// Attribute & Attribute_Value
// ===================================================================

Attribute :: struct {
	raw: ^SK.Attribute,
}

#assert(size_of(Attribute) == size_of(NS.id))

Attribute_Value :: struct {
	raw: ^SK.AttributeValue,
}

attribute_create :: proc(name: string, kind: Attribute_Type) -> (a: Attribute, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.Attribute.alloc()->initWithName(ns, kind)
	if raw == nil {
		return {}, false
	}
	return Attribute{raw = raw}, true
}

attribute_destroy :: proc(a: ^Attribute) {
	if a != nil && a.raw != nil {
		a.raw->release()
		a.raw = nil
	}
}

attribute_value_create_float :: proc(value: f32) -> Attribute_Value {
	scoped_autoreleasepool()
	raw := SK.AttributeValue.valueWithFloat(value)
	if raw != nil {
		raw->retain()
	}
	return Attribute_Value{raw = raw}
}

attribute_value_create_vec2 :: proc(value: [2]f32) -> Attribute_Value {
	scoped_autoreleasepool()
	raw := SK.AttributeValue.valueWithVectorFloat2(SK.vector_float2{value.x, value.y})
	if raw != nil {
		raw->retain()
	}
	return Attribute_Value{raw = raw}
}

attribute_value_create_vec3 :: proc(value: [3]f32) -> Attribute_Value {
	scoped_autoreleasepool()
	raw := SK.AttributeValue.valueWithVectorFloat3(SK.vector_float3{value.x, value.y, value.z, 0})
	if raw != nil {
		raw->retain()
	}
	return Attribute_Value{raw = raw}
}

attribute_value_create_vec4 :: proc(value: [4]f32) -> Attribute_Value {
	scoped_autoreleasepool()
	raw := SK.AttributeValue.valueWithVectorFloat4(
		SK.vector_float4{value.x, value.y, value.z, value.w},
	)
	if raw != nil {
		raw->retain()
	}
	return Attribute_Value{raw = raw}
}

attribute_value_destroy :: proc(v: ^Attribute_Value) {
	if v != nil && v.raw != nil {
		v.raw->release()
		v.raw = nil
	}
}

// ===================================================================
// Shader
// ===================================================================

Shader :: struct {
	raw: ^SK.Shader,
}

shader_create :: proc(source: string, uniforms: []Uniform = nil) -> (sh: Shader, ok: bool) {
	if len(source) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	ns := ns_string_from_odin(source)
	defer ns->release()

	raw: ^SK.Shader
	if arr := uniforms_to_ns_array(uniforms); arr != nil {
		raw = SK.Shader.alloc()->initWithSource(ns, arr)
	} else {
		raw = SK.Shader.alloc()->initWithSource(ns)
	}
	if raw == nil {
		return {}, false
	}
	return Shader{raw = raw}, true
}

shader_create_file :: proc(name: string) -> (sh: Shader, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.Shader.shaderWithFileNamed(ns)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Shader{raw = raw}, true
}

shader_retain :: proc(sh: Shader) -> Shader {
	if sh.raw != nil {
		sh.raw->retain()
	}
	return sh
}

shader_destroy :: proc(sh: ^Shader) {
	if sh != nil && sh.raw != nil {
		sh.raw->release()
		sh.raw = nil
	}
}

shader_source :: proc(sh: Shader, allocator := context.temp_allocator) -> string {
	if sh.raw == nil {
		return ""
	}
	return odin_string_from_ns(sh.raw->source(), allocator)
}

shader_set_source :: proc(sh: Shader, source: string) {
	if sh.raw == nil {
		return
	}
	ns := ns_string_from_odin(source)
	defer ns->release()
	sh.raw->setSource(ns)
}

shader_add_uniform :: proc(sh: Shader, u: Uniform) {
	if sh.raw == nil || u.raw == nil {
		return
	}
	sh.raw->addUniform(u.raw)
}

shader_uniform_by_name :: proc(sh: Shader, name: string) -> (u: Uniform, ok: bool) {
	if sh.raw == nil || len(name) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := sh.raw->uniformNamed(ns)
	if raw == nil {
		return {}, false
	}
	return Uniform{raw = raw}, true
}

shader_remove_uniform :: proc(sh: Shader, name: string) {
	if sh.raw == nil || len(name) == 0 {
		return
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	sh.raw->removeUniformNamed(ns)
}

shader_set_attributes :: proc(sh: Shader, attrs: []Attribute) {
	if sh.raw == nil {
		return
	}
	scoped_autoreleasepool()
	arr := attributes_to_ns_array(attrs)
	if arr == nil {
		sh.raw->setAttributes(NS.Array.array())
		return
	}
	sh.raw->setAttributes(arr)
}

@(private = "file")
uniforms_to_ns_array :: proc(uniforms: []Uniform) -> ^NS.Array {
	if len(uniforms) == 0 {
		return nil
	}
	has_nil := false
	for u in uniforms {
		if u.raw == nil {
			has_nil = true
			break
		}
	}
	if !has_nil {
		return NS.Array.arrayWithObjects((^NS.id)(raw_data(uniforms)), NS.UInteger(len(uniforms)))
	}
	filtered := make([dynamic]NS.id, 0, len(uniforms), context.temp_allocator)
	for u in uniforms {
		if u.raw != nil {
			append(&filtered, (NS.id)(u.raw))
		}
	}
	if len(filtered) == 0 {
		return nil
	}
	return NS.Array.arrayWithObjects(raw_data(filtered), NS.UInteger(len(filtered)))
}

@(private = "file")
attributes_to_ns_array :: proc(attrs: []Attribute) -> ^NS.Array {
	if len(attrs) == 0 {
		return nil
	}
	has_nil := false
	for a in attrs {
		if a.raw == nil {
			has_nil = true
			break
		}
	}
	if !has_nil {
		return NS.Array.arrayWithObjects((^NS.id)(raw_data(attrs)), NS.UInteger(len(attrs)))
	}
	filtered := make([dynamic]NS.id, 0, len(attrs), context.temp_allocator)
	for a in attrs {
		if a.raw != nil {
			append(&filtered, (NS.id)(a.raw))
		}
	}
	if len(filtered) == 0 {
		return nil
	}
	return NS.Array.arrayWithObjects(raw_data(filtered), NS.UInteger(len(filtered)))
}
