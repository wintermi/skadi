#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:math"
import "skadi:skadi"

Art_Assets :: struct {
	ship_sheet:     skadi.Texture,
	ship_albedo:    skadi.Texture,
	chaser_sheet:   skadi.Texture,
	chaser_albedo:  skadi.Texture,
	orbiter_sheet:  skadi.Texture,
	orbiter_albedo: skadi.Texture,
	brute_sheet:    skadi.Texture,
	brute_albedo:   skadi.Texture,
	glow_dot:       skadi.Texture,
	bullet_tex:     skadi.Texture,
	crystal_tex:    skadi.Texture,
	font_tex:       skadi.Texture,
	font:           ^skadi.Bitmap_Font,
}

art_init :: proc() -> Art_Assets {
	a: Art_Assets
	a.ship_sheet, a.ship_albedo = make_lit_shape_sheet(96, .Ship)
	a.chaser_sheet, a.chaser_albedo = make_lit_shape_sheet(80, .Chaser)
	a.orbiter_sheet, a.orbiter_albedo = make_lit_shape_sheet(80, .Orbiter)
	a.brute_sheet, a.brute_albedo = make_lit_shape_sheet(104, .Brute)
	a.glow_dot = make_glow_dot(64)
	a.bullet_tex = make_bullet_texture(48, 20)
	a.crystal_tex = make_crystal_texture(48)
	a.font_tex, a.font = make_arcade_font()
	return a
}

art_destroy :: proc(a: ^Art_Assets) {
	if a == nil {
		return
	}
	skadi.bitmap_font_destroy(&a.font)
	skadi.texture_destroy(&a.font_tex)
	skadi.texture_destroy(&a.crystal_tex)
	skadi.texture_destroy(&a.bullet_tex)
	skadi.texture_destroy(&a.glow_dot)
	skadi.texture_destroy(&a.brute_albedo)
	skadi.texture_destroy(&a.brute_sheet)
	skadi.texture_destroy(&a.orbiter_albedo)
	skadi.texture_destroy(&a.orbiter_sheet)
	skadi.texture_destroy(&a.chaser_albedo)
	skadi.texture_destroy(&a.chaser_sheet)
	skadi.texture_destroy(&a.ship_albedo)
	skadi.texture_destroy(&a.ship_sheet)
}

@(private = "file")
Shape_Kind :: enum {
	Ship,
	Chaser,
	Orbiter,
	Brute,
}

// Signed distance to a regular polygon or silhouette in normalized [-1, 1] coordinates.
@(private = "file")
shape_sdf :: proc(p: [2]f64, kind: Shape_Kind) -> f64 {
	switch kind {
	case .Ship:
		// Sleek arrowhead pointing right (+X) bounded by swept wing and rear bevel edges.
		ax, ay := p.x, math.abs(p.y)
		d_top := (ay + ax * 0.58 - 0.52) / math.sqrt(1.0 + 0.58 * 0.58)
		d_back := -(ax + 0.72) + ay * 0.35
		return max(d_top, d_back)
	case .Chaser:
		// Sharp diamond.
		return (math.abs(p.x) * 0.9 + math.abs(p.y) * 1.1) - 0.78
	case .Orbiter:
		// Four-lobed star/spinner.
		r := math.sqrt(p.x * p.x + p.y * p.y)
		ang := math.atan2(p.y, p.x)
		return r - (0.62 + 0.22 * math.cos(ang * 4.0))
	case .Brute:
		// Beveled hexagon.
		ax, ay := math.abs(p.x), math.abs(p.y)
		return max(ay * 0.866025 + ax * 0.5, ax) - 0.80
	}
	return 1.0
}

