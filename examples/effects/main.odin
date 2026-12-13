#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:math"
import "skadi:skadi"

LIGHT_CAT :: u32(1) << 0

Effects_Demo :: struct {
	light:      skadi.Light,
	u_time:     skadi.Uniform,
	start_time: f64,
	started:    bool,
}

@(private = "file")
demo: Effects_Demo

SHADER_WAVE :: `
void main() {
	vec2 uv = v_tex_coord;
	float wave = sin(uv.x * 12.0 + u_time * 3.0) * cos(uv.y * 12.0 - u_time * 2.2);
	vec3 col = mix(vec3(0.10, 0.45, 0.85), vec3(0.95, 0.35, 0.65), wave * 0.5 + 0.5);
	float dist = length(uv - vec2(0.5));
	float alpha = smoothstep(0.50, 0.44, dist);
	gl_FragColor = vec4(col * alpha, alpha);
}
`

make_soft_dot_texture :: proc(size: int) -> (skadi.Texture, bool) {
	pixels := make([]u8, size * size * 4)
	defer delete(pixels)

	half := f64(size) * 0.5
	for y in 0 ..< size {
		for x in 0 ..< size {
			dx := (f64(x) + 0.5 - half) / half
			dy := (f64(y) + 0.5 - half) / half
			d := math.sqrt(dx * dx + dy * dy)
			a := clamp(1.0 - d, 0.0, 1.0)
			a = a * a
			v := u8(a * 255.0)
			i := (y * size + x) * 4
			pixels[i + 0] = v
			pixels[i + 1] = v
			pixels[i + 2] = v
			pixels[i + 3] = v
		}
	}
	return skadi.texture_create_rgba8(pixels, size, size)
}

on_update :: proc(scene: skadi.Scene, current_time: f64, user_data: rawptr) {
	_ = scene
	st := (^Effects_Demo)(user_data)
	if !st.started {
		st.start_time = current_time
		st.started = true
	}
	t := f32(current_time - st.start_time)
	skadi.uniform_set_float(st.u_time, t)
}

on_mouse_move :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	_ = scene
	st := (^Effects_Demo)(user_data)
	skadi.node_set_position(st.light, ev.position)
}

