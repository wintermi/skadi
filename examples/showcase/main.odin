#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

// Interactive verification showcase for:
// - Lighting_2D RGB tinting (`a_tint`), packed textures, and Sprite_Pool slot reset (`lighting_2d`)
// - Overlay scissor clipping, partial arcs, ellipses, rounded rects, and tapered gradient ribbons
// - In-place Shape path updates (`shape_set_arc`, `shape_set_points`, rounded caps) inside Crop
// - Pooled & outlined Bitmap_Font emission (`bitmap_font_emit`, `bitmap_font_emit_outlined`)
// - Post_Pipeline bloom `upsample_spread`, `app_fps`, and Audio_Engine route-change recovery
package main

import "core:fmt"
import "core:math"
import "core:sync"
import "skadi:skadi"

SCENE_W :: 1280.0
SCENE_H :: 720.0
ARENA_RECT :: skadi.Rect{60, 60, SCENE_W - 120, SCENE_H - 140}
SCARF_NODES :: 12

Showcase :: struct {
	app:           ^skadi.App,
	lighting:      ^skadi.Lighting_2D,
	sheet:         skadi.Texture,
	albedo_sub:    skadi.Texture,
	font_tex:      skadi.Texture,
	font:          ^skadi.Bitmap_Font,
	lit_pool:      ^skadi.Sprite_Pool,
	text_pool:     ^skadi.Sprite_Pool,
	fuse_shape:    skadi.Shape,
	chevron_shape: skadi.Shape,
	audio_eng:     skadi.Audio_Engine,
	audio_stream:  ^skadi.Audio_Stream,
	audio_phase:   f64,
	audio_ready:   bool,
	audio_muted:   bool,
	route_changes: int,
	route_lock:    sync.Mutex,
	scissor_on:    bool,
	wide_bloom:    bool,
	shuffle_slots: bool,
	time:          f64,
	last_time:     f64,
	has_time:      bool,
}

@(private = "file")
demo: Showcase

make_packed_disc_texture :: proc(n: int) -> (sheet: skadi.Texture, sub: skadi.Texture, ok: bool) {
	albedo := make([]u8, n * n * 4, context.temp_allocator)
	normals := make([]u8, n * n * 4, context.temp_allocator)
	half := f64(n) * 0.5

	for y in 0 ..< n {
		for x in 0 ..< n {
			nx := (f64(x) + 0.5 - half) / (half - 2.0)
			ny := (f64(y) + 0.5 - half) / (half - 2.0)
			r2 := nx * nx + ny * ny
			if r2 > 1.0 {
				continue
			}
			nz := math.sqrt(max(1.0 - r2, 0.0))
			cov := u8(clamp((1.0 - math.sqrt(r2)) * 18.0, 0.0, 1.0) * 255.0)
			i := (y * n + x) * 4

			// Neutral bright albedo so Lighting_2D `a_tint` shows cleanly.
			albedo[i + 0] = 220
			albedo[i + 1] = 220
			albedo[i + 2] = 225
			albedo[i + 3] = cov

			// Y-down normal map with coverage in alpha to verify opaque normal packing.
			normals[i + 0] = u8(clamp(nx * 0.5 + 0.5, 0, 1) * 255.0)
			normals[i + 1] = u8(clamp(-ny * 0.5 + 0.5, 0, 1) * 255.0)
			normals[i + 2] = u8(clamp(nz * 0.5 + 0.5, 0, 1) * 255.0)
			normals[i + 3] = cov
		}
	}

	opts := skadi.Texture_Options {
		filter      = .Linear,
		mipmaps     = false,
		flipped     = false,
		premultiply = true,
	}
	return skadi.lighting_2d_create_packed_texture(albedo, normals, n, n, opts, inset_px = 0.5)
}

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

make_font :: proc() -> (tex: skadi.Texture, font: ^skadi.Bitmap_Font) {
	COLS :: 16
	ROWS :: 4
	CELL :: 8
	W :: COLS * CELL
	H :: ROWS * CELL

	px := make([]u8, W * H * 4, context.temp_allocator)
	for idx in 0 ..< 64 {
		col := idx % COLS
		row := idx / COLS
		ox, oy := col * CELL + 1, row * CELL
		for gy in 0 ..< 7 {
			bits := FONT_5X7[idx][gy]
			for gx in 0 ..< 5 {
				if (bits & (1 << uint(4 - gx))) != 0 {
					i := ((oy + gy) * W + (ox + gx)) * 4
					px[i + 0], px[i + 1], px[i + 2], px[i + 3] = 255, 255, 255, 255
				}
			}
		}
	}
	opts := skadi.Texture_Options {
		filter      = .Nearest,
		mipmaps     = false,
		flipped     = true,
		premultiply = true,
	}
	tex, _ = skadi.texture_create_rgba8_straight(px, W, H, opts)
	font, _ = skadi.bitmap_font_create_grid(tex, COLS, ROWS, ' ', 64, 16.0, 0.85)
	return
}

