#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import "base:runtime"
import cffi "core:c"
import "core:image"
import "core:image/png"
import "core:slice"
import "core:sync"
import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Texture :: struct {
	raw: ^SK.Texture,
}

#assert(size_of(Texture) == size_of(NS.id))

Texture_Options :: struct {
	filter:      Texture_Filter,
	mipmaps:     bool,
	flipped:     bool,
	premultiply: bool,
	// Optional hook invoked on straight RGBA8 pixels (before premultiplication) when loading PNGs.
	adjust:      proc(pixels: [][4]u8, width, height: int),
}

TEXTURE_OPTIONS_PNG_DEFAULT :: Texture_Options {
	filter      = .Linear,
	mipmaps     = true,
	flipped     = true, // Top-down PNG rows match SpriteKit's Y-up coordinates when flipped=true.
	premultiply = true,
}

// Premultiplies straight RGBA8 pixel bytes in place with rounded integer scaling.
rgba8_premultiply :: proc(pixels: []u8) {
	n := len(pixels) / 4
	for i in 0 ..< n {
		base := i * 4
		a := u32(pixels[base + 3])
		if a == 255 {
			continue
		}
		if a == 0 {
			pixels[base] = 0
			pixels[base + 1] = 0
			pixels[base + 2] = 0
			continue
		}
		pixels[base] = u8((u32(pixels[base]) * a + 127) / 255)
		pixels[base + 1] = u8((u32(pixels[base + 1]) * a + 127) / 255)
		pixels[base + 2] = u8((u32(pixels[base + 2]) * a + 127) / 255)
	}
}

// Creates a texture from straight (un-premultiplied) RGBA8 pixel bytes, premultiplying into a
// temporary buffer before uploading to SpriteKit.
texture_create_rgba8_straight :: proc(
	pixels: []u8,
	width, height: int,
	opts := Texture_Options {
		filter = .Linear,
		mipmaps = false,
		flipped = false,
		premultiply = true,
	},
) -> (
	tex: Texture,
	ok: bool,
) {
	if width <= 0 || height <= 0 || width > len(pixels) / 4 / height {
		return {}, false
	}
	expected := width * height * 4
	buf := make([]u8, expected, context.temp_allocator)
	defer delete(buf, context.temp_allocator)
	copy(buf, pixels[:expected])

	if opts.adjust != nil {
		opts.adjust(([^][4]u8)(raw_data(buf))[:width * height], width, height)
	}
	if opts.premultiply {
		rgba8_premultiply(buf)
	}

	tex, ok = texture_create_rgba8(buf, width, height, opts.flipped)
	if !ok {
		return {}, false
	}
	texture_set_filtering(tex, opts.filter)
	texture_set_uses_mipmaps(tex, opts.mipmaps)
	return tex, true
}

// Decodes an in-memory PNG byte slice (via core:image/png) into an owned SpriteKit texture.
texture_create_png :: proc(
	png_bytes: []u8,
	opts := TEXTURE_OPTIONS_PNG_DEFAULT,
) -> (
	tex: Texture,
	ok: bool,
) {
	if len(png_bytes) == 0 {
		return {}, false
	}
	img, err := png.load_from_bytes(png_bytes, {.alpha_add_if_missing}, context.temp_allocator)
	if err != nil || img == nil {
		return {}, false
	}
	defer image.destroy(img, context.temp_allocator)

	if img.width <= 0 || img.height <= 0 || img.channels != 4 || img.depth != 8 {
		return {}, false
	}
	expected := img.width * img.height * 4
	if len(img.pixels) < expected {
		return {}, false
	}
	pixels := img.pixels[:expected]
	if opts.adjust != nil {
		opts.adjust(([^][4]u8)(raw_data(pixels))[:img.width * img.height], img.width, img.height)
	}
	if opts.premultiply {
		rgba8_premultiply(pixels)
	}

	tex, ok = texture_create_rgba8(pixels, img.width, img.height, opts.flipped)
	if !ok {
		return {}, false
	}
	texture_set_filtering(tex, opts.filter)
	texture_set_uses_mipmaps(tex, opts.mipmaps)
	return tex, true
}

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

Mutable_Texture_Write_Proc :: proc(pixels: []u8, user_data: rawptr)

foreign import libSystem "system:System"

