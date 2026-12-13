#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:math"
import "skadi:skadi"

Demo_State :: struct {
	orbit_node: skadi.Shape,
	center:     skadi.Vec2,
	radius:     f64,
	start_time: f64,
	started:    bool,
}

@(private = "file")
demo_state: Demo_State

make_checker_texture :: proc(size: int, tile: int, c0, c1: [4]u8) -> (skadi.Texture, bool) {
	pixels := make([]u8, size * size * 4)
	defer delete(pixels)

	for y in 0 ..< size {
		for x in 0 ..< size {
			use_c1 := ((x / tile) + (y / tile)) % 2 == 1
			c := c1 if use_c1 else c0
			i := (y * size + x) * 4
			pixels[i + 0] = c[0]
			pixels[i + 1] = c[1]
			pixels[i + 2] = c[2]
			pixels[i + 3] = c[3]
		}
	}
	tex, ok := skadi.texture_create_rgba8(pixels, size, size)
	if ok {
		skadi.texture_set_filtering(tex, .Nearest)
	}
	return tex, ok
}

on_update :: proc(scene: skadi.Scene, current_time: f64, user_data: rawptr) {
	_ = scene
	st := (^Demo_State)(user_data)
	if !st.started {
		st.start_time = current_time
		st.started = true
	}
	t := current_time - st.start_time
	angle := t * 1.4
	pos := skadi.Vec2 {
		st.center.x + math.cos(angle) * st.radius,
		st.center.y + math.sin(angle) * st.radius,
	}
	skadi.node_set_position(st.orbit_node, pos)
}

on_ready :: proc(app: ^skadi.App) {
	size := skadi.Size{800, 600}
	center := skadi.Vec2{size.width * 0.5, size.height * 0.5}

	scene := skadi.scene_create(size)
	defer skadi.scene_destroy(&scene)

	skadi.scene_set_scale_mode(scene, .AspectFit)
	skadi.scene_set_background_color(scene, skadi.color_hex(0x0B1020))

	// Glowing orbital ring.
	ring := skadi.shape_create_circle(140)
	defer skadi.node_destroy(&ring)
	skadi.node_set_position(ring, center)
	skadi.shape_set_fill_color(ring, skadi.COLOR_CLEAR)
	skadi.shape_set_stroke_color(ring, skadi.color_hex(0x38BDF8, 0.55))
	skadi.shape_set_line_width(ring, 2.0)
	skadi.shape_set_glow_width(ring, 6.0)
	skadi.node_add_child(scene, ring)

	// Procedural checkerboard sprite spinning at the center.
	if tex, ok := make_checker_texture(16, 4, {56, 189, 248, 255}, {30, 58, 138, 255}); ok {
		defer skadi.texture_destroy(&tex)
		box := skadi.sprite_create_texture_sized(tex, skadi.COLOR_WHITE, {88, 88})
		defer skadi.node_destroy(&box)
		skadi.node_set_position(box, center)
		skadi.node_add_child(scene, box)

		spin := skadi.action_repeat_forever(skadi.action_rotate_by(math.TAU, 8.0))
		pulse := skadi.action_repeat_forever(
			skadi.action_sequence(
				skadi.action_scale_to(1.12, 1.2),
				skadi.action_scale_to(0.92, 1.2),
			),
		)
		skadi.node_run_action(box, skadi.action_group(spin, pulse))
	}

	// Orbiting node driven by Scene_Callbacks.on_update.
	orb := skadi.shape_create_circle(14)
	defer skadi.node_destroy(&orb)
	skadi.shape_set_fill_color(orb, skadi.color_hex(0xF472B6))
	skadi.shape_set_stroke_color(orb, skadi.COLOR_WHITE)
	skadi.shape_set_line_width(orb, 2.0)
	skadi.shape_set_glow_width(orb, 4.0)
	skadi.node_add_child(scene, orb)

	demo_state = Demo_State {
		orbit_node = orb,
		center     = center,
		radius     = 140,
	}

	// Title and subtitle labels.
	title := skadi.label_create("SKADI", "AvenirNext-Bold")
	defer skadi.node_destroy(&title)
	skadi.label_set_font_size(title, 42)
	skadi.label_set_font_color(title, skadi.color_hex(0xE2E8F0))
	skadi.label_set_alignment(title, .Center, .Center)
	skadi.node_set_position(title, {center.x, size.height - 72})
	skadi.node_add_child(scene, title)

	subtitle := skadi.label_create("Idiomatic Odin over Apple SpriteKit", "AvenirNext-Regular")
	defer skadi.node_destroy(&subtitle)
	skadi.label_set_font_size(subtitle, 18)
	skadi.label_set_font_color(subtitle, skadi.color_hex(0x94A3B8))
	skadi.label_set_alignment(subtitle, .Center, .Center)
	skadi.node_set_position(subtitle, {center.x, 56})
	skadi.node_add_child(scene, subtitle)

	skadi.scene_set_callbacks(
		scene,
		skadi.Scene_Callbacks{on_update = on_update, user_data = &demo_state},
	)

	skadi.app_present_scene(app, scene)
}

main :: proc() {
	skadi.run(
		skadi.App_Config {
			title = "Skadi — Hello SpriteKit",
			size = {800, 600},
			resizable = true,
			shows_fps = true,
			shows_node_count = true,
			ignores_sibling_order = true,
			preferred_fps = 60,
			on_ready = on_ready,
		},
	)
}
