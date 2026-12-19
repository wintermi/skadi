#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:runtime"
import "core:math"
import "core:strings"

Bitmap_Glyph :: struct {
	uv_rect: Rect, // Unit [0..1] texture rect (SpriteKit bottom-left origin).
	size:    Size, // Draw size at font.base_size.
	offset:  Vec2, // Offset from pen baseline at font.base_size.
	advance: f64, // Horizontal pen advance at font.base_size.
}

@(private = "file")
Bitmap_Glyph_Entry :: struct {
	glyph:     Bitmap_Glyph,
	tex:       Texture,
	large_tex: Texture,
	present:   bool,
}

// Sprite-sheet bitmap font with optional DPI-aware large sheet and cached sub-textures.
Bitmap_Font :: struct {
	texture:         Texture,
	large_texture:   Texture,
	large_threshold: f64, // Switch to large_texture when size * pixel_scale >= large_threshold.
	base_size:       f64,
	line_height:     f64,
	space_advance:   f64,
	ascii:           [128]Bitmap_Glyph_Entry,
	extra:           map[rune]Bitmap_Glyph_Entry,
	fallback:        Bitmap_Glyph_Entry,
	revision:        u64,
	allocator:       runtime.Allocator,
}

bitmap_font_create :: proc(
	texture: Texture,
	base_size: f64,
	line_height := 0.0,
	space_advance := 0.0,
	allocator := context.allocator,
) -> (
	font: ^Bitmap_Font,
	ok: bool,
) {
	if texture.raw == nil || !is_positive_finite(base_size) {
		return nil, false
	}
	lh := line_height if is_positive_finite(line_height) else base_size * 1.2
	sp := space_advance if is_positive_finite(space_advance) else base_size * 0.5

	f := new(Bitmap_Font, allocator)
	f.texture = texture_retain(texture)
	f.base_size = base_size
	f.line_height = lh
	f.space_advance = sp
	f.extra = make(map[rune]Bitmap_Glyph_Entry, 16, allocator)
	f.allocator = allocator
	return f, true
}

// Convenience constructor for uniform top-down grid sprite-sheet fonts.
bitmap_font_create_grid :: proc(
	texture: Texture,
	cols, rows: int,
	first_rune: rune,
	rune_count: int,
	base_size: f64,
	advance_ratio := 1.0,
	allocator := context.allocator,
) -> (
	font: ^Bitmap_Font,
	ok: bool,
) {
	if cols <= 0 || rows <= 0 || rune_count <= 0 || !is_positive_finite(advance_ratio) {
		return nil, false
	}
	f, created := bitmap_font_create(
		texture,
		base_size,
		base_size * 1.2,
		base_size * advance_ratio * 0.6,
		allocator,
	)
	if !created {
		return nil, false
	}

	cell_u := 1.0 / f64(cols)
	cell_v := 1.0 / f64(rows)
	max_cells := min(rune_count, cols * rows)
	for i in 0 ..< max_cells {
		col := i % cols
		row := i / cols
		// Flip row so row 0 maps to the top of the sheet in SpriteKit's bottom-left UV space.
		uv := Rect {
			x      = f64(col) * cell_u,
			y      = 1.0 - f64(row + 1) * cell_v,
			width  = cell_u,
			height = cell_v,
		}
		g := Bitmap_Glyph {
			uv_rect = uv,
			size    = {base_size, base_size},
			offset  = {0, 0},
			advance = base_size * advance_ratio,
		}
		bitmap_font_set_glyph(f, first_rune + rune(i), g)
	}
	return f, true
}