render_audio :: proc(out: [][2]f32, sample_rate: f64, user_data: rawptr) {
	d := (^Showcase)(user_data)
	step := 220.0 / sample_rate
	for &frame in out {
		d.audio_phase += step
		if d.audio_phase >= 1.0 {
			d.audio_phase -= 1.0
		}
		v := f32(math.sin(d.audio_phase * math.TAU) * 0.04)
		frame = {v, v}
	}
}

showcase_start_audio :: proc(
	d: ^Showcase,
	eng: skadi.Audio_Engine,
	start_fn: proc(eng: skadi.Audio_Engine) -> bool = skadi.audio_engine_start,
) {
	sync.mutex_lock(&d.route_lock)
	before_routes := d.route_changes
	sync.mutex_unlock(&d.route_lock)

	skadi.audio_engine_set_config_change_callback(eng, on_audio_config_change, d)
	started := start_fn(eng)
	sync.mutex_lock(&d.route_lock)
	if d.route_changes == before_routes {
		d.audio_ready = started
	}
	sync.mutex_unlock(&d.route_lock)
}

on_audio_config_change :: proc(eng: skadi.Audio_Engine, restarted: bool, user_data: rawptr) {
	d := (^Showcase)(user_data)
	sync.mutex_lock(&d.route_lock)
	has_stream := d.audio_stream != nil
	sync.mutex_unlock(&d.route_lock)

	ready := has_stream && (restarted || skadi.audio_engine_is_running(eng))
	if has_stream && !ready {
		// Retry startup outside route_lock when initial startup failed (no output device at
		// launch), enabling playback and subsequent automatic recovery once a device appears.
		ready = skadi.audio_engine_start(eng)
	}

	sync.mutex_lock(&d.route_lock)
	d.route_changes += 1
	d.audio_ready = d.audio_stream != nil && ready
	sync.mutex_unlock(&d.route_lock)
}

on_key_down :: proc(scene: skadi.Scene, ev: skadi.Key_Event, user_data: rawptr) {
	_ = scene
	_ = user_data
	if ev.is_repeat {
		return
	}
	#partial switch ev.key {
	case .Escape:
		skadi.app_quit(demo.app)
	case .S:
		demo.scissor_on = !demo.scissor_on
	case .W:
		demo.wide_bloom = !demo.wide_bloom
	case .T:
		demo.shuffle_slots = !demo.shuffle_slots
	case .M:
		sync.mutex_lock(&demo.route_lock)
		ready := demo.audio_ready
		sync.mutex_unlock(&demo.route_lock)
		if ready && demo.audio_stream != nil {
			demo.audio_muted = !demo.audio_muted
			skadi.audio_stream_set_muted(demo.audio_stream, demo.audio_muted)
		}
	}
}

