#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "core:fmt"
import "core:math"
import "core:testing"
import NS "vendor:darwin/AppKit"

@(test)
test_color_conversions_handle_grayscale_and_nil :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Grayscale NSColors (like whiteColor/blackColor) throw in Cocoa if getRed: is called
	// without converting to an RGB color space first.
	white := color_from_ns(NS.Color.whiteColor())
	testing.expect(t, math.abs(white.r - 1.0) < 1e-5)
	testing.expect(t, math.abs(white.g - 1.0) < 1e-5)
	testing.expect(t, math.abs(white.b - 1.0) < 1e-5)
	testing.expect(t, math.abs(white.a - 1.0) < 1e-5)

	clear := color_from_ns(nil)
	testing.expect_value(t, clear, COLOR_CLEAR)

	hex := color_hex(0x336699, 0.5)
	testing.expect(t, math.abs(hex.r - f64(0x33) / 255.0) < 1e-6)
	testing.expect(t, math.abs(hex.g - f64(0x66) / 255.0) < 1e-6)
	testing.expect(t, math.abs(hex.b - f64(0x99) / 255.0) < 1e-6)
	testing.expect(t, math.abs(hex.a - 0.5) < 1e-6)

	roundtrip := color_from_ns(color_to_ns(hex))
	testing.expect(t, math.abs(roundtrip.r - hex.r) < 1e-4)
	testing.expect(t, math.abs(roundtrip.g - hex.g) < 1e-4)
	testing.expect(t, math.abs(roundtrip.b - hex.b) < 1e-4)
	testing.expect(t, math.abs(roundtrip.a - hex.a) < 1e-4)
}

@(test)
test_texture_rgba8_validation_and_subrect :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	pixels: [4 * 4 * 4]u8
	for i in 0 ..< len(pixels) {
		pixels[i] = 255
	}

	// Reject invalid dimensions and truncated pixel buffers.
	_, bad_w := texture_create_rgba8(pixels[:], 0, 4)
	testing.expect(t, !bad_w)
	_, bad_h := texture_create_rgba8(pixels[:], 4, -1)
	testing.expect(t, !bad_h)
	_, short_buf := texture_create_rgba8(pixels[:12], 4, 4)
	testing.expect(t, !short_buf)

	tex, ok := texture_create_rgba8(pixels[:], 4, 4)
	testing.expect(t, ok)
	defer texture_destroy(&tex)

	testing.expect_value(t, texture_size(tex), Size{4, 4})

	sub, sub_ok := texture_create_subrect(tex, Rect{0.25, 0.5, 0.5, 0.25})
	testing.expect(t, sub_ok)
	defer texture_destroy(&sub)

	sub_size := texture_size(sub)
	testing.expect(t, math.abs(sub_size.width - 2.0) < 1e-5)
	testing.expect(t, math.abs(sub_size.height - 1.0) < 1e-5)

	// Double destroy must be safe and clear handle.
	texture_destroy(&sub)
	testing.expect(t, sub.raw == nil)
}

@(test)
test_action_composition_filters_nil_and_computes_durations :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Empty and nil-only collections must fall back safely without throwing NSInvalidArgumentException.
	empty_seq := action_sequence()
	testing.expect(t, empty_seq.raw != nil)
	testing.expect_value(t, action_duration(empty_seq), 0.0)

	nil_only_group := action_group(Action{}, Action{})
	testing.expect(t, nil_only_group.raw != nil)
	testing.expect_value(t, action_duration(nil_only_group), 0.0)

	// Mixed valid and nil entries keep valid entries only.
	seq := action_sequence(action_wait(0.25), Action{}, action_move_by({10, 0}, 0.75))
	testing.expect(t, math.abs(action_duration(seq) - 1.0) < 1e-6)

	grp := action_group(action_wait(0.25), Action{}, action_rotate_by(1.0, 1.5))
	testing.expect(t, math.abs(action_duration(grp) - 1.5) < 1e-6)

	rep := action_repeat(action_wait(0.5), 3)
	testing.expect(t, math.abs(action_duration(rep) - 1.5) < 1e-6)

	empty_anim := action_animate_textures([]Texture{Texture{}}, 0.1)
	testing.expect(t, empty_anim.raw != nil)
	testing.expect_value(t, action_duration(empty_anim), 0.0)
}

