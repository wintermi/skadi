#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:fmt"
import "core:math"
import "skadi:skadi"

SCENE_W :: 960.0
SCENE_H :: 540.0
LIGHT_COUNT :: 12

Active_Wave :: struct {
	uv:     [2]f32,
	age:    f32,
	active: bool,
}

Post_Demo :: struct {
	app:           ^skadi.App,
	lighting:      ^skadi.Lighting_2D,
	spheres:       [6]skadi.Sprite,
	hud:           skadi.Label,
	waves:         [4]Active_Wave,
	next_wave:     int,
	bloom_enabled: bool,
	show_debug:    bool,
	grade_idx:     int,
	time:          f64,
	last_time:     f64,
	has_time:      bool,
}

@(private = "file")
demo: Post_Demo

GRADES := [3]skadi.Post_Grade {
	{
		lift = {0.01, 0.00, 0.03},
		gamma = {1.0, 1.0, 1.05},
		gain = {1.05, 1.0, 1.1},
		vignette = 0.35,
	},
	{
		lift = {0.03, 0.01, 0.00},
		gamma = {1.05, 1.0, 0.95},
		gain = {1.12, 1.0, 0.9},
		vignette = 0.30,
	},
	skadi.POST_GRADE_NEUTRAL,
}

GRADE_NAMES := [3]string{"Miami Neon", "Warm Sunset", "Neutral"}

// Generates a side-by-side albedo (left half) + hemisphere normal map (right half) texture.
make_lit_sphere_texture :: proc(n: int) -> (tex: skadi.Texture, ok: bool) {
	pixels := make([]u8, 2 * n * n * 4, context.temp_allocator)
	defer delete(pixels, context.temp_allocator)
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
			alpha := u8(clamp((1.0 - math.sqrt(r2)) * 20.0, 0.0, 1.0) * 255.0)

			// Left half: cool metallic slate albedo.
			left_i := (y * (2 * n) + x) * 4
			pixels[left_i + 0] = 170
			pixels[left_i + 1] = 190
			pixels[left_i + 2] = 215
			pixels[left_i + 3] = alpha

			// Right half: tangent-space normal (x right, y up, z out) encoded in 0..255.
			right_i := (y * (2 * n) + (n + x)) * 4
			pixels[right_i + 0] = u8(clamp(nx * 0.5 + 0.5, 0, 1) * 255.0)
			pixels[right_i + 1] = u8(clamp(ny * 0.5 + 0.5, 0, 1) * 255.0)
			pixels[right_i + 2] = u8(clamp(nz * 0.5 + 0.5, 0, 1) * 255.0)
			pixels[right_i + 3] = 255
		}
	}

	opts := skadi.Texture_Options {
		filter      = .Linear,
		mipmaps     = true,
		flipped     = false,
		premultiply = true,
	}
	return skadi.texture_create_rgba8_straight(pixels, 2 * n, n, opts)
}

spawn_wave :: proc(uv: [2]f32) {
	demo.waves[demo.next_wave] = Active_Wave {
		uv     = uv,
		age    = 0,
		active = true,
	}
	demo.next_wave = (demo.next_wave + 1) % len(demo.waves)
}

light_pos_and_color :: proc(i: int, t: f64) -> (pos: skadi.Vec2, col: [3]f32) {
	ang := t * (0.65 + 0.08 * f64(i % 4)) + f64(i) * (math.TAU / LIGHT_COUNT)
	rx := 240.0 + 130.0 * math.sin(t * 0.4 + f64(i))
	ry := 130.0 + 70.0 * math.cos(t * 0.5 + f64(i) * 1.3)
	pos = {SCENE_W * 0.5 + math.cos(ang) * rx, SCENE_H * 0.5 + math.sin(ang) * ry}
	hue := f64(i) / LIGHT_COUNT * math.TAU
	col = {
		f32(1.2 + 0.9 * math.sin(hue)),
		f32(1.1 + 0.9 * math.sin(hue + 2.094)),
		f32(1.3 + 0.9 * math.sin(hue + 4.188)),
	}
	return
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
	case .Space:
		spawn_wave({0.5, 0.5})
	case .B:
		demo.bloom_enabled = !demo.bloom_enabled
	case .D:
		demo.show_debug = !demo.show_debug
	case .G:
		demo.grade_idx = (demo.grade_idx + 1) % len(GRADES)
	}
}