on_update :: proc(scene: skadi.Scene, current_time: f64, user_data: rawptr) {
	_ = scene
	_ = user_data
	defer free_all(context.temp_allocator)

	dt := 0.0
	if demo.has_time {
		dt = clamp(current_time - demo.last_time, 0, 0.05)
	}
	demo.last_time = current_time
	demo.has_time = true
	demo.time += dt

	// 1. Update Lighting_2D with orbiting warm + cyan lights.
	drawable := skadi.app_drawable_size(demo.app)
	fit, fit_ok := skadi.canvas_fit({SCENE_W, SCENE_H}, drawable)
	if fit_ok && demo.lighting != nil {
		skadi.lighting_2d_set_light_height(demo.lighting, f32(80.0 * fit.scale))
		skadi.lighting_2d_set_max_radius(demo.lighting, f32(1600.0 * fit.scale))
		skadi.lighting_2d_clear(demo.lighting)

		l1 := skadi.Vec2 {
			SCENE_W * 0.5 + math.cos(demo.time * 1.1) * 340,
			390 + math.sin(demo.time * 1.7) * 90,
		}
		l2 := skadi.Vec2 {
			SCENE_W * 0.5 + math.cos(demo.time * 0.8 + math.PI) * 300,
			310 + math.sin(demo.time * 1.3) * 100,
		}
		skadi.lighting_2d_add(
			demo.lighting,
			skadi.Light_2D {
				position = skadi.canvas_to_viewport(fit, l1),
				radius = f32(420 * fit.scale),
				color = {1.5, 0.8, 0.35},
			},
		)
		skadi.lighting_2d_add(
			demo.lighting,
			skadi.Light_2D {
				position = skadi.canvas_to_viewport(fit, l2),
				radius = f32(380 * fit.scale),
				color = {0.35, 1.3, 1.5},
			},
		)
		skadi.lighting_2d_upload(demo.lighting, drawable)
	}

	// 2. Emit 5 tinted/untinted normal-mapped sprites through Sprite_Pool (`lighting_2d = true`).
	tints := [5]struct {
		col:   skadi.Color,
		blend: f64,
		flip:  bool,
	} {
		{skadi.COLOR_WHITE, 0.0, false},
		{skadi.color_rgb8(190, 255, 120), 1.0, false}, // Stencil lime
		{skadi.color_rgb8(255, 130, 230), 1.0, true}, // Stencil magenta (flipped X)
		{skadi.color_rgb8(170, 225, 255), 1.0, false}, // Frozen crystal
		{skadi.color_rgb8(100, 70, 185), 1.0, true}, // Shadow echo (flipped X)
	}
	offset := int(demo.time * 2.0) % len(tints) if demo.shuffle_slots else 0

	skadi.sprite_pool_begin_frame(demo.lit_pool)
	for slot_idx in 0 ..< len(tints) {
		k := (slot_idx + offset) % len(tints)
		p := skadi.SPRITE_EMIT_DEFAULT
		p.texture = demo.albedo_sub
		p.position = {220 + f64(k) * 210, 410}
		p.size = {104, 104}
		p.rotation = demo.time * 0.8 if k == 2 else 0
		p.scale = {-1, 1} if tints[k].flip else {1, 1}
		p.color = tints[k].col
		p.color_blend = tints[k].blend
		p.shader = skadi.lighting_2d_shader(demo.lighting)
		p.lighting_2d = true
		skadi.sprite_pool_emit(demo.lit_pool, p)
	}
	skadi.sprite_pool_end_frame(demo.lit_pool)

	// 3. In-place Shape arc & polygon updates inside the clipped arena Crop node.
	fuse_frac := 1.0 - math.mod(demo.time * 0.25, 1.0)
	skadi.shape_set_arc(
		demo.fuse_shape,
		46,
		math.PI * 0.5,
		math.PI * 0.5 - math.TAU * fuse_frac,
		true,
	)
	skadi.node_set_rotation(demo.chevron_shape, demo.time * 1.4)

	// 4. Pooled & outlined Bitmap_Font banner + live FPS readout.
	sync.mutex_lock(&demo.route_lock)
	routes := demo.route_changes
	audio_ready := demo.audio_ready
	sync.mutex_unlock(&demo.route_lock)
	audio_label := "N/A" if !audio_ready else ("MUTE" if demo.audio_muted else "ON")

	skadi.sprite_pool_begin_frame(demo.text_pool)
	skadi.bitmap_font_emit_outlined(
		demo.font,
		demo.text_pool,
		"SKADI SHOWCASE",
		{SCENE_W * 0.5, 540},
		38,
		skadi.color_rgb8(255, 215, 115),
		skadi.color_rgb8(18, 12, 32),
		2.8,
		.Center,
		tracking = 2.0,
		z_position = 20,
		outline_copies = 8,
	)
	hud := fmt.tprintf(
		"FPS %.0f  SCISSOR:%s(S)  BLOOM:%s(W)  SHUFFLE:%s(T)  AUDIO:%s(M)  ROUTES:%d",
		skadi.app_fps(demo.app),
		"ON" if demo.scissor_on else "OFF",
		"WIDE" if demo.wide_bloom else "TIGHT",
		"ON" if demo.shuffle_slots else "OFF",
		audio_label,
		routes,
	)
	skadi.bitmap_font_emit(
		demo.font,
		demo.text_pool,
		hud,
		{SCENE_W * 0.5, SCENE_H - 46},
		15,
		skadi.color_rgb8(170, 235, 240),
		.Center,
		tracking = 1.0,
		z_position = 25,
	)
	skadi.sprite_pool_end_frame(demo.text_pool)

	// 5. Post_Pipeline bloom spread toggle.
	if pp := skadi.app_post_pipeline(demo.app); pp != nil {
		bloom := skadi.POST_BLOOM_DEFAULT
		bloom.upsample_spread = 1.0 if demo.wide_bloom else 0.5
		skadi.post_pipeline_set_bloom(pp, bloom)
	}
}