@(private)
foreign libSystem {
	_Block_copy :: proc "c" (aBlock: rawptr) -> rawptr ---
	_Block_release :: proc "c" (aBlock: rawptr) ---
	dlsym :: proc "c" (handle: rawptr, symbol: cstring) -> rawptr ---
}

@(private = "file")
DARWIN_RTLD_DEFAULT :: rawptr(~uintptr(1)) // (void *)-2 in macOS <dlfcn.h>

// Resolves _NSConcreteStackBlock dynamically to avoid LLVM global-name collisions with
// Odin's intrinsics.objc_block under single-module -o:speed release builds.
@(private = "file")
objc_stack_block_isa :: proc "c" () -> ^intrinsics.objc_class {
	@(static) cached: ^intrinsics.objc_class
	if isa := sync.atomic_load_explicit(&cached, .Acquire); isa != nil {
		return isa
	}
	isa := (^intrinsics.objc_class)(dlsym(DARWIN_RTLD_DEFAULT, "_NSConcreteStackBlock"))
	sync.atomic_store_explicit(&cached, isa, .Release)
	return isa
}

@(private = "file")
OBJC_BLOCK_HAS_COPY_DISPOSE :: u32(1 << 25)

@(private = "file")
Mutable_Texture_Block_Descriptor :: struct {
	reserved:       uint,
	size:           uint,
	copy_helper:    proc "c" (dst, src: rawptr),
	dispose_helper: proc "c" (src: rawptr),
}

@(private)
Mutable_Texture_Block :: struct {
	isa:        ^intrinsics.objc_class,
	flags:      u32,
	reserved:   u32,
	invoke:     proc "c" (
		bl: ^Mutable_Texture_Block,
		pixel_data: rawptr,
		length_in_bytes: cffi.size_t,
	),
	descriptor: ^Mutable_Texture_Block_Descriptor,
	write_ctx:  ^Mutable_Texture_Write_Ctx,
}

@(private)
Mutable_Texture_Write_Ctx :: struct {
	ref_count:    i32,
	fn:           Mutable_Texture_Write_Proc,
	user_data:    rawptr,
	owned_buf:    []u8,
	cb_ctx:       Callback_Context,
	release_fn:   proc "c" (data: rawptr, slot: int),
	release_data: rawptr,
	release_slot: int,
	allocator:    runtime.Allocator,
}

@(private)
mutable_texture_write_ctx_retain :: proc "c" (write_ctx: ^Mutable_Texture_Write_Ctx) {
	if write_ctx != nil {
		sync.atomic_add_explicit(&write_ctx.ref_count, 1, .Relaxed)
	}
}

@(private)
mutable_texture_write_ctx_release :: proc "c" (write_ctx: ^Mutable_Texture_Write_Ctx) {
	if write_ctx == nil {
		return
	}
	if sync.atomic_sub_explicit(&write_ctx.ref_count, 1, .Acq_Rel) != 1 {
		return
	}
	if write_ctx.release_fn != nil {
		write_ctx.release_fn(write_ctx.release_data, write_ctx.release_slot)
		return
	}
	context = runtime.default_context()
	if write_ctx.owned_buf != nil {
		delete(write_ctx.owned_buf, write_ctx.allocator)
	}
	free(write_ctx, write_ctx.allocator)
}

@(private = "file")
mutable_texture_block_copy :: proc "c" (dst, src: rawptr) {
	_ = src
	b := (^Mutable_Texture_Block)(dst)
	if b != nil && b.write_ctx != nil {
		mutable_texture_write_ctx_retain(b.write_ctx)
	}
}

@(private = "file")
mutable_texture_block_dispose :: proc "c" (src: rawptr) {
	b := (^Mutable_Texture_Block)(src)
	if b != nil && b.write_ctx != nil {
		mutable_texture_write_ctx_release(b.write_ctx)
	}
}

@(private = "file")
mutable_texture_block_descriptor := Mutable_Texture_Block_Descriptor {
	reserved       = 0,
	size           = size_of(Mutable_Texture_Block),
	copy_helper    = mutable_texture_block_copy,
	dispose_helper = mutable_texture_block_dispose,
}

