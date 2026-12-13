#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Texture :: struct {
	raw: ^SK.Texture,
}

#assert(size_of(Texture) == size_of(NS.id))

texture_create_image :: proc(name: string) -> (tex: Texture, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.Texture.textureWithImageNamed(ns)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Texture{raw = raw}, true
}

// Creates a texture from tightly packed premultiplied RGBA8 pixel bytes (width * height * 4 bytes).
texture_create_rgba8 :: proc(
	pixels: []u8,
	width, height: int,
	flipped: bool = false,
) -> (
	tex: Texture,
	ok: bool,
) {
	if width <= 0 || height <= 0 || width > len(pixels) / 4 / height {
		return {}, false
	}
	expected := width * height * 4
	scoped_autoreleasepool()
	data := NS.Data.dataWithBytes(raw_data(pixels), NS.UInteger(expected))
	if data == nil {
		return {}, false
	}
	size := CG.Size {
		width  = CG.Float(width),
		height = CG.Float(height),
	}
	raw := SK.Texture.textureWithData(data, size, flipped)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Texture{raw = raw}, true
}

// Creates a sub-texture view in unit coordinates [0..1] from an existing texture.
texture_create_subrect :: proc(source: Texture, unit_rect: Rect) -> (tex: Texture, ok: bool) {
	if source.raw == nil ||
	   !is_finite(unit_rect.x) ||
	   !is_finite(unit_rect.y) ||
	   !is_positive_finite(unit_rect.width) ||
	   !is_positive_finite(unit_rect.height) {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Texture.textureWithRect(rect_to_cg(unit_rect), source.raw)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Texture{raw = raw}, true
}

texture_create_noise :: proc(
	size: Size,
	smoothness: f64,
	grayscale: bool = false,
) -> (
	tex: Texture,
	ok: bool,
) {
	if !is_positive_finite(size.width) || !is_positive_finite(size.height) {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Texture.textureNoiseWithSmoothness(CG.Float(smoothness), size_to_cg(size), grayscale)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Texture{raw = raw}, true
}

texture_retain :: proc(t: Texture) -> Texture {
	if t.raw != nil {
		t.raw->retain()
	}
	return t
}

texture_destroy :: proc(t: ^Texture) {
	if t != nil && t.raw != nil {
		t.raw->release()
		t.raw = nil
	}
}

texture_size :: proc(t: Texture) -> Size {
	if t.raw == nil {
		return {}
	}
	return cg_to_size(t.raw->size())
}

texture_rect :: proc(t: Texture) -> Rect {
	if t.raw == nil {
		return {}
	}
	return cg_to_rect(t.raw->textureRect())
}

texture_filtering :: proc(t: Texture) -> Texture_Filter {
	if t.raw == nil {
		return .Linear
	}
	return t.raw->filteringMode()
}

texture_set_filtering :: proc(t: Texture, mode: Texture_Filter) {
	if t.raw == nil {
		return
	}
	t.raw->setFilteringMode(mode)
}

texture_uses_mipmaps :: proc(t: Texture) -> bool {
	if t.raw == nil {
		return false
	}
	return t.raw->usesMipmaps()
}

texture_set_uses_mipmaps :: proc(t: Texture, enabled: bool) {
	if t.raw == nil {
		return
	}
	t.raw->setUsesMipmaps(enabled)
}

texture_create_normal_map :: proc(
	source: Texture,
	smoothness: f64 = 1.0,
	contrast: f64 = 1.0,
) -> (
	tex: Texture,
	ok: bool,
) {
	if source.raw == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := source.raw->textureByGeneratingNormalMap(CG.Float(smoothness), CG.Float(contrast))
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Texture{raw = raw}, true
}

Mutable_Texture :: struct {
	using texture: Texture,
}

mutable_texture_raw :: proc(t: Mutable_Texture) -> ^SK.MutableTexture {
	return (^SK.MutableTexture)(t.raw)
}

mutable_texture_create :: proc(size: Size) -> (tex: Mutable_Texture, ok: bool) {
	if !is_positive_finite(size.width) || !is_positive_finite(size.height) {
		return {}, false
	}
	raw := SK.MutableTexture.alloc()->initWithSize(size_to_cg(size))
	if raw == nil {
		return {}, false
	}
	return Mutable_Texture{texture = Texture{raw = raw}}, true
}