on_render_overlay :: proc(app: ^skadi.App, ov: ^skadi.Overlay) {
	_ = app

	// Unclipped rounded-rect accent bar in the bottom margin (below ARENA_RECT, clear of HUD text).
	skadi.overlay_clear_scissor(ov)
	skadi.overlay_set_blend_mode(ov, .Alpha)
	skadi.overlay_rounded_rect(
		ov,
		{520, 18, 240, 24},
		12,
		skadi.color_rgba(0.18, 0.14, 0.34, 0.75),
	)

	// Arena frame outline.
	skadi.overlay_set_blend_mode(ov, .Add)
	skadi.overlay_rect_outline(ov, ARENA_RECT, 2.5, skadi.color_rgba(0.3, 0.85, 0.9, 0.8))

	// Scissored arena primitives: intentionally extend past ARENA_RECT when scissor is OFF.
	if demo.scissor_on {
		skadi.overlay_set_scissor(ov, ARENA_RECT)
	}

	// Translucent mist ellipses drifting across the arena floor (crossing left/right edges).
	skadi.overlay_set_blend_mode(ov, .Alpha)
	for i in 0 ..< 3 {
		x := math.mod(demo.time * (50 + f64(i) * 18) + f64(i) * 440, SCENE_W + 300) - 150
		skadi.overlay_ellipse(
			ov,
			{x, 120 + f64(i) * 28},
			180,
			20,
			skadi.color_rgba(0.6, 0.7, 0.9, 0.22),
		)
	}

	// Tapered gradient ribbon waving like Kit's scarf with round end caps.
	scarf: [SCARF_NODES]skadi.Vec2
	for i in 0 ..< SCARF_NODES {
		u := f64(i) / f64(SCARF_NODES - 1)
		scarf[i] = {220 + f64(i) * 22, 230 + math.sin(demo.time * 5.0 - u * 4.5) * (8 + 26 * u)}
	}
	skadi.overlay_ribbon_tapered(
		ov,
		scarf[:],
		14,
		4,
		skadi.color_rgb8(235, 95, 90),
		skadi.color_rgb8(140, 40, 65),
		round_caps = true,
	)

	// Additive partial arcs (spinning rift arcs + countdown progress arc).
	skadi.overlay_set_blend_mode(ov, .Add)
	rift_center := skadi.Vec2{980, 230}
	for k in 0 ..< 3 {
		a0 := demo.time * 2.4 + f64(k) * (math.TAU / 3.0)
		skadi.overlay_arc(
			ov,
			rift_center,
			44,
			50,
			a0,
			a0 + 0.95,
			skadi.color_rgba(0.9, 0.5, 1.4, 0.95),
			32,
		)
	}
	prog := 1.0 - math.mod(demo.time * 0.3, 1.0)
	skadi.overlay_arc(
		ov,
		{640, 230},
		40,
		46,
		math.PI * 0.5,
		math.PI * 0.5 - math.TAU * prog,
		skadi.color_rgba(1.4, 0.9, 0.35, 0.95),
		40,
	)
}

on_will_terminate :: proc(app: ^skadi.App) {
	_ = app
	// Clear and drain route callbacks outside route_lock before tearing down the stream.
	skadi.audio_engine_set_config_change_callback(demo.audio_eng, nil)
	skadi.audio_stream_destroy(&demo.audio_stream, demo.audio_eng)
	skadi.audio_engine_destroy(&demo.audio_eng)
	skadi.sprite_pool_destroy(&demo.lit_pool)
	skadi.sprite_pool_destroy(&demo.text_pool)
	skadi.bitmap_font_destroy(&demo.font)
	skadi.texture_destroy(&demo.font_tex)
	skadi.texture_destroy(&demo.albedo_sub)
	skadi.texture_destroy(&demo.sheet)
	skadi.lighting_2d_destroy(&demo.lighting)
}

