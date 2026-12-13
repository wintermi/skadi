#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import cffi "core:c"
import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

TextureFilteringMode :: enum NS.Integer {
	Nearest = 0,
	Linear  = 1,
}

@(objc_class = "SKTexture", objc_superclass = NS.Object)
Texture :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Texture, objc_selector = "textureWithImageNamed:", objc_name = "textureWithImageNamed", objc_is_class_method = true)
	Texture_textureWithImageNamed :: proc(name: ^NS.String) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureWithRect:inTexture:", objc_name = "textureWithRect", objc_is_class_method = true)
	Texture_textureWithRect :: proc(rect: CG.Rect, texture: ^Texture) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureVectorNoiseWithSmoothness:size:", objc_name = "textureVectorNoiseWithSmoothness", objc_is_class_method = true)
	Texture_textureVectorNoiseWithSmoothness :: proc(smoothness: CG.Float, size: CG.Size) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureNoiseWithSmoothness:size:grayscale:", objc_name = "textureNoiseWithSmoothness", objc_is_class_method = true)
	Texture_textureNoiseWithSmoothness :: proc(smoothness: CG.Float, size: CG.Size, grayscale: bool) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureWithCGImage:", objc_name = "textureWithCGImage", objc_is_class_method = true)
	Texture_textureWithCGImage :: proc(image: CG.ImageRef) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureWithImage:", objc_name = "textureWithImage", objc_is_class_method = true)
	Texture_textureWithImage :: proc(image: ^NS.Image) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureWithData:size:", objc_name = "textureWithData_size", objc_is_class_method = true)
	Texture_textureWithData_size :: proc(pixelData: ^NS.Data, size: CG.Size) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureWithData:size:flipped:", objc_name = "textureWithData_size_flipped", objc_is_class_method = true)
	Texture_textureWithData_size_flipped :: proc(pixelData: ^NS.Data, size: CG.Size, flipped: bool) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureWithData:size:rowLength:alignment:", objc_name = "textureWithData_size_rowLength_alignment", objc_is_class_method = true)
	Texture_textureWithData_size_rowLength_alignment :: proc(pixelData: ^NS.Data, size: CG.Size, rowLength: cffi.uint, alignment: cffi.uint) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureByGeneratingNormalMap", objc_name = "textureByGeneratingNormalMap_")
	Texture_textureByGeneratingNormalMap_ :: proc(self: ^Texture) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureByGeneratingNormalMapWithSmoothness:contrast:", objc_name = "textureByGeneratingNormalMapWithSmoothness")
	Texture_textureByGeneratingNormalMapWithSmoothness :: proc(self: ^Texture, smoothness: CG.Float, contrast: CG.Float) -> instancetype ---

	@(objc_type = Texture, objc_selector = "textureRect", objc_name = "textureRect")
	Texture_textureRect :: proc(self: ^Texture) -> CG.Rect ---

	@(objc_type = Texture, objc_selector = "size", objc_name = "size")
	Texture_size :: proc(self: ^Texture) -> CG.Size ---

	@(objc_type = Texture, objc_selector = "filteringMode", objc_name = "filteringMode")
	Texture_filteringMode :: proc(self: ^Texture) -> TextureFilteringMode ---

	@(objc_type = Texture, objc_selector = "setFilteringMode:", objc_name = "setFilteringMode")
	Texture_setFilteringMode :: proc(self: ^Texture, filteringMode: TextureFilteringMode) ---

	@(objc_type = Texture, objc_selector = "usesMipmaps", objc_name = "usesMipmaps")
	Texture_usesMipmaps :: proc(self: ^Texture) -> bool ---

	@(objc_type = Texture, objc_selector = "setUsesMipmaps:", objc_name = "setUsesMipmaps")
	Texture_setUsesMipmaps :: proc(self: ^Texture, usesMipmaps: bool) ---

	@(objc_type = Texture, objc_selector = "CGImage", objc_name = "CGImage")
	Texture_CGImage :: proc(self: ^Texture) -> CG.ImageRef ---

	@(objc_type = Texture, objc_selector = "preloadTextures:withCompletionHandler:", objc_name = "preloadTextures", objc_is_class_method = true)
	Texture_preloadTextures :: proc(textures: ^NS.Array, completionHandler: ^Objc_Block(proc "c" ())) ---

	@(objc_type = Texture, objc_selector = "preloadWithCompletionHandler:", objc_name = "preloadWithCompletionHandler")
	Texture_preloadWithCompletionHandler :: proc(self: ^Texture, completionHandler: ^Objc_Block(proc "c" ())) ---
}

@(objc_type = Texture, objc_name = "textureWithData", objc_is_class_method = true)
Texture_textureWithData :: proc {
	Texture_textureWithData_size,
	Texture_textureWithData_size_flipped,
	Texture_textureWithData_size_rowLength_alignment,
}

@(objc_type = Texture, objc_name = "textureByGeneratingNormalMap")
Texture_textureByGeneratingNormalMap :: proc {
	Texture_textureByGeneratingNormalMap_,
	Texture_textureByGeneratingNormalMapWithSmoothness,
}