bitmap_font_destroy :: proc(font_ptr: ^^Bitmap_Font) {
	if font_ptr == nil || font_ptr^ == nil {
		return
	}
	f := font_ptr^
	font_ptr^ = nil

	for &e in f.ascii {
		texture_destroy(&e.tex)
		texture_destroy(&e.large_tex)
	}
	for _, &e in f.extra {
		texture_destroy(&e.tex)
		texture_destroy(&e.large_tex)
	}
	delete(f.extra)
	texture_destroy(&f.fallback.tex)
	texture_destroy(&f.fallback.large_tex)
	texture_destroy(&f.texture)
	texture_destroy(&f.large_texture)
	free(f, f.allocator)
}

bitmap_font_set_glyph :: proc(font: ^Bitmap_Font, r: rune, glyph: Bitmap_Glyph) -> bool {
	if font == nil || font.texture.raw == nil {
		return false
	}
	tex, ok := texture_create_subrect(font.texture, glyph.uv_rect)
	if !ok {
		return false
	}
	large_tex: Texture
	if font.large_texture.raw != nil {
		large_tex, _ = texture_create_subrect(font.large_texture, glyph.uv_rect)
	}

	entry := Bitmap_Glyph_Entry {
		glyph     = glyph,
		tex       = tex,
		large_tex = large_tex,
		present   = true,
	}

	if r >= 0 && int(r) < len(font.ascii) {
		texture_destroy(&font.ascii[r].tex)
		texture_destroy(&font.ascii[r].large_tex)
		font.ascii[r] = entry
	} else {
		if prev, exists := &font.extra[r]; exists {
			texture_destroy(&prev.tex)
			texture_destroy(&prev.large_tex)
		}
		font.extra[r] = entry
	}
	font.revision += 1
	return true
}

bitmap_font_set_fallback_glyph :: proc(font: ^Bitmap_Font, glyph: Bitmap_Glyph) -> bool {
	if font == nil || font.texture.raw == nil {
		return false
	}
	tex, ok := texture_create_subrect(font.texture, glyph.uv_rect)
	if !ok {
		return false
	}
	large_tex: Texture
	if font.large_texture.raw != nil {
		large_tex, _ = texture_create_subrect(font.large_texture, glyph.uv_rect)
	}
	texture_destroy(&font.fallback.tex)
	texture_destroy(&font.fallback.large_tex)
	font.fallback = Bitmap_Glyph_Entry {
		glyph     = glyph,
		tex       = tex,
		large_tex = large_tex,
		present   = true,
	}
	font.revision += 1
	return true
}

// Registers a high-resolution alternate sheet sharing the same UV layout, used automatically
// when rendered glyph height (size * pixel_scale) meets or exceeds `pixel_threshold`.
bitmap_font_set_large_sheet :: proc(
	font: ^Bitmap_Font,
	large_texture: Texture,
	pixel_threshold: f64,
) -> bool {
	if font == nil || large_texture.raw == nil || !is_positive_finite(pixel_threshold) {
		return false
	}
	texture_destroy(&font.large_texture)
	font.large_texture = texture_retain(large_texture)
	font.large_threshold = pixel_threshold

	for &e in font.ascii {
		if e.present {
			texture_destroy(&e.large_tex)
			e.large_tex, _ = texture_create_subrect(font.large_texture, e.glyph.uv_rect)
		}
	}
	for _, &e in font.extra {
		if e.present {
			texture_destroy(&e.large_tex)
			e.large_tex, _ = texture_create_subrect(font.large_texture, e.glyph.uv_rect)
		}
	}
	if font.fallback.present {
		texture_destroy(&font.fallback.large_tex)
		font.fallback.large_tex, _ = texture_create_subrect(
			font.large_texture,
			font.fallback.glyph.uv_rect,
		)
	}
	font.revision += 1
	return true
}

@(private = "file")
bitmap_font_lookup :: proc(font: ^Bitmap_Font, r: rune) -> (entry: ^Bitmap_Glyph_Entry, ok: bool) {
	if font == nil {
		return nil, false
	}
	if r >= 0 && int(r) < len(font.ascii) {
		if font.ascii[r].present {
			return &font.ascii[r], true
		}
	} else if e, exists := &font.extra[r]; exists && e.present {
		return e, true
	}
	if font.fallback.present {
		return &font.fallback, true
	}
	return nil, false
}

