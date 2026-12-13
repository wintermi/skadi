#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import NS "vendor:darwin/AppKit"

@(objc_class = "SKTextureAtlas", objc_superclass = NS.Object)
TextureAtlas :: struct {
	using _: NS.Object,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = TextureAtlas, objc_selector = "atlasNamed:", objc_name = "atlasNamed", objc_is_class_method = true)
	TextureAtlas_atlasNamed :: proc(name: ^NS.String) -> instancetype ---

	@(objc_type = TextureAtlas, objc_selector = "atlasWithDictionary:", objc_name = "atlasWithDictionary", objc_is_class_method = true)
	TextureAtlas_atlasWithDictionary :: proc(properties: ^NS.Dictionary) -> instancetype ---

	@(objc_type = TextureAtlas, objc_selector = "textureNamed:", objc_name = "textureNamed")
	TextureAtlas_textureNamed :: proc(self: ^TextureAtlas, name: ^NS.String) -> ^Texture ---

	@(objc_type = TextureAtlas, objc_selector = "preloadTextureAtlases:withCompletionHandler:", objc_name = "preloadTextureAtlases", objc_is_class_method = true)
	TextureAtlas_preloadTextureAtlases :: proc(textureAtlases: ^NS.Array, completionHandler: ^Objc_Block(proc "c" ())) ---

	@(objc_type = TextureAtlas, objc_selector = "preloadTextureAtlasesNamed:withCompletionHandler:", objc_name = "preloadTextureAtlasesNamed", objc_is_class_method = true)
	TextureAtlas_preloadTextureAtlasesNamed :: proc(atlasNames: ^NS.Array, completionHandler: ^Objc_Block(proc "c" (error: ^NS.Error, foundAtlases: ^NS.Array))) ---

	@(objc_type = TextureAtlas, objc_selector = "preloadWithCompletionHandler:", objc_name = "preloadWithCompletionHandler")
	TextureAtlas_preloadWithCompletionHandler :: proc(self: ^TextureAtlas, completionHandler: ^Objc_Block(proc "c" ())) ---

	@(objc_type = TextureAtlas, objc_selector = "textureNames", objc_name = "textureNames")
	TextureAtlas_textureNames :: proc(self: ^TextureAtlas) -> ^NS.Array ---
}