on_ready :: proc(app: ^skadi.App) {
	size := skadi.Size{800, 600}
	center := skadi.Vec2{size.width * 0.5, size.height * 0.5}

	scene := skadi.scene_create(size)
	defer skadi.scene_destroy(&scene)

	skadi.scene_set_scale_mode(scene, .AspectFit)
	skadi.scene_set_background_color(scene, skadi.color_hex(0x070B14))

	// Normal-mapped background lit dynamically by the mouse-following SKLightNode.
	if noise, ok := skadi.texture_create_noise({256, 256}, 0.65, true); ok {
		defer skadi.texture_destroy(&noise)
		bg := skadi.sprite_create_texture_sized(noise, skadi.color_hex(0x334155), size)
		defer skadi.node_destroy(&bg)
		skadi.node_set_position(bg, center)
		skadi.node_set_z_position(bg, -10)
		skadi.sprite_set_color_blend_factor(bg, 0.75)
		if normal_map, norm_ok := skadi.texture_create_normal_map(noise, 0.8, 2.5); norm_ok {
			defer skadi.texture_destroy(&normal_map)
			skadi.sprite_set_normal_texture(bg, normal_map)
		}
		skadi.sprite_set_lighting_mask(bg, LIGHT_CAT)
		skadi.node_add_child(scene, bg)
	}

	light := skadi.light_create()
	defer skadi.node_destroy(&light)
	skadi.node_set_position(light, center)
	skadi.light_set_category_mask(light, LIGHT_CAT)
	skadi.light_set_color(light, skadi.color_hex(0x93C5FD))
	skadi.light_set_ambient_color(light, skadi.color_hex(0x1E293B))
	skadi.light_set_falloff(light, 1.2)
	skadi.node_add_child(scene, light)

	// Custom fragment shader + animated Warp_Grid distortion on the left.
	u_time, _ := skadi.uniform_create_float("u_time", 0)
	if sh, sh_ok := skadi.shader_create(SHADER_WAVE, []skadi.Uniform{u_time}); sh_ok {
		defer skadi.shader_destroy(&sh)
		orb := skadi.sprite_create_color(skadi.COLOR_WHITE, {180, 180})
		defer skadi.node_destroy(&orb)
		skadi.node_set_position(orb, {220, 320})
		skadi.sprite_set_shader(orb, sh)
		skadi.sprite_set_subdivision_levels(orb, 2)

		if rest, ok_r := skadi.warp_grid_create(2, 2); ok_r {
			defer skadi.warp_grid_destroy(&rest)
			bulge_pts := [9][2]f32 {
				{0.0, 0.0},
				{0.5, -0.08},
				{1.0, 0.0},
				{-0.08, 0.5},
				{0.5, 0.5},
				{1.08, 0.5},
				{0.0, 1.0},
				{0.5, 1.08},
				{1.0, 1.0},
			}
			if bulge, ok_b := skadi.warp_grid_replacing_dest(rest, bulge_pts[:]); ok_b {
				defer skadi.warp_grid_destroy(&bulge)
				skadi.sprite_set_warp(orb, rest)
				breathe := skadi.action_repeat_forever(
					skadi.action_sequence(
						skadi.action_warp_to(bulge, 1.2),
						skadi.action_warp_to(rest, 1.2),
					),
				)
				skadi.node_run_action(orb, breathe)
			}
		}
		skadi.node_add_child(scene, orb)
	}

	// Additive particle fountain on the right with a Keyframe_Sequence color ramp.
	emitter := skadi.emitter_create()
	defer skadi.node_destroy(&emitter)
	skadi.node_set_position(emitter, {580, 210})
	if dot, dot_ok := make_soft_dot_texture(32); dot_ok {
		defer skadi.texture_destroy(&dot)
		skadi.emitter_set_texture(emitter, dot)
	}
	skadi.emitter_set_blend_mode(emitter, .Add)
	skadi.emitter_set_birth_rate(emitter, 90)
	skadi.emitter_set_lifetime(emitter, 1.8, 0.4)
	skadi.emitter_set_speed(emitter, 150, 40)
	skadi.emitter_set_emission_angle(emitter, math.PI * 0.5, 0.45)
	skadi.emitter_set_acceleration(emitter, {0, -90})
	skadi.emitter_set_scale(emitter, 0.65, 0.25, -0.25)
	skadi.emitter_set_color_blend_factor(emitter, 1.0)

	ramp := skadi.keyframe_sequence_create(3)
	defer skadi.keyframe_sequence_destroy(&ramp)
	skadi.keyframe_sequence_add_color(ramp, skadi.color_hex(0x38BDF8, 1.0), 0.0)
	skadi.keyframe_sequence_add_color(ramp, skadi.color_hex(0xC084FC, 0.8), 0.5)
	skadi.keyframe_sequence_add_color(ramp, skadi.color_hex(0xF472B6, 0.0), 1.0)
	skadi.emitter_set_color_sequence(emitter, ramp)
	skadi.emitter_advance_time(emitter, 1.0)
	skadi.node_add_child(scene, emitter)

	// Labels.
	title := skadi.label_create(
		"Skadi Effects — Shader + Warp | Dynamic Light | Particles",
		"AvenirNext-DemiBold",
	)
	defer skadi.node_destroy(&title)
	skadi.label_set_font_size(title, 18)
	skadi.label_set_font_color(title, skadi.color_hex(0xE2E8F0))
	skadi.label_set_alignment(title, .Center, .Top)
	skadi.node_set_position(title, {center.x, size.height - 28})
	skadi.node_add_child(scene, title)

	demo = Effects_Demo {
		light  = light,
		u_time = u_time,
	}

	skadi.scene_set_callbacks(
		scene,
		skadi.Scene_Callbacks{on_update = on_update, user_data = &demo},
	)
	skadi.scene_set_input_callbacks(
		scene,
		skadi.Input_Callbacks{on_mouse_moved = on_mouse_move, user_data = &demo},
	)

	skadi.app_present_scene(app, scene)
}

on_will_terminate :: proc(app: ^skadi.App) {
	_ = app
	skadi.uniform_destroy(&demo.u_time)
}

main :: proc() {
	skadi.run(
		skadi.App_Config {
			title = "Skadi — Visual Effects, Lighting & Shaders",
			size = {800, 600},
			resizable = true,
			shows_fps = true,
			shows_node_count = true,
			shows_draw_count = true,
			ignores_sibling_order = true,
			preferred_fps = 60,
			on_ready = on_ready,
			on_will_terminate = on_will_terminate,
		},
	)
}