// Builds a side-by-side albedo (left half) + beveled normal map (right half) texture for Lighting_2D.
@(private = "file")
make_lit_shape_sheet :: proc(
	n: int,
	kind: Shape_Kind,
) -> (
	sheet: skadi.Texture,
	albedo_sub: skadi.Texture,
) {
	pixels := make([]u8, 2 * n * n * 4, context.temp_allocator)
	defer delete(pixels, context.temp_allocator)

	half := f64(n) * 0.5
	eps := 2.5 / f64(n)

	base_col: [3]f64
	rim_col: [3]f64
	switch kind {
	case .Ship:
		base_col = {130, 220, 255}
		rim_col = {220, 250, 255}
	case .Chaser:
		base_col = {255, 95, 130}
		rim_col = {255, 195, 210}
	case .Orbiter:
		base_col = {85, 240, 210}
		rim_col = {200, 255, 245}
	case .Brute:
		base_col = {255, 175, 65}
		rim_col = {255, 235, 170}
	}

	for y in 0 ..< n {
		for x in 0 ..< n {
			p := [2]f64{(f64(x) + 0.5 - half) / half, (f64(y) + 0.5 - half) / half}
			d := shape_sdf(p, kind)
			cov := clamp((0.03 - d) / 0.06, 0.0, 1.0)
			if cov <= 0.001 {
				continue
			}

			// Compute smooth bevel normal from SDF gradient.
			gx :=
				(shape_sdf({p.x + eps, p.y}, kind) - shape_sdf({p.x - eps, p.y}, kind)) / (2 * eps)
			gy :=
				(shape_sdf({p.x, p.y + eps}, kind) - shape_sdf({p.x, p.y - eps}, kind)) / (2 * eps)
			bevel := clamp(math.exp(d * 4.5), 0.12, 0.92)
			nx := gx * bevel
			ny := gy * bevel
			nz := math.sqrt(max(1.0 - nx * nx - ny * ny, 0.08))
			inv_l := 1.0 / math.sqrt(nx * nx + ny * ny + nz * nz)
			nx, ny, nz = nx * inv_l, ny * inv_l, nz * inv_l

			// Panel accent near rim and cockpit/core highlight.
			rim := clamp(1.0 - math.abs(d + 0.09) * 11.0, 0.0, 1.0)
			core := clamp(1.0 - math.sqrt(p.x * p.x + p.y * p.y) * 2.6, 0.0, 1.0)
			r := clamp(math.lerp(base_col[0], rim_col[0], max(rim * 0.75, core * 0.55)), 0, 255)
			g := clamp(math.lerp(base_col[1], rim_col[1], max(rim * 0.75, core * 0.55)), 0, 255)
			b := clamp(math.lerp(base_col[2], rim_col[2], max(rim * 0.75, core * 0.55)), 0, 255)

			li := (y * (2 * n) + x) * 4
			pixels[li + 0] = u8(r)
			pixels[li + 1] = u8(g)
			pixels[li + 2] = u8(b)
			pixels[li + 3] = u8(cov * 255.0)

			ri := (y * (2 * n) + (n + x)) * 4
			pixels[ri + 0] = u8(clamp(nx * 0.5 + 0.5, 0, 1) * 255.0)
			pixels[ri + 1] = u8(clamp(ny * 0.5 + 0.5, 0, 1) * 255.0)
			pixels[ri + 2] = u8(clamp(nz * 0.5 + 0.5, 0, 1) * 255.0)
			pixels[ri + 3] = 255
		}
	}

	opts := skadi.Texture_Options {
		filter      = .Linear,
		mipmaps     = true,
		flipped     = false,
		premultiply = true,
	}
	sheet, _ = skadi.texture_create_rgba8_straight(pixels, 2 * n, n, opts)
	albedo_sub, _ = skadi.texture_create_subrect(sheet, {0.0, 0.0, 0.5, 1.0})
	return
}

@(private = "file")
make_glow_dot :: proc(size: int) -> skadi.Texture {
	pixels := make([]u8, size * size * 4, context.temp_allocator)
	defer delete(pixels, context.temp_allocator)
	half := f64(size) * 0.5
	for y in 0 ..< size {
		for x in 0 ..< size {
			dx := (f64(x) + 0.5 - half) / half
			dy := (f64(y) + 0.5 - half) / half
			d2 := dx * dx + dy * dy
			if d2 >= 1.0 {
				continue
			}
			a := clamp(math.exp(-d2 * 5.5) * 0.65 + math.exp(-d2 * 36.0), 0.0, 1.0)
			i := (y * size + x) * 4
			pixels[i + 0] = 255
			pixels[i + 1] = 255
			pixels[i + 2] = 255
			pixels[i + 3] = u8(a * 255.0)
		}
	}
	tex, _ := skadi.texture_create_rgba8_straight(
		pixels,
		size,
		size,
		skadi.Texture_Options{filter = .Linear, mipmaps = true, premultiply = true},
	)
	return tex
}