@(private = "file")
bitmap_font_measure_line_parts :: proc(
	font: ^Bitmap_Font,
	line: string,
) -> (
	base_advance: f64,
	rune_count: int,
) {
	for r in line {
		if r == ' ' {
			base_advance += font.space_advance
		} else if e, ok := bitmap_font_lookup(font, r); ok {
			base_advance += e.glyph.advance
		} else {
			base_advance += font.space_advance
		}
		rune_count += 1
	}
	return base_advance, rune_count
}

@(private = "file")
bitmap_font_measure_line :: proc(
	font: ^Bitmap_Font,
	line: string,
	scale: f64,
	tracking: f64,
) -> f64 {
	base_adv, count := bitmap_font_measure_line_parts(font, line)
	if count == 0 {
		return 0
	}
	return base_adv * scale + f64(count - 1) * tracking
}

// Measures multi-line text rendered at `size` with optional `tracking` between runes.
bitmap_font_measure :: proc(font: ^Bitmap_Font, text: string, size: f64, tracking := 0.0) -> Size {
	if font == nil || !is_positive_finite(size) || len(text) == 0 {
		return {}
	}
	scale := size / font.base_size
	max_w := 0.0
	lines := 0
	rest := text
	for {
		line, ok := strings.split_lines_iterator(&rest)
		if !ok {
			break
		}
		lines += 1
		max_w = max(max_w, bitmap_font_measure_line(font, line, scale, tracking))
	}
	if lines == 0 {
		return {}
	}
	height := size + f64(lines - 1) * font.line_height * scale
	return Size{width = max_w, height = height}
}

// Returns the largest font size <= `max_size` at which `text` fits inside `max_width`,
// keeping `tracking` fixed per gap while scaling glyph advances. Returns 0 if fixed tracking
// alone prevents any positive font size from fitting.
bitmap_font_fit_size :: proc(
	font: ^Bitmap_Font,
	text: string,
	max_size: f64,
	max_width: f64,
	tracking := 0.0,
) -> f64 {
	if font == nil ||
	   !is_positive_finite(max_size) ||
	   !is_positive_finite(max_width) ||
	   !is_finite(tracking) {
		return 0
	}
	if len(text) == 0 {
		return max_size
	}
	best := max_size
	max_scale := max_size / font.base_size
	rest := text
	for {
		line, ok := strings.split_lines_iterator(&rest)
		if !ok {
			break
		}
		base_adv, count := bitmap_font_measure_line_parts(font, line)
		if count == 0 {
			continue
		}
		fixed_track := f64(count - 1) * tracking
		if base_adv * max_scale + fixed_track <= max_width {
			continue
		}
		avail := max_width - fixed_track
		if base_adv <= 0 || avail <= 0 {
			return 0
		}
		best = min(best, font.base_size * (avail / base_adv))
	}
	return best
}

