#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "core:strings"
import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Vec2 :: [2]f64

#assert(size_of(Vec2) == size_of(CG.Point) && align_of(Vec2) == align_of(CG.Point))

Size :: struct {
	width:  f64,
	height: f64,
}

Rect :: struct {
	x:      f64,
	y:      f64,
	width:  f64,
	height: f64,
}

// sRGB RGBA color with components in [0.0, 1.0].
Color :: struct {
	r: f64,
	g: f64,
	b: f64,
	a: f64,
}

COLOR_CLEAR :: Color{0, 0, 0, 0}
COLOR_BLACK :: Color{0, 0, 0, 1}
COLOR_WHITE :: Color{1, 1, 1, 1}
COLOR_RED :: Color{1, 0, 0, 1}
COLOR_GREEN :: Color{0, 1, 0, 1}
COLOR_BLUE :: Color{0, 0, 1, 1}
COLOR_YELLOW :: Color{1, 1, 0, 1}
COLOR_CYAN :: Color{0, 1, 1, 1}
COLOR_MAGENTA :: Color{1, 0, 1, 1}

Blend_Mode :: SK.BlendMode
Scale_Mode :: SK.SceneScaleMode
Label_VAlign :: SK.LabelVerticalAlignmentMode
Label_HAlign :: SK.LabelHorizontalAlignmentMode
Texture_Filter :: SK.TextureFilteringMode
Timing_Mode :: SK.ActionTimingMode
Transition_Direction :: SK.TransitionDirection

// Creates an autorelease pool drained at the end of the enclosing scope.
scoped_autoreleasepool :: NS.scoped_autoreleasepool

color_rgba :: proc(r, g, b: f64, a: f64 = 1.0) -> Color {
	return Color{r = r, g = g, b = b, a = a}
}

color_rgb8 :: proc(r, g, b: u8, a: u8 = 255) -> Color {
	return Color{r = f64(r) / 255.0, g = f64(g) / 255.0, b = f64(b) / 255.0, a = f64(a) / 255.0}
}

// Constructs a color from a 24-bit 0xRRGGBB integer and an alpha in [0.0, 1.0].
color_hex :: proc(rgb: u32, a: f64 = 1.0) -> Color {
	return Color {
		r = f64((rgb >> 16) & 0xFF) / 255.0,
		g = f64((rgb >> 8) & 0xFF) / 255.0,
		b = f64(rgb & 0xFF) / 255.0,
		a = a,
	}
}

// Converts an sRGB Color to an autoreleased NSColor/SKColor.
color_to_ns :: proc(c: Color) -> ^SK.Color {
	return NS.Color.colorWithSRGBRed(CG.Float(c.r), CG.Float(c.g), CG.Float(c.b), CG.Float(c.a))
}

// Reads RGBA components from any NSColor/SKColor, converting non-RGB color spaces to sRGB first.
color_from_ns :: proc(c: ^SK.Color) -> Color {
	if c == nil {
		return COLOR_CLEAR
	}
	srgb := c->colorUsingColorSpace(NS.ColorSpace.sRGBColorSpace())
	if srgb == nil {
		return COLOR_CLEAR
	}
	r, g, b, a: CG.Float
	srgb->getRed(&r, &g, &b, &a)
	return Color{r = f64(r), g = f64(g), b = f64(b), a = f64(a)}
}

@(private)
vec2_to_cg_point :: proc(v: Vec2) -> CG.Point {
	return CG.Point{x = CG.Float(v.x), y = CG.Float(v.y)}
}

@(private)
cg_point_to_vec2 :: proc(p: CG.Point) -> Vec2 {
	return Vec2{f64(p.x), f64(p.y)}
}

@(private)
vec2_to_cg_vector :: proc(v: Vec2) -> CG.Vector {
	return CG.Vector{dx = CG.Float(v.x), dy = CG.Float(v.y)}
}

@(private)
size_to_cg :: proc(s: Size) -> CG.Size {
	return CG.Size{width = CG.Float(s.width), height = CG.Float(s.height)}
}

@(private)
cg_to_size :: proc(s: CG.Size) -> Size {
	return Size{width = f64(s.width), height = f64(s.height)}
}

@(private)
rect_to_cg :: proc(r: Rect) -> CG.Rect {
	return CG.Rect {
		origin = CG.Point{x = CG.Float(r.x), y = CG.Float(r.y)},
		size = CG.Size{width = CG.Float(r.width), height = CG.Float(r.height)},
	}
}

@(private)
cg_to_rect :: proc(r: CG.Rect) -> Rect {
	return Rect {
		x = f64(r.origin.x),
		y = f64(r.origin.y),
		width = f64(r.size.width),
		height = f64(r.size.height),
	}
}

// Allocates an owned NSString copying UTF-8 bytes from an Odin string. Caller must release.
@(private)
ns_string_from_odin :: proc(s: string) -> ^NS.String {
	if len(s) == 0 {
		return NS.String.alloc()->init()
	}
	return(
		NS.String.alloc()->initWithBytes(raw_data(s), NS.UInteger(len(s)), NS.UTF8StringEncoding) \
	)
}

@(private)
odin_string_from_ns :: proc(s: ^NS.String, allocator := context.temp_allocator) -> string {
	if s == nil {
		return ""
	}
	return strings.clone(s->odinString(), allocator)
}