@(private = "file")
make_bullet_texture :: proc(w, h: int) -> skadi.Texture {
	pixels := make([]u8, w * h * 4, context.temp_allocator)
	defer delete(pixels, context.temp_allocator)
	hw, hh := f64(w) * 0.5, f64(h) * 0.5
	for y in 0 ..< h {
		for x in 0 ..< w {
			dx := (f64(x) + 0.5 - hw) / hw
			dy := (f64(y) + 0.5 - hh) / hh
			d2 := dx * dx + dy * dy
			if d2 >= 1.0 {
				continue
			}
			core := math.exp(-d2 * 10.0)
			halo := math.exp(-d2 * 3.0) * 0.65
			i := (y * w + x) * 4
			pixels[i + 0] = u8(clamp(160 + core * 95, 0, 255))
			pixels[i + 1] = u8(clamp(230 + core * 25, 0, 255))
			pixels[i + 2] = 255
			pixels[i + 3] = u8(clamp(core + halo, 0, 1) * 255.0)
		}
	}
	tex, _ := skadi.texture_create_rgba8_straight(
		pixels,
		w,
		h,
		skadi.Texture_Options{filter = .Linear, mipmaps = true, premultiply = true},
	)
	return tex
}

@(private = "file")
make_crystal_texture :: proc(n: int) -> skadi.Texture {
	pixels := make([]u8, n * n * 4, context.temp_allocator)
	defer delete(pixels, context.temp_allocator)
	half := f64(n) * 0.5
	for y in 0 ..< n {
		for x in 0 ..< n {
			dx := math.abs((f64(x) + 0.5 - half) / half)
			dy := math.abs((f64(y) + 0.5 - half) / half)
			d := dx * 1.15 + dy * 0.85
			if d > 0.95 {
				continue
			}
			core := clamp((0.65 - d) * 3.0, 0, 1)
			glow := math.exp(-d * d * 4.0) * 0.6
			i := (y * n + x) * 4
			pixels[i + 0] = 255
			pixels[i + 1] = u8(clamp(210 + core * 45, 0, 255))
			pixels[i + 2] = u8(clamp(90 + core * 165, 0, 255))
			pixels[i + 3] = u8(clamp(core + glow, 0, 1) * 255.0)
		}
	}
	tex, _ := skadi.texture_create_rgba8_straight(
		pixels,
		n,
		n,
		skadi.Texture_Options{filter = .Linear, mipmaps = true, premultiply = true},
	)
	return tex
}

// ===================================================================
// Procedural 5x7 Arcade Bitmap Font (ASCII 32..95)
// ===================================================================