// Emits glyphs for `text` directly into an existing `Sprite_Pool` (without calling
// begin_frame/end_frame), returning the number of glyph sprites emitted.
bitmap_font_emit :: proc(
	font: ^Bitmap_Font,
	pool: ^Sprite_Pool,
	text: string,
	position: Vec2,
	size: f64,
	color := COLOR_WHITE,
	align := Bitmap_Text_Align.Left,
	tracking := 0.0,
	pixel_scale := 1.0,
	z_position := 0.0,
) -> int {
	if font == nil || pool == nil || !is_positive_finite(size) || len(text) == 0 {
		return 0
	}
	use_large :=
		font.large_texture.raw != nil &&
		is_positive_finite(font.large_threshold) &&
		size * max(pixel_scale, 0) >= font.large_threshold

	scale := size / font.base_size
	tint := Color{color.r, color.g, color.b, 1.0}
	emitted_total := 0

	rest := text
	line_idx := 0
	for {
		line, ok := strings.split_lines_iterator(&rest)
		if !ok {
			break
		}
		line_w := bitmap_font_measure_line(font, line, scale, tracking)
		pen_x := position.x
		switch align {
		case .Left:
		case .Center:
			pen_x -= line_w * 0.5
		case .Right:
			pen_x -= line_w
		}
		baseline_y := position.y - f64(line_idx) * font.line_height * scale

		glyph_idx := 0
		for r in line {
			if glyph_idx > 0 {
				pen_x += tracking
			}
			glyph_idx += 1
			if r == ' ' {
				pen_x += font.space_advance * scale
				continue
			}
			entry, found := bitmap_font_lookup(font, r)
			if !found {
				pen_x += font.space_advance * scale
				continue
			}
			tex := entry.large_tex if (use_large && entry.large_tex.raw != nil) else entry.tex
			params := SPRITE_EMIT_DEFAULT
			params.texture = tex
			params.anchor = {0, 0}
			params.position = {
				pen_x + entry.glyph.offset.x * scale,
				baseline_y + entry.glyph.offset.y * scale,
			}
			params.size = {entry.glyph.size.width * scale, entry.glyph.size.height * scale}
			params.color = tint
			params.color_blend = 1.0
			params.alpha = color.a
			params.z_position = z_position
			_, emitted := sprite_pool_emit(pool, params)
			if !emitted {
				return emitted_total
			}
			emitted_total += 1
			pen_x += entry.glyph.advance * scale
		}
		line_idx += 1
	}
	return emitted_total
}

// Emits foreground glyphs at `z_position` followed by `outline_copies` ring copies in
// `outline_color` at `z_position - 0.001` so foreground text is preserved if the pool fills.
bitmap_font_emit_outlined :: proc(
	font: ^Bitmap_Font,
	pool: ^Sprite_Pool,
	text: string,
	position: Vec2,
	size: f64,
	color: Color,
	outline_color: Color,
	outline_radius: f64,
	align := Bitmap_Text_Align.Left,
	tracking := 0.0,
	pixel_scale := 1.0,
	z_position := 0.0,
	outline_copies := 8,
) -> int {
	return bitmap_font_emit_outlined_impl(
		font,
		pool,
		text,
		position,
		size,
		color,
		outline_color,
		outline_radius,
		align,
		tracking,
		pixel_scale,
		z_position,
		outline_copies,
		nil,
	)
}

@(private)
bitmap_font_emit_outlined_impl :: proc(
	font: ^Bitmap_Font,
	pool: ^Sprite_Pool,
	text: string,
	position: Vec2,
	size: f64,
	color: Color,
	outline_color: Color,
	outline_radius: f64,
	align := Bitmap_Text_Align.Left,
	tracking := 0.0,
	pixel_scale := 1.0,
	z_position := 0.0,
	outline_copies := 8,
	out_passes: ^int = nil,
) -> int {
	if out_passes != nil {
		out_passes^ = 0
	}
	if font == nil ||
	   pool == nil ||
	   !is_positive_finite(size) ||
	   len(text) == 0 ||
	   pool.active >= len(pool.slots) {
		return 0
	}
	if out_passes != nil {
		out_passes^ += 1
	}
	total := bitmap_font_emit(
		font,
		pool,
		text,
		position,
		size,
		color,
		align,
		tracking,
		pixel_scale,
		z_position,
	)
	if total > 0 &&
	   outline_copies > 0 &&
	   is_positive_finite(outline_radius) &&
	   pool.active < len(pool.slots) {
		for i in 0 ..< outline_copies {
			if pool.active >= len(pool.slots) {
				break
			}
			if out_passes != nil {
				out_passes^ += 1
			}
			ang := f64(i) * math.TAU / f64(outline_copies)
			off := Vec2{math.cos(ang), math.sin(ang)} * outline_radius
			emitted := bitmap_font_emit(
				font,
				pool,
				text,
				position + off,
				size,
				outline_color,
				align,
				tracking,
				pixel_scale,
				z_position - 0.001,
			)
			total += emitted
			if emitted == 0 {
				break
			}
		}
	}
	return total
}