on_mouse_down :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	_ = scene
	_ = user_data
	drawable := skadi.app_drawable_size(demo.app)
	fit, ok := skadi.canvas_fit({SCENE_W, SCENE_H}, drawable)
	if !ok {
		return
	}
	vp := skadi.canvas_to_viewport(fit, ev.position)
	u := clamp(f32(vp.x / drawable.width), 0, 1)
	// Metal post-process UVs have origin at top-left, while viewport coordinates are bottom-left.
	v := clamp(f32(1.0 - vp.y / drawable.height), 0, 1)
	spawn_wave({u, v})
}

update_lighting :: proc(d: ^Post_Demo, drawable: skadi.Size, fit: skadi.Canvas_Fit) {
	if d == nil || d.lighting == nil {
		return
	}
	// Upload orbiting HDR point lights into Lighting_2D's 64x2 data texture, preserving
	// AspectFit letterboxing and scaling light_height with drawable scale for Retina parity.
	d.lighting.config.light_height = f32(90.0 * fit.scale)
	skadi.lighting_2d_clear(d.lighting)
	for i in 0 ..< LIGHT_COUNT {
		pos, col := light_pos_and_color(i, d.time)
		skadi.lighting_2d_add(
			d.lighting,
			skadi.Light_2D {
				position = skadi.canvas_to_viewport(fit, pos),
				radius = f32(280.0 * fit.scale),
				color = col,
			},
		)
	}
	skadi.lighting_2d_upload(d.lighting, drawable)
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

	drawable := skadi.app_drawable_size(demo.app)
	fit, fit_ok := skadi.canvas_fit({SCENE_W, SCENE_H}, drawable)
	if fit_ok {
		update_lighting(&demo, drawable, fit)
	}

	// Update Metal Post_Pipeline bloom, grading, and shockwaves.
	if pp := skadi.app_post_pipeline(demo.app); pp != nil {
		bloom := skadi.POST_BLOOM_DEFAULT
		bloom.enabled = demo.bloom_enabled
		skadi.post_pipeline_set_bloom(pp, bloom)
		skadi.post_pipeline_set_grade(pp, GRADES[demo.grade_idx])

		skadi.post_pipeline_clear_shockwaves(pp)
		for &w in demo.waves {
			if !w.active {
				continue
			}
			w.age += f32(dt)
			if w.age >= 0.85 {
				w.active = false
				continue
			}
			fade := 1.0 - w.age / 0.85
			skadi.post_pipeline_add_shockwave(
				pp,
				skadi.Post_Shockwave {
					uv = w.uv,
					radius_px = w.age * f32(drawable.width) * 0.7,
					strength_px = 26.0 * fade * fade * f32(fit.scale if fit_ok else 1.0),
				},
			)
		}
	}

	skadi.label_set_text(
		demo.hud,
		fmt.tprintf(
			"Bloom: %s (B)  |  Grade: %s (G)  |  Debug: %s (D)  |  Click/Space: Shockwave  |  Esc: Quit",
			"ON" if demo.bloom_enabled else "OFF",
			GRADE_NAMES[demo.grade_idx],
			"ON" if demo.show_debug else "OFF",
		),
	)
}

on_render_overlay :: proc(app: ^skadi.App, ov: ^skadi.Overlay) {
	_ = app
	skadi.overlay_set_blend_mode(ov, .Add)
	for i in 0 ..< LIGHT_COUNT {
		pos, col := light_pos_and_color(i, demo.time)
		// HDR color (> 1.0) drives the Metal Kawase bloom pyramid cleanly.
		hdr := skadi.color_rgba(f64(col[0]) * 1.4, f64(col[1]) * 1.4, f64(col[2]) * 1.4, 0.9)
		skadi.overlay_circle(ov, pos, 7.0, hdr, 16)
		skadi.overlay_ring(
			ov,
			pos,
			8.0,
			12.0,
			skadi.color_rgba(f64(col[0]), f64(col[1]), f64(col[2]), 0.35),
			18,
		)

		trail: [6]skadi.Vec2
		for k in 0 ..< len(trail) {
			tp, _ := light_pos_and_color(i, demo.time - f64(k) * 0.03)
			trail[k] = tp
		}
		skadi.overlay_ribbon(
			ov,
			trail[:],
			3.0,
			skadi.color_rgba(f64(col[0]), f64(col[1]), f64(col[2]), 0.3),
		)
	}
}