@(private = "file")
FONT_5X7 := [64][7]u8 {
	{0, 0, 0, 0, 0, 0, 0}, // ' '
	{4, 4, 4, 4, 4, 0, 4}, // '!'
	{10, 10, 0, 0, 0, 0, 0}, // '"'
	{10, 31, 10, 10, 31, 10, 0}, // '#'
	{4, 15, 20, 14, 5, 30, 4}, // '$'
	{24, 25, 2, 4, 8, 19, 3}, // '%'
	{12, 18, 20, 8, 21, 18, 13}, // '&'
	{4, 4, 0, 0, 0, 0, 0}, // '\''
	{2, 4, 8, 8, 8, 4, 2}, // '('
	{8, 4, 2, 2, 2, 4, 8}, // ')'
	{0, 4, 21, 14, 21, 4, 0}, // '*'
	{0, 4, 4, 31, 4, 4, 0}, // '+'
	{0, 0, 0, 0, 0, 4, 8}, // ','
	{0, 0, 0, 31, 0, 0, 0}, // '-'
	{0, 0, 0, 0, 0, 0, 4}, // '.'
	{1, 2, 2, 4, 8, 8, 16}, // '/'
	{14, 17, 19, 21, 25, 17, 14}, // '0'
	{4, 12, 4, 4, 4, 4, 14}, // '1'
	{14, 17, 1, 6, 8, 16, 31}, // '2'
	{31, 2, 4, 6, 1, 17, 14}, // '3'
	{2, 6, 10, 18, 31, 2, 2}, // '4'
	{31, 16, 30, 1, 1, 17, 14}, // '5'
	{6, 8, 16, 30, 17, 17, 14}, // '6'
	{31, 1, 2, 4, 8, 8, 8}, // '7'
	{14, 17, 17, 14, 17, 17, 14}, // '8'
	{14, 17, 17, 15, 1, 2, 12}, // '9'
	{0, 0, 4, 0, 0, 4, 0}, // ':'
	{0, 0, 4, 0, 0, 4, 8}, // ';'
	{2, 4, 8, 16, 8, 4, 2}, // '<'
	{0, 0, 31, 0, 31, 0, 0}, // '='
	{8, 4, 2, 1, 2, 4, 8}, // '>'
	{14, 17, 1, 2, 4, 0, 4}, // '?'
	{14, 17, 23, 21, 23, 16, 14}, // '@'
	{14, 17, 17, 31, 17, 17, 17}, // 'A'
	{30, 17, 17, 30, 17, 17, 30}, // 'B'
	{14, 17, 16, 16, 16, 17, 14}, // 'C'
	{28, 18, 17, 17, 17, 18, 28}, // 'D'
	{31, 16, 16, 30, 16, 16, 31}, // 'E'
	{31, 16, 16, 30, 16, 16, 16}, // 'F'
	{14, 17, 16, 23, 17, 17, 15}, // 'G'
	{17, 17, 17, 31, 17, 17, 17}, // 'H'
	{14, 4, 4, 4, 4, 4, 14}, // 'I'
	{7, 2, 2, 2, 2, 18, 12}, // 'J'
	{17, 18, 20, 24, 20, 18, 17}, // 'K'
	{16, 16, 16, 16, 16, 16, 31}, // 'L'
	{17, 27, 21, 21, 17, 17, 17}, // 'M'
	{17, 25, 21, 19, 17, 17, 17}, // 'N'
	{14, 17, 17, 17, 17, 17, 14}, // 'O'
	{30, 17, 17, 30, 16, 16, 16}, // 'P'
	{14, 17, 17, 17, 21, 18, 13}, // 'Q'
	{30, 17, 17, 30, 20, 18, 17}, // 'R'
	{15, 16, 16, 14, 1, 1, 30}, // 'S'
	{31, 4, 4, 4, 4, 4, 4}, // 'T'
	{17, 17, 17, 17, 17, 17, 14}, // 'U'
	{17, 17, 17, 17, 17, 10, 4}, // 'V'
	{17, 17, 17, 21, 21, 27, 17}, // 'W'
	{17, 17, 10, 4, 10, 17, 17}, // 'X'
	{17, 17, 10, 4, 4, 4, 4}, // 'Y'
	{31, 1, 2, 4, 8, 16, 31}, // 'Z'
	{14, 8, 8, 8, 8, 8, 14}, // '['
	{16, 8, 8, 4, 2, 2, 1}, // '\\'
	{14, 2, 2, 2, 2, 2, 14}, // ']'
	{4, 10, 17, 0, 0, 0, 0}, // '^'
	{0, 0, 0, 0, 0, 0, 31}, // '_'
}

@(private = "file")
make_arcade_font :: proc() -> (tex: skadi.Texture, font: ^skadi.Bitmap_Font) {
	COLS :: 16
	ROWS :: 4
	CELL :: 8
	W :: COLS * CELL
	H :: ROWS * CELL

	pixels := make([]u8, W * H * 4, context.temp_allocator)
	defer delete(pixels, context.temp_allocator)

	for idx in 0 ..< 64 {
		col := idx % COLS
		row := idx / COLS
		ox := col * CELL + 1
		oy := row * CELL
		for gy in 0 ..< 7 {
			bits := FONT_5X7[idx][gy]
			for gx in 0 ..< 5 {
				if (bits & (1 << uint(4 - gx))) != 0 {
					px := ox + gx
					py := oy + gy
					i := (py * W + px) * 4
					pixels[i + 0] = 255
					pixels[i + 1] = 255
					pixels[i + 2] = 255
					pixels[i + 3] = 255
				}
			}
		}
	}

	opts := skadi.Texture_Options {
		filter      = .Nearest,
		mipmaps     = false,
		flipped     = true, // Top-down rows match bitmap_font_create_grid.
		premultiply = true,
	}
	tex, _ = skadi.texture_create_rgba8_straight(pixels, W, H, opts)
	font, _ = skadi.bitmap_font_create_grid(tex, COLS, ROWS, ' ', 64, 16.0, 0.85)
	return
}
