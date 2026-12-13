#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import NS "vendor:darwin/AppKit"

@(objc_class = "SKShader", objc_superclass = NS.Object)
Shader :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Shader, objc_selector = "initWithSource:", objc_name = "initWithSource_")
	Shader_initWithSource_ :: proc(self: ^Shader, source: ^NS.String) -> instancetype ---

	@(objc_type = Shader, objc_selector = "initWithSource:uniforms:", objc_name = "initWithSource_uniforms")
	Shader_initWithSource_uniforms :: proc(self: ^Shader, source: ^NS.String, uniforms: ^NS.Array) -> instancetype ---

	@(objc_type = Shader, objc_selector = "shader", objc_name = "shader", objc_is_class_method = true)
	Shader_shader :: proc() -> instancetype ---

	@(objc_type = Shader, objc_selector = "shaderWithSource:", objc_name = "shaderWithSource_", objc_is_class_method = true)
	Shader_shaderWithSource_ :: proc(source: ^NS.String) -> instancetype ---

	@(objc_type = Shader, objc_selector = "shaderWithSource:uniforms:", objc_name = "shaderWithSource_uniforms", objc_is_class_method = true)
	Shader_shaderWithSource_uniforms :: proc(source: ^NS.String, uniforms: ^NS.Array) -> instancetype ---

	@(objc_type = Shader, objc_selector = "shaderWithFileNamed:", objc_name = "shaderWithFileNamed", objc_is_class_method = true)
	Shader_shaderWithFileNamed :: proc(name: ^NS.String) -> instancetype ---

	@(objc_type = Shader, objc_selector = "source", objc_name = "source")
	Shader_source :: proc(self: ^Shader) -> ^NS.String ---

	@(objc_type = Shader, objc_selector = "setSource:", objc_name = "setSource")
	Shader_setSource :: proc(self: ^Shader, source: ^NS.String) ---

	@(objc_type = Shader, objc_selector = "uniforms", objc_name = "uniforms")
	Shader_uniforms :: proc(self: ^Shader) -> ^NS.Array ---

	@(objc_type = Shader, objc_selector = "setUniforms:", objc_name = "setUniforms")
	Shader_setUniforms :: proc(self: ^Shader, uniforms: ^NS.Array) ---

	@(objc_type = Shader, objc_selector = "addUniform:", objc_name = "addUniform")
	Shader_addUniform :: proc(self: ^Shader, uniform: ^Uniform) ---

	@(objc_type = Shader, objc_selector = "uniformNamed:", objc_name = "uniformNamed")
	Shader_uniformNamed :: proc(self: ^Shader, name: ^NS.String) -> ^Uniform ---

	@(objc_type = Shader, objc_selector = "removeUniformNamed:", objc_name = "removeUniformNamed")
	Shader_removeUniformNamed :: proc(self: ^Shader, name: ^NS.String) ---

	@(objc_type = Shader, objc_selector = "attributes", objc_name = "attributes")
	Shader_attributes :: proc(self: ^Shader) -> ^NS.Array ---

	@(objc_type = Shader, objc_selector = "setAttributes:", objc_name = "setAttributes")
	Shader_setAttributes :: proc(self: ^Shader, attributes: ^NS.Array) ---
}

@(objc_type = Shader, objc_name = "initWithSource")
Shader_initWithSource :: proc {
	Shader_initWithSource_,
	Shader_initWithSource_uniforms,
}

@(objc_type = Shader, objc_name = "shaderWithSource", objc_is_class_method = true)
Shader_shaderWithSource :: proc {
	Shader_shaderWithSource_,
	Shader_shaderWithSource_uniforms,
}