@(test)
test_node_polymorphism_hierarchy_bounds_and_nil_safety :: proc(t: ^testing.T) {
	scoped_autoreleasepool()
	defer free_all(context.temp_allocator)

	scene := scene_create({640, 480})
	defer scene_destroy(&scene)

	sprite := sprite_create_color(COLOR_CYAN, {32, 32})
	defer node_destroy(&sprite)
	node_set_name(sprite, "hero")

	circle := shape_create_circle(16)
	defer node_destroy(&circle)
	node_set_name(circle, "orb")

	label := label_create("Skadi")
	defer node_destroy(&label)

	node_add_child(scene, sprite)
	node_add_child(scene, circle)
	node_add_child(sprite, label)

	testing.expect_value(t, node_child_count(scene), 2)
	testing.expect(t, node_in_parent_hierarchy(label, scene))

	found, ok := node_child_by_name(scene, "orb")
	testing.expect(t, ok)
	testing.expect_value(t, found.raw, circle.raw)

	_, missing := node_child_by_name(scene, "does-not-exist")
	testing.expect(t, !missing)

	_, neg_idx := node_child_at(scene, -1)
	testing.expect(t, !neg_idx)
	_, oob_idx := node_child_at(scene, 99)
	testing.expect(t, !oob_idx)

	// Reparent label from sprite to circle.
	node_move_to_parent(label, circle)
	parent, has_parent := node_parent(label)
	testing.expect(t, has_parent)
	testing.expect_value(t, parent.raw, circle.raw)
	testing.expect_value(t, node_child_count(sprite), 0)

	// Destroyed/zero handle operations must be no-ops.
	node_destroy(&label)
	node_destroy(&label)
	testing.expect(t, label.raw == nil)
	node_set_position(label, {10, 20})
	testing.expect_value(t, node_position(label), Vec2{0, 0})
}

@(test)
test_scene_callbacks_copy_by_value_and_restore_context :: proc(t: ^testing.T) {
	scoped_autoreleasepool()
	defer free_all(context.temp_allocator)

	State :: struct {
		ticks:     int,
		last_time: f64,
		formatted: string,
	}
	state := State{}

	scene := scene_create({320, 240})
	defer scene_destroy(&scene)

	// Attach callbacks inside a helper proc so any stack-local Scene_Callbacks expires on return.
	attach :: proc(s: Scene, st: ^State) {
		scene_set_callbacks(
			s,
			Scene_Callbacks {
				on_update = proc(sc: Scene, current_time: f64, user_data: rawptr) {
					_ = sc
					s_ptr := (^State)(user_data)
					s_ptr.ticks += 1
					s_ptr.last_time = current_time
					// Using fmt.tprintf verifies Odin's context was restored inside the ObjC callback.
					s_ptr.formatted = fmt.tprintf("t=%.2f", current_time)
				},
				user_data = st,
			},
		)
	}
	attach(scene, &state)

	raw_del := scene_raw(scene)->delegate()
	testing.expect(t, raw_del != nil)

	raw_del->update(NS.TimeInterval(2.5), scene_raw(scene))
	testing.expect_value(t, state.ticks, 1)
	testing.expect_value(t, state.last_time, 2.5)
	testing.expect_value(t, state.formatted, "t=2.50")

	// Presenting transfers ownership to the view; releasing our local scene handle must not wipe callbacks.
	view := view_create(Rect{0, 0, 320, 240})
	defer view_destroy(&view)
	view_present_scene(view, scene)
	scene_destroy(&scene)

	presented, has_scene := view_scene(view)
	testing.expect(t, has_scene)
	presented_del := scene_raw(presented)->delegate()
	testing.expect(t, presented_del != nil)
	presented_del->update(NS.TimeInterval(3.5), scene_raw(presented))
	testing.expect_value(t, state.ticks, 2)
	testing.expect_value(t, state.formatted, "t=3.50")

	scene_clear_callbacks(presented)
	testing.expect(t, scene_raw(presented)->delegate() == nil)
}

@(test)
test_view_callbacks_control_rendering :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	State :: struct {
		allow: bool,
		calls: int,
	}
	state := State {
		allow = false,
	}

	view := view_create(Rect{0, 0, 320, 240})
	defer view_destroy(&view)

	view_set_callbacks(view, View_Callbacks {
		should_render = proc(v: View, time: f64, user_data: rawptr) -> bool {
			_ = v
			_ = time
			s := (^State)(user_data)
			s.calls += 1
			return s.allow
		},
		user_data = &state,
	})

	raw_del := view.raw->delegate()
	testing.expect(t, raw_del != nil)
	testing.expect_value(t, raw_del->view(view.raw, NS.TimeInterval(1.0)), false)

	state.allow = true
	testing.expect_value(t, raw_del->view(view.raw, NS.TimeInterval(2.0)), true)
	testing.expect_value(t, state.calls, 2)

	view_clear_callbacks(view)
	testing.expect(t, view.raw->delegate() == nil)
}
