#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import cffi "core:c"
import CG "core:sys/darwin/CoreGraphics"

@(objc_class = "SKMutableTexture", objc_superclass = Texture)
MutableTexture :: struct {
	using _: Texture,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = MutableTexture, objc_selector = "initWithSize:", objc_name = "initWithSize_")
	MutableTexture_initWithSize_ :: proc(self: ^MutableTexture, size: CG.Size) -> instancetype ---

	@(objc_type = MutableTexture, objc_selector = "mutableTextureWithSize:", objc_name = "mutableTextureWithSize", objc_is_class_method = true)
	MutableTexture_mutableTextureWithSize :: proc(size: CG.Size) -> instancetype ---

	@(objc_type = MutableTexture, objc_selector = "initWithSize:pixelFormat:", objc_name = "initWithSize_pixelFormat")
	MutableTexture_initWithSize_pixelFormat :: proc(self: ^MutableTexture, size: CG.Size, format: cffi.int) -> instancetype ---

	@(objc_type = MutableTexture, objc_selector = "modifyPixelDataWithBlock:", objc_name = "modifyPixelDataWithBlock")
	MutableTexture_modifyPixelDataWithBlock :: proc(self: ^MutableTexture, block: ^Objc_Block(proc "c" (pixelData: rawptr, lengthInBytes: cffi.size_t))) ---
}

@(objc_type = MutableTexture, objc_name = "initWithSize")
MutableTexture_initWithSize :: proc {
	MutableTexture_initWithSize_,
	MutableTexture_initWithSize_pixelFormat,
}