on_ready :: proc(app: ^skadi.App) {
	defer free_all(context.temp_allocator)

	scene := skadi.scene_create({SCENE_W, SCENE_H})
	defer skadi.scene_destroy(&scene)
	skadi.scene_set_scale_mode(scene, .AspectFit)
	skadi.scene_set_background_color(scene, skadi.color_hex(0x0A0818))

	lcfg := skadi.LIGHTING_2D_DEFAULT_CONFIG
	lcfg.ambient = {0.35, 0.32, 0.42}
	lcfg.key_dir = {0.4, 0.5, 0.7}
	lcfg.key_color = {0.45, 0.40, 0.38}
	lcfg.normal_uv_offset = {0.5, 0.0}
	lcfg.invert_normal_y = true
	lighting, _ := skadi.lighting_2d_create(lcfg)

	sheet, sub, _ := make_packed_disc_texture(128)
	font_tex, font := make_font()
	lit_pool, _ := skadi.sprite_pool_create(16)
	text_pool, _ := skadi.sprite_pool_create(1024)

	// Clipped arena Crop node hosting the lit pool + in-place updating Shape nodes.
	crop := skadi.crop_create()
	defer skadi.node_destroy(&crop)
	mask := skadi.sprite_create_color(skadi.COLOR_WHITE, {ARENA_RECT.width, ARENA_RECT.height})
	defer skadi.node_destroy(&mask)
	skadi.node_set_position(
		mask,
		{ARENA_RECT.x + ARENA_RECT.width * 0.5, ARENA_RECT.y + ARENA_RECT.height * 0.5},
	)
	skadi.crop_set_mask(crop, mask)
	skadi.node_add_child(scene, crop)

	skadi.node_add_child(crop, skadi.sprite_pool_root(lit_pool))

	// Rounded-rect HUD card in the scene below the pooled HUD glyphs (z=25) so overlay never occludes text.
	hud_card := skadi.shape_create_rect_at({40, SCENE_H - 64, SCENE_W - 80, 44}, 14)
	defer skadi.node_destroy(&hud_card)
	skadi.shape_set_fill_color(hud_card, skadi.color_rgba(0.06, 0.05, 0.14, 0.85))
	skadi.shape_set_stroke_color(hud_card, skadi.color_rgba(0.3, 0.85, 0.9, 0.45))
	skadi.shape_set_line_width(hud_card, 1.5)
	skadi.node_set_z_position(hud_card, 10)
	skadi.node_add_child(scene, hud_card)

	skadi.node_add_child(scene, skadi.sprite_pool_root(text_pool))

	fuse := skadi.shape_create_arc(46, 0, math.TAU)
	defer skadi.node_destroy(&fuse)
	skadi.node_set_position(fuse, {640, 230})
	skadi.shape_set_fill_color(fuse, skadi.COLOR_CLEAR)
	skadi.shape_set_stroke_color(fuse, skadi.color_rgb8(90, 240, 230))
	skadi.shape_set_line_width(fuse, 4.0)
	skadi.shape_set_line_cap(fuse, .Round)
	skadi.node_add_child(crop, fuse)

	tri := [3]skadi.Vec2{{0, 22}, {-16, -14}, {16, -14}}
	chev := skadi.shape_create_polygon(tri[:])
	defer skadi.node_destroy(&chev)
	skadi.node_set_position(chev, {980, 230})
	skadi.shape_set_fill_color(chev, skadi.color_rgba(0.65, 0.35, 1.0, 0.55))
	skadi.shape_set_stroke_color(chev, skadi.color_rgb8(230, 190, 255))
	skadi.shape_set_line_width(chev, 2.5)
	skadi.shape_set_line_join(chev, .Round)
	skadi.node_add_child(crop, chev)

	demo = Showcase {
		app           = app,
		lighting      = lighting,
		sheet         = sheet,
		albedo_sub    = sub,
		font_tex      = font_tex,
		font          = font,
		lit_pool      = lit_pool,
		text_pool     = text_pool,
		fuse_shape    = fuse,
		chevron_shape = chev,
		audio_muted   = true,
		scissor_on    = true,
		wide_bloom    = true,
		shuffle_slots = true,
	}

	if eng, eng_ok := skadi.audio_engine_create(); eng_ok {
		demo.audio_eng = eng
		if stream, stream_ok := skadi.audio_stream_create(eng, render_audio, &demo, 48000.0);
		   stream_ok {
			demo.audio_stream = stream
			skadi.audio_stream_set_muted(stream, demo.audio_muted)
			showcase_start_audio(&demo, eng)
		}
	}

	skadi.scene_set_callbacks(scene, skadi.Scene_Callbacks{on_update = on_update})
	skadi.scene_set_input_callbacks(scene, skadi.Input_Callbacks{on_key_down = on_key_down})
	skadi.app_present_scene(app, scene)
}

main :: proc() {
	skadi.run(
		skadi.App_Config {
			title = "Skadi Showcase",
			size = {SCENE_W, SCENE_H},
			resizable = true,
			render_backend = .Metal_Pipeline,
			ignores_sibling_order = true,
			preferred_fps = 120,
			on_ready = on_ready,
			on_render_overlay = on_render_overlay,
			on_will_terminate = on_will_terminate,
		},
	)
}