// ===================================================================
// Bitmap_Text (Retained Diffing Glyph Node)
// ===================================================================

Bitmap_Text_Align :: enum {
	Left,
	Center,
	Right,
}

Bitmap_Text :: struct {
	font:             ^Bitmap_Font,
	pool:             ^Sprite_Pool,
	cached_text:      [dynamic]u8,
	cached_size:      f64,
	cached_color:     Color,
	cached_align:     Bitmap_Text_Align,
	cached_tracking:  f64,
	cached_use_large: bool,
	cached_revision:  u64,
	has_layout:       bool,
	layout_count:     int,
	allocator:        runtime.Allocator,
}

bitmap_text_create :: proc(
	font: ^Bitmap_Font,
	max_glyphs := 64,
	allocator := context.allocator,
) -> (
	bt: ^Bitmap_Text,
	ok: bool,
) {
	if font == nil || max_glyphs <= 0 {
		return nil, false
	}
	pool, pool_ok := sprite_pool_create(max_glyphs, Texture{}, allocator)
	if !pool_ok {
		return nil, false
	}

	t := new(Bitmap_Text, allocator)
	t.font = font
	t.pool = pool
	t.cached_text = make([dynamic]u8, 0, max_glyphs, allocator)
	t.allocator = allocator
	return t, true
}

bitmap_text_destroy :: proc(bt_ptr: ^^Bitmap_Text) {
	if bt_ptr == nil || bt_ptr^ == nil {
		return
	}
	bt := bt_ptr^
	bt_ptr^ = nil

	sprite_pool_destroy(&bt.pool)
	delete(bt.cached_text)
	free(bt, bt.allocator)
}

bitmap_text_root :: proc(bt: ^Bitmap_Text) -> Node {
	if bt == nil {
		return {}
	}
	return sprite_pool_root(bt.pool)
}

bitmap_text_glyph_count :: proc(bt: ^Bitmap_Text) -> int {
	if bt == nil {
		return 0
	}
	return sprite_pool_active_count(bt.pool)
}

// Updates the rendered bitmap glyphs, skipping work when text and style are unchanged.
bitmap_text_set :: proc(
	bt: ^Bitmap_Text,
	text: string,
	size: f64,
	color := COLOR_WHITE,
	align := Bitmap_Text_Align.Left,
	tracking := 0.0,
	pixel_scale := 1.0,
) {
	if bt == nil || bt.font == nil || !is_positive_finite(size) {
		return
	}
	f := bt.font
	use_large :=
		f.large_texture.raw != nil &&
		is_positive_finite(f.large_threshold) &&
		size * max(pixel_scale, 0) >= f.large_threshold

	if bt.has_layout &&
	   bt.cached_revision == f.revision &&
	   string(bt.cached_text[:]) == text &&
	   bt.cached_size == size &&
	   bt.cached_color == color &&
	   bt.cached_align == align &&
	   bt.cached_tracking == tracking &&
	   bt.cached_use_large == use_large {
		return
	}

	clear(&bt.cached_text)
	append(&bt.cached_text, ..transmute([]u8)text)
	bt.cached_size = size
	bt.cached_color = color
	bt.cached_align = align
	bt.cached_tracking = tracking
	bt.cached_use_large = use_large
	bt.cached_revision = f.revision
	bt.has_layout = true
	bt.layout_count += 1

	sprite_pool_begin_frame(bt.pool)
	bitmap_font_emit(f, bt.pool, text, {0, 0}, size, color, align, tracking, pixel_scale)
	sprite_pool_end_frame(bt.pool)
}