@(private)
mutable_texture_block_invoke :: proc "c" (
	bl: ^Mutable_Texture_Block,
	pixel_data: rawptr,
	length_in_bytes: cffi.size_t,
) {
	if bl == nil || bl.write_ctx == nil || pixel_data == nil || length_in_bytes == 0 {
		return
	}
	write_ctx := bl.write_ctx
	pixels := ([^]u8)(pixel_data)[:int(length_in_bytes)]
	if write_ctx.fn != nil {
		context = callback_context_resolve(write_ctx.cb_ctx)
		write_ctx.fn(pixels, write_ctx.user_data)
	} else if len(write_ctx.owned_buf) > 0 {
		n := min(len(pixels), len(write_ctx.owned_buf))
		copy(pixels[:n], write_ctx.owned_buf[:n])
	}
}

@(private)
mutable_texture_make_block :: proc(
	write_ctx: ^Mutable_Texture_Write_Ctx,
) -> Mutable_Texture_Block {
	return Mutable_Texture_Block {
		isa = objc_stack_block_isa(),
		flags = OBJC_BLOCK_HAS_COPY_DISPOSE,
		reserved = 0,
		invoke = mutable_texture_block_invoke,
		descriptor = &mutable_texture_block_descriptor,
		write_ctx = write_ctx,
	}
}

@(private)
mutable_texture_submit_ctx :: proc(
	t: Mutable_Texture,
	write_ctx: ^Mutable_Texture_Write_Ctx,
) -> bool {
	if write_ctx == nil {
		return false
	}
	defer mutable_texture_write_ctx_release(write_ctx)
	if t.raw == nil {
		return false
	}
	block := mutable_texture_make_block(write_ctx)
	mutable_texture_raw(t)->modifyPixelDataWithBlock(auto_cast &block)
	return true
}

@(private)
mutable_texture_alloc_write_ctx :: proc(
	writer: Mutable_Texture_Write_Proc,
	user_data: rawptr,
	allocator: runtime.Allocator,
) -> ^Mutable_Texture_Write_Ctx {
	write_ctx, ctx_err := new(Mutable_Texture_Write_Ctx, allocator)
	if ctx_err != nil || write_ctx == nil {
		return nil
	}
	write_ctx.ref_count = 1
	write_ctx.fn = writer
	write_ctx.user_data = user_data
	write_ctx.cb_ctx = callback_context_capture(context)
	write_ctx.allocator = allocator
	return write_ctx
}

@(private)
mutable_texture_alloc_upload_ctx :: proc(
	pixels: []u8,
	allocator: runtime.Allocator,
) -> ^Mutable_Texture_Write_Ctx {
	write_ctx, ctx_err := new(Mutable_Texture_Write_Ctx, allocator)
	if ctx_err != nil || write_ctx == nil {
		return nil
	}
	owned_buf, buf_err := slice.clone(pixels, allocator)
	if buf_err != nil || len(owned_buf) != len(pixels) {
		if owned_buf != nil {
			delete(owned_buf, allocator)
		}
		free(write_ctx, allocator)
		return nil
	}
	write_ctx.ref_count = 1
	write_ctx.owned_buf = owned_buf
	write_ctx.allocator = allocator
	return write_ctx
}

// Schedules `writer` to run with mutable access to the texture's raw RGBA8 backing bytes.
// SpriteKit may execute the block asynchronously on an arbitrary queue; `user_data` must remain
// valid until `writer` completes. Internal block state uses the thread-safe heap allocator and
// is released automatically via Objective-C block disposal even if SpriteKit drops the block.
mutable_texture_write :: proc(
	t: Mutable_Texture,
	writer: Mutable_Texture_Write_Proc,
	user_data: rawptr = nil,
) -> bool {
	if t.raw == nil || writer == nil {
		return false
	}
	write_ctx := mutable_texture_alloc_write_ctx(writer, user_data, runtime.heap_allocator())
	if write_ctx == nil {
		return false
	}
	return mutable_texture_submit_ctx(t, write_ctx)
}

// Schedules an upload of tightly packed RGBA8 bytes into a Mutable_Texture, clipping to the
// smaller length. Clones `pixels` on the thread-safe heap so callers may reuse or free the
// source slice immediately, and releases the snapshot via Objective-C block disposal.
mutable_texture_upload_rgba8 :: proc(t: Mutable_Texture, pixels: []u8) -> bool {
	if t.raw == nil || len(pixels) == 0 {
		return false
	}
	write_ctx := mutable_texture_alloc_upload_ctx(pixels, runtime.heap_allocator())
	if write_ctx == nil {
		return false
	}
	return mutable_texture_submit_ctx(t, write_ctx)
}