on_render_post_overlay :: proc(app: ^skadi.App, ov: ^skadi.Overlay) {
	_ = app
	if !demo.show_debug {
		return
	}
	// Drawn after bloom and shockwaves so debug bounds stay sharp and un-distorted.
	skadi.overlay_set_blend_mode(ov, .Alpha)
	for sp in demo.spheres {
		p := skadi.node_position(sp)
		skadi.overlay_rect_outline(
			ov,
			{p.x - 56, p.y - 56, 112, 112},
			1.5,
			skadi.color_hex(0x22C55E, 0.85),
		)
	}
}

on_will_terminate :: proc(app: ^skadi.App) {
	_ = app
	skadi.lighting_2d_destroy(&demo.lighting)
}

on_ready :: proc(app: ^skadi.App) {
	defer free_all(context.temp_allocator)

	scene := skadi.scene_create({SCENE_W, SCENE_H})
	defer skadi.scene_destroy(&scene)
	skadi.scene_set_scale_mode(scene, .AspectFit)
	skadi.scene_set_background_color(scene, skadi.color_hex(0x060812))

	lcfg := skadi.LIGHTING_2D_DEFAULT_CONFIG
	lcfg.ambient = {0.14, 0.14, 0.20}
	lcfg.key_dir = {-0.3, 0.7, 0.65}
	lcfg.key_color = {0.35, 0.40, 0.50}
	lcfg.normal_uv_offset = {0.5, 0.0}
	lcfg.light_height = 90.0
	lighting, lighting_ok := skadi.lighting_2d_create(lcfg)
	if !lighting_ok {
		fmt.eprintln("postprocess: lighting_2d_create failed; continuing without 2D lighting")
	}

	sheet, sheet_ok := make_lit_sphere_texture(128)
	defer skadi.texture_destroy(&sheet)
	albedo_sub: skadi.Texture
	if sheet_ok {
		albedo_sub, _ = skadi.texture_create_subrect(sheet, {0.0, 0.0, 0.5, 1.0})
	}
	defer skadi.texture_destroy(&albedo_sub)

	positions := [6]skadi.Vec2 {
		{240, 180},
		{480, 180},
		{720, 180},
		{240, 360},
		{480, 360},
		{720, 360},
	}

	demo = Post_Demo {
		app           = app,
		lighting      = lighting,
		bloom_enabled = true,
	}

	for pos, i in positions {
		sp := skadi.sprite_create_texture_sized(albedo_sub, skadi.COLOR_WHITE, {112, 112})
		defer skadi.node_destroy(&sp)
		skadi.node_set_position(sp, pos)
		if lighting_ok {
			skadi.sprite_set_shader(sp, skadi.lighting_2d_shader(lighting))
		}
		skadi.node_add_child(scene, sp)
		demo.spheres[i] = sp
	}

	hud := skadi.label_create("", "AvenirNext-DemiBold")
	defer skadi.node_destroy(&hud)
	skadi.label_set_font_size(hud, 15)
	skadi.label_set_font_color(hud, skadi.color_hex(0xE2E8F0))
	skadi.label_set_alignment(hud, .Center, .Bottom)
	skadi.node_set_position(hud, {SCENE_W * 0.5, 22})
	skadi.node_add_child(scene, hud)
	demo.hud = hud

	skadi.scene_set_callbacks(scene, skadi.Scene_Callbacks{on_update = on_update})
	skadi.scene_set_input_callbacks(
		scene,
		skadi.Input_Callbacks{on_key_down = on_key_down, on_mouse_down = on_mouse_down},
	)

	skadi.app_present_scene(app, scene)
}

main :: proc() {
	skadi.run(
		skadi.App_Config {
			title = "Skadi — Metal Post-Processing & 2D Lighting",
			size = {SCENE_W, SCENE_H},
			resizable = true,
			render_backend = .Metal_Pipeline,
			ignores_sibling_order = true,
			preferred_fps = 120,
			on_ready = on_ready,
			on_render_overlay = on_render_overlay,
			on_render_post_overlay = on_render_post_overlay,
			on_will_terminate = on_will_terminate,
		},
	)
}
