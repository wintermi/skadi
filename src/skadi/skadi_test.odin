#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import "base:runtime"
import "core:fmt"
import "core:log"
import "core:math"
import "core:sync"
import CG "core:sys/darwin/CoreGraphics"
import ObjC "core:sys/darwin/ObjectiveC"
import "core:testing"
import "core:thread"
import "core:time"
import AV "vendor:darwin/AVFoundation"
import NS "vendor:darwin/AppKit"
import AT "vendor:darwin/AudioToolbox"
import GC "vendor:darwin/GameController"
import MTL "vendor:darwin/Metal"

SKADI_REQUIRE_METAL :: #config(SKADI_REQUIRE_METAL, false)

@(private = "file")
test_metal_device :: proc(t: ^testing.T) -> (device: ^MTL.Device, ok: bool) {
	device = MTL.CreateSystemDefaultDevice()
	if device == nil {
		when SKADI_REQUIRE_METAL {
			testing.fail_now(t, "Metal device unavailable (SKADI_REQUIRE_METAL=true)")
		}
		log.warn("SKIP: Metal device unavailable in this environment")
		return nil, false
	}
	return device, true
}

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
	_, overflow := texture_create_rgba8(pixels[:], 1 << 31, 1 << 31)
	testing.expect(t, !overflow)

	tex, ok := texture_create_rgba8(pixels[:], 4, 4)
	testing.expect(t, ok)
	defer texture_destroy(&tex)

	testing.expect_value(t, texture_size(tex), Size{4, 4})

	_, zero_sub := texture_create_subrect(tex, Rect{0, 0, 0, 0.5})
	testing.expect(t, !zero_sub)
	_, neg_sub := texture_create_subrect(tex, Rect{0, 0, -0.5, 0.5})
	testing.expect(t, !neg_sub)
	_, nan_sub := texture_create_subrect(tex, Rect{math.nan_f64(), 0, 0.5, 0.5})
	testing.expect(t, !nan_sub)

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
test_node_keyed_actions_reject_empty_keys :: proc(t: ^testing.T) {
	scoped_autoreleasepool()
	n := node_create()
	defer node_destroy(&n)

	node_run_action_keyed(n, action_wait(1), "")
	testing.expect(t, !node_has_actions(n))

	node_run_action_keyed(n, action_wait(1), "wait")
	_, found := node_action_for_key(n, "wait")
	testing.expect(t, found)
	node_remove_action(n, "wait")
	testing.expect(t, !node_has_actions(n))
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

@(test)
test_physics_category_and_contact_match_ordering :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	CAT_BALL := physics_category(0)
	CAT_WALL := physics_category(1)
	CAT_SENSOR := physics_category(31)
	testing.expect_value(t, CAT_BALL, u32(1))
	testing.expect_value(t, CAT_SENSOR, u32(1) << 31)
	testing.expect_value(t, physics_category(32), u32(0))

	ball, ball_ok := physics_body_create_circle(12)
	testing.expect(t, ball_ok)
	defer physics_body_destroy(&ball)
	physics_body_set_category_mask(ball, CAT_BALL)

	wall, wall_ok := physics_body_create_rect({100, 10})
	testing.expect(t, wall_ok)
	defer physics_body_destroy(&wall)
	physics_body_set_category_mask(wall, CAT_WALL)

	// Canonical order works when body_a is ball and body_b is wall.
	c1 := Physics_Contact {
		body_a = ball,
		body_b = wall,
	}
	first, second, ok1 := physics_contact_match(c1, CAT_BALL, CAT_WALL)
	testing.expect(t, ok1)
	testing.expect_value(t, first.raw, ball.raw)
	testing.expect_value(t, second.raw, wall.raw)

	// Canonical order also works when SpriteKit swaps body_a and body_b.
	c2 := Physics_Contact {
		body_a = wall,
		body_b = ball,
	}
	first2, second2, ok2 := physics_contact_match(c2, CAT_BALL, CAT_WALL)
	testing.expect(t, ok2)
	testing.expect_value(t, first2.raw, ball.raw)
	testing.expect_value(t, second2.raw, wall.raw)

	// Non-matching category and nil bodies return false.
	_, _, no_match := physics_contact_match(c1, CAT_BALL, CAT_SENSOR)
	testing.expect(t, !no_match)
	_, _, nil_match := physics_contact_match(Physics_Contact{body_a = ball}, CAT_BALL, CAT_WALL)
	testing.expect(t, !nil_match)
}

@(test)
test_physics_body_validation_compound_and_node_link :: proc(t: ^testing.T) {
	scoped_autoreleasepool()
	defer free_all(context.temp_allocator)

	_, bad_r := physics_body_create_circle(0)
	testing.expect(t, !bad_r)
	_, bad_rect := physics_body_create_rect({10, -5})
	testing.expect(t, !bad_rect)
	_, empty_compound := physics_body_create_compound({})
	testing.expect(t, !empty_compound)
	_, nil_compound := physics_body_create_compound([]Physics_Body{Physics_Body{}})
	testing.expect(t, !nil_compound)

	part_a, ok_a := physics_body_create_circle(10, {-10, 0})
	testing.expect(t, ok_a)
	defer physics_body_destroy(&part_a)

	part_b, ok_b := physics_body_create_circle(10, {10, 0})
	testing.expect(t, ok_b)
	defer physics_body_destroy(&part_b)

	// Compound body filters out nil entries instead of crashing NSArray.
	compound, ok_c := physics_body_create_compound([]Physics_Body{part_a, Physics_Body{}, part_b})
	testing.expect(t, ok_c)
	defer physics_body_destroy(&compound)

	sprite := sprite_create_color(COLOR_WHITE, {40, 20})
	defer node_destroy(&sprite)

	node_set_physics_body(sprite, compound)
	attached, has_body := node_physics_body(sprite)
	testing.expect(t, has_body)
	testing.expect_value(t, attached.raw, compound.raw)

	owner, has_owner := physics_body_node(attached)
	testing.expect(t, has_owner)
	testing.expect_value(t, owner.raw, sprite.raw)

	// Passing a zero Physics_Body detaches the body from the node.
	node_set_physics_body(sprite, Physics_Body{})
	_, still_has := node_physics_body(sprite)
	testing.expect(t, !still_has)
}

@(test)
test_physics_joints_polymorphism_and_world_lifecycle :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	scene := scene_create({400, 400})
	defer scene_destroy(&scene)
	world := scene_physics_world(scene)

	a_node := node_create()
	defer node_destroy(&a_node)
	b_node := node_create()
	defer node_destroy(&b_node)

	body_a, ok_a := physics_body_create_circle(12)
	testing.expect(t, ok_a)
	defer physics_body_destroy(&body_a)
	physics_body_set_dynamic(body_a, false)

	body_b, ok_b := physics_body_create_circle(12)
	testing.expect(t, ok_b)
	defer physics_body_destroy(&body_b)

	node_set_physics_body(a_node, body_a)
	node_set_physics_body(b_node, body_b)
	node_set_position(a_node, {200, 300})
	node_set_position(b_node, {200, 220})
	node_add_child(scene, a_node)
	node_add_child(scene, b_node)

	// Nil body rejected.
	_, bad_pin := physics_joint_pin_create(body_a, Physics_Body{}, {200, 300})
	testing.expect(t, !bad_pin)

	pin, pin_ok := physics_joint_pin_create(body_a, body_b, {200, 300})
	testing.expect(t, pin_ok)
	defer physics_joint_destroy(&pin)
	physics_joint_pin_set_limits(pin, true, -0.5, 0.5)

	spring, spring_ok := physics_joint_spring_create(body_a, body_b, {200, 300}, {200, 220})
	testing.expect(t, spring_ok)
	defer physics_joint_destroy(&spring)
	physics_joint_spring_set_frequency(spring, 2.0)
	physics_joint_spring_set_damping(spring, 0.4)

	// Subtype polymorphism: pin and spring pass directly to Physics_Joint procs.
	physics_world_add_joint(world, pin)
	physics_world_add_joint(world, spring)
	physics_world_remove_joint(world, pin)
	physics_world_remove_all_joints(world)

	// Double destroy must be safe.
	physics_joint_destroy(&pin)
	physics_joint_destroy(&pin)
	testing.expect(t, pin.raw == nil)
}

@(test)
test_physics_world_contact_callbacks_copy_and_restore_context :: proc(t: ^testing.T) {
	scoped_autoreleasepool()
	defer free_all(context.temp_allocator)

	State :: struct {
		begins: int,
		ends:   int,
		label:  string,
	}
	state := State{}

	scene := scene_create({400, 400})
	defer scene_destroy(&scene)
	world := scene_physics_world(scene)

	// Attach from a helper proc so stack-local callbacks go out of scope before dispatch.
	attach :: proc(w: Physics_World, st: ^State) {
		physics_world_set_contact_callbacks(w, Physics_Contact_Callbacks {
			on_begin = proc(c: Physics_Contact, user_data: rawptr) {
				_ = c
				s := (^State)(user_data)
				s.begins += 1
				s.label = fmt.tprintf("begin:%d", s.begins)
			},
			on_end = proc(c: Physics_Contact, user_data: rawptr) {
				_ = c
				s := (^State)(user_data)
				s.ends += 1
			},
			user_data = st,
		})
	}
	attach(world, &state)

	raw_del := world.raw->contactDelegate()
	testing.expect(t, raw_del != nil)
	raw_del->didBeginContact(nil)
	raw_del->didEndContact(nil)

	testing.expect_value(t, state.begins, 1)
	testing.expect_value(t, state.ends, 1)
	testing.expect_value(t, state.label, "begin:1")

	physics_world_clear_contact_callbacks(world)
	testing.expect(t, world.raw->contactDelegate() == nil)
}

@(test)
test_region_boolean_ops_and_field_sampling :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	_, bad_circle := region_create_circle(0)
	testing.expect(t, !bad_circle)
	_, bad_rect := region_create_rect({0, 10})
	testing.expect(t, !bad_rect)

	outer, ok_outer := region_create_circle(50)
	testing.expect(t, ok_outer)
	defer region_destroy(&outer)

	inner, ok_inner := region_create_rect({20, 20})
	testing.expect(t, ok_inner)
	defer region_destroy(&inner)

	ring := region_difference(outer, inner)
	defer region_destroy(&ring)

	// Origin is inside the cut-out square; (30, 0) is inside the outer circle only.
	testing.expect(t, !region_contains_point(ring, {0, 0}))
	testing.expect(t, region_contains_point(ring, {30, 0}))
	testing.expect(t, !region_contains_point(ring, {80, 0}))

	inv := region_inverse(outer)
	defer region_destroy(&inv)
	testing.expect(t, !region_contains_point(inv, {0, 0}))
	testing.expect(t, region_contains_point(inv, {80, 0}))

	scene := scene_create({400, 400})
	defer scene_destroy(&scene)

	field := field_create_linear_gravity({4.0, -1.5})
	defer node_destroy(&field)
	field_set_region(field, outer)
	node_add_child(scene, field)

	dir := field_direction(field)
	testing.expect(t, math.abs(dir.x - 4.0) < 1e-4)
	testing.expect(t, math.abs(dir.y - (-1.5)) < 1e-4)

	// Inside the field's radius-50 region at the origin we get {4, -1.5}; outside it is {0, 0}.
	inside := physics_world_sample_fields_at(scene_physics_world(scene), {0, 0})
	outside := physics_world_sample_fields_at(scene_physics_world(scene), {200, 200})
	testing.expect(t, math.abs(inside.x - 4.0) < 1e-4 && math.abs(inside.y - (-1.5)) < 1e-4)
	testing.expect(t, math.abs(outside.x) < 1e-5 && math.abs(outside.y) < 1e-5)
}

@(test)
test_scene_input_callbacks_dispatch_and_restore_context :: proc(t: ^testing.T) {
	scoped_autoreleasepool()
	defer free_all(context.temp_allocator)

	State :: struct {
		last_key:    Key_Code,
		last_repeat: bool,
		last_mods:   Key_Modifiers,
		last_button: Mouse_Button,
		clicks:      int,
		key_ups:     int,
		summary:     string,
	}
	state := State{}

	scene := scene_create({640, 480})
	defer scene_destroy(&scene)

	// Attach stack-local callbacks in a helper proc to verify they are copied by value.
	attach :: proc(s: Scene, st: ^State) {
		scene_set_input_callbacks(s, Input_Callbacks {
			on_key_down = proc(sc: Scene, ev: Key_Event, user_data: rawptr) {
				_ = sc
				s_ptr := (^State)(user_data)
				s_ptr.last_key = ev.key
				s_ptr.last_repeat = ev.is_repeat
				s_ptr.last_mods = ev.modifiers
				s_ptr.summary = fmt.tprintf("key=%v", ev.key)
			},
			on_key_up = proc(sc: Scene, ev: Key_Event, user_data: rawptr) {
				_ = sc
				_ = ev
				(^State)(user_data).key_ups += 1
			},
			on_mouse_down = proc(sc: Scene, ev: Mouse_Event, user_data: rawptr) {
				_ = sc
				s_ptr := (^State)(user_data)
				s_ptr.last_button = ev.button
				s_ptr.clicks = ev.click_count
			},
			user_data = st,
		})
	}
	attach(scene, &state)

	key_down := NS.Event.keyEventWithType(
		.KeyDown,
		CG.Point{0, 0},
		{.Shift, .Command},
		NS.TimeInterval(0),
		0,
		nil,
		NS.AT(" "),
		NS.AT(" "),
		true,
		u16(Key_Code.Space),
	)
	key_up := NS.Event.keyEventWithType(
		.KeyUp,
		CG.Point{0, 0},
		{},
		NS.TimeInterval(0),
		0,
		nil,
		NS.AT(" "),
		NS.AT(" "),
		false,
		u16(Key_Code.Space),
	)
	right_click := NS.Event.mouseEventWithType(
		.RightMouseDown,
		CG.Point{120, 80},
		{},
		NS.TimeInterval(0),
		0,
		nil,
		0,
		2,
		1.0,
	)

	scene_raw(scene)->keyDown(key_down)
	scene_raw(scene)->keyUp(key_up)
	scene_raw(scene)->rightMouseDown(right_click)

	testing.expect_value(t, state.last_key, Key_Code.Space)
	testing.expect_value(t, state.last_repeat, true)
	testing.expect(t, .Shift in state.last_mods && .Command in state.last_mods)
	testing.expect_value(t, state.summary, "key=Space")
	testing.expect_value(t, state.key_ups, 1)
	testing.expect_value(t, state.last_button, Mouse_Button.Right)
	testing.expect_value(t, state.clicks, 2)

	// Releasing our local scene handle while presented in a view must keep input callbacks alive.
	view := view_create(Rect{0, 0, 640, 480})
	defer view_destroy(&view)
	view_present_scene(view, scene)
	scene_destroy(&scene)

	presented, has_scene := view_scene(view)
	testing.expect(t, has_scene)
	scene_raw(presented)->keyUp(key_up)
	testing.expect_value(t, state.key_ups, 2)

	scene_clear_input_callbacks(presented)
	scene_raw(presented)->keyUp(key_up)
	testing.expect_value(t, state.key_ups, 2)
}

@(test)
test_input_state_tracks_held_keys_buttons_and_bounds :: proc(t: ^testing.T) {
	st := Input_State{}

	input_state_record_key_down(&st, Key_Event{key = .W, key_code = u16(Key_Code.W)})
	testing.expect(t, input_is_key_down(&st, .W))
	testing.expect(t, !input_is_key_down(&st, .S))

	input_state_record_key_up(&st, Key_Event{key = .W, key_code = u16(Key_Code.W)})
	testing.expect(t, !input_is_key_down(&st, .W))

	// Out-of-range key_code and nil state must never panic.
	input_state_record_key_down(&st, Key_Event{key_code = 500})
	testing.expect(t, !input_is_key_down(nil, .W))

	input_state_record_mouse_down(&st, Mouse_Event{position = {42, 84}, button = .Left})
	testing.expect(t, input_is_mouse_down(&st, .Left))
	testing.expect_value(t, st.mouse_position, Vec2{42, 84})

	input_state_record_mouse_up(&st, Mouse_Event{position = {50, 90}, button = .Left})
	testing.expect(t, !input_is_mouse_down(&st, .Left))
	testing.expect_value(t, st.mouse_position, Vec2{50, 90})
}

@(test)
test_audio_video_validation_and_scene_listener :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	_, bad_audio_file := audio_create_file("")
	testing.expect(t, !bad_audio_file)
	_, bad_audio_path := audio_create_file_path("")
	testing.expect(t, !bad_audio_path)

	_, bad_video_file := video_create_file("")
	testing.expect(t, !bad_video_file)
	_, bad_video_player := video_create_player(nil)
	testing.expect(t, !bad_video_player)

	scene := scene_create({400, 300})
	defer scene_destroy(&scene)

	audio := audio_create_av_node(nil)
	defer node_destroy(&audio)
	audio_set_autoplay_looped(audio, false)
	audio_set_positional(audio, true)
	node_add_child(scene, audio)

	listener := node_create()
	defer node_destroy(&listener)
	node_add_child(scene, listener)
	scene_set_listener(scene, listener)

	got_listener, ok_listener := scene_listener(scene)
	testing.expect(t, ok_listener)
	testing.expect_value(t, got_listener.raw, listener.raw)
	testing.expect(t, scene_audio_engine(scene) != nil)

	player := AV.Player.alloc()->init()
	defer player->release()
	video, ok_video := video_create_player(player)
	testing.expect(t, ok_video)
	defer node_destroy(&video)
	video_set_size(video, {320, 180})
	testing.expect_value(t, video_size(video), Size{320, 180})

	// Audio/playback actions construct valid autoreleased handles.
	seq := action_sequence(
		action_play(),
		action_change_volume_to(0.5, 0.25),
		action_stereo_pan_to(-0.5, 0.25),
		action_pause(),
	)
	testing.expect(t, math.abs(action_duration(seq) - 0.5) < 1e-6)
}

@(test)
test_keyframe_sequence_interpolation_and_empty_guard :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	empty := keyframe_sequence_create()
	defer keyframe_sequence_destroy(&empty)
	_, empty_ok := keyframe_sequence_sample_float(empty, 0.5)
	testing.expect(t, !empty_ok)

	floats := keyframe_sequence_create(2)
	defer keyframe_sequence_destroy(&floats)
	keyframe_sequence_add_float(floats, 0.0, 0.0)
	keyframe_sequence_add_float(floats, 10.0, 1.0)
	keyframe_sequence_set_interpolation(floats, .Linear)
	keyframe_sequence_set_repeat(floats, .Clamp)

	mid, mid_ok := keyframe_sequence_sample_float(floats, 0.5)
	testing.expect(t, mid_ok)
	testing.expect(t, math.abs(mid - 5.0) < 1e-4)

	clamped, clamp_ok := keyframe_sequence_sample_float(floats, 2.0)
	testing.expect(t, clamp_ok)
	testing.expect(t, math.abs(clamped - 10.0) < 1e-4)

	colors := keyframe_sequence_create(2)
	defer keyframe_sequence_destroy(&colors)
	keyframe_sequence_add_color(colors, COLOR_RED, 0.0)
	keyframe_sequence_add_color(colors, COLOR_BLUE, 1.0)

	blend, blend_ok := keyframe_sequence_sample_color(colors, 0.5)
	testing.expect(t, blend_ok)
	testing.expect(t, math.abs(blend.r - 0.5) < 0.02)
	testing.expect(t, math.abs(blend.b - 0.5) < 0.02)

	_, as_float := keyframe_sequence_sample_float(colors, 0.5)
	testing.expect(t, !as_float)
	_, as_color := keyframe_sequence_sample_color(floats, 0.5)
	testing.expect(t, !as_color)

	// Mixing types into an existing sequence must be rejected so sampleAtTime never crashes.
	keyframe_sequence_add_color(floats, COLOR_RED, 2.0)
	testing.expect_value(t, keyframe_sequence_count(floats), 2)
	_, still_float := keyframe_sequence_sample_float(floats, 0.5)
	testing.expect(t, still_float)

	keyframe_sequence_add_float(colors, 1.0, 2.0)
	testing.expect_value(t, keyframe_sequence_count(colors), 2)
	_, still_color := keyframe_sequence_sample_color(colors, 0.5)
	testing.expect(t, still_color)
}

@(test)
test_shader_uniform_filtering_and_lookup :: proc(t: ^testing.T) {
	scoped_autoreleasepool()
	defer free_all(context.temp_allocator)

	_, bad_sh := shader_create("")
	testing.expect(t, !bad_sh)
	_, bad_u := uniform_create_float("", 1.0)
	testing.expect(t, !bad_u)

	u_time, ok_t := uniform_create_float("u_time", 2.5)
	testing.expect(t, ok_t)
	defer uniform_destroy(&u_time)

	u_vec, ok_v := uniform_create_vec3("u_dir", {1, 2, 3})
	testing.expect(t, ok_v)
	defer uniform_destroy(&u_vec)
	testing.expect_value(t, uniform_vec3(u_vec), [3]f32{1, 2, 3})

	// Nil Uniform entries must be filtered instead of crashing NSArray.
	sh, ok_sh := shader_create(
		"void main() { gl_FragColor = SKDefaultShading(); }",
		[]Uniform{u_time, Uniform{}, u_vec},
	)
	testing.expect(t, ok_sh)
	defer shader_destroy(&sh)

	found, ok_found := shader_uniform_by_name(sh, "u_time")
	testing.expect(t, ok_found)
	testing.expect(t, math.abs(f64(uniform_float(found)) - 2.5) < 1e-5)

	shader_remove_uniform(sh, "u_time")
	_, still_found := shader_uniform_by_name(sh, "u_time")
	testing.expect(t, !still_found)
}

@(test)
test_warp_grid_validation_and_bounds :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	_, bad_dims := warp_grid_create(0, 2)
	testing.expect(t, !bad_dims)

	short_pts := [2][2]f32{{0, 0}, {1, 0}}
	_, short_grid := warp_grid_create_positions(1, 1, nil, short_pts[:])
	testing.expect(t, !short_grid)

	// (cols + 1) * (rows + 1) overflow wrapping to 0 or negative must be rejected.
	_, wrap_zero := warp_grid_create_positions((1 << 32) - 1, (1 << 32) - 1, short_pts[:], nil)
	testing.expect(t, !wrap_zero)
	_, wrap_neg := warp_grid_create_positions((1 << 31) - 1, (1 << 32) - 1, short_pts[:], nil)
	testing.expect(t, !wrap_neg)

	dst := [4][2]f32{{0.1, 0.1}, {0.9, 0.0}, {0.0, 1.0}, {1.0, 0.9}}
	grid, ok := warp_grid_create_positions(1, 1, nil, dst[:])
	testing.expect(t, ok)
	defer warp_grid_destroy(&grid)

	testing.expect_value(t, warp_grid_vertex_count(grid), 4)
	p0, ok_p0 := warp_grid_dest_at(grid, 0)
	testing.expect(t, ok_p0)
	testing.expect(t, math.abs(f64(p0.x) - 0.1) < 1e-5 && math.abs(f64(p0.y) - 0.1) < 1e-5)

	_, neg_idx := warp_grid_dest_at(grid, -1)
	testing.expect(t, !neg_idx)
	_, oob_idx := warp_grid_dest_at(grid, 4)
	testing.expect(t, !oob_idx)

	act := action_warp_to(grid, 0.5)
	testing.expect(t, math.abs(action_duration(act) - 0.5) < 1e-6)
}

@(test)
test_effects_crop_light_emitter_and_normal_map :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	_, bad_mut := mutable_texture_create({0, 16})
	testing.expect(t, !bad_mut)

	mut, ok_mut := mutable_texture_create({16, 16})
	testing.expect(t, ok_mut)
	defer texture_destroy(&mut)
	testing.expect_value(t, texture_size(mut), Size{16, 16})

	noise, ok_noise := texture_create_noise({16, 16}, 0.5, true)
	testing.expect(t, ok_noise)
	defer texture_destroy(&noise)

	normal_map, ok_norm := texture_create_normal_map(noise, 1.0, 1.0)
	testing.expect(t, ok_norm)
	defer texture_destroy(&normal_map)
	testing.expect_value(t, texture_size(normal_map), Size{16, 16})

	crop := crop_create()
	defer node_destroy(&crop)
	mask := shape_create_circle(24)
	defer node_destroy(&mask)
	crop_set_mask(crop, mask)
	got_mask, has_mask := crop_mask(crop)
	testing.expect(t, has_mask)
	testing.expect_value(t, got_mask.raw, mask.raw)

	light := light_create()
	defer node_destroy(&light)
	light_set_falloff(light, 1.5)
	light_set_category_mask(light, 1)
	testing.expect(t, math.abs(light_falloff(light) - 1.5) < 1e-5)
	testing.expect_value(t, light_category_mask(light), u32(1))

	emitter := emitter_create()
	defer node_destroy(&emitter)
	emitter_set_texture(emitter, noise)
	emitter_set_birth_rate(emitter, 30)
	emitter_set_lifetime(emitter, 1.0)
	emitter_advance_time(emitter, 0.2)
	emitter_reset(emitter)
	testing.expect(t, math.abs(emitter_birth_rate(emitter) - 30.0) < 1e-5)
}

@(test)
test_tile_map_bounds_lookup_and_coordinate_roundtrip :: proc(t: ^testing.T) {
	scoped_autoreleasepool()
	defer free_all(context.temp_allocator)

	pixels := [4 * 4 * 4]u8{}
	for i in 0 ..< len(pixels) {
		pixels[i] = 200
	}
	tex, ok_tex := texture_create_rgba8(pixels[:], 4, 4)
	testing.expect(t, ok_tex)
	defer texture_destroy(&tex)

	def_a, ok_da := tile_definition_create(tex, {32, 32})
	testing.expect(t, ok_da)
	defer tile_definition_destroy(&def_a)
	tile_definition_set_name(def_a, "grass")

	def_b, ok_db := tile_definition_create(tex, {32, 32})
	testing.expect(t, ok_db)
	defer tile_definition_destroy(&def_b)
	tile_definition_set_name(def_b, "water")

	grp_a, ok_ga := tile_group_create(def_a)
	testing.expect(t, ok_ga)
	defer tile_group_destroy(&grp_a)
	tile_group_set_name(grp_a, "grass")

	grp_b, ok_gb := tile_group_create(def_b)
	testing.expect(t, ok_gb)
	defer tile_group_destroy(&grp_b)
	tile_group_set_name(grp_b, "water")

	// Nil tile groups are filtered; empty slice rejected.
	_, empty_set := tile_set_create({})
	testing.expect(t, !empty_set)

	set, ok_set := tile_set_create([]Tile_Group{grp_a, Tile_Group{}, grp_b})
	testing.expect(t, ok_set)
	defer tile_set_destroy(&set)

	_, bad_map := tile_map_create(set, 0, 4, {32, 32})
	testing.expect(t, !bad_map)

	tm, ok_tm := tile_map_create(set, 8, 6, {32, 32})
	testing.expect(t, ok_tm)
	defer node_destroy(&tm)

	testing.expect_value(t, tile_map_size(tm), Size{256, 192})

	tile_map_fill(tm, grp_a)
	tile_map_set_tile(tm, 3, 2, grp_b)

	got_g, ok_g := tile_map_tile_group_at(tm, 3, 2)
	testing.expect(t, ok_g)
	testing.expect_value(t, tile_group_name(got_g), "water")

	// Center of (3, 2) round-trips back to (3, 2), and outside-bounds returns ok = false.
	center, ok_center := tile_map_center_of_tile(tm, 3, 2)
	testing.expect(t, ok_center)
	col, row, ok_cell := tile_map_cell_at_position(tm, center)
	testing.expect(t, ok_cell)
	testing.expect_value(t, col, 3)
	testing.expect_value(t, row, 2)

	outside := []Vec2 {
		{-129, 0},
		{0, -97},
		{128, 0},
		{0, 96},
		{9999, 9999},
		{math.nan_f64(), 0},
		{0, math.nan_f64()},
	}
	for pos in outside {
		_, _, inside := tile_map_cell_at_position(tm, pos)
		testing.expect(t, !inside)
	}
	tile_map_set_anchor_point(tm, {0, 0})
	_, _, left := tile_map_cell_at_position(tm, {-1, 0})
	testing.expect(t, !left)
	_, _, origin := tile_map_cell_at_position(tm, {0, 0})
	testing.expect(t, origin)
	_, _, last := tile_map_cell_at_position(tm, {255, 191})
	testing.expect(t, last)

	_, oob_tile := tile_map_tile_group_at(tm, -1, 0)
	testing.expect(t, !oob_tile)
	_, oob_tile2 := tile_map_tile_group_at(tm, 8, 0)
	testing.expect(t, !oob_tile2)
}

@(test)
test_constraints_clamped_by_renderer_update :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	renderer, ren_ok := renderer_create(device)
	testing.expect(t, ren_ok)
	if !ren_ok {
		return
	}
	defer renderer_destroy(&renderer)

	scene := scene_create({400, 400})
	defer scene_destroy(&scene)

	n := node_create()
	defer node_destroy(&n)
	node_set_position(n, {200, 100})
	node_add_child(scene, n)

	x_range := range_create(10, 50)
	defer range_destroy(&x_range)

	c, ok_c := constraint_create_position_x(x_range)
	testing.expect(t, ok_c)
	defer constraint_destroy(&c)

	// Nil Constraint entries are filtered cleanly.
	node_set_constraints(n, []Constraint{Constraint{}, c})

	renderer_set_scene(renderer, scene)
	renderer_update(renderer, 0.016)
	renderer_update(renderer, 0.032)

	pos := node_position(n)
	testing.expect(t, math.abs(pos.x - 50.0) < 1e-4)
	testing.expect(t, math.abs(pos.y - 100.0) < 1e-4)
}

@(test)
test_transform_node_3d_and_reference_validation :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	tn := transform_node_create()
	defer node_destroy(&tn)
	transform_node_set_euler_angles(tn, {0.2, 0.4, -0.3})
	e := transform_node_euler_angles(tn)
	testing.expect(t, math.abs(f64(e.x) - 0.2) < 1e-4)
	testing.expect(t, math.abs(f64(e.y) - 0.4) < 1e-4)
	testing.expect(t, math.abs(f64(e.z) - (-0.3)) < 1e-4)

	_, bad_3d := node_3d_create({0, 100})
	testing.expect(t, !bad_3d)
	n3d, ok_3d := node_3d_create({128, 96})
	testing.expect(t, ok_3d)
	defer node_destroy(&n3d)
	testing.expect_value(t, node_3d_viewport_size(n3d), Size{128, 96})

	_, bad_ref := reference_create_file("")
	testing.expect(t, !bad_ref)
	_, bad_ref_path := reference_create_file_path("")
	testing.expect(t, !bad_ref_path)
}

@(test)
test_concurrent_callback_registration :: proc(t: ^testing.T) {
	NUM_THREADS :: 8
	Shared :: struct {
		barrier: sync.Barrier,
		ok:      [NUM_THREADS]bool,
	}
	shared := Shared{}
	sync.barrier_init(&shared.barrier, NUM_THREADS)

	worker :: proc(th: ^thread.Thread) {
		scoped_autoreleasepool()
		sh := (^Shared)(th.data)
		idx := th.user_index
		sync.barrier_wait(&sh.barrier)

		scene := scene_create({100, 100})
		defer scene_destroy(&scene)

		scene_set_callbacks(scene, Scene_Callbacks{})
		scene_set_input_callbacks(scene, Input_Callbacks{})
		physics_world_set_contact_callbacks(
			scene_physics_world(scene),
			Physics_Contact_Callbacks{},
		)

		sh.ok[idx] =
			scene_raw(scene)->delegate() != nil &&
			scene_raw(scene)->odinInputHandler() != nil &&
			scene_physics_world(scene).raw->contactDelegate() != nil

		scene_clear_callbacks(scene)
		scene_clear_input_callbacks(scene)
		physics_world_clear_contact_callbacks(scene_physics_world(scene))
	}

	threads: [NUM_THREADS]^thread.Thread
	for i in 0 ..< NUM_THREADS {
		threads[i] = thread.create(worker)
		threads[i].data = &shared
		threads[i].user_index = i
		thread.start(threads[i])
	}
	for th in threads {
		thread.join(th)
		thread.destroy(th)
	}
	for ok in shared.ok {
		testing.expect(t, ok)
	}
}

@(test)
test_callback_context_rebinds_thread_temp_allocator :: proc(t: ^testing.T) {
	// A context captured on a worker that has since exited must not keep pointing at
	// that worker's thread-local temp arena.
	captured: Callback_Context
	worker :: proc(th: ^thread.Thread) {
		(^Callback_Context)(th.data)^ = callback_context_capture(context)
	}
	th := thread.create(worker)
	th.data = &captured
	thread.start(th)
	thread.join(th)
	thread.destroy(th)

	resolved := callback_context_resolve(captured)
	testing.expect(t, resolved.temp_allocator.data == &runtime.global_default_temp_allocator_data)

	// A caller-supplied temp allocator is kept as-is.
	marker: int
	custom := context
	custom.temp_allocator = runtime.Allocator {
		procedure = runtime.nil_allocator_proc,
		data      = &marker,
	}
	kept := callback_context_resolve(callback_context_capture(custom))
	testing.expect(t, kept.temp_allocator.data == &marker)
}

@(test)
test_node_hierarchy_rejects_invalid_parenting :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	parent := node_create()
	defer node_destroy(&parent)
	child := node_create()
	defer node_destroy(&child)
	grandchild := node_create()
	defer node_destroy(&grandchild)
	other := node_create()
	defer node_destroy(&other)

	node_add_child(parent, child)
	node_add_child(child, grandchild)

	// Re-adding a parented node, self-parenting, and cycles would throw in SpriteKit.
	node_add_child(other, child)
	node_add_child(parent, child)
	node_add_child(parent, parent)
	node_add_child(grandchild, parent)
	node_insert_child(grandchild, parent, 0)
	testing.expect_value(t, node_child_count(parent), 1)
	testing.expect_value(t, node_child_count(other), 0)
	testing.expect_value(t, node_child_count(grandchild), 0)

	node_move_to_parent(parent, grandchild)
	node_move_to_parent(child, child)
	got, _ := node_parent(child)
	testing.expect(t, got.raw == parent.raw)

	// Moving to an unrelated node still works.
	node_move_to_parent(grandchild, other)
	got, _ = node_parent(grandchild)
	testing.expect(t, got.raw == other.raw)
}

@(test)
test_node_insert_child_bounds :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	parent := node_create()
	defer node_destroy(&parent)
	a := node_create()
	defer node_destroy(&a)
	b := node_create()
	defer node_destroy(&b)

	node_insert_child(parent, a, -1)
	node_insert_child(parent, a, 1)
	testing.expect_value(t, node_child_count(parent), 0)

	// index == count appends.
	node_insert_child(parent, a, 0)
	node_insert_child(parent, b, 1)
	testing.expect_value(t, node_child_count(parent), 2)
	second, _ := node_child_at(parent, 1)
	testing.expect(t, second.raw == b.raw)
}

@(test)
test_invalid_utf8_strings_do_not_become_nil :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	bad := "caf\xe9"
	ns := ns_string_from_odin(bad)
	testing.expect(t, ns != nil)
	if ns != nil {
		testing.expect_value(t, odin_string_from_ns(ns), "caf\uFFFD")
		ns->release()
	}

	l := label_create()
	defer node_destroy(&l)
	label_set_text(l, bad)
	testing.expect_value(t, label_text(l), "caf\uFFFD")

	// Would throw on fileURLWithPath:nil before the fallback.
	a, a_ok := audio_create_file_path("/nonexistent/caf\xe9.wav")
	if a_ok {
		node_destroy(&a)
	}
	v, v_ok := video_create_file_path("/nonexistent/caf\xe9.mov")
	if v_ok {
		node_destroy(&v)
	}
	r, r_ok := reference_create_file_path("/nonexistent/caf\xe9.sks")
	if r_ok {
		node_destroy(&r)
	}
}

@(test)
test_physics_world_add_joint_requires_bodies_in_scene :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	scene := scene_create({400, 400})
	defer scene_destroy(&scene)
	world := scene_physics_world(scene)

	body_a, _ := physics_body_create_circle(12)
	defer physics_body_destroy(&body_a)
	body_b, _ := physics_body_create_circle(12)
	defer physics_body_destroy(&body_b)
	pin, pin_ok := physics_joint_pin_create(body_a, body_b, {200, 300})
	testing.expect(t, pin_ok)
	defer physics_joint_destroy(&pin)

	// SpriteKit crashes on both of these without the guard.
	physics_world_add_joint(world, pin)

	a_node := node_create()
	defer node_destroy(&a_node)
	b_node := node_create()
	defer node_destroy(&b_node)
	node_set_physics_body(a_node, body_a)
	node_set_physics_body(b_node, body_b)
	physics_world_add_joint(world, pin)

	node_add_child(scene, a_node)
	node_add_child(scene, b_node)
	physics_world_add_joint(world, pin)
	// Duplicate add into the same world must be a no-op rather than throwing.
	physics_world_add_joint(world, pin)

	// Cross-scene and wrong-world joint additions must be no-ops rather than aborting Box2D.
	other_scene := scene_create({400, 400})
	defer scene_destroy(&other_scene)
	other_world := scene_physics_world(other_scene)

	c_node := node_create()
	defer node_destroy(&c_node)
	body_c, _ := physics_body_create_circle(12)
	defer physics_body_destroy(&body_c)
	node_set_physics_body(c_node, body_c)
	node_add_child(other_scene, c_node)

	cross_pin, cross_ok := physics_joint_pin_create(body_a, body_c, {0, 0})
	testing.expect(t, cross_ok)
	defer physics_joint_destroy(&cross_pin)
	physics_world_add_joint(world, cross_pin)
	physics_world_add_joint(other_world, cross_pin)

	// Both bodies in scene, added to other_scene's world.
	physics_world_remove_joint(world, pin)
	physics_world_add_joint(other_world, pin)
	testing.expect_value(t, int(body_a.raw->joints()->count()), 0)

	// Self-joints must be rejected at creation.
	_, self_pin := physics_joint_pin_create(body_a, body_a, {0, 0})
	testing.expect(t, !self_pin)
}

@(test)
test_physics_body_rejects_shared_node_ownership :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	scene := scene_create({400, 400})
	defer scene_destroy(&scene)

	n1 := node_create()
	defer node_destroy(&n1)
	n2 := node_create()
	defer node_destroy(&n2)

	body, _ := physics_body_create_circle(10)
	defer physics_body_destroy(&body)

	node_set_physics_body(n1, body)
	// Already owned by n1; attaching to n2 must be a no-op so adding both to a scene does not throw.
	node_set_physics_body(n2, body)
	_, n2_has := node_physics_body(n2)
	testing.expect(t, !n2_has)

	node_add_child(scene, n1)
	node_add_child(scene, n2)

	// Detaching from n1 allows re-attaching to n2.
	node_set_physics_body(n1, Physics_Body{})
	node_set_physics_body(n2, body)
	got, n2_now := node_physics_body(n2)
	testing.expect(t, n2_now && got.raw == body.raw)
}

@(test)
test_non_finite_dimensions_rejected :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	nan := math.nan_f64()
	inf := math.inf_f64(1)

	_, bad_circle := physics_body_create_circle(nan)
	testing.expect(t, !bad_circle)
	_, inf_rect := physics_body_create_rect({inf, 10})
	testing.expect(t, !inf_rect)
	_, bad_reg_c := region_create_circle(math.nan_f32())
	testing.expect(t, !bad_reg_c)
	_, bad_reg_r := region_create_rect({nan, 10})
	testing.expect(t, !bad_reg_r)
	_, bad_mut := mutable_texture_create({nan, 16})
	testing.expect(t, !bad_mut)
	_, bad_3d := node_3d_create({nan, 100})
	testing.expect(t, !bad_3d)
}

@(test)
test_handles_to_ns_array_frees_large_filtered_temp_buffer :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Point temp_allocator at the test's tracking allocator so an unfreed buffer fails the test.
	prev_temp := context.temp_allocator
	context.temp_allocator = context.allocator
	defer context.temp_allocator = prev_temp

	actions: [20]Action
	for i in 0 ..< len(actions) {
		if i % 2 == 0 {
			actions[i] = action_wait(0.1)
		}
	}
	arr := handles_to_ns_array(actions[:])
	testing.expect(t, arr != nil)
	testing.expect_value(t, int(arr->count()), 10)
}

@(test)
test_window_style_masks_fullscreen_behavior_and_nil_guards :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Nil window and nil app guards + safe fallbacks.
	testing.expect_value(t, window_title(nil), "")
	testing.expect_value(t, window_logical_size(nil), Size{})
	testing.expect_value(t, window_backing_scale(nil), 1.0)
	testing.expect_value(t, window_drawable_size(nil), Size{})
	testing.expect(t, window_refresh_rate(nil) > 0)
	testing.expect(t, !window_is_focused(nil))
	testing.expect(t, !window_is_fullscreen(nil))
	testing.expect(t, !window_is_borderless(nil))
	testing.expect_value(t, window_fullscreen_behavior(nil), Fullscreen_Behavior.None)
	testing.expect_value(t, app_backing_scale(nil), 1.0)
	testing.expect(t, app_refresh_rate(nil) > 0)

	// SkadiWindow overrides canBecomeKeyWindow/canBecomeMainWindow to return true for borderless windows.
	cls := host_window_class()
	testing.expect(t, cls != nil)
	key_sel := intrinsics.objc_find_selector("canBecomeKeyWindow")
	main_sel := intrinsics.objc_find_selector("canBecomeMainWindow")
	key_imp := (proc "c" (_: ObjC.id, _: ObjC.SEL) -> bool)(
		ObjC.method_getImplementation(ObjC.class_getInstanceMethod(cls, key_sel)),
	)
	main_imp := (proc "c" (_: ObjC.id, _: ObjC.SEL) -> bool)(
		ObjC.method_getImplementation(ObjC.class_getInstanceMethod(cls, main_sel)),
	)
	testing.expect(t, key_imp != nil && key_imp(nil, key_sel))
	testing.expect(t, main_imp != nil && main_imp(nil, main_sel))

	// Borderless toggling preserves .Resizable and refuses to strip chrome in native full-screen.
	titled := window_style_mask_for_config(
		resizable = true,
		borderless = false,
		fullscreen = false,
	)
	testing.expect(t, .Titled in titled && .Resizable in titled)

	borderless := window_style_mask_apply_borderless(titled, true)
	testing.expect(t, !(.Titled in borderless) && .Resizable in borderless)

	restored := window_style_mask_apply_borderless(borderless, false)
	testing.expect(t, .Titled in restored && .Closable in restored && .Resizable in restored)

	in_fs := titled + {.FullScreen}
	testing.expect_value(t, window_style_mask_apply_borderless(in_fs, true), in_fs)

	// Fullscreen config forces .Resizable + .Titled even when resizable=false or borderless=true.
	fs_cfg := window_style_mask_for_config(resizable = false, borderless = true, fullscreen = true)
	testing.expect(t, .Resizable in fs_cfg && .Titled in fs_cfg)

	// Fullscreen collection behavior flags are mutually exclusive while preserving unrelated flags.
	base := NS.WindowCollectionBehavior{.Managed}
	prim := window_collection_behavior_apply(base, .Primary)
	testing.expect_value(t, window_collection_behavior_kind(prim), Fullscreen_Behavior.Primary)
	testing.expect(t, .Managed in prim && !(.FullScreenAuxiliary in prim))

	aux := window_collection_behavior_apply(prim, .Auxiliary)
	testing.expect_value(t, window_collection_behavior_kind(aux), Fullscreen_Behavior.Auxiliary)
	testing.expect(t, .Managed in aux && !(.FullScreenPrimary in aux))

	none := window_collection_behavior_apply(aux, .None)
	testing.expect_value(t, window_collection_behavior_kind(none), Fullscreen_Behavior.None)
	testing.expect(t, .Managed in none && .FullScreenNone in none)
}

@(test)
test_window_delegate_callbacks_dispatch_and_should_close :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	State :: struct {
		focus_events:      int,
		last_focused:      bool,
		resize_events:     int,
		fullscreen_events: int,
		last_fullscreen:   bool,
		allow_close:       bool,
		close_checks:      int,
		formatted:         string,
	}
	st: State

	del := window_delegate_create(
		nil,
		Window_Callbacks {
			on_focus_changed = proc(w: ^NS.Window, focused: bool, user_data: rawptr) {
				_ = w
				s := (^State)(user_data)
				s.focus_events += 1
				s.last_focused = focused
			},
			on_resize = proc(w: ^NS.Window, logical: Size, drawable: Size, user_data: rawptr) {
				_ = w
				s := (^State)(user_data)
				s.resize_events += 1
				// Exercises Callback_Context temp allocator resolution on ObjC callback entry.
				s.formatted = fmt.tprintf("%.0fx%.0f", logical.width, drawable.height)
			},
			on_fullscreen_changed = proc(w: ^NS.Window, fullscreen: bool, user_data: rawptr) {
				_ = w
				s := (^State)(user_data)
				s.fullscreen_events += 1
				s.last_fullscreen = fullscreen
			},
			on_should_close = proc(w: ^NS.Window, user_data: rawptr) -> bool {
				_ = w
				s := (^State)(user_data)
				s.close_checks += 1
				return s.allow_close
			},
			user_data = &st,
		},
		context,
	)
	defer del->release()

	del->windowDidBecomeKey(nil)
	testing.expect_value(t, st.focus_events, 1)
	testing.expect(t, st.last_focused)

	del->windowDidResignKey(nil)
	testing.expect_value(t, st.focus_events, 2)
	testing.expect(t, !st.last_focused)

	del->windowDidResize(nil)
	del->windowDidChangeBackingProperties(nil)
	testing.expect_value(t, st.resize_events, 2)
	testing.expect_value(t, st.formatted, "0x0")

	del->windowDidEnterFullScreen(nil)
	testing.expect_value(t, st.fullscreen_events, 1)
	testing.expect(t, st.last_fullscreen)

	del->windowDidExitFullScreen(nil)
	testing.expect_value(t, st.fullscreen_events, 2)
	testing.expect(t, !st.last_fullscreen)

	st.allow_close = false
	testing.expect(t, !del->windowShouldClose(nil))
	st.allow_close = true
	testing.expect(t, del->windowShouldClose(nil))
	testing.expect_value(t, st.close_checks, 2)

	// Default on_should_close (nil) must allow closing.
	default_del := window_delegate_create(nil, Window_Callbacks{}, context)
	defer default_del->release()
	testing.expect(t, default_del->windowShouldClose(nil))
}

@(test)
test_cursor_state_balances_hide_confine_across_focus_and_restore :: proc(t: ^testing.T) {
	Counts :: struct {
		hides:      int,
		unhides:    int,
		confines:   int,
		unconfines: int,
	}
	counts: Counts

	st := Cursor_State {
		hooks = Cursor_Hooks{set_hidden = proc(hidden: bool, user_data: rawptr) {
				c := (^Counts)(user_data)
				if hidden {
					c.hides += 1
				} else {
					c.unhides += 1
				}
			}, set_confined = proc(confined: bool, user_data: rawptr) {
				c := (^Counts)(user_data)
				if confined {
					c.confines += 1
				} else {
					c.unconfines += 1
				}
			}, user_data = &counts},
	}

	// Requesting hide/confine before focus must not touch the OS cursor yet.
	cursor_state_set_hidden(&st, true)
	cursor_state_set_confined(&st, true)
	testing.expect_value(t, counts, Counts{})

	// Gaining focus applies both once; repeated calls remain idempotent.
	cursor_state_set_focused(&st, true)
	cursor_state_set_hidden(&st, true)
	cursor_state_set_confined(&st, true)
	testing.expect_value(t, counts, Counts{hides = 1, confines = 1})

	// Losing focus balances both while remembering the caller's desired state.
	cursor_state_set_focused(&st, false)
	testing.expect_value(t, counts, Counts{hides = 1, unhides = 1, confines = 1, unconfines = 1})
	testing.expect(t, st.hidden_wanted && st.confined_wanted)

	// Regaining focus re-applies both; restore releases them cleanly and idempotently.
	cursor_state_set_focused(&st, true)
	testing.expect_value(t, counts, Counts{hides = 2, unhides = 1, confines = 2, unconfines = 1})

	cursor_state_restore(&st)
	cursor_state_restore(&st)
	testing.expect_value(t, counts, Counts{hides = 2, unhides = 2, confines = 2, unconfines = 2})
	testing.expect(t, !st.hidden_applied && !st.confined_applied)
}

@(test)
test_canvas_fit_aspect_bleed_roundtrip_and_camera :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Reject non-positive or non-finite inputs.
	_, bad_zero := canvas_fit({0, 1080}, {1920, 1080})
	testing.expect(t, !bad_zero)
	_, bad_neg := canvas_fit({1920, 1080}, {1920, -10})
	testing.expect(t, !bad_neg)
	_, bad_nan := canvas_fit({math.nan_f64(), 1080}, {1920, 1080})
	testing.expect(t, !bad_nan)
	_, bad_inf := canvas_fit({1920, 1080}, {math.inf_f64(1), 1080})
	testing.expect(t, !bad_inf)

	// 16:9 canvas on a 16:10 display: fits width exactly and bleeds vertically.
	fit_16_10, ok1 := canvas_fit({1920, 1080}, {1440, 900})
	testing.expect(t, ok1)
	testing.expect(t, math.abs(fit_16_10.scale - 0.75) < 1e-6)
	testing.expect_value(t, fit_16_10.offset, Vec2{0, 45})
	testing.expect(t, math.abs(fit_16_10.visible_rect.x) < 1e-6)
	testing.expect(t, math.abs(fit_16_10.visible_rect.y - -60.0) < 1e-6)
	testing.expect(t, math.abs(fit_16_10.visible_rect.width - 1920.0) < 1e-6)
	testing.expect(t, math.abs(fit_16_10.visible_rect.height - 1200.0) < 1e-6)

	// 16:9 canvas on a 21:9 ultrawide: fits height exactly and bleeds horizontally.
	fit_wide, ok2 := canvas_fit({1920, 1080}, {2560, 1080})
	testing.expect(t, ok2)
	testing.expect(t, math.abs(fit_wide.scale - 1.0) < 1e-6)
	testing.expect_value(t, fit_wide.offset, Vec2{320, 0})
	testing.expect(t, math.abs(fit_wide.visible_rect.x - -320.0) < 1e-6)
	testing.expect(t, math.abs(fit_wide.visible_rect.width - 2560.0) < 1e-6)

	// Round-trip coordinate conversion and zero-scale guard.
	pt := Vec2{420.5, 815.25}
	vp := canvas_to_viewport(fit_16_10, pt)
	back := viewport_to_canvas(fit_16_10, vp)
	testing.expect(t, math.abs(back.x - pt.x) < 1e-6)
	testing.expect(t, math.abs(back.y - pt.y) < 1e-6)
	testing.expect_value(t, viewport_to_canvas(Canvas_Fit{}, vp), Vec2{})

	// camera_fit_canvas syncs scene size, centers camera on canvas, and applies inverse scale.
	scene := scene_create({800, 600})
	defer scene_destroy(&scene)
	cam := camera_create()
	defer node_destroy(&cam)
	node_add_child(scene, cam)
	scene_set_camera(scene, cam)

	cam_fit, ok3 := camera_fit_canvas(cam, scene, {1920, 1080}, {1440, 900})
	testing.expect(t, ok3)
	testing.expect_value(t, scene_size(scene), Size{1440, 900})
	testing.expect_value(t, node_position(cam), Vec2{960, 540})
	cam_scale := node_scale(cam)
	testing.expect(t, math.abs(cam_scale.x - 1.0 / cam_fit.scale) < 1e-6)
	testing.expect(t, math.abs(cam_scale.y - 1.0 / cam_fit.scale) < 1e-6)
}

@(test)
test_input_state_edges_text_ring_buffer_and_focus_reset :: proc(t: ^testing.T) {
	st: Input_State

	// Key down triggers pressed once; auto-repeat and duplicate down do not re-trigger pressed.
	down_a := Key_Event {
		key        = .A,
		key_code   = u16(Key_Code.A),
		characters = "a",
	}
	input_state_record_key_down(&st, down_a)
	testing.expect(t, input_is_key_down(&st, .A))
	testing.expect(t, input_is_key_pressed(&st, .A))
	testing.expect(t, input_any_key_pressed(&st))

	// Stray key up for an unheld key must not trigger released.
	input_state_record_key_up(&st, Key_Event{key = .B, key_code = u16(Key_Code.B)})
	testing.expect(t, !input_is_key_released(&st, .B))

	// Filter control chars, Apple PUA function keys, and Cmd/Ctrl shortcut chords from text queue.
	input_state_record_key_down(
		&st,
		Key_Event{key = .Return, key_code = u16(Key_Code.Return), characters = "\r"},
	)
	input_state_record_key_down(
		&st,
		Key_Event{key = .Up, key_code = u16(Key_Code.Up), characters = "\uF700"},
	)
	input_state_record_key_down(
		&st,
		Key_Event{key = .F, key_code = u16(Key_Code.F), characters = "f", modifiers = {.Command}},
	)
	input_state_record_key_down(
		&st,
		Key_Event{key = .E, key_code = u16(Key_Code.E), characters = "é"},
	)

	r1, ok1 := input_pop_char(&st)
	r2, ok2 := input_pop_char(&st)
	_, ok3 := input_pop_char(&st)
	testing.expect(t, ok1 && r1 == 'a')
	testing.expect(t, ok2 && r2 == 'é')
	testing.expect(t, !ok3)

	// Mouse edges & scroll accumulation.
	input_state_record_mouse_down(&st, Mouse_Event{position = {120, 80}, button = .Left})
	input_state_record_scroll(&st, Scroll_Event{position = {120, 80}, delta = {1, -2}})
	input_state_record_scroll(&st, Scroll_Event{position = {120, 80}, delta = {0.5, -1}})
	testing.expect(t, input_is_mouse_down(&st, .Left))
	testing.expect(t, input_is_mouse_pressed(&st, .Left))
	testing.expect_value(t, st.scroll_delta, Vec2{1.5, -3})

	// input_end_frame clears edges and scroll delta while preserving held state.
	input_end_frame(&st)
	testing.expect(t, input_is_key_down(&st, .A))
	testing.expect(t, !input_is_key_pressed(&st, .A))
	testing.expect(t, !input_any_key_pressed(&st))
	testing.expect(t, input_is_mouse_down(&st, .Left))
	testing.expect(t, !input_is_mouse_pressed(&st, .Left))
	testing.expect_value(t, st.scroll_delta, Vec2{})

	// Repeat key down after end_frame does not re-trigger pressed.
	rep_a := Key_Event {
		key        = .A,
		key_code   = u16(Key_Code.A),
		characters = "a",
		is_repeat  = true,
	}
	input_state_record_key_down(&st, rep_a)
	testing.expect(t, !input_is_key_pressed(&st, .A))

	// Key up and mouse up trigger released edges.
	input_state_record_key_up(&st, Key_Event{key = .A, key_code = u16(Key_Code.A)})
	input_state_record_mouse_up(&st, Mouse_Event{position = {120, 80}, button = .Left})
	testing.expect(t, !input_is_key_down(&st, .A))
	testing.expect(t, input_is_key_released(&st, .A))
	testing.expect(t, !input_is_mouse_down(&st, .Left))
	testing.expect(t, input_is_mouse_released(&st, .Left))

	// Ring buffer drops oldest runes when overflowing capacity.
	input_clear_chars(&st)
	for i in 0 ..< INPUT_CHAR_QUEUE_CAP + 4 {
		r := rune('A' + (i % 26))
		buf := [1]u8{u8(r)}
		input_state_record_key_down(
			&st,
			Key_Event{key = .A, key_code = u16(Key_Code.A), characters = string(buf[:])},
		)
	}
	first, has_first := input_pop_char(&st)
	testing.expect(t, has_first && first == rune('A' + (4 % 26)))

	// Focus loss reset clears all held inputs while keeping mouse position.
	input_reset(&st)
	testing.expect(t, !input_is_key_down(&st, .A))
	testing.expect(t, !input_is_key_down(&st, .E))
	testing.expect(t, !input_is_mouse_down(&st, .Left))
	_, has_char := input_pop_char(&st)
	testing.expect(t, !has_char)
	testing.expect_value(t, st.mouse_position, Vec2{120, 80})
}

@(test)
test_gamepad_deadzone_and_glyph_classification :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Radial deadzone zeroes inside circle, rescales smoothly, and clamps diagonals onto unit circle.
	testing.expect_value(t, gamepad_apply_deadzone({0.14, 0.14}, 0.2, .Radial), [2]f32{})
	half := gamepad_apply_deadzone({0.6, 0.0}, 0.2, .Radial)
	testing.expect(t, math.abs(half.x - 0.5) < 1e-5 && math.abs(half.y) < 1e-5)

	diag := gamepad_apply_deadzone({1.0, 1.0}, 0.2, .Radial)
	diag_len := math.sqrt(diag.x * diag.x + diag.y * diag.y)
	testing.expect(t, math.abs(diag_len - 1.0) < 1e-5)

	// Axial deadzone filters each axis independently.
	axial := gamepad_apply_deadzone({0.1, -0.6}, 0.2, .Axial)
	testing.expect_value(t, axial.x, f32(0))
	testing.expect(t, math.abs(axial.y - -0.5) < 1e-5)

	// Invalid / NaN / full deadzone guards.
	testing.expect_value(t, gamepad_apply_deadzone({math.nan_f32(), 0.5}, 0.2, .Radial), [2]f32{})
	testing.expect_value(t, gamepad_apply_deadzone({0.9, 0.0}, 1.0, .Radial), [2]f32{})
	testing.expect_value(t, gamepad_apply_trigger_deadzone(0.05, 0.1), f32(0))
	testing.expect(t, math.abs(gamepad_apply_trigger_deadzone(0.55, 0.1) - 0.5) < 1e-5)
	testing.expect_value(t, gamepad_apply_trigger_deadzone(math.nan_f32(), 0.1), f32(0))

	// Glyph family classification across major controller vendors.
	testing.expect_value(
		t,
		gamepad_classify_glyph_family("DualSense Wireless Controller", "Sony"),
		Gamepad_Glyph_Family.PlayStation,
	)
	testing.expect_value(
		t,
		gamepad_classify_glyph_family("Xbox Wireless Controller", ""),
		Gamepad_Glyph_Family.Xbox,
	)
	testing.expect_value(
		t,
		gamepad_classify_glyph_family("Switch Pro Controller", "Nintendo"),
		Gamepad_Glyph_Family.Nintendo,
	)
	testing.expect_value(
		t,
		gamepad_classify_glyph_family("USB Gamepad", "Generic"),
		Gamepad_Glyph_Family.Generic,
	)
}

@(test)
test_gamepad_manager_hotplug_polling_edges_and_input_source :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	Events :: struct {
		connects:    int,
		disconnects: int,
		last_slot:   int,
	}
	ev: Events

	mgr := gamepad_manager_create(Gamepad_Callbacks {
		on_connected = proc(
			slot: int,
			glyph: Gamepad_Glyph_Family,
			name: string,
			user_data: rawptr,
		) {
			_ = glyph
			_ = name
			e := (^Events)(user_data)
			e.connects += 1
			e.last_slot = slot
		},
		on_disconnected = proc(slot: int, user_data: rawptr) {
			e := (^Events)(user_data)
			e.disconnects += 1
			e.last_slot = slot
		},
		user_data = &ev,
	})
	defer gamepad_manager_destroy(&mgr)

	if gamepad_connected_count(mgr) + 2 > MAX_GAMEPADS {
		log.warn("SKIP: insufficient free gamepad slots for dual virtual controller test")
		return
	}
	connect_baseline := ev.connects
	disconnect_baseline := ev.disconnects

	// Virtual extended and micro controllers let us exercise real GameController polling.
	ext_ctrl := GC.Controller.controllerWithExtendedGamepad()
	micro_ctrl := GC.Controller.controllerWithMicroGamepad()
	testing.expect(t, ext_ctrl != nil && micro_ctrl != nil)

	// Attach via NSNotificationCenter just like macOS hot-plug delivery.
	center := NS.NotificationCenter.defaultCenter()
	center->postNotificationName(GC.ControllerDidConnectNotification, ext_ctrl)
	testing.expect_value(t, ev.connects, connect_baseline + 1)
	slot_ext := ev.last_slot
	testing.expect(t, slot_ext >= 0 && slot_ext < MAX_GAMEPADS)
	testing.expect(t, gamepad_is_connected(mgr, slot_ext))

	// Duplicate connect notification for the same controller must be ignored.
	center->postNotificationName(GC.ControllerDidConnectNotification, ext_ctrl)
	testing.expect_value(t, ev.connects, connect_baseline + 1)

	// Attach micro gamepad into a second slot.
	slot_micro, micro_ok := gamepad_manager_attach(mgr, micro_ctrl)
	testing.expect(t, micro_ok && slot_micro != slot_ext)

	// Drive button + stick + trigger values on the extended controller and poll frame 1.
	ext := ext_ctrl->extendedGamepad()
	ext->buttonA()->setValue(1.0)
	ext->leftThumbstick()->setValueForXAxis(0.6, 0.0)
	ext->leftTrigger()->setValue(0.525)

	gamepad_manager_poll(mgr)
	testing.expect(t, gamepad_was_connected(mgr, slot_ext))
	testing.expect(t, gamepad_is_button_down(mgr, .South, slot_ext))
	testing.expect(t, gamepad_is_button_pressed(mgr, .South, slot_ext))
	testing.expect(t, gamepad_any_button_pressed(mgr, slot_ext))
	testing.expect(t, math.abs(gamepad_left_stick(mgr, slot_ext).x - 0.5) < 1e-4)
	testing.expect(t, math.abs(gamepad_left_trigger(mgr, slot_ext) - 0.5) < 1e-4)
	testing.expect_value(t, gamepad_last_input_source(mgr), Input_Source.Gamepad)

	// Keyboard input switches last_input_source back to Keyboard_Mouse.
	kb: Input_State
	input_state_record_key_down(&kb, Key_Event{key = .Space, key_code = u16(Key_Code.Space)})
	gamepad_manager_sync_input_source(mgr, &kb)
	testing.expect_value(t, gamepad_last_input_source(mgr), Input_Source.Keyboard_Mouse)

	// Frame 2: holding buttonA clears pressed and just_connected edges; micro buttonX presses.
	micro_ctrl->microGamepad()->buttonX()->setValue(1.0)
	gamepad_manager_poll(mgr)
	testing.expect(t, !gamepad_was_connected(mgr, slot_ext))
	testing.expect(t, gamepad_is_button_down(mgr, .South, slot_ext))
	testing.expect(t, !gamepad_is_button_pressed(mgr, .South, slot_ext))
	testing.expect(t, gamepad_is_button_pressed(mgr, .West, slot_micro))
	testing.expect_value(t, gamepad_last_input_source(mgr), Input_Source.Gamepad)

	// Frame 3: releasing buttonA fires released edge.
	ext->buttonA()->setValue(0.0)
	gamepad_manager_poll(mgr)
	testing.expect(t, !gamepad_is_button_down(mgr, .South, slot_ext))
	testing.expect(t, gamepad_is_button_released(mgr, .South, slot_ext))

	// Snapshot controllers have no haptics hardware; rumble must fail cleanly without crashing.
	testing.expect(t, !gamepad_rumble(mgr, 0.8, 0.5, 0.2, slot_ext))
	testing.expect(t, !gamepad_rumble(mgr, 0.8, 0.5, 0.0, slot_ext))
	testing.expect(t, !gamepad_rumble(mgr, 0.8, 0.5, 0.2, 99))

	// Disconnect via notification fires callback and sets just_disconnected for exactly one frame.
	center->postNotificationName(GC.ControllerDidDisconnectNotification, ext_ctrl)
	testing.expect_value(t, ev.disconnects, disconnect_baseline + 1)
	testing.expect(t, !gamepad_is_connected(mgr, slot_ext))

	gamepad_manager_poll(mgr)
	testing.expect(t, gamepad_was_disconnected(mgr, slot_ext))

	gamepad_manager_poll(mgr)
	testing.expect(t, !gamepad_was_disconnected(mgr, slot_ext))

	// Explicit destroy zeroes handle and safely ignores repeat calls.
	gamepad_manager_destroy(&mgr)
	testing.expect(t, mgr == nil)
	gamepad_manager_destroy(&mgr)
}

@(test)
test_audio_buffer_list_conversion_planar_interleaved_and_mono :: proc(t: ^testing.T) {
	src := [2][2]f32{{0.25, -0.75}, {0.5, 0.5}}

	// Planar stereo (2 buffers) at non-zero frame offset.
	Planar_List :: struct #align (8) {
		mNumberBuffers: u32,
		mBuffers:       [2]AT.Buffer,
	}
	left_buf: [4]f32
	right_buf: [4]f32
	planar := Planar_List {
		mNumberBuffers = 2,
		mBuffers       = {
			{mNumberChannels = 1, mDataByteSize = size_of(left_buf), mData = &left_buf[0]},
			{mNumberChannels = 1, mDataByteSize = size_of(right_buf), mData = &right_buf[0]},
		},
	}
	audio_write_buffer_list(src[:], 1, (^AT.BufferList)(&planar))
	testing.expect_value(t, left_buf, [4]f32{0, 0.25, 0.5, 0})
	testing.expect_value(t, right_buf, [4]f32{0, -0.75, 0.5, 0})

	// Interleaved stereo (1 buffer, 2 channels) at offset 1.
	interleaved_data: [8]f32
	interleaved := AT.BufferList {
		mNumberBuffers = 1,
		mBuffers       = {
			{
				mNumberChannels = 2,
				mDataByteSize = size_of(interleaved_data),
				mData = &interleaved_data[0],
			},
		},
	}
	audio_write_buffer_list(src[:], 1, &interleaved)
	testing.expect_value(t, interleaved_data, [8]f32{0, 0, 0.25, -0.75, 0.5, 0.5, 0, 0})

	// Mono downmix (1 buffer, 1 channel).
	mono_data: [4]f32
	mono := AT.BufferList {
		mNumberBuffers = 1,
		mBuffers       = {
			{mNumberChannels = 1, mDataByteSize = size_of(mono_data), mData = &mono_data[0]},
		},
	}
	audio_write_buffer_list(src[:], 1, &mono)
	testing.expect_value(t, mono_data, [4]f32{0, -0.25, 0.5, 0})
}

@(test)
test_audio_engine_offline_stream_bus_mute_and_volume :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	eng, eng_ok := audio_engine_create()
	testing.expect(t, eng_ok)
	defer audio_engine_destroy(&eng)

	bus, bus_ok := audio_bus_create(eng)
	testing.expect(t, bus_ok)
	defer audio_bus_destroy(&bus, eng)

	Signal_State :: struct {
		left:   f32,
		right:  f32,
		frames: int,
	}
	sig := Signal_State {
		left  = 0.5,
		right = -0.25,
	}

	render_const :: proc(out: [][2]f32, sample_rate: f64, user_data: rawptr) {
		_ = sample_rate
		s := (^Signal_State)(user_data)
		for &f in out {
			f = {s.left, s.right}
		}
		s.frames += len(out)
	}

	// Reject nil render proc and non-positive sample rate.
	_, bad_proc := audio_stream_create(eng, nil)
	testing.expect(t, !bad_proc)
	_, bad_sr := audio_stream_create(eng, render_const, &sig, 0)
	testing.expect(t, !bad_sr)

	stream, st_ok := audio_stream_create(eng, render_const, &sig, 48000, &bus)
	testing.expect(t, st_ok)
	defer audio_stream_destroy(&stream, eng)

	testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 1024))
	testing.expect(t, audio_engine_start(eng))
	testing.expect(t, audio_engine_is_running(eng))

	// Render 256 frames offline and verify real AVAudioSourceNode -> AVAudioMixerNode output.
	out: [256][2]f32
	testing.expect(t, audio_engine_render_offline(eng, out[:], 48000))
	testing.expect(t, sig.frames >= 256)
	testing.expect(t, math.abs(out[128][0] - 0.5) < 1e-3)
	testing.expect(t, math.abs(out[128][1] - -0.25) < 1e-3)

	// Muting the bus silences output while remembering its prior volume.
	audio_bus_set_volume(&bus, 0.5)
	audio_bus_set_muted(&bus, true)
	testing.expect(t, audio_bus_muted(&bus))
	testing.expect_value(t, audio_bus_volume(&bus), f32(0.5))

	// Render enough frames (~50ms) for AUMultiChannelMixer's anti-zipper gain ramp to settle.
	for _ in 0 ..< 10 {
		testing.expect(t, audio_engine_render_offline(eng, out[:], 48000))
	}
	testing.expect(t, math.abs(out[255][0]) < 1e-4)
	testing.expect(t, math.abs(out[255][1]) < 1e-4)

	// Unmuting restores the saved 0.5 volume.
	audio_bus_set_muted(&bus, false)
	for _ in 0 ..< 10 {
		testing.expect(t, audio_engine_render_offline(eng, out[:], 48000))
	}
	testing.expect(t, math.abs(out[255][0] - 0.25) < 1e-3)
	testing.expect(t, math.abs(out[255][1] - -0.125) < 1e-3)
}

@(test)
test_audio_voice_pool_offline_playback_stealing_and_validation :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Validation of buffer constructors and semitone rate helper.
	_, empty_stereo := audio_buffer_create_stereo_f32(nil, 48000)
	testing.expect(t, !empty_stereo)
	_, bad_mono_sr := audio_buffer_create_mono_f32([]f32{0.5}, -1)
	testing.expect(t, !bad_mono_sr)
	testing.expect(t, math.abs(audio_semitones_to_rate(0) - 1.0) < 1e-5)
	testing.expect(t, math.abs(audio_semitones_to_rate(12) - 2.0) < 1e-5)
	testing.expect(t, math.abs(audio_semitones_to_rate(-12) - 0.5) < 1e-5)
	testing.expect_value(t, audio_semitones_to_rate(math.nan_f32()), f32(1.0))

	samples: [2048]f32
	for &s in samples {
		s = 0.4
	}
	buf, buf_ok := audio_buffer_create_mono_f32(samples[:], 48000)
	testing.expect(t, buf_ok)
	defer audio_buffer_destroy(&buf)
	testing.expect_value(t, audio_buffer_frame_count(buf), 2048)
	testing.expect_value(t, audio_buffer_channels(buf), 2)
	testing.expect(t, math.abs(audio_buffer_sample_rate(buf) - 48000.0) < 1e-3)

	wrong_sr, wrong_ok := audio_buffer_create_mono_f32(samples[:128], 44100)
	testing.expect(t, wrong_ok)
	defer audio_buffer_destroy(&wrong_sr)

	eng, eng_ok := audio_engine_create()
	testing.expect(t, eng_ok)
	defer audio_engine_destroy(&eng)

	pool, pool_ok := audio_voice_pool_create(eng, 2, 48000)
	testing.expect(t, pool_ok)
	defer audio_voice_pool_destroy(&pool, eng)

	testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 1024))
	testing.expect(t, audio_engine_start(eng))

	// Sample-rate mismatch must be rejected cleanly instead of throwing in AVAudioPlayerNode.
	_, bad_play := audio_voice_pool_play(pool, wrong_sr)
	testing.expect(t, !bad_play)

	// Polyphonic allocation and round-robin voice stealing when full.
	v0, ok0 := audio_voice_pool_play(
		pool,
		buf,
		Audio_Play_Options{volume = 0.5, pan = 0, rate = 1.0, loop = true},
	)
	v1, ok1 := audio_voice_pool_play(
		pool,
		buf,
		Audio_Play_Options{volume = 0.5, pan = 0, rate = 1.5, loop = true},
	)
	testing.expect(t, ok0 && ok1 && v0 == 0 && v1 == 1)
	testing.expect_value(t, audio_voice_pool_active_count(pool), 2)

	v2, ok2 := audio_voice_pool_play(
		pool,
		buf,
		Audio_Play_Options{volume = 1.0, pan = 0, rate = 1.0, loop = true},
	)
	testing.expect(t, ok2 && v2 == 0)

	// Offline render must contain audible non-zero output from the active voices.
	out: [512][2]f32
	testing.expect(t, audio_engine_render_offline(eng, out[:], 48000))
	peak := f32(0)
	for f in out {
		peak = max(peak, math.abs(f[0]), math.abs(f[1]))
	}
	testing.expect(t, peak > 0.1)

	audio_voice_pool_stop_all(pool)
	testing.expect_value(t, audio_voice_pool_active_count(pool), 0)
}

@(test)
test_audio_bus_dsp_inserts_and_scene_engine_interop :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	scene := scene_create({320, 240})
	defer scene_destroy(&scene)

	eng, ok := audio_engine_from_scene(scene)
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)

	bus, bus_ok := audio_bus_create(eng)
	testing.expect(t, bus_ok)
	defer audio_bus_destroy(&bus, eng)

	reverb, rev_ok := audio_bus_attach_reverb(&bus, eng, .SmallRoom, 20)
	delay, del_ok := audio_bus_attach_delay(&bus, eng, 0.15, 25, 20)
	eq, eq_ok := audio_bus_attach_eq(&bus, eng, 3)
	testing.expect(t, rev_ok && reverb != nil)
	testing.expect(t, del_ok && delay != nil)
	testing.expect(t, eq_ok && eq != nil)
	testing.expect_value(t, bus.effect_count, 3)

	_, bad_eq := audio_bus_attach_eq(&bus, eng, 0)
	testing.expect(t, !bad_eq)
}

@(test)
test_texture_premultiply_png_decode_mutable_write_and_view_snapshot :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Premultiply edge cases: alpha=128 rounds cleanly, alpha=0 zeroes RGB, alpha=255 untouched.
	px := [12]u8{200, 100, 50, 128, 255, 128, 64, 0, 10, 20, 30, 255}
	rgba8_premultiply(px[:])
	testing.expect_value(t, px, [12]u8{100, 50, 25, 128, 0, 0, 0, 0, 10, 20, 30, 255})

	// Valid 2x2 RGBA8 PNG bytes.
	png_2x2 := [?]u8 {
		0x89,
		0x50,
		0x4E,
		0x47,
		0x0D,
		0x0A,
		0x1A,
		0x0A,
		0x00,
		0x00,
		0x00,
		0x0D,
		0x49,
		0x48,
		0x44,
		0x52,
		0x00,
		0x00,
		0x00,
		0x02,
		0x00,
		0x00,
		0x00,
		0x02,
		0x08,
		0x06,
		0x00,
		0x00,
		0x00,
		0x72,
		0xB6,
		0x0D,
		0x24,
		0x00,
		0x00,
		0x00,
		0x14,
		0x49,
		0x44,
		0x41,
		0x54,
		0x78,
		0x9C,
		0x63,
		0x38,
		0x91,
		0x62,
		0xD4,
		0xF0,
		0x9F,
		0x81,
		0x01,
		0x82,
		0x80,
		0xC4,
		0x7F,
		0x00,
		0x3E,
		0x67,
		0x06,
		0xDA,
		0xE0,
		0x3D,
		0xFD,
		0x04,
		0x00,
		0x00,
		0x00,
		0x00,
		0x49,
		0x45,
		0x4E,
		0x44,
		0xAE,
		0x42,
		0x60,
		0x82,
	}

	// Reject empty and corrupted PNG payloads.
	_, bad_empty := texture_create_png(nil)
	testing.expect(t, !bad_empty)
	_, bad_corrupt := texture_create_png([]u8{1, 2, 3, 4, 5})
	testing.expect(t, !bad_corrupt)

	// Decode PNG with custom adjust hook, nearest filtering, and mipmaps enabled.
	@(static) adjust_seen_pixels: int
	adjust_seen_pixels = 0
	opts := TEXTURE_OPTIONS_PNG_DEFAULT
	opts.filter = .Nearest
	opts.adjust = proc(pixels: [][4]u8, w, h: int) {
		adjust_seen_pixels = len(pixels) + w * 100 + h * 10
		pixels[0][0] = 255
	}
	png_tex, png_ok := texture_create_png(png_2x2[:], opts)
	testing.expect(t, png_ok)
	defer texture_destroy(&png_tex)
	testing.expect_value(t, texture_size(png_tex), Size{2, 2})
	testing.expect_value(t, texture_filtering(png_tex), Texture_Filter.Nearest)
	testing.expect(t, texture_uses_mipmaps(png_tex))
	testing.expect_value(t, adjust_seen_pixels, 4 + 200 + 20)

	// Straight-alpha upload helper.
	straight := [16]u8{200, 100, 50, 128, 255, 255, 255, 255, 0, 0, 0, 0, 10, 20, 30, 255}
	st_tex, st_ok := texture_create_rgba8_straight(straight[:], 2, 2)
	testing.expect(t, st_ok)
	defer texture_destroy(&st_tex)
	testing.expect_value(t, texture_size(st_tex), Size{2, 2})

	// Mutable_Texture write block must run with exact backing byte length.
	mut, mut_ok := mutable_texture_create({8, 4})
	testing.expect(t, mut_ok)
	defer texture_destroy(&mut)

	wrote_len := 0
	testing.expect(t, mutable_texture_write(mut, proc(pixels: []u8, ud: rawptr) {
				(^int)(ud)^ = len(pixels)
				for &b in pixels {
					b = 255
				}
			}, &wrote_len))
	testing.expect_value(t, wrote_len, 8 * 4 * 4)
	testing.expect(t, mutable_texture_upload_rgba8(mut, straight[:]))

	// SKView textureFromNode snapshot + crop validation.
	view := view_create(Rect{0, 0, 128, 128})
	defer view_destroy(&view)
	box := sprite_create_color(COLOR_RED, {32, 24})
	defer node_destroy(&box)

	snap, snap_ok := view_render_to_texture(view, box)
	testing.expect(t, snap_ok)
	defer texture_destroy(&snap)
	testing.expect(t, texture_size(snap).width > 0 && texture_size(snap).height > 0)

	_, bad_crop := view_render_to_texture_crop(view, box, Rect{0, 0, 0, 16})
	testing.expect(t, !bad_crop)
	_, nan_crop := view_render_to_texture_crop(view, box, Rect{math.nan_f64(), 0, 16, 16})
	testing.expect(t, !nan_crop)

	cropped, crop_ok := view_render_to_texture_crop(view, box, Rect{-8, -8, 16, 16})
	testing.expect(t, crop_ok)
	defer texture_destroy(&cropped)
	testing.expect(t, texture_size(cropped).width > 0)
}

@(test)
test_sprite_pool_recycling_hiding_and_capacity :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	_, bad_cap := sprite_pool_create(0)
	testing.expect(t, !bad_cap)

	pool, ok := sprite_pool_create(3)
	testing.expect(t, ok)
	defer sprite_pool_destroy(&pool)
	testing.expect_value(t, sprite_pool_capacity(pool), 3)

	// Frame 1: emit up to capacity; 4th emit fails cleanly.
	sprite_pool_begin_frame(pool)
	p := SPRITE_EMIT_DEFAULT
	p.size = {16, 16}
	s0, ok0 := sprite_pool_emit(pool, p)
	s1, ok1 := sprite_pool_emit(pool, p)
	s2, ok2 := sprite_pool_emit(pool, p)
	_, ok3 := sprite_pool_emit(pool, p)
	sprite_pool_end_frame(pool)

	testing.expect(t, ok0 && ok1 && ok2 && !ok3)
	testing.expect_value(t, sprite_pool_active_count(pool), 3)
	testing.expect(t, !node_hidden(s0) && !node_hidden(s1) && !node_hidden(s2))

	// Frame 2: emit 1 sprite — reuses exact s0 handle and hides s1, s2.
	sprite_pool_begin_frame(pool)
	p.position = {42, 99}
	s0_again, again_ok := sprite_pool_emit(pool, p)
	sprite_pool_end_frame(pool)

	testing.expect(t, again_ok && s0_again.raw == s0.raw)
	testing.expect_value(t, sprite_pool_active_count(pool), 1)
	testing.expect_value(t, node_position(s0_again), Vec2{42, 99})
	testing.expect(t, !node_hidden(s0) && node_hidden(s1) && node_hidden(s2))

	// Clear hides remaining active sprites.
	sprite_pool_clear(pool)
	testing.expect_value(t, sprite_pool_active_count(pool), 0)
	testing.expect(t, node_hidden(s0))

	sprite_pool_destroy(&pool)
	testing.expect(t, pool == nil)
}

@(test)
test_bitmap_font_measure_fit_sheet_switching_and_diffing :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	pixels: [16 * 8 * 4]u8
	for &b in pixels {
		b = 255
	}
	small_tex, ok1 := texture_create_rgba8(pixels[:], 16, 8)
	testing.expect(t, ok1)
	defer texture_destroy(&small_tex)

	large_tex, ok2 := texture_create_rgba8(pixels[:], 16, 8)
	testing.expect(t, ok2)
	defer texture_destroy(&large_tex)

	// 4x2 grid of 8 glyphs 'A'..'H', base_size=20, advance=16, line_height=24, space=9.6.
	font, fok := bitmap_font_create_grid(small_tex, 4, 2, 'A', 8, 20.0, 0.8)
	testing.expect(t, fok)
	defer bitmap_font_destroy(&font)

	// Fallback glyph and non-ASCII glyph in extra map.
	testing.expect(
		t,
		bitmap_font_set_fallback_glyph(
			font,
			Bitmap_Glyph{uv_rect = {0, 0, 0.25, 0.5}, size = {20, 20}, advance = 16},
		),
	)
	testing.expect(
		t,
		bitmap_font_set_glyph(
			font,
			'é',
			Bitmap_Glyph{uv_rect = {0.25, 0, 0.25, 0.5}, size = {20, 20}, advance = 12},
		),
	)
	testing.expect(t, bitmap_font_set_large_sheet(font, large_tex, 40.0))

	// Single-line, non-ASCII, tracking, and multi-line measurement.
	m1 := bitmap_font_measure(font, "AB", 20.0)
	testing.expect(t, math.abs(m1.width - 32.0) < 1e-5 && math.abs(m1.height - 20.0) < 1e-5)

	m_track := bitmap_font_measure(font, "Aé?", 20.0, 2.0)
	testing.expect(t, math.abs(m_track.width - (16.0 + 2.0 + 12.0 + 2.0 + 16.0)) < 1e-5)

	m_multi := bitmap_font_measure(font, "AB\nABCD", 20.0)
	testing.expect(
		t,
		math.abs(m_multi.width - 64.0) < 1e-5 && math.abs(m_multi.height - 44.0) < 1e-5,
	)

	// Fit size leaves short text unchanged and shrinks wide text proportionally.
	testing.expect(t, math.abs(bitmap_font_fit_size(font, "AB", 20.0, 100.0) - 20.0) < 1e-5)
	testing.expect(t, math.abs(bitmap_font_fit_size(font, "ABCD", 20.0, 32.0) - 10.0) < 1e-5)

	// Bitmap_Text layout, centering, diffing no-op, and DPI-aware large sheet switch.
	bt, bok := bitmap_text_create(font, 16)
	testing.expect(t, bok)
	defer bitmap_text_destroy(&bt)

	bitmap_text_set(bt, "AB", 20.0, COLOR_YELLOW, .Center, 0.0, 1.0)
	testing.expect_value(t, bitmap_text_glyph_count(bt), 2)
	testing.expect_value(t, bt.layout_count, 1)
	testing.expect(t, !bt.cached_use_large)
	testing.expect_value(t, node_position(bt.pool.slots[0].sprite), Vec2{-16, 0})
	testing.expect_value(t, node_position(bt.pool.slots[1].sprite), Vec2{0, 0})

	// Calling with identical inputs must be a zero-work no-op.
	bitmap_text_set(bt, "AB", 20.0, COLOR_YELLOW, .Center, 0.0, 1.0)
	testing.expect_value(t, bt.layout_count, 1)

	// Raising pixel_scale so size * pixel_scale >= 40 triggers rebuild using large sheet.
	bitmap_text_set(bt, "AB", 20.0, COLOR_YELLOW, .Center, 0.0, 2.0)
	testing.expect_value(t, bt.layout_count, 2)
	testing.expect(t, bt.cached_use_large)

	// Right alignment shifts both glyphs left of origin.
	bitmap_text_set(bt, "AB", 20.0, COLOR_YELLOW, .Right, 0.0, 2.0)
	testing.expect_value(t, node_position(bt.pool.slots[0].sprite), Vec2{-32, 0})
	testing.expect_value(t, node_position(bt.pool.slots[1].sprite), Vec2{-16, 0})
}

@(test)
test_effect_ci_filter_attach_and_clear :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	_, bad_empty := ci_filter_create("")
	testing.expect(t, !bad_empty)
	_, bad_name := ci_filter_create("NotARealCoreImageFilter_XYZ")
	testing.expect(t, !bad_name)

	blur, ok := ci_filter_create("CIGaussianBlur")
	testing.expect(t, ok)
	defer ci_filter_destroy(&blur)

	// Unknown keys and non-finite values must return false without throwing NSUnknownKeyException.
	testing.expect(t, !ci_filter_set_float(blur, "inputNotARealKey", 4.0))
	testing.expect(t, !ci_filter_set_float(blur, "inputRadius", math.nan_f64()))
	testing.expect(t, ci_filter_set_float(blur, "inputRadius", 8.0))

	ns_radius := ns_string_from_odin("inputRadius")
	defer ns_radius->release()
	val := intrinsics.objc_send(^NS.Number, blur.raw, "valueForKey:", ns_radius)
	testing.expect(t, val != nil && math.abs(f64(val->doubleValue()) - 8.0) < 1e-6)

	eff := effect_create()
	defer node_destroy(&eff)
	effect_set_filter(eff, blur)
	testing.expect(t, effect_raw(eff)->filter() == blur.raw)

	effect_clear_filter(eff)
	testing.expect(t, effect_raw(eff)->filter() == nil)
}

@(test)
test_lighting_2d_texel_packing_precision_and_upload :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Verify 16-bit normalized position + HDR color + radius packing round-trips accurately.
	vp := Size{1920, 1080}
	max_r := f32(1024)
	test_lights := [2]Light_2D {
		{position = {960.25, 540.75}, radius = 320, color = {2.0, 1.0, 0.5}},
		{position = {-120.0, 1200.0}, radius = 800, color = {4.0, 0.0, 1.5}},
	}
	buf: [MAX_LIGHTS_2D * 2 * 4]u8
	lighting_2d_pack_texels(test_lights[:], vp, max_r, buf[:])

	for lt, i in test_lights {
		b0 := i * 4
		nx := (f64(buf[b0 + 0]) * 256.0 + f64(buf[b0 + 1])) / 65535.0
		ny := (f64(buf[b0 + 2]) * 256.0 + f64(buf[b0 + 3])) / 65535.0
		dec_x := (nx * 2.0 - 0.5) * vp.width
		dec_y := (ny * 2.0 - 0.5) * vp.height
		testing.expect(t, math.abs(dec_x - lt.position.x) < 0.1)
		testing.expect(t, math.abs(dec_y - lt.position.y) < 0.1)

		b1 := MAX_LIGHTS_2D * 4 + i * 4
		dec_r := f32(buf[b1 + 0]) / 255.0 * LIGHTING_2D_MAX_HDR_COLOR
		dec_rad := f32(buf[b1 + 3]) / 255.0 * max_r
		testing.expect(t, math.abs(dec_r - lt.color[0]) < 0.03)
		testing.expect(t, math.abs(dec_rad - lt.radius) < 5.0)
	}

	// Capacity enforcement (64 max), invalid light rejection, and live shader upload.
	l, lok := lighting_2d_create()
	testing.expect(t, lok)
	defer lighting_2d_destroy(&l)

	testing.expect(
		t,
		!lighting_2d_add(l, Light_2D{position = {10, 10}, radius = 0, color = {1, 1, 1}}),
	)
	for i in 0 ..< MAX_LIGHTS_2D {
		testing.expect(
			t,
			lighting_2d_add(
				l,
				Light_2D{position = {f64(i * 10), 100}, radius = 200, color = {1, 0.5, 0.25}},
			),
		)
	}
	testing.expect(
		t,
		!lighting_2d_add(l, Light_2D{position = {0, 0}, radius = 100, color = {1, 1, 1}}),
	)
	testing.expect(t, lighting_2d_upload(l, vp))

	sp := sprite_create_color(COLOR_WHITE, {32, 32})
	defer node_destroy(&sp)
	sprite_set_shader(sp, lighting_2d_shader(l))
	lighting_2d_set_sprite_orientation(sp, 0.5, true, false)

	ns_attr := ns_string_from_odin("a_orientation")
	defer ns_attr->release()
	attr_val := sprite_raw(sp)->valueForAttributeNamed(ns_attr)
	testing.expect(t, attr_val != nil)
	if attr_val != nil {
		v := transmute([4]f32)attr_val->vectorFloat4Value()
		c := f32(math.cos(0.5))
		s := f32(math.sin(0.5))
		testing.expect(t, math.abs(v[0] - (-c)) < 1e-4)
		testing.expect(t, math.abs(v[1] - (-s)) < 1e-4)
		testing.expect(t, math.abs(v[2] - (-s)) < 1e-4)
		testing.expect(t, math.abs(v[3] - c) < 1e-4)
	}

	lighting_2d_destroy(&l)
	testing.expect(t, l == nil)
}

@(test)
test_post_pipeline_headless_gpu_bloom_custom_pass_and_overlay :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	pp, pp_ok := post_pipeline_create(device, .RGBA8Unorm)
	testing.expect(t, pp_ok)
	defer post_pipeline_destroy(&pp)

	testing.expect(t, !post_pipeline_resize(pp, 0, 64))
	testing.expect(t, post_pipeline_resize(pp, 64, 64))
	testing.expect(t, post_pipeline_resize(pp, 64, 64)) // Idempotent resize.

	// Two custom user Metal passes exercising scene_tex <-> ping_tex ping-pong and uniform upload:
	// pass 1 adds u.add.z (0.2) to blue, pass 2 adds u.add.z (0.25) to blue -> corner B ~= 0.45.
	custom_msl :: `
struct AddUniform { float4 add; };
fragment float4 add_fs(
	PostVertexOut in [[stage_in]],
	texture2d<float> src [[texture(0)]],
	sampler samp [[sampler(0)]],
	constant AddUniform& u [[buffer(0)]]
) {
	float4 c = src.sample(samp, in.uv);
	return float4(c.rgb + u.add.rgb, c.a);
}
`
	custom_pass, cp_ok := post_pass_create(pp, custom_msl, "add_fs")
	testing.expect(t, cp_ok)
	defer post_pass_destroy(&custom_pass)

	add1 := [4]f32{0.0, 0.0, 0.2, 0.0}
	add2 := [4]f32{0.0, 0.0, 0.25, 0.0}
	testing.expect(
		t,
		post_pipeline_add_custom_pass(pp, custom_pass, ([^]u8)(&add1)[:size_of(add1)]),
	)
	testing.expect(
		t,
		post_pipeline_add_custom_pass(pp, custom_pass, ([^]u8)(&add2)[:size_of(add2)]),
	)

	bloom_cfg := POST_BLOOM_DEFAULT
	bloom_cfg.levels = 4
	bloom_cfg.intensity = 1.5
	post_pipeline_set_bloom(pp, bloom_cfg)
	post_pipeline_set_grade(pp, POST_GRADE_NEUTRAL)

	ov, ov_ok := overlay_create(device, .RGBA16Float, 2048)
	testing.expect(t, ov_ok)
	defer overlay_destroy(&ov)

	// Shared RGBA8Unorm output target so we can read pixels back on CPU.
	out_desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA8Unorm,
		64,
		64,
		false,
	)
	out_desc->setUsage({.RenderTarget, .ShaderRead})
	out_desc->setStorageMode(.Shared)
	out_tex := device->newTextureWithDescriptor(out_desc)
	testing.expect(t, out_tex != nil)
	defer out_tex->release()

	out_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
	out_att := out_pass->colorAttachments()->objectAtIndexedSubscript(0)
	out_att->setTexture(out_tex)
	out_att->setLoadAction(.Clear)
	out_att->setStoreAction(.Store)

	// Render a SpriteKit scene + HDR additive Overlay circle + distinct green ribbon into Post_Pipeline.
	ren, ren_ok := renderer_create(device)
	testing.expect(t, ren_ok)
	defer renderer_destroy(&ren)

	sc := scene_create({64, 64})
	defer scene_destroy(&sc)
	scene_set_background_color(sc, COLOR_BLACK)
	renderer_set_scene(ren, sc)
	renderer_update(ren, 0.0)

	cmd := queue->commandBuffer()
	testing.expect(t, cmd != nil)

	scene_pass := post_pipeline_scene_render_pass(pp, COLOR_BLACK)
	renderer_render(ren, Rect{0, 0, 64, 64}, cmd, scene_pass)

	// Draw a bright HDR red circle at (32, 32) radius 6 + additive ring + separate green ribbon at y=52.
	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Add)
	overlay_circle(ov, {32, 32}, 6.0, color_rgba(2.5, 0.0, 0.0, 1.0), 16)
	overlay_ring(ov, {32, 32}, 7.0, 8.5, color_rgba(1.5, 0.0, 0.0, 0.8), 16)
	ribbon_pts := [3]Vec2{{10, 52}, {32, 52}, {54, 52}}
	overlay_ribbon(ov, ribbon_pts[:], 4.0, color_rgba(0.0, 0.65, 0.0, 1.0))
	testing.expect(t, overlay_vertex_count(ov) > 0)
	testing.expect(t, overlay_encode(ov, cmd, post_pipeline_scene_texture(pp)))

	testing.expect(t, post_pipeline_execute(pp, cmd, out_pass))
	cmd->commit()
	cmd->waitUntilCompleted()

	pixels: [64 * 64 * 4]u8
	out_tex->getBytes(&pixels[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)

	// 1. Center pixel (32, 32) must be bright red from the HDR circle.
	center_idx := (32 * 64 + 32) * 4
	testing.expect(t, pixels[center_idx + 0] > 200)

	// 2. Pixel at (18, 32) is 14px from center (outside radius 8.5): red > 0 proves Kawase bloom spread.
	halo_idx := (32 * 64 + 18) * 4
	testing.expect(t, pixels[halo_idx + 0] > 0)

	// 3. Separate ribbon at Y-up y=52 (Metal top-down row 12, col 32) proves overlay_ribbon rendered.
	ribbon_idx := (12 * 64 + 32) * 4
	testing.expect(t, pixels[ribbon_idx + 1] > 110)

	// 4. Far corner (2, 2) had black scene input: blue ~= 0.45 (~115) proves both custom ping-pong
	//    passes and their uniform buffers executed (pass 1 alone would be ~51 < 80).
	corner_idx := (2 * 64 + 2) * 4
	testing.expect(t, pixels[corner_idx + 2] > 90 && pixels[corner_idx + 0] < 10)
}

@(test)
test_overlay_camera_bounds_and_post_composite_crispness :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Camera bounds match camera_fit_canvas (16:9 canvas on 16:10 viewport) + camera shake offset.
	sc := scene_create({800, 600})
	defer scene_destroy(&sc)
	cam := camera_create()
	defer node_destroy(&cam)
	node_add_child(sc, cam)
	scene_set_camera(sc, cam)

	fit, ok := camera_fit_canvas(cam, sc, {1920, 1080}, {1440, 900})
	testing.expect(t, ok)

	// Shift camera by shake {+10, -20}. (SKNode stores scale internally as f32.)
	node_set_position(cam, node_position(cam) + Vec2{10, -20})
	cam_bounds, cb_ok := overlay_bounds_from_camera(cam, sc)
	testing.expect(t, cb_ok)
	testing.expect(t, math.abs(cam_bounds.x - (fit.visible_rect.x + 10)) < 1e-3)
	testing.expect(t, math.abs(cam_bounds.y - (fit.visible_rect.y - 20)) < 1e-3)
	testing.expect(t, math.abs(cam_bounds.width - fit.visible_rect.width) < 1e-3)
	testing.expect(t, math.abs(cam_bounds.height - fit.visible_rect.height) < 1e-3)

	// Without a camera, bounds respect scene anchorPoint.
	scene_set_anchor_point(sc, {0.5, 0.5})
	no_cam_bounds, nc_ok := overlay_bounds_from_camera(Camera{}, sc)
	testing.expect(t, nc_ok)
	testing.expect_value(t, no_cam_bounds, Rect{-720, -450, 1440, 900})

	// Headless Metal test: render a post-composite Overlay with shifted bounds onto an RGBA8Unorm
	// target AFTER Post_Pipeline — verifying exact rect placement and zero bloom halo outside it.
	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	pp, pp_ok := post_pipeline_create(device, .RGBA8Unorm)
	testing.expect(t, pp_ok)
	defer post_pipeline_destroy(&pp)
	testing.expect(t, post_pipeline_resize(pp, 64, 64))

	post_ov, pov_ok := overlay_create(device, .RGBA8Unorm, 512)
	testing.expect(t, pov_ok)
	defer overlay_destroy(&post_ov)

	out_desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA8Unorm,
		64,
		64,
		false,
	)
	out_desc->setUsage({.RenderTarget, .ShaderRead})
	out_desc->setStorageMode(.Shared)
	out_tex := device->newTextureWithDescriptor(out_desc)
	testing.expect(t, out_tex != nil)
	defer out_tex->release()

	out_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
	out_att := out_pass->colorAttachments()->objectAtIndexedSubscript(0)
	out_att->setTexture(out_tex)
	out_att->setLoadAction(.Clear)
	out_att->setStoreAction(.Store)

	cmd := queue->commandBuffer()
	testing.expect(t, cmd != nil)

	// Clear HDR scene to black, execute Post_Pipeline (bloom enabled), then draw post-composite rect.
	clear_enc := cmd->renderCommandEncoderWithDescriptor(
		post_pipeline_scene_render_pass(pp, COLOR_BLACK),
	)
	clear_enc->endEncoding()
	testing.expect(t, post_pipeline_execute(pp, cmd, out_pass))

	// Use shifted bounds [-32, -32, 64, 64]; a rect at [-4, -4, 8, 8] lands at screen center (32, 32).
	overlay_begin_rect(post_ov, Rect{-32, -32, 64, 64})
	overlay_rect(post_ov, Rect{-4, -4, 8, 8}, COLOR_GREEN)
	testing.expect(t, overlay_encode(post_ov, cmd, out_tex))

	cmd->commit()
	cmd->waitUntilCompleted()

	pixels: [64 * 64 * 4]u8
	out_tex->getBytes(&pixels[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)

	// Center pixel (32, 32) is crisp pure green.
	center_i := (32 * 64 + 32) * 4
	testing.expect(
		t,
		pixels[center_i + 0] == 0 && pixels[center_i + 1] > 240 && pixels[center_i + 2] == 0,
	)

	// Pixel 6px outside the rect (22, 32) stays strictly black (proving no bloom bled from post_overlay).
	outside_i := (32 * 64 + 22) * 4
	testing.expect(
		t,
		pixels[outside_i + 0] == 0 && pixels[outside_i + 1] == 0 && pixels[outside_i + 2] == 0,
	)
}

@(test)
test_lighting_2d_headless_gpu_render_and_light_position :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	ren, ren_ok := renderer_create(device)
	testing.expect(t, ren_ok)
	defer renderer_destroy(&ren)

	sc := scene_create({64, 64})
	defer scene_destroy(&sc)
	scene_set_background_color(sc, COLOR_BLACK)

	// Pure dark ambient + no key light, single red point light at (16, 48) (upper-left in Y-up).
	// Also set key_dir = {0, 0, 0} to verify zero directional vector does not produce NaN.
	cfg := LIGHTING_2D_DEFAULT_CONFIG
	cfg.ambient = {0, 0, 0}
	cfg.key_dir = {0, 0, 0}
	cfg.key_color = {0, 0, 0}
	cfg.light_height = 8.0
	cfg.max_radius = 128.0
	l, lok := lighting_2d_create(cfg)
	testing.expect(t, lok)
	defer lighting_2d_destroy(&l)

	testing.expect(
		t,
		lighting_2d_add(l, Light_2D{position = {16, 48}, radius = 24, color = {2.0, 0.0, 0.0}}),
	)
	testing.expect(t, lighting_2d_upload(l, {64, 64}))

	// Full-scene white sprite using Lighting_2D shader.
	white_px: [4 * 4 * 4]u8
	for &b in white_px {
		b = 255
	}
	white_tex, wt_ok := texture_create_rgba8(white_px[:], 4, 4)
	testing.expect(t, wt_ok)
	defer texture_destroy(&white_tex)

	sp := sprite_create_texture_sized(white_tex, COLOR_WHITE, {64, 64})
	defer node_destroy(&sp)
	node_set_position(sp, {32, 32})
	sprite_set_shader(sp, lighting_2d_shader(l))
	node_add_child(sc, sp)

	renderer_set_scene(ren, sc)
	renderer_update(ren, 0.0)

	out_desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA8Unorm,
		64,
		64,
		false,
	)
	out_desc->setUsage({.RenderTarget, .ShaderRead})
	out_desc->setStorageMode(.Shared)
	out_tex := device->newTextureWithDescriptor(out_desc)
	testing.expect(t, out_tex != nil)
	defer out_tex->release()

	out_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := out_pass->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(out_tex)
	att->setLoadAction(.Clear)
	att->setStoreAction(.Store)

	cmd := queue->commandBuffer()
	testing.expect(t, cmd != nil)
	renderer_render(ren, Rect{0, 0, 64, 64}, cmd, out_pass)
	cmd->commit()
	cmd->waitUntilCompleted()

	pixels: [64 * 64 * 4]u8
	out_tex->getBytes(&pixels[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)

	// In Metal top-down pixel readback, Y-up scene point (16, 48) is row (64 - 48) = 16, col 16.
	lit_i := (16 * 64 + 16) * 4
	flipped_i := (48 * 64 + 16) * 4
	dark_i := (48 * 64 + 48) * 4
	testing.expect(t, pixels[lit_i + 0] > 180 && pixels[lit_i + 1] < 10)
	testing.expect(t, pixels[flipped_i + 0] < 10)
	testing.expect(t, pixels[dark_i + 0] < 10)
}

@(test)
test_overlay_ring_buffers_isolated_across_passes :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	ov, ok := overlay_create(device, .RGBA8Unorm, 64)
	testing.expect(t, ok)
	defer overlay_destroy(&ov)

	desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(.RGBA8Unorm, 32, 32, false)
	desc->setUsage({.RenderTarget, .ShaderRead})
	desc->setStorageMode(.Shared)
	tex := device->newTextureWithDescriptor(desc)
	testing.expect(t, tex != nil)
	defer tex->release()

	cmd := queue->commandBuffer()
	testing.expect(t, cmd != nil)

	// Clear target first.
	clear_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := clear_pass->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(tex)
	att->setLoadAction(.Clear)
	att->setStoreAction(.Store)
	if enc := cmd->renderCommandEncoderWithDescriptor(clear_pass); enc != nil {
		enc->endEncoding()
	}

	// Encode two independent passes on the same Overlay inside one uncommitted command buffer.
	// Without ring-buffered vertex storage, pass 2 overwrites pass 1's vertices before GPU execution.
	overlay_begin(ov, {32, 32})
	overlay_rect(ov, Rect{2, 8, 10, 16}, COLOR_RED)
	testing.expect(t, overlay_encode(ov, cmd, tex))

	overlay_begin(ov, {32, 32})
	overlay_rect(ov, Rect{20, 8, 10, 16}, COLOR_BLUE)
	testing.expect(t, overlay_encode(ov, cmd, tex))

	cmd->commit()
	cmd->waitUntilCompleted()

	pixels: [32 * 32 * 4]u8
	tex->getBytes(&pixels[0], 32 * 4, MTL.Region{{0, 0, 0}, {32, 32, 1}}, 0)

	left_i := (16 * 32 + 6) * 4
	right_i := (16 * 32 + 24) * 4
	testing.expect(t, pixels[left_i + 0] > 220 && pixels[left_i + 2] < 10)
	testing.expect(t, pixels[right_i + 2] > 220 && pixels[right_i + 0] < 10)
}

@(test)
test_audio_stream_stopped_render_outputs_silence_without_invoking_callback :: proc(t: ^testing.T) {
	called := false
	cb :: proc(out: [][2]f32, sample_rate: f64, user_data: rawptr) {
		_ = out
		_ = sample_rate
		(^bool)(user_data)^ = true
	}

	st: Audio_Stream
	st.render_proc = cb
	st.user_data = &called
	st.sample_rate = 48000
	st.rt_state = AUDIO_STREAM_STOPPED_BIT

	samples := [8]f32{1, 1, 1, 1, 1, 1, 1, 1}
	list: AT.BufferList
	list.mNumberBuffers = 1
	list.mBuffers[0] = AT.Buffer {
		mNumberChannels = 2,
		mDataByteSize   = size_of(samples),
		mData           = &samples[0],
	}

	is_silence := false
	status := audio_stream_render_block(&is_silence, nil, 4, &list, &st)
	testing.expect(t, status == 0)
	testing.expect(t, is_silence)
	testing.expect(t, !called)
	for s in samples {
		testing.expect_value(t, s, f32(0))
	}
	// Active count must be back to 0 (only STOPPED_BIT remains).
	testing.expect_value(t, st.rt_state, AUDIO_STREAM_STOPPED_BIT)
}

@(test)
test_gamepad_observer_safely_noops_after_manager_destroy :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	mgr := gamepad_manager_create()
	testing.expect(t, mgr != nil && mgr.observer != nil)

	// Retain observer to simulate an in-flight NSNotificationCenter dispatch outliving destroy.
	obs := mgr.observer
	obs->retain()
	defer obs->release()

	gamepad_manager_destroy(&mgr)
	testing.expect(t, mgr == nil)

	// Late connect/disconnect notifications on the retained observer must cleanly no-op.
	notif := NS.Notification.notificationWithName(GC.ControllerDidConnectNotification, nil)
	intrinsics.objc_send(nil, obs, "controllerDidConnect:", notif)
	intrinsics.objc_send(nil, obs, "controllerDidDisconnect:", notif)
}

@(test)
test_audio_voice_pool_rejects_play_when_engine_stopped :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)

	pool, pool_ok := audio_voice_pool_create(eng, 2, 48000)
	testing.expect(t, pool_ok)
	defer audio_voice_pool_destroy(&pool, eng)

	mono: [64]f32
	for &s in mono {
		s = 0.25
	}
	buf, buf_ok := audio_buffer_create_mono_f32(mono[:], 48000)
	testing.expect(t, buf_ok)
	defer audio_buffer_destroy(&buf)

	// Engine has not been started yet; play must return false instead of throwing.
	vid, play_ok := audio_voice_pool_play(pool, buf)
	testing.expect(t, !play_ok && vid == -1)
	testing.expect_value(t, audio_voice_pool_active_count(pool), 0)
}

@(test)
test_input_state_records_modifier_flags_including_left_right_chord :: proc(t: ^testing.T) {
	st: Input_State

	// Press Left Shift, then Right Shift while Left Shift is still held.
	input_state_record_flags_changed(&st, u16(Key_Code.Shift), {.Shift})
	testing.expect(t, input_is_key_down(&st, .Shift))
	testing.expect(t, input_is_key_pressed(&st, .Shift))
	input_end_frame(&st)

	input_state_record_flags_changed(&st, u16(Key_Code.Right_Shift), {.Shift})
	testing.expect(t, input_is_key_down(&st, .Shift))
	testing.expect(t, input_is_key_down(&st, .Right_Shift))
	testing.expect(t, input_is_key_pressed(&st, .Right_Shift))
	input_end_frame(&st)

	// Releasing Left Shift keeps .Shift bit set because Right Shift is still held.
	input_state_record_flags_changed(&st, u16(Key_Code.Shift), {.Shift})
	testing.expect(t, !input_is_key_down(&st, .Shift))
	testing.expect(t, input_is_key_released(&st, .Shift))
	testing.expect(t, input_is_key_down(&st, .Right_Shift))
	input_end_frame(&st)

	// Releasing Right Shift clears .Shift bit.
	input_state_record_flags_changed(&st, u16(Key_Code.Right_Shift), {})
	testing.expect(t, !input_is_key_down(&st, .Right_Shift))
	testing.expect(t, input_is_key_released(&st, .Right_Shift))
}

@(test)
test_input_state_accumulates_and_clears_relative_mouse_delta :: proc(t: ^testing.T) {
	st: Input_State
	input_state_record_mouse_move(&st, Mouse_Event{position = {10, 20}, delta = {3.5, -1.5}})
	input_state_record_mouse_move(&st, Mouse_Event{position = {10, 20}, delta = {-1.0, 4.0}})
	testing.expect_value(t, input_mouse_delta(&st), Vec2{2.5, 2.5})

	input_end_frame(&st)
	testing.expect_value(t, input_mouse_delta(&st), Vec2{0, 0})

	input_state_record_mouse_move(&st, Mouse_Event{position = {10, 20}, delta = {5.0, 6.0}})
	input_reset(&st)
	testing.expect_value(t, input_mouse_delta(&st), Vec2{0, 0})
}

@(test)
test_audio_voice_pool_oneshot_returns_to_idle_and_reuses_voice :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)

	pool, pool_ok := audio_voice_pool_create(eng, 2, 48000)
	testing.expect(t, pool_ok)
	defer audio_voice_pool_destroy(&pool, eng)

	testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 1024))
	testing.expect(t, audio_engine_start(eng))

	mono: [128]f32
	for &s in mono {
		s = 0.5
	}
	buf, buf_ok := audio_buffer_create_mono_f32(mono[:], 48000)
	testing.expect(t, buf_ok)
	defer audio_buffer_destroy(&buf)

	v0, ok0 := audio_voice_pool_play(pool, buf)
	testing.expect(t, ok0 && v0 == 0)
	testing.expect_value(t, audio_voice_pool_active_count(pool), 1)

	// Render past the 128-frame one-shot so AVFoundation finishes it and fires .DataRendered.
	out: [512][2]f32
	for _ in 0 ..< 4 {
		testing.expect(t, audio_engine_render_offline(eng, out[:], 48000))
	}
	// Completion handler runs on AVFoundation's callback queue; wait briefly for idle transition.
	for _ in 0 ..< 200 {
		if audio_voice_pool_active_count(pool) == 0 {
			break
		}
		time.sleep(1 * time.Millisecond)
	}
	testing.expect_value(t, audio_voice_pool_active_count(pool), 0)

	// Playing another one-shot must reuse now-idle voice 0 rather than taking voice 1.
	v1, ok1 := audio_voice_pool_play(pool, buf)
	testing.expect(t, ok1 && v1 == 0)
}

@(test)
test_audio_render_offline_chunks_over_max_frames_and_handles_mono :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)

	tone :: proc(out: [][2]f32, sample_rate: f64, user_data: rawptr) {
		_ = sample_rate
		_ = user_data
		for &f in out {
			f = {0.4, 0.4}
		}
	}
	stream, st_ok := audio_stream_create(eng, tone, nil, 44100)
	testing.expect(t, st_ok)
	defer audio_stream_destroy(&stream, eng)

	// Enable mono 44.1 kHz offline mode with a small max_frames=256 and pull 600 frames in one call.
	testing.expect(t, audio_engine_enable_offline(eng, 44100, 1, 256))
	testing.expect(t, audio_engine_start(eng))

	out: [600][2]f32
	testing.expect(t, audio_engine_render_offline(eng, out[:]))

	// Tail samples past frame 512 (3rd chunk) must be non-zero and duplicated to both stereo slots.
	testing.expect(t, math.abs(out[599][0]) > 0.1)
	testing.expect_value(t, out[599][0], out[599][1])
}

@(test)
test_sprite_pool_textured_white_blend_sets_opaque_color :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	px := [4]u8{255, 255, 255, 255}
	tex, tok := texture_create_rgba8(px[:], 1, 1)
	testing.expect(t, tok)
	defer texture_destroy(&tex)

	pool, pok := sprite_pool_create(2, tex)
	testing.expect(t, pok)
	defer sprite_pool_destroy(&pool)

	sprite_pool_begin_frame(pool)
	params := SPRITE_EMIT_DEFAULT
	params.color = COLOR_WHITE
	params.color_blend = 1.0
	sp, ok := sprite_pool_emit(pool, params)
	testing.expect(t, ok)
	sprite_pool_end_frame(pool)

	// SKSpriteNode(texture:) starts with alpha=0 color; pool must sync COLOR_WHITE alpha=1.
	c := sprite_color(sp)
	testing.expect(t, math.abs(c.a - 1.0) < 1e-3)
}

@(test)
test_post_pass_create_accepts_warnings_and_rejects_errors :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	pp, pp_ok := post_pipeline_create(device, .RGBA8Unorm)
	testing.expect(t, pp_ok)
	defer post_pipeline_destroy(&pp)

	// Valid MSL that emits an unused-variable compiler warning must still succeed.
	warn_msl :: `
fragment float4 warn_fs(
	PostVertexOut in [[stage_in]],
	texture2d<float> src [[texture(0)]],
	sampler samp [[sampler(0)]]
) {
	float unused_var = 1.0;
	return src.sample(samp, in.uv);
}
`
	pass, ok := post_pass_create(pp, warn_msl, "warn_fs")
	testing.expect(t, ok)
	post_pass_destroy(&pass)

	// Invalid MSL syntax must fail cleanly.
	_, bad_ok := post_pass_create(pp, "fragment float4 broken( { }", "broken")
	testing.expect(t, !bad_ok)
}

@(test)
test_post_shockwave_validation_and_gpu_displacement :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	pp, pp_ok := post_pipeline_create(device, .RGBA8Unorm)
	testing.expect(t, pp_ok)
	defer post_pipeline_destroy(&pp)
	testing.expect(t, post_pipeline_resize(pp, 64, 64))

	// Reject negative radius, Inf strength, and NaN uv.
	testing.expect(
		t,
		!post_pipeline_add_shockwave(
			pp,
			Post_Shockwave{uv = {0.5, 0.5}, radius_px = -50, strength_px = 4},
		),
	)
	testing.expect(
		t,
		!post_pipeline_add_shockwave(
			pp,
			Post_Shockwave{uv = {0.5, 0.5}, radius_px = 10, strength_px = math.inf_f32(1)},
		),
	)
	testing.expect(
		t,
		!post_pipeline_add_shockwave(
			pp,
			Post_Shockwave{uv = {math.nan_f32(), 0.5}, radius_px = 10, strength_px = 4},
		),
	)

	// Draw a solid red left half and black right half, disable bloom, and place a shockwave ring
	// straddling the center seam so pixels right of center sample displaced red pixels.
	ov, ov_ok := overlay_create(device, .RGBA16Float, 64)
	testing.expect(t, ov_ok)
	defer overlay_destroy(&ov)

	bloom := POST_BLOOM_DEFAULT
	bloom.enabled = false
	post_pipeline_set_bloom(pp, bloom)
	post_pipeline_set_grade(pp, POST_GRADE_NEUTRAL)
	testing.expect(
		t,
		post_pipeline_add_shockwave(
			pp,
			Post_Shockwave{uv = {0.5, 0.5}, radius_px = 18, strength_px = 10},
		),
	)

	out_desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA8Unorm,
		64,
		64,
		false,
	)
	out_desc->setUsage({.RenderTarget, .ShaderRead})
	out_desc->setStorageMode(.Shared)
	out_tex := device->newTextureWithDescriptor(out_desc)
	testing.expect(t, out_tex != nil)
	defer out_tex->release()

	cmd := queue->commandBuffer()
	testing.expect(t, cmd != nil)
	if enc := cmd->renderCommandEncoderWithDescriptor(post_pipeline_scene_render_pass(pp));
	   enc != nil {
		enc->endEncoding()
	}
	overlay_begin(ov, {64, 64})
	// Paint red on x in [0, 10) and green on x in [28, 34) so we can verify both:
	// (1) r < radius_px does not NaN (green center intact), and
	// (2) the shockwave ring at x=14 displaces its sample coordinate left into [0, 10) (red).
	overlay_rect(ov, Rect{0, 0, 10, 64}, COLOR_RED)
	overlay_rect(ov, Rect{28, 0, 6, 64}, COLOR_GREEN)
	testing.expect(t, overlay_encode(ov, cmd, post_pipeline_scene_texture(pp)))

	out_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := out_pass->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(out_tex)
	att->setLoadAction(.Clear)
	att->setStoreAction(.Store)
	testing.expect(t, post_pipeline_execute(pp, cmd, out_pass))
	cmd->commit()
	cmd->waitUntilCompleted()

	pixels: [64 * 64 * 4]u8
	out_tex->getBytes(&pixels[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)

	// Inside shockwave (r = 2 < radius_px=18): green strip at x=30 stays green (not NaN/black).
	inside_green := (32 * 64 + 30) * 4
	testing.expect(t, pixels[inside_green + 1] > 180)
	// On shockwave ring (x=14, outside the [0,10) red bar): displacement shifts sample to x=4 -> red!
	displaced := (32 * 64 + 14) * 4
	testing.expect(t, pixels[displaced + 0] > 180 && pixels[displaced + 1] < 20)
}

@(test)
test_metal_host_delegate_safely_noops_after_destroy :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	host, ok := metal_host_create(Rect{0, 0, 128, 128}, 60, true, false)
	testing.expect(t, ok)
	if !ok {
		return
	}
	del := (^NS.Object)(host.delegate)
	testing.expect(t, del != nil)
	del->retain()
	defer del->release()

	metal_host_destroy(&host)
	testing.expect(t, host == nil)

	// Calling drawInMTKView: on a retained delegate after destroy must cleanly no-op.
	intrinsics.objc_send(nil, del, "drawInMTKView:", (^NS.Object)(nil))
}

@(test)
test_metal_pipeline_scene_coords_respect_scale_mode_and_camera :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// AspectFit 16:9 scene (1280x720) rendered into 16:10 viewport (1280x800):
	// uniform scale=1.0 leaves 40pt vertical letterbox margins -> visible y in [-40, 760].
	sc := scene_create({1280, 720})
	defer scene_destroy(&sc)
	scene_set_scale_mode(sc, .AspectFit)

	fit_bounds, ok := overlay_bounds_from_camera(Camera{}, sc, Size{1280, 800})
	testing.expect(t, ok)
	testing.expect(t, math.abs(fit_bounds.x - 0) < 1e-3)
	testing.expect(t, math.abs(fit_bounds.y - (-40)) < 1e-3)
	testing.expect(t, math.abs(fit_bounds.width - 1280) < 1e-3)
	testing.expect(t, math.abs(fit_bounds.height - 800) < 1e-3)

	// Clicking bottom-left of letterboxed scene (norm y = 40/800 = 0.05) maps to scene (0, 0).
	p_origin := scene_point_from_normalized_viewport(sc, Vec2{0, 40.0 / 800.0}, Size{1280, 800})
	testing.expect(t, math.abs(p_origin.x) < 1e-3 && math.abs(p_origin.y) < 1e-3)

	// AspectFill crops horizontally instead -> scale = 800/720, visible width = 1152.
	scene_set_scale_mode(sc, .AspectFill)
	fill_bounds, fill_ok := overlay_bounds_from_camera(Camera{}, sc, Size{1280, 800})
	testing.expect(t, fill_ok)
	testing.expect(t, math.abs(fill_bounds.width - 1152) < 1e-2)
	testing.expect(t, math.abs(fill_bounds.height - 720) < 1e-2)

	// With camera_fit_canvas + 90-degree camera rotation, viewport top-center maps left of cam.
	cam := camera_create()
	defer node_destroy(&cam)
	node_add_child(sc, cam)
	scene_set_camera(sc, cam)
	scene_set_scale_mode(sc, .ResizeFill)
	_, cf_ok := camera_fit_canvas(cam, sc, {1280, 720}, {640, 360})
	testing.expect(t, cf_ok)

	// Center of viewport maps to camera position (640, 360), bottom-left maps to (0, 0).
	p_center := scene_point_from_normalized_viewport(sc, Vec2{0.5, 0.5}, Size{640, 360})
	p_bl := scene_point_from_normalized_viewport(sc, Vec2{0, 0}, Size{640, 360})
	testing.expect(t, math.abs(p_center.x - 640) < 1e-2 && math.abs(p_center.y - 360) < 1e-2)
	testing.expect(t, math.abs(p_bl.x) < 1e-2 && math.abs(p_bl.y) < 1e-2)

	// Rotate camera by +90 deg: viewport top-center (0.5, 1.0) -> local (0, +360) -> (-360, 0) from center.
	node_set_rotation(cam, math.PI * 0.5)
	p_top_rot := scene_point_from_normalized_viewport(sc, Vec2{0.5, 1.0}, Size{640, 360})
	testing.expect(t, math.abs(p_top_rot.x - (640 - 360)) < 1e-2)
	testing.expect(t, math.abs(p_top_rot.y - 360) < 1e-2)
}

@(test)
test_mutable_texture_deferred_upload_snapshot_and_thread_temp_allocator :: proc(t: ^testing.T) {
	// Capture two deferred upload contexts from a helper frame, mutating the caller buffer
	// immediately after each submission so neither can rely on stack state or borrowed bytes.
	prepare_pair :: proc(alloc: runtime.Allocator) -> (ctx1, ctx2: ^Mutable_Texture_Write_Ctx) {
		buf := [8]u8{10, 20, 30, 40, 50, 60, 70, 80}
		ctx1 = mutable_texture_alloc_upload_ctx(buf[:], alloc)
		buf = {99, 88, 77, 66, 55, 44, 33, 22}
		ctx2 = mutable_texture_alloc_upload_ctx(buf[:], alloc)
		buf = {0, 0, 0, 0, 0, 0, 0, 0}
		return
	}

	ctx1, ctx2 := prepare_pair(context.allocator)
	dst1: [8]u8
	dst2: [8]u8
	bl1 := mutable_texture_make_block(ctx1)
	bl2 := mutable_texture_make_block(ctx2)
	bl1.invoke(&bl1, &dst1[0], len(dst1))
	bl2.invoke(&bl2, &dst2[0], len(dst2))
	mutable_texture_write_ctx_release(ctx1)
	mutable_texture_write_ctx_release(ctx2)
	testing.expect_value(t, dst1, [8]u8{10, 20, 30, 40, 50, 60, 70, 80})
	testing.expect_value(t, dst2, [8]u8{99, 88, 77, 66, 55, 44, 33, 22})

	// Executing a mutable texture callback on another thread must rebind the thread-local
	// default temp allocator instead of using the submitting thread's temp arena.
	Worker_State :: struct {
		copied_block:    ^Mutable_Texture_Block,
		main_temp_data:  rawptr,
		seen_temp_data:  rawptr,
		worker_expected: rawptr,
		wrote_len:       int,
	}

	ws := Worker_State {
		main_temp_data = &runtime.global_default_temp_allocator_data,
	}
	wctx := mutable_texture_alloc_write_ctx(proc(pixels: []u8, ud: rawptr) {
			s := (^Worker_State)(ud)
			s.seen_temp_data = context.temp_allocator.data
			s.worker_expected = &runtime.global_default_temp_allocator_data
			s.wrote_len = len(pixels)
			pixels[0] = 0xAB
		}, &ws, context.allocator)
	testing.expect(t, wctx != nil)
	stack_bl := mutable_texture_make_block(wctx)
	ws.copied_block = (^Mutable_Texture_Block)(_Block_copy(&stack_bl))
	testing.expect(t, ws.copied_block != nil)
	mutable_texture_write_ctx_release(wctx)

	th := thread.create_and_start_with_data(&ws, proc(data: rawptr) {
		s := (^Worker_State)(data)
		dst: [16]u8
		s.copied_block.invoke(s.copied_block, &dst[0], len(dst))
		_Block_release(s.copied_block)
	})
	thread.join(th)
	thread.destroy(th)

	testing.expect_value(t, ws.wrote_len, 16)
	testing.expect(t, ws.seen_temp_data == ws.worker_expected)
	testing.expect(t, ws.seen_temp_data != ws.main_temp_data)
}

@(test)
test_input_flags_changed_reentrant_clear_and_replace_callbacks :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	make_shift_event :: proc(down: bool) -> ^NS.Event {
		mods := NS.EventModifierFlags{.Shift} if down else NS.EventModifierFlags{}
		return NS.Event.keyEventWithType(
			.FlagsChanged,
			CG.Point{0, 0},
			mods,
			NS.TimeInterval(0),
			0,
			nil,
			NS.AT(""),
			NS.AT(""),
			false,
			u16(Key_Code.Shift),
		)
	}

	// Case 1: on_flags_changed clears its own callbacks; retired on_key_down must not fire.
	Clear_State :: struct {
		flags_calls: int,
		key_calls:   int,
	}
	cs: Clear_State
	sc1 := scene_create({320, 240})
	defer scene_destroy(&sc1)
	scene_set_input_callbacks(sc1, Input_Callbacks {
		on_flags_changed = proc(sc: Scene, mods: Key_Modifiers, ud: rawptr) {
			_ = mods
			s := (^Clear_State)(ud)
			s.flags_calls += 1
			scene_clear_input_callbacks(sc)
		},
		on_key_down = proc(sc: Scene, ev: Key_Event, ud: rawptr) {
			_ = sc
			_ = ev
			(^Clear_State)(ud).key_calls += 1
		},
		user_data = &cs,
	})
	intrinsics.objc_send(nil, scene_raw(sc1), "flagsChanged:", make_shift_event(true))
	testing.expect_value(t, cs.flags_calls, 1)
	testing.expect_value(t, cs.key_calls, 0)
	// Idempotent clear and post-clear dispatch.
	scene_clear_input_callbacks(sc1)
	intrinsics.objc_send(nil, scene_raw(sc1), "flagsChanged:", make_shift_event(false))
	testing.expect_value(t, cs.flags_calls, 1)
	testing.expect_value(t, cs.key_calls, 0)

	// Case 2: on_flags_changed replaces callbacks; retired handler gets no synthesized key event
	// and the replacement handler receives subsequent events cleanly.
	Replace_State :: struct {
		old_flags: int,
		old_keys:  int,
		new_flags: int,
		new_keys:  int,
	}
	rs: Replace_State
	sc2 := scene_create({320, 240})
	defer scene_destroy(&sc2)
	scene_set_input_callbacks(sc2, Input_Callbacks {
		on_flags_changed = proc(sc: Scene, mods: Key_Modifiers, ud: rawptr) {
			_ = mods
			s := (^Replace_State)(ud)
			s.old_flags += 1
			scene_set_input_callbacks(sc, Input_Callbacks {
				on_flags_changed = proc(_: Scene, _: Key_Modifiers, ud2: rawptr) {
					(^Replace_State)(ud2).new_flags += 1
				},
				on_key_down = proc(_: Scene, _: Key_Event, ud2: rawptr) {
					(^Replace_State)(ud2).new_keys += 1
				},
				user_data = ud,
			})
		},
		on_key_down = proc(sc: Scene, ev: Key_Event, ud: rawptr) {
			_ = sc
			_ = ev
			(^Replace_State)(ud).old_keys += 1
		},
		user_data = &rs,
	})
	intrinsics.objc_send(nil, scene_raw(sc2), "flagsChanged:", make_shift_event(true))
	testing.expect_value(t, rs.old_flags, 1)
	testing.expect_value(t, rs.old_keys, 0)
	testing.expect_value(t, rs.new_flags, 0)

	intrinsics.objc_send(nil, scene_raw(sc2), "flagsChanged:", make_shift_event(true))
	testing.expect_value(t, rs.new_flags, 1)
	testing.expect_value(t, rs.new_keys, 1)
}

@(test)
test_gamepad_manager_destroy_inside_hotplug_callbacks_does_not_deadlock :: proc(t: ^testing.T) {
	testing.set_fail_timeout(t, 5 * time.Second)
	scoped_autoreleasepool()

	center := NS.NotificationCenter.defaultCenter()

	// Case 1: destroy inside on_connected during NSNotificationCenter delivery.
	Connect_Ctx :: struct {
		mgr:           ^Gamepad_Manager,
		armed:         bool,
		called:        bool,
		was_connected: bool,
	}
	cctx: Connect_Ctx
	cctx.mgr = gamepad_manager_create(Gamepad_Callbacks {
		on_connected = proc(slot: int, glyph: Gamepad_Glyph_Family, name: string, ud: rawptr) {
			_ = glyph
			_ = name
			c := (^Connect_Ctx)(ud)
			if !c.armed {
				return
			}
			c.called = true
			c.was_connected = gamepad_is_connected(c.mgr, slot)
			gamepad_manager_destroy(&c.mgr)
		},
		user_data = &cctx,
	})
	defer gamepad_manager_destroy(&cctx.mgr)

	if gamepad_connected_count(cctx.mgr) >= MAX_GAMEPADS {
		log.warn("SKIP: all MAX_GAMEPADS slots occupied by physical controllers")
		return
	}
	cctx.armed = true

	ctrl1 := GC.Controller.controllerWithExtendedGamepad()
	testing.expect(t, ctrl1 != nil)
	center->postNotificationName(GC.ControllerDidConnectNotification, ctrl1)
	testing.expect(t, cctx.called)
	testing.expect(t, cctx.was_connected)
	testing.expect(t, cctx.mgr == nil)

	// Case 2: destroy inside on_disconnected during NSNotificationCenter delivery.
	Disconnect_Ctx :: struct {
		mgr:                   ^Gamepad_Manager,
		armed_disconnect:      bool,
		connect_count:         int,
		disconnect_called:     bool,
		connected_in_callback: bool,
	}
	dctx: Disconnect_Ctx
	dctx.mgr = gamepad_manager_create(Gamepad_Callbacks {
		on_connected = proc(slot: int, glyph: Gamepad_Glyph_Family, name: string, ud: rawptr) {
			_ = slot
			_ = glyph
			_ = name
			(^Disconnect_Ctx)(ud).connect_count += 1
		},
		on_disconnected = proc(slot: int, ud: rawptr) {
			d := (^Disconnect_Ctx)(ud)
			if !d.armed_disconnect {
				return
			}
			d.disconnect_called = true
			d.connected_in_callback = gamepad_is_connected(d.mgr, slot)
			gamepad_manager_destroy(&d.mgr)
		},
		user_data = &dctx,
	})
	defer gamepad_manager_destroy(&dctx.mgr)

	if gamepad_connected_count(dctx.mgr) >= MAX_GAMEPADS {
		log.warn("SKIP: all MAX_GAMEPADS slots occupied by physical controllers")
		return
	}
	connect_baseline := dctx.connect_count

	ctrl2 := GC.Controller.controllerWithExtendedGamepad()
	testing.expect(t, ctrl2 != nil)
	center->postNotificationName(GC.ControllerDidConnectNotification, ctrl2)
	// Duplicate connect notification for the same controller must be ignored.
	center->postNotificationName(GC.ControllerDidConnectNotification, ctrl2)
	testing.expect_value(t, dctx.connect_count, connect_baseline + 1)

	dctx.armed_disconnect = true
	center->postNotificationName(GC.ControllerDidDisconnectNotification, ctrl2)
	testing.expect(t, dctx.disconnect_called)
	testing.expect(t, !dctx.connected_in_callback)
	testing.expect(t, dctx.mgr == nil)
}

@(test)
test_audio_frame_count_validation_and_offline_bounds :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Checked frame-count helper guards zero, negative, max u32, and u32+1 boundaries.
	_, neg_ok := audio_frame_count_checked(-1)
	testing.expect(t, !neg_ok)
	_, zero_ok := audio_frame_count_checked(0)
	testing.expect(t, !zero_ok)

	one, one_ok := audio_frame_count_checked(1)
	testing.expect(t, one_ok)
	testing.expect_value(t, one, AV.AudioFrameCount(1))

	max_u32 := i64(max(AV.AudioFrameCount))
	max_fc, max_ok := audio_frame_count_checked(max_u32)
	testing.expect(t, max_ok)
	testing.expect_value(t, max_fc, max(AV.AudioFrameCount))

	_, over_ok := audio_frame_count_checked(max_u32 + 1)
	testing.expect(t, !over_ok)

	// Offline rendering configuration rejects out-of-range frame/channel counts.
	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)

	testing.expect(t, !audio_engine_enable_offline(eng, 48000, 2, 0))
	testing.expect(t, !audio_engine_enable_offline(eng, 48000, 2, int(max_u32) + 1))
	testing.expect(
		t,
		!audio_engine_enable_offline(eng, 48000, int(max(AV.AudioChannelCount)) + 1, 512),
	)
	testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 512))

	// Valid stereo and mono PCM buffer creation continues to work.
	stereo := [4][2]f32{{0.1, -0.1}, {0.2, -0.2}, {0.3, -0.3}, {0.4, -0.4}}
	sb, s_ok := audio_buffer_create_stereo_f32(stereo[:])
	testing.expect(t, s_ok)
	defer audio_buffer_destroy(&sb)
	testing.expect_value(t, audio_buffer_frame_count(sb), 4)

	mono := [4]f32{0.25, 0.5, 0.75, 1.0}
	mb, m_ok := audio_buffer_create_mono_f32(mono[:])
	testing.expect(t, m_ok)
	defer audio_buffer_destroy(&mb)
	testing.expect_value(t, audio_buffer_frame_count(mb), 4)
}

@(test)
test_overlay_many_passes_and_multi_cmd_buffer_isolation :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	ov, ok := overlay_create(device, .RGBA8Unorm, 64)
	testing.expect(t, ok)
	defer overlay_destroy(&ov)

	desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(.RGBA8Unorm, 32, 32, false)
	desc->setUsage({.RenderTarget, .ShaderRead})
	desc->setStorageMode(.Shared)
	tex := device->newTextureWithDescriptor(desc)
	testing.expect(t, tex != nil)
	defer tex->release()

	clear_target :: proc(cmd: ^MTL.CommandBuffer, tex: ^MTL.Texture) {
		rpd := MTL.RenderPassDescriptor.renderPassDescriptor()
		att := rpd->colorAttachments()->objectAtIndexedSubscript(0)
		att->setTexture(tex)
		att->setLoadAction(.Clear)
		att->setStoreAction(.Store)
		if enc := cmd->renderCommandEncoderWithDescriptor(rpd); enc != nil {
			enc->endEncoding()
		}
	}

	// Encode 5 passes (> OVERLAY_RING_BUFFERS=4) into one uncommitted command buffer.
	cmd := queue->commandBuffer()
	testing.expect(t, cmd != nil)
	clear_target(cmd, tex)

	overlay_begin(ov, {32, 32})
	overlay_rect(ov, Rect{2, 8, 8, 16}, COLOR_RED)
	testing.expect(t, overlay_encode(ov, cmd, tex))

	for _ in 0 ..< 3 {
		overlay_begin(ov, {32, 32})
		overlay_rect(ov, Rect{12, 12, 6, 8}, COLOR_GREEN)
		testing.expect(t, overlay_encode(ov, cmd, tex))
	}

	overlay_begin(ov, {32, 32})
	overlay_rect(ov, Rect{22, 8, 8, 16}, COLOR_BLUE)
	testing.expect(t, overlay_encode(ov, cmd, tex))

	cmd->commit()
	cmd->waitUntilCompleted()

	pixels: [32 * 32 * 4]u8
	tex->getBytes(&pixels[0], 32 * 4, MTL.Region{{0, 0, 0}, {32, 32, 1}}, 0)

	left_i := (16 * 32 + 5) * 4
	right_i := (16 * 32 + 25) * 4
	testing.expect(t, pixels[left_i + 0] > 220 && pixels[left_i + 2] < 10)
	testing.expect(t, pixels[right_i + 2] > 220 && pixels[right_i + 0] < 10)

	slots_after_five := len(ov.slots)
	testing.expect(t, slots_after_five >= 5)

	// Re-encoding after completion must recycle existing slots without growing the pool.
	cmd2 := queue->commandBuffer()
	cmd3 := queue->commandBuffer()
	testing.expect(t, cmd2 != nil && cmd3 != nil)
	clear_target(cmd2, tex)
	overlay_begin(ov, {32, 32})
	overlay_rect(ov, Rect{2, 8, 8, 16}, COLOR_RED)
	testing.expect(t, overlay_encode(ov, cmd2, tex))

	overlay_begin(ov, {32, 32})
	overlay_rect(ov, Rect{22, 8, 8, 16}, COLOR_BLUE)
	testing.expect(t, overlay_encode(ov, cmd3, tex))

	cmd2->commit()
	cmd3->commit()
	cmd3->waitUntilCompleted()
	testing.expect_value(t, len(ov.slots), slots_after_five)

	tex->getBytes(&pixels[0], 32 * 4, MTL.Region{{0, 0, 0}, {32, 32, 1}}, 0)
	testing.expect(t, pixels[left_i + 0] > 220 && pixels[left_i + 2] < 10)
	testing.expect(t, pixels[right_i + 2] > 220 && pixels[right_i + 0] < 10)
}

@(test)
test_camera_hierarchy_picking_and_rotated_reflected_overlay_gpu :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Part 1: Camera under translated, scaled, and rotated parent hierarchy.
	sc := scene_create({200, 100})
	defer scene_destroy(&sc)
	scene_set_scale_mode(sc, .ResizeFill)

	parent := node_create()
	defer node_destroy(&parent)
	node_set_position(parent, {100, 80})
	node_add_child(sc, parent)

	cam := camera_create()
	defer node_destroy(&cam)
	node_set_position(cam, {10, 20})
	node_add_child(parent, cam)
	scene_set_camera(sc, cam)

	center := scene_point_from_normalized_viewport(sc, {0.5, 0.5}, {200, 100})
	expected_center := node_convert_point_from(sc, {0, 0}, cam)
	testing.expect(t, math.abs(center.x - expected_center.x) < 1e-3)
	testing.expect(t, math.abs(center.y - expected_center.y) < 1e-3)
	testing.expect(t, math.abs(center.x - 110) < 1e-3 && math.abs(center.y - 100) < 1e-3)

	// Apply parent rotation (90 deg), non-uniform parent scale, and negative camera scale.
	node_set_rotation(parent, math.PI * 0.5)
	node_set_scale_xy(parent, {2.0, 0.5})
	node_set_scale_xy(cam, {-1.0, 1.5})

	samples := [?]Vec2{{0.5, 0.5}, {0.0, 0.0}, {1.0, 0.0}, {0.25, 0.75}}
	for norm in samples {
		got := scene_point_from_normalized_viewport(sc, norm, {200, 100})
		cam_local := Vec2{(norm.x - 0.5) * 200, (norm.y - 0.5) * 100}
		want := node_convert_point_from(sc, cam_local, cam)
		testing.expect(t, math.abs(got.x - want.x) < 1e-3)
		testing.expect(t, math.abs(got.y - want.y) < 1e-3)
	}

	// Verify AspectFit and AspectFill with nested camera.
	scene_set_scale_mode(sc, .AspectFit)
	got_fit := scene_point_from_normalized_viewport(sc, {0.0, 1.0}, {200, 200})
	want_fit := node_convert_point_from(sc, {-100, 100}, cam)
	testing.expect(t, math.abs(got_fit.x - want_fit.x) < 1e-3)
	testing.expect(t, math.abs(got_fit.y - want_fit.y) < 1e-3)

	scene_set_scale_mode(sc, .AspectFill)
	got_fill := scene_point_from_normalized_viewport(sc, {1.0, 0.5}, {200, 200})
	want_fill := node_convert_point_from(sc, {50, 0}, cam)
	testing.expect(t, math.abs(got_fill.x - want_fill.x) < 1e-3)
	testing.expect(t, math.abs(got_fill.y - want_fill.y) < 1e-3)

	// Part 2: GPU readback verifying overlay_begin_camera honors camera rotation and reflection.
	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	ov, ok := overlay_create(device, .RGBA8Unorm, 128)
	testing.expect(t, ok)
	defer overlay_destroy(&ov)

	desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(.RGBA8Unorm, 64, 64, false)
	desc->setUsage({.RenderTarget, .ShaderRead})
	desc->setStorageMode(.Shared)
	tex := device->newTextureWithDescriptor(desc)
	testing.expect(t, tex != nil)
	defer tex->release()

	gpu_sc := scene_create({64, 64})
	defer scene_destroy(&gpu_sc)
	scene_set_scale_mode(gpu_sc, .ResizeFill)

	gpu_parent := node_create()
	defer node_destroy(&gpu_parent)
	node_set_position(gpu_parent, {32, 32})
	node_add_child(gpu_sc, gpu_parent)

	gpu_cam := camera_create()
	defer node_destroy(&gpu_cam)
	node_add_child(gpu_parent, gpu_cam)
	scene_set_camera(gpu_sc, gpu_cam)

	// +90 deg rotated camera: world point (12, 32) is -20 on world X, which maps to +20 on
	// camera-local Y (top-center of viewport: col 32, top-down row = 32 - 20 = 12).
	node_set_rotation(gpu_cam, math.PI * 0.5)
	cmd := queue->commandBuffer()
	testing.expect(t, cmd != nil)
	rpd := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := rpd->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(tex)
	att->setLoadAction(.Clear)
	att->setStoreAction(.Store)
	if enc := cmd->renderCommandEncoderWithDescriptor(rpd); enc != nil {
		enc->endEncoding()
	}
	testing.expect(t, overlay_begin_camera(ov, gpu_cam, gpu_sc, {64, 64}))
	overlay_rect(ov, Rect{8, 28, 8, 8}, COLOR_RED)
	testing.expect(t, overlay_encode(ov, cmd, tex))
	cmd->commit()
	cmd->waitUntilCompleted()

	pixels: [64 * 64 * 4]u8
	tex->getBytes(&pixels[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	top_center := (12 * 64 + 32) * 4
	left_mid := (32 * 64 + 12) * 4
	testing.expect(t, pixels[top_center + 0] > 220 && pixels[top_center + 1] < 10)
	testing.expect(t, pixels[left_mid + 0] < 10)

	// Horizontally reflected camera (xScale = -1, rotation = 0): world point (12, 32) (left of
	// camera center) must appear on the right side of the viewport (col = 32 + 20 = 52, row 32).
	node_set_rotation(gpu_cam, 0)
	node_set_scale_xy(gpu_cam, {-1, 1})
	cmd2 := queue->commandBuffer()
	testing.expect(t, cmd2 != nil)
	if enc := cmd2->renderCommandEncoderWithDescriptor(rpd); enc != nil {
		enc->endEncoding()
	}
	testing.expect(t, overlay_begin_camera(ov, gpu_cam, gpu_sc, {64, 64}))
	overlay_rect(ov, Rect{8, 28, 8, 8}, COLOR_BLUE)
	testing.expect(t, overlay_encode(ov, cmd2, tex))
	cmd2->commit()
	cmd2->waitUntilCompleted()

	tex->getBytes(&pixels[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	right_mid := (32 * 64 + 52) * 4
	testing.expect(t, pixels[right_mid + 2] > 220 && pixels[right_mid + 0] < 10)
	testing.expect(t, pixels[left_mid + 2] < 10)
}

@(test)
test_audio_engine_from_scene_destroy_preserves_shared_playback :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	sc := scene_create({320, 240})
	defer scene_destroy(&sc)

	eng1, ok1 := audio_engine_from_scene(sc)
	testing.expect(t, ok1)
	eng2, ok2 := audio_engine_from_scene(sc)
	testing.expect(t, ok2)
	defer audio_engine_destroy(&eng2)

	testing.expect(t, audio_engine_enable_offline(eng1, 48000, 2, 512))
	testing.expect(t, audio_engine_start(eng1))
	testing.expect(t, audio_engine_is_running(eng1))
	testing.expect(t, audio_engine_is_running(eng2))

	// Destroying one shared scene handle must release only that handle, not stop the engine.
	audio_engine_destroy(&eng1)
	testing.expect(t, eng1.raw == nil)
	testing.expect(t, audio_engine_is_running(eng2))

	// Explicit stop still stops the shared engine.
	audio_engine_stop(eng2)
	testing.expect(t, !audio_engine_is_running(eng2))

	// Standalone engine destruction continues to stop before releasing.
	standalone, sok := audio_engine_create()
	testing.expect(t, sok)
	raw_standalone := standalone.raw
	raw_standalone->retain()
	defer raw_standalone->release()
	testing.expect(t, audio_engine_enable_offline(standalone, 48000, 2, 512))
	testing.expect(t, audio_engine_start(standalone))
	testing.expect(t, raw_standalone->isRunning())
	audio_engine_destroy(&standalone)
	testing.expect(t, !raw_standalone->isRunning())
}

@(test)
test_post_custom_pass_survives_caller_destroy_and_pool_drain :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	pp, pp_ok := post_pipeline_create(device, .RGBA8Unorm)
	testing.expect(t, pp_ok)
	defer post_pipeline_destroy(&pp)
	testing.expect(t, post_pipeline_resize(pp, 32, 32))

	bloom := POST_BLOOM_DEFAULT
	bloom.enabled = false
	post_pipeline_set_bloom(pp, bloom)
	post_pipeline_set_grade(pp, POST_GRADE_NEUTRAL)

	add_blue_msl :: `
struct AddUniform { float4 add; };
fragment float4 add_blue_fs(
	PostVertexOut in [[stage_in]],
	texture2d<float> src [[texture(0)]],
	sampler samp [[sampler(0)]],
	constant AddUniform& u [[buffer(0)]]
) {
	return src.sample(samp, in.uv) + u.add;
}
`

	// Create, schedule twice, and destroy the caller handle inside a nested autorelease pool.
	{
		scoped_autoreleasepool()
		pass, ok := post_pass_create(pp, add_blue_msl, "add_blue_fs")
		testing.expect(t, ok)
		defer post_pass_destroy(&pass)

		u := [4]f32{0, 0, 0.25, 0}
		u_bytes := transmute([16]u8)u
		testing.expect(t, post_pipeline_add_custom_pass(pp, pass, u_bytes[:]))
		testing.expect(t, post_pipeline_add_custom_pass(pp, pass, u_bytes[:]))

		// Oversized uniform must be rejected without retaining.
		too_big: [POST_MAX_CUSTOM_UNIFORM_BYTES + 1]u8
		testing.expect(t, !post_pipeline_add_custom_pass(pp, pass, too_big[:]))
	}

	out_desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA8Unorm,
		32,
		32,
		false,
	)
	out_desc->setUsage({.RenderTarget, .ShaderRead})
	out_desc->setStorageMode(.Shared)
	out_tex := device->newTextureWithDescriptor(out_desc)
	testing.expect(t, out_tex != nil)
	defer out_tex->release()

	out_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := out_pass->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(out_tex)
	att->setLoadAction(.Clear)
	att->setStoreAction(.Store)

	cmd := queue->commandBuffer()
	testing.expect(t, cmd != nil)
	if enc := cmd->renderCommandEncoderWithDescriptor(
		post_pipeline_scene_render_pass(pp, COLOR_BLACK),
	); enc != nil {
		enc->endEncoding()
	}
	testing.expect(t, post_pipeline_execute(pp, cmd, out_pass))
	cmd->commit()
	cmd->waitUntilCompleted()

	pixels: [32 * 32 * 4]u8
	out_tex->getBytes(&pixels[0], 32 * 4, MTL.Region{{0, 0, 0}, {32, 32, 1}}, 0)
	mid := (16 * 32 + 16) * 4
	// Two passes of +0.25 blue -> ~0.50 -> ~128 (passes through soft-knee below 1.0 linearly).
	testing.expect(t, pixels[mid + 2] > 100 && pixels[mid + 0] < 10)

	// Clearing custom passes releases scheduled pipelines and restores black output.
	post_pipeline_clear_custom_passes(pp)
	cmd2 := queue->commandBuffer()
	testing.expect(t, cmd2 != nil)
	if enc := cmd2->renderCommandEncoderWithDescriptor(
		post_pipeline_scene_render_pass(pp, COLOR_BLACK),
	); enc != nil {
		enc->endEncoding()
	}
	testing.expect(t, post_pipeline_execute(pp, cmd2, out_pass))
	cmd2->commit()
	cmd2->waitUntilCompleted()

	out_tex->getBytes(&pixels[0], 32 * 4, MTL.Region{{0, 0, 0}, {32, 32, 1}}, 0)
	testing.expect(t, pixels[mid + 2] < 10)
}

@(test)
test_modifier_key_identity_and_focus_reset_via_responder_bridge :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	make_flags_event :: proc(key: Key_Code, mods: Key_Modifiers) -> ^NS.Event {
		return NS.Event.keyEventWithType(
			.FlagsChanged,
			CG.Point{0, 0},
			mods,
			NS.TimeInterval(0),
			0,
			nil,
			NS.AT(""),
			NS.AT(""),
			false,
			u16(key),
		)
	}

	Capture :: struct {
		input:     Input_State,
		last_down: Key_Event,
		last_up:   Key_Event,
		downs:     int,
		ups:       int,
	}
	cap: Capture

	sc := scene_create({320, 240})
	defer scene_destroy(&sc)
	scene_set_input_callbacks(sc, Input_Callbacks {
		on_key_down = proc(_: Scene, ev: Key_Event, ud: rawptr) {
			c := (^Capture)(ud)
			c.last_down = ev
			c.downs += 1
			input_state_record_key_down(&c.input, ev)
		},
		on_key_up = proc(_: Scene, ev: Key_Event, ud: rawptr) {
			c := (^Capture)(ud)
			c.last_up = ev
			c.ups += 1
			input_state_record_key_up(&c.input, ev)
		},
		user_data = &cap,
	})

	// Verify synthesized modifier events populate ev.key accurately (not Key_Code.A = 0).
	pairs := [?]struct {
		key:  Key_Code,
		flag: NS.EventModifierFlag,
	} {
		{.Shift, .Shift},
		{.Right_Shift, .Shift},
		{.Control, .Control},
		{.Option, .Option},
		{.Command, .Command},
	}
	for p in pairs {
		intrinsics.objc_send(
			nil,
			scene_raw(sc),
			"flagsChanged:",
			make_flags_event(p.key, {p.flag}),
		)
		testing.expect_value(t, cap.last_down.key, p.key)
		testing.expect_value(t, cap.last_down.key_code, u16(p.key))
		testing.expect(t, input_is_key_down(&cap.input, p.key))

		intrinsics.objc_send(nil, scene_raw(sc), "flagsChanged:", make_flags_event(p.key, {}))
		testing.expect_value(t, cap.last_up.key, p.key)
		testing.expect_value(t, cap.last_up.key_code, u16(p.key))
		testing.expect(t, !input_is_key_down(&cap.input, p.key))
	}

	// Simultaneous Left + Right Shift: releasing Left while Right stays held must emit Left up.
	intrinsics.objc_send(nil, scene_raw(sc), "flagsChanged:", make_flags_event(.Shift, {.Shift}))
	intrinsics.objc_send(
		nil,
		scene_raw(sc),
		"flagsChanged:",
		make_flags_event(.Right_Shift, {.Shift}),
	)
	testing.expect(t, input_is_key_down(&cap.input, .Shift))
	testing.expect(t, input_is_key_down(&cap.input, .Right_Shift))

	intrinsics.objc_send(nil, scene_raw(sc), "flagsChanged:", make_flags_event(.Shift, {.Shift}))
	testing.expect_value(t, cap.last_up.key, Key_Code.Shift)
	testing.expect(t, !input_is_key_down(&cap.input, .Shift))
	testing.expect(t, input_is_key_down(&cap.input, .Right_Shift))

	intrinsics.objc_send(nil, scene_raw(sc), "flagsChanged:", make_flags_event(.Right_Shift, {}))
	testing.expect(t, !input_is_key_down(&cap.input, .Right_Shift))

	// Focus loss while Shift is held followed by a missed release must not invert the next press.
	intrinsics.objc_send(nil, scene_raw(sc), "flagsChanged:", make_flags_event(.Shift, {.Shift}))
	testing.expect(t, input_is_key_down(&cap.input, .Shift))

	input_reset(&cap.input)
	scene_reset_input_modifiers(sc)
	downs_before := cap.downs
	ups_before := cap.ups

	// User released Shift while unfocused (no event delivered), then presses Shift after refocus.
	intrinsics.objc_send(nil, scene_raw(sc), "flagsChanged:", make_flags_event(.Shift, {.Shift}))
	testing.expect_value(t, cap.downs, downs_before + 1)
	testing.expect_value(t, cap.ups, ups_before)
	testing.expect_value(t, cap.last_down.key, Key_Code.Shift)
	testing.expect(t, input_is_key_down(&cap.input, .Shift))
	testing.expect(t, input_is_key_pressed(&cap.input, .Shift))
}

@(test)
test_bitmap_font_fit_size_preserves_fixed_tracking :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	px := [16]u8{255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255}
	sheet, ok := texture_create_rgba8(px[:], 2, 2)
	testing.expect(t, ok)
	defer texture_destroy(&sheet)

	font, f_ok := bitmap_font_create(sheet, 10.0, 12.0, 6.0)
	testing.expect(t, f_ok)
	defer bitmap_font_destroy(&font)

	g_a := Bitmap_Glyph {
		uv_rect = {0, 0, 1, 1},
		size    = {10, 10},
		advance = 10.0,
	}
	testing.expect(t, bitmap_font_set_glyph(font, 'A', g_a))
	g_i := Bitmap_Glyph {
		uv_rect = {0, 0, 1, 1},
		size    = {4, 10},
		advance = 4.0,
	}
	testing.expect(t, bitmap_font_set_glyph(font, 'I', g_i))

	// Exact regression case: "AA" (adv=10 each, base=10), max_size=10, max_width=15, tracking=4.
	// Width(s) = 2*s + 4 <= 15 => s = 5.5.
	fit := bitmap_font_fit_size(font, "AA", 10.0, 15.0, 4.0)
	testing.expect(t, math.abs(fit - 5.5) < 1e-6)
	remeasured := bitmap_font_measure(font, "AA", fit, 4.0)
	testing.expect(t, math.abs(remeasured.width - 15.0) < 1e-6)

	// Zero tracking scales proportionally.
	fit_zero := bitmap_font_fit_size(font, "AA", 10.0, 15.0, 0.0)
	testing.expect(t, math.abs(fit_zero - 7.5) < 1e-6)

	// Negative tracking leaves extra room for scalable advances.
	// Width(s) = 2*s - 2 <= 15 => s = 8.5.
	fit_neg := bitmap_font_fit_size(font, "AA", 10.0, 15.0, -2.0)
	testing.expect(t, math.abs(fit_neg - 8.5) < 1e-6)
	testing.expect(t, math.abs(bitmap_font_measure(font, "AA", fit_neg, -2.0).width - 15.0) < 1e-6)

	// Single character has zero tracking gaps.
	fit_single := bitmap_font_fit_size(font, "A", 10.0, 8.0, 50.0)
	testing.expect(t, math.abs(fit_single - 8.0) < 1e-6)

	// Multi-line: "AA" is wider at max_size (22 vs 20), but "III" has 2*4=8 fixed tracking so
	// at max_width=12, "AA" allows s=4.0 while "III" (1.2*s + 8 <= 12) allows only s=3.333...
	fit_multi := bitmap_font_fit_size(font, "AA\nIII", 10.0, 12.0, 4.0)
	testing.expect(t, math.abs(fit_multi - (4.0 / 1.2)) < 1e-5)
	testing.expect(t, bitmap_font_measure(font, "AA\nIII", fit_multi, 4.0).width <= 12.0 + 1e-6)

	// Spaces and missing glyphs (falling back to space_advance=6) fit accurately.
	fit_space := bitmap_font_fit_size(font, "A ?", 10.0, 18.0, 2.0)
	testing.expect(t, bitmap_font_measure(font, "A ?", fit_space, 2.0).width <= 18.0 + 1e-6)

	// Fixed tracking alone >= max_width cannot fit at any positive size -> returns 0.
	testing.expect_value(t, bitmap_font_fit_size(font, "AAA", 10.0, 8.0, 5.0), 0.0)
	// Empty text keeps max_size.
	testing.expect_value(t, bitmap_font_fit_size(font, "", 10.0, 8.0, 5.0), 10.0)
}

@(test)
test_bitmap_text_cache_invalidates_on_font_mutations :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	px := [16]u8{255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255}
	sheet, ok := texture_create_rgba8(px[:], 2, 2)
	testing.expect(t, ok)
	defer texture_destroy(&sheet)

	large1, l1_ok := texture_create_rgba8(px[:], 2, 2)
	testing.expect(t, l1_ok)
	defer texture_destroy(&large1)

	large2, l2_ok := texture_create_rgba8(px[:], 2, 2)
	testing.expect(t, l2_ok)
	defer texture_destroy(&large2)

	font, f_ok := bitmap_font_create(sheet, 16.0)
	testing.expect(t, f_ok)
	defer bitmap_font_destroy(&font)

	g := Bitmap_Glyph {
		uv_rect = {0, 0, 1, 1},
		size    = {16, 16},
		advance = 16,
	}
	testing.expect(t, bitmap_font_set_glyph(font, 'A', g))

	bt, bt_ok := bitmap_text_create(font, 16)
	testing.expect(t, bt_ok)
	defer bitmap_text_destroy(&bt)

	// Initial layout of missing glyph 'B' renders 0 glyphs.
	bitmap_text_set(bt, "B", 16.0)
	testing.expect_value(t, bitmap_text_glyph_count(bt), 0)
	testing.expect_value(t, bt.layout_count, 1)

	// Repeating unchanged text with unchanged font hits the cache.
	bitmap_text_set(bt, "B", 16.0)
	testing.expect_value(t, bt.layout_count, 1)

	// Failed font mutation must not invalidate the cache.
	testing.expect(t, !bitmap_font_set_glyph(font, 'B', Bitmap_Glyph{uv_rect = {0, 0, 0, 0}}))
	bitmap_text_set(bt, "B", 16.0)
	testing.expect_value(t, bt.layout_count, 1)

	// Adding missing glyph 'B' invalidates the cache on the next identical bitmap_text_set call.
	testing.expect(t, bitmap_font_set_glyph(font, 'B', g))
	bitmap_text_set(bt, "B", 16.0)
	testing.expect_value(t, bitmap_text_glyph_count(bt), 1)
	testing.expect_value(t, bt.layout_count, 2)

	// Replacing glyph 'B' with a wider advance triggers relayout.
	g_wide := g
	g_wide.advance = 24
	testing.expect(t, bitmap_font_set_glyph(font, 'B', g_wide))
	bitmap_text_set(bt, "B", 16.0)
	testing.expect_value(t, bt.layout_count, 3)

	// Setting a fallback glyph refreshes text containing unmapped runes.
	bitmap_text_set(bt, "?", 16.0)
	testing.expect_value(t, bitmap_text_glyph_count(bt), 0)
	prev_layouts := bt.layout_count
	testing.expect(t, bitmap_font_set_fallback_glyph(font, g))
	bitmap_text_set(bt, "?", 16.0)
	testing.expect_value(t, bitmap_text_glyph_count(bt), 1)
	testing.expect_value(t, bt.layout_count, prev_layouts + 1)

	// Replacing an active large sheet invalidates the cache even though use_large stays true.
	testing.expect(t, bitmap_font_set_large_sheet(font, large1, 16.0))
	bitmap_text_set(bt, "B", 32.0)
	layouts_before_swap := bt.layout_count
	testing.expect(t, bitmap_font_set_large_sheet(font, large2, 16.0))
	bitmap_text_set(bt, "B", 32.0)
	testing.expect_value(t, bt.layout_count, layouts_before_swap + 1)
}

@(test)
test_gamepad_sync_input_source_mouse_movement_and_micro_jitter :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	mgr := gamepad_manager_create()
	defer gamepad_manager_destroy(&mgr)

	if gamepad_connected_count(mgr) >= MAX_GAMEPADS {
		log.warn("SKIP: all MAX_GAMEPADS slots occupied by physical controllers")
		return
	}

	ctrl := GC.Controller.controllerWithExtendedGamepad()
	testing.expect(t, ctrl != nil)
	slot, ok := gamepad_manager_attach(mgr, ctrl)
	testing.expect(t, ok && slot >= 0 && slot < MAX_GAMEPADS)
	gamepad_manager_poll(mgr)
	testing.expect_value(t, gamepad_last_input_source(mgr), Input_Source.Gamepad)

	// Zero movement and sub-threshold micro-jitter must preserve .Gamepad.
	input: Input_State
	input_state_record_mouse_move(&input, Mouse_Event{position = {10, 10}, delta = {0, 0}})
	gamepad_manager_sync_input_source(mgr, &input)
	testing.expect_value(t, gamepad_last_input_source(mgr), Input_Source.Gamepad)

	input_state_record_mouse_move(&input, Mouse_Event{position = {10.4, 10.4}, delta = {0.4, 0.4}})
	gamepad_manager_sync_input_source(mgr, &input)
	testing.expect_value(t, gamepad_last_input_source(mgr), Input_Source.Gamepad)
	input_end_frame(&input)

	// Meaningful mouse motion switches active input source back to .Keyboard_Mouse.
	input_state_record_mouse_move(&input, Mouse_Event{position = {25, 25}, delta = {15, 15}})
	gamepad_manager_sync_input_source(mgr, &input)
	testing.expect_value(t, gamepad_last_input_source(mgr), Input_Source.Keyboard_Mouse)
	input_end_frame(&input)
	testing.expect_value(t, input.mouse_delta, Vec2{0, 0})

	// Subsequent gamepad input switches back to .Gamepad, and clicks/scroll still switch to KB/M.
	ctrl->extendedGamepad()->buttonA()->setValue(1.0)
	gamepad_manager_poll(mgr)
	testing.expect_value(t, gamepad_last_input_source(mgr), Input_Source.Gamepad)

	input_state_record_scroll(&input, Scroll_Event{delta = {0, 2}})
	gamepad_manager_sync_input_source(mgr, &input)
	testing.expect_value(t, gamepad_last_input_source(mgr), Input_Source.Keyboard_Mouse)
}

@(test)
test_app_backend_query_scene_presentation_and_metal_encode_failures :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// SpriteKit_View backend reports .SpriteKit_View and presents scenes via SKView.
	view := view_create(Rect{0, 0, 128, 128})
	defer view_destroy(&view)
	sc1 := scene_create({128, 128})
	defer scene_destroy(&sc1)
	sc2 := scene_create({128, 128})
	defer scene_destroy(&sc2)

	sk_app := App {
		view = view,
	}
	testing.expect_value(t, app_render_backend(&sk_app), Render_Backend.SpriteKit_View)
	app_present_scene(&sk_app, sc1)
	if presented, ok := view_scene(view); ok {
		testing.expect(t, presented.raw == sc1.raw)
	}
	app_present_scene_transition(&sk_app, sc2, transition_cross_fade(0.1))

	// Metal_Pipeline backend reports .Metal_Pipeline, presents scenes directly (ignoring
	// unsupported SKTransition), and refuses to present when a required pass fails.
	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	host, ok := metal_host_create(Rect{0, 0, 64, 64}, 60, true, false)
	testing.expect(t, ok)
	if !ok {
		return
	}
	defer metal_host_destroy(&host)

	metal_app := App {
		metal = host,
	}
	host.app = &metal_app
	testing.expect_value(t, app_render_backend(&metal_app), Render_Backend.Metal_Pipeline)

	app_present_scene_transition(&metal_app, sc1, transition_cross_fade(0.25))
	testing.expect(t, host.scene.raw == sc1.raw)

	out_desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.BGRA8Unorm,
		64,
		64,
		false,
	)
	out_desc->setUsage({.RenderTarget, .ShaderRead})
	out_desc->setStorageMode(.Shared)
	out_tex := device->newTextureWithDescriptor(out_desc)
	testing.expect(t, out_tex != nil)
	defer out_tex->release()

	out_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := out_pass->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(out_tex)
	att->setLoadAction(.Clear)
	att->setStoreAction(.Store)

	// Before post_pipeline_resize, scene_tex is nil so encoding must fail and skip present.
	cmd_fail := host.queue->commandBuffer()
	testing.expect(t, cmd_fail != nil)
	testing.expect(t, !metal_host_encode_frame(host, cmd_fail, out_pass, 64, 64))
	cmd_fail->commit()
	cmd_fail->waitUntilCompleted()

	// After post_pipeline_resize, encoding succeeds and allows presentation.
	testing.expect(t, post_pipeline_resize(host.post, 64, 64))
	cmd_ok := host.queue->commandBuffer()
	testing.expect(t, cmd_ok != nil)
	testing.expect(t, metal_host_encode_frame(host, cmd_ok, out_pass, 64, 64))
	cmd_ok->commit()
	cmd_ok->waitUntilCompleted()
}

@(test)
test_gamepad_manager_destroy_waits_for_inflight_callbacks :: proc(t: ^testing.T) {
	testing.set_fail_timeout(t, 5 * time.Second)
	scoped_autoreleasepool()

	Sync_State :: struct {
		mu:                     sync.Mutex,
		cond:                   sync.Cond,
		armed:                  bool,
		entered:                bool,
		allow_exit:             bool,
		destroy_done:           bool,
		cb_saw_destroy_pending: bool,
		cb_state_ok:            bool,
		cb_calls:               int,
		mgr:                    ^Gamepad_Manager,
		mgr_ref:                ^Gamepad_Manager,
		ctrl:                   ^GC.Controller,
		notif_name:             ^NS.String,
	}

	post_worker :: proc(th: ^thread.Thread) {
		scoped_autoreleasepool()
		st := (^Sync_State)(th.data)
		NS.NotificationCenter.defaultCenter()->postNotificationName(st.notif_name, st.ctrl)
	}

	destroy_worker :: proc(th: ^thread.Thread) {
		scoped_autoreleasepool()
		st := (^Sync_State)(th.data)
		gamepad_manager_destroy(&st.mgr)
		sync.mutex_lock(&st.mu)
		st.destroy_done = true
		sync.cond_broadcast(&st.cond)
		sync.mutex_unlock(&st.mu)
	}

	send_direct_notification :: proc(
		obs: ^NS.Object,
		is_connect: bool,
		name: ^NS.String,
		ctrl: ^GC.Controller,
	) {
		scoped_autoreleasepool()
		notif := intrinsics.objc_send(
			^NS.Notification,
			NS.Notification,
			"notificationWithName:object:",
			name,
			ctrl,
		)
		if is_connect {
			intrinsics.objc_send(nil, obs, "controllerDidConnect:", notif)
		} else {
			intrinsics.objc_send(nil, obs, "controllerDidDisconnect:", notif)
		}
	}

	// Subtest A: external thread destroys manager while on_connected is executing.
	{
		st: Sync_State
		st.mgr = gamepad_manager_create(
		Gamepad_Callbacks {
			on_connected = proc(slot: int, glyph: Gamepad_Glyph_Family, name: string, ud: rawptr) {
				_ = glyph
				_ = name
				s := (^Sync_State)(ud)
				sync.mutex_lock(&s.mu)
				if !s.armed {
					sync.mutex_unlock(&s.mu)
					return
				}
				s.cb_calls += 1
				s.entered = true
				sync.cond_broadcast(&s.cond)
				for !s.allow_exit {
					sync.cond_wait(&s.cond, &s.mu)
				}
				s.cb_saw_destroy_pending = !s.destroy_done
				sync.mutex_unlock(&s.mu)
				// Querying manager state while external destroy waits must stay valid and deadlock-free.
				s.cb_state_ok = gamepad_is_connected(s.mgr_ref, slot)
			},
			user_data = &st,
		},
		)
		defer gamepad_manager_destroy(&st.mgr)
		st.mgr_ref = st.mgr

		if gamepad_connected_count(st.mgr) >= MAX_GAMEPADS {
			log.warn("SKIP: all MAX_GAMEPADS slots occupied by physical controllers")
			return
		}

		obs := st.mgr.observer
		obs->retain()
		defer obs->release()

		ctrl := GC.Controller.controllerWithExtendedGamepad()
		ctrl_late := GC.Controller.controllerWithExtendedGamepad()
		testing.expect(t, ctrl != nil && ctrl_late != nil)
		ctrl->retain()
		defer ctrl->release()

		st.ctrl = ctrl
		st.notif_name = GC.ControllerDidConnectNotification
		sync.mutex_lock(&st.mu)
		st.armed = true
		sync.mutex_unlock(&st.mu)

		t_post := thread.create(post_worker)
		t_post.data = &st
		thread.start(t_post)

		sync.mutex_lock(&st.mu)
		for !st.entered {
			sync.cond_wait(&st.cond, &st.mu)
		}
		sync.mutex_unlock(&st.mu)

		t_destroy := thread.create(destroy_worker)
		t_destroy.data = &st
		thread.start(t_destroy)

		for !gamepad_observer_is_invalidated(obs) {
			sync.cpu_relax()
		}

		// Destroyer has invalidated the observer and must still be blocked waiting on on_connected.
		sync.mutex_lock(&st.mu)
		still_pending := !st.destroy_done
		sync.mutex_unlock(&st.mu)
		testing.expect(t, still_pending)

		// A concurrent late notification arriving after invalidation must not start a new callback.
		send_direct_notification(obs, true, GC.ControllerDidConnectNotification, ctrl_late)

		sync.mutex_lock(&st.mu)
		st.allow_exit = true
		sync.cond_broadcast(&st.cond)
		sync.mutex_unlock(&st.mu)

		thread.join(t_post)
		thread.destroy(t_post)
		thread.join(t_destroy)
		thread.destroy(t_destroy)

		testing.expect(t, st.cb_saw_destroy_pending)
		testing.expect(t, st.cb_state_ok)
		testing.expect(t, st.destroy_done)
		testing.expect(t, st.mgr == nil)
		testing.expect_value(t, st.cb_calls, 1)

		// Post-destruction notification delivered to a retained observer safely does nothing.
		send_direct_notification(obs, true, GC.ControllerDidConnectNotification, ctrl_late)
		testing.expect_value(t, st.cb_calls, 1)
	}

	// Subtest B: external thread destroys manager while on_disconnected is executing.
	{
		st: Sync_State
		st.mgr = gamepad_manager_create(Gamepad_Callbacks {
			on_disconnected = proc(slot: int, ud: rawptr) {
				s := (^Sync_State)(ud)
				sync.mutex_lock(&s.mu)
				if !s.armed {
					sync.mutex_unlock(&s.mu)
					return
				}
				s.cb_calls += 1
				s.entered = true
				sync.cond_broadcast(&s.cond)
				for !s.allow_exit {
					sync.cond_wait(&s.cond, &s.mu)
				}
				s.cb_saw_destroy_pending = !s.destroy_done
				sync.mutex_unlock(&s.mu)
				s.cb_state_ok = !gamepad_is_connected(s.mgr_ref, slot)
			},
			user_data = &st,
		})
		defer gamepad_manager_destroy(&st.mgr)
		st.mgr_ref = st.mgr

		if gamepad_connected_count(st.mgr) >= MAX_GAMEPADS {
			log.warn("SKIP: all MAX_GAMEPADS slots occupied by physical controllers")
			return
		}

		obs := st.mgr.observer
		obs->retain()
		defer obs->release()

		ctrl := GC.Controller.controllerWithExtendedGamepad()
		testing.expect(t, ctrl != nil)
		ctrl->retain()
		defer ctrl->release()

		_, attached := gamepad_manager_attach(st.mgr, ctrl)
		testing.expect(t, attached)

		st.ctrl = ctrl
		st.notif_name = GC.ControllerDidDisconnectNotification
		sync.mutex_lock(&st.mu)
		st.armed = true
		sync.mutex_unlock(&st.mu)

		t_post := thread.create(post_worker)
		t_post.data = &st
		thread.start(t_post)

		sync.mutex_lock(&st.mu)
		for !st.entered {
			sync.cond_wait(&st.cond, &st.mu)
		}
		sync.mutex_unlock(&st.mu)

		t_destroy := thread.create(destroy_worker)
		t_destroy.data = &st
		thread.start(t_destroy)

		for !gamepad_observer_is_invalidated(obs) {
			sync.cpu_relax()
		}

		sync.mutex_lock(&st.mu)
		still_pending := !st.destroy_done
		sync.mutex_unlock(&st.mu)
		testing.expect(t, still_pending)

		send_direct_notification(obs, false, GC.ControllerDidDisconnectNotification, ctrl)

		sync.mutex_lock(&st.mu)
		st.allow_exit = true
		sync.cond_broadcast(&st.cond)
		sync.mutex_unlock(&st.mu)

		thread.join(t_post)
		thread.destroy(t_post)
		thread.join(t_destroy)
		thread.destroy(t_destroy)

		testing.expect(t, st.cb_saw_destroy_pending)
		testing.expect(t, st.cb_state_ok)
		testing.expect(t, st.destroy_done)
		testing.expect(t, st.mgr == nil)
		testing.expect_value(t, st.cb_calls, 1)

		send_direct_notification(obs, false, GC.ControllerDidDisconnectNotification, ctrl)
		testing.expect_value(t, st.cb_calls, 1)
	}
}

@(test)
test_input_flags_changed_retains_scene_during_reentrant_swap :: proc(t: ^testing.T) {
	make_shift_event :: proc(down: bool) -> ^NS.Event {
		flags := Key_Modifiers{.Shift} if down else Key_Modifiers{}
		return NS.Event.keyEventWithType(
			.FlagsChanged,
			NS.Point{0, 0},
			flags,
			NS.TimeInterval(0),
			0,
			nil,
			NS.AT(""),
			NS.AT(""),
			false,
			u16(Key_Code.Shift),
		)
	}

	// Part 1: Direct flagsChanged path releasing the sole external owner of the scene inside
	// on_flags_changed must keep the scene alive through dispatch and balance retain/release.
	Direct_Ctx :: struct {
		sc:                     Scene,
		rc_in_flags_before:     NS.UInteger,
		rc_in_flags_after:      NS.UInteger,
		rc_in_synthesized:      NS.UInteger,
		flags_calls, key_calls: int,
	}
	dctx: Direct_Ctx
	{
		scoped_autoreleasepool()
		dctx.sc = scene_create({128, 128})
		raw_sc := scene_raw(dctx.sc)
		testing.expect_value(t, raw_sc->retainCount(), NS.UInteger(1))
		scene_set_input_callbacks(dctx.sc, Input_Callbacks {
			on_flags_changed = proc(sc: Scene, _: Key_Modifiers, ud: rawptr) {
				c := (^Direct_Ctx)(ud)
				c.flags_calls += 1
				raw := scene_raw(sc)
				c.rc_in_flags_before = raw->retainCount()
				scene_destroy(&c.sc)
				c.rc_in_flags_after = raw->retainCount()
			},
			on_key_down = proc(sc: Scene, _: Key_Event, ud: rawptr) {
				c := (^Direct_Ctx)(ud)
				c.key_calls += 1
				c.rc_in_synthesized = scene_raw(sc)->retainCount()
			},
			user_data = &dctx,
		})
		intrinsics.objc_send(nil, raw_sc, "flagsChanged:", make_shift_event(true))
	}
	testing.expect_value(t, dctx.flags_calls, 1)
	testing.expect_value(t, dctx.key_calls, 1)
	testing.expect_value(t, dctx.rc_in_flags_before, NS.UInteger(2))
	testing.expect_value(t, dctx.rc_in_flags_after, NS.UInteger(1))
	testing.expect_value(t, dctx.rc_in_synthesized, NS.UInteger(1))

	// Verify retain/release balance on both normal and early-return (clear/replace) paths.
	{
		scoped_autoreleasepool()
		sc_bal := scene_create({128, 128})
		defer scene_destroy(&sc_bal)
		raw_bal := scene_raw(sc_bal)
		rc_before := raw_bal->retainCount()
		scene_set_input_callbacks(sc_bal, Input_Callbacks {
			on_flags_changed = proc(sc: Scene, _: Key_Modifiers, _: rawptr) {
				scene_clear_input_callbacks(sc)
			},
		})
		intrinsics.objc_send(nil, raw_bal, "flagsChanged:", make_shift_event(true))
		testing.expect_value(t, raw_bal->retainCount(), rc_before)

		scene_set_input_callbacks(sc_bal, Input_Callbacks {
			on_flags_changed = proc(sc: Scene, _: Key_Modifiers, _: rawptr) {
				scene_set_input_callbacks(sc, Input_Callbacks{})
			},
		})
		intrinsics.objc_send(nil, raw_bal, "flagsChanged:", make_shift_event(true))
		testing.expect_value(t, raw_bal->retainCount(), rc_before)
	}

	// Part 2: Actual Metal_Host input-forwarding path presenting a replacement scene inside
	// on_flags_changed (both when clearing callbacks and when leaving them attached).
	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	scoped_autoreleasepool()
	host, ok := metal_host_create(Rect{0, 0, 64, 64}, 60, true, false)
	testing.expect(t, ok)
	if !ok {
		return
	}
	defer metal_host_destroy(&host)

	Swap_Ctx :: struct {
		host:                  ^Metal_Host,
		next_scene:            Scene,
		clear_old:             bool,
		rc_after_present:      NS.UInteger,
		rc_in_old_key:         NS.UInteger,
		old_flags, old_keys:   int,
		next_flags, next_keys: int,
	}

	// Subcase A: present replacement scene AND clear old callbacks inside on_flags_changed.
	sctx_a: Swap_Ctx
	sctx_a.host = host
	sctx_a.clear_old = true
	sctx_a.next_scene = scene_create({64, 64})
	defer scene_destroy(&sctx_a.next_scene)
	scene_set_input_callbacks(sctx_a.next_scene, Input_Callbacks {
		on_flags_changed = proc(_: Scene, _: Key_Modifiers, ud: rawptr) {
			(^Swap_Ctx)(ud).next_flags += 1
		},
		on_key_down = proc(_: Scene, _: Key_Event, ud: rawptr) {
			(^Swap_Ctx)(ud).next_keys += 1
		},
		user_data = &sctx_a,
	})
	{
		scoped_autoreleasepool()
		sc1 := scene_create({64, 64})
		scene_set_input_callbacks(sc1, Input_Callbacks {
			on_flags_changed = proc(sc: Scene, _: Key_Modifiers, ud: rawptr) {
				c := (^Swap_Ctx)(ud)
				c.old_flags += 1
				if c.clear_old {
					scene_clear_input_callbacks(sc)
				}
				metal_host_present_scene(c.host, c.next_scene)
				c.rc_after_present = scene_raw(sc)->retainCount()
			},
			on_key_down = proc(sc: Scene, _: Key_Event, ud: rawptr) {
				c := (^Swap_Ctx)(ud)
				c.old_keys += 1
				c.rc_in_old_key = scene_raw(sc)->retainCount()
			},
			user_data = &sctx_a,
		})
		metal_host_present_scene(host, sc1)
		scene_destroy(&sc1) // Host/renderer now hold the only external references to sc1.

		intrinsics.objc_send(nil, host.mtk_view, "flagsChanged:", make_shift_event(true))
	}
	testing.expect_value(t, sctx_a.old_flags, 1)
	testing.expect_value(t, sctx_a.old_keys, 0)
	testing.expect(t, sctx_a.rc_after_present >= 1)
	testing.expect_value(t, sctx_a.next_flags, 0)

	// Subsequent modifier event reaches the replacement scene cleanly.
	{
		scoped_autoreleasepool()
		intrinsics.objc_send(nil, host.mtk_view, "flagsChanged:", make_shift_event(true))
	}
	testing.expect_value(t, sctx_a.next_flags, 1)
	testing.expect_value(t, sctx_a.next_keys, 1)

	// Subcase B: present replacement scene WITHOUT clearing old callbacks inside on_flags_changed.
	sctx_b: Swap_Ctx
	sctx_b.host = host
	sctx_b.clear_old = false
	sctx_b.next_scene = scene_create({64, 64})
	defer scene_destroy(&sctx_b.next_scene)
	scene_set_input_callbacks(sctx_b.next_scene, Input_Callbacks {
		on_flags_changed = proc(_: Scene, _: Key_Modifiers, ud: rawptr) {
			(^Swap_Ctx)(ud).next_flags += 1
		},
		on_key_down = proc(_: Scene, _: Key_Event, ud: rawptr) {
			(^Swap_Ctx)(ud).next_keys += 1
		},
		user_data = &sctx_b,
	})
	{
		scoped_autoreleasepool()
		sc_old := scene_create({64, 64})
		scene_set_input_callbacks(sc_old, Input_Callbacks {
			on_flags_changed = proc(sc: Scene, _: Key_Modifiers, ud: rawptr) {
				c := (^Swap_Ctx)(ud)
				c.old_flags += 1
				metal_host_present_scene(c.host, c.next_scene)
				c.rc_after_present = scene_raw(sc)->retainCount()
			},
			on_key_down = proc(sc: Scene, _: Key_Event, ud: rawptr) {
				c := (^Swap_Ctx)(ud)
				c.old_keys += 1
				c.rc_in_old_key = scene_raw(sc)->retainCount()
			},
			user_data = &sctx_b,
		})
		metal_host_present_scene(host, sc_old)
		scene_destroy(&sc_old)

		intrinsics.objc_send(nil, host.mtk_view, "flagsChanged:", make_shift_event(true))
	}
	testing.expect_value(t, sctx_b.old_flags, 1)
	testing.expect_value(t, sctx_b.old_keys, 1)
	testing.expect(t, sctx_b.rc_after_present >= 1)
	testing.expect(t, sctx_b.rc_in_old_key >= 1)

	{
		scoped_autoreleasepool()
		intrinsics.objc_send(nil, host.mtk_view, "flagsChanged:", make_shift_event(true))
	}
	testing.expect_value(t, sctx_b.next_flags, 1)
	testing.expect_value(t, sctx_b.next_keys, 1)

	// Subcase C: verify zero retain imbalance when caller keeps an extra ref across Metal swap.
	{
		scoped_autoreleasepool()
		sc_keep := scene_create({64, 64})
		defer scene_destroy(&sc_keep)
		raw_keep := scene_raw(sc_keep)
		rc_only_caller := raw_keep->retainCount()

		Swap_Bal :: struct {
			host: ^Metal_Host,
			next: Scene,
		}
		sb := Swap_Bal {
			host = host,
			next = sctx_b.next_scene,
		}
		scene_set_input_callbacks(sc_keep, Input_Callbacks {
			on_flags_changed = proc(sc: Scene, _: Key_Modifiers, ud: rawptr) {
				b := (^Swap_Bal)(ud)
				scene_clear_input_callbacks(sc)
				metal_host_present_scene(b.host, b.next)
			},
			user_data = &sb,
		})
		metal_host_present_scene(host, sc_keep)
		intrinsics.objc_send(nil, host.mtk_view, "flagsChanged:", make_shift_event(true))
		testing.expect_value(t, raw_keep->retainCount(), rc_only_caller)
	}
}

@(private = "file")
Controlled_Allocator :: struct {
	backing:    runtime.Allocator,
	fail_alloc: bool,
	allow_left: int,
}

@(private = "file")
controlled_allocator_proc :: proc(
	allocator_data: rawptr,
	mode: runtime.Allocator_Mode,
	size, alignment: int,
	old_memory: rawptr,
	old_size: int,
	location := #caller_location,
) -> (
	[]byte,
	runtime.Allocator_Error,
) {
	c := (^Controlled_Allocator)(allocator_data)
	#partial switch mode {
	case .Alloc, .Alloc_Non_Zeroed, .Resize, .Resize_Non_Zeroed:
		if c.fail_alloc {
			if c.allow_left > 0 {
				c.allow_left -= 1
			} else {
				return nil, .Out_Of_Memory
			}
		}
	}
	return c.backing.procedure(
		c.backing.data,
		mode,
		size,
		alignment,
		old_memory,
		old_size,
		location,
	)
}

@(private = "file")
controlled_allocator :: proc(c: ^Controlled_Allocator) -> runtime.Allocator {
	return runtime.Allocator{procedure = controlled_allocator_proc, data = c}
}

@(test)
test_overlay_multi_cmd_buffer_batch_readers_and_reuse :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue_a := device->newCommandQueue()
	queue_b := device->newCommandQueue()
	testing.expect(t, queue_a != nil && queue_b != nil)
	defer queue_a->release()
	defer queue_b->release()

	ov, ok := overlay_create(device, .RGBA8Unorm, 64)
	testing.expect(t, ok)
	defer overlay_destroy(&ov)

	make_shared_tex :: proc(dev: ^MTL.Device) -> ^MTL.Texture {
		desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
			.RGBA8Unorm,
			16,
			16,
			false,
		)
		desc->setUsage({.RenderTarget, .ShaderRead})
		desc->setStorageMode(.Shared)
		return dev->newTextureWithDescriptor(desc)
	}

	clear_tex :: proc(cmd: ^MTL.CommandBuffer, tex: ^MTL.Texture) {
		rpd := MTL.RenderPassDescriptor.renderPassDescriptor()
		att := rpd->colorAttachments()->objectAtIndexedSubscript(0)
		att->setTexture(tex)
		att->setLoadAction(.Clear)
		att->setStoreAction(.Store)
		att->setClearColor(MTL.ClearColor{0, 0, 0, 1})
		enc := cmd->renderCommandEncoderWithDescriptor(rpd)
		enc->endEncoding()
	}

	read_center :: proc(tex: ^MTL.Texture) -> [4]u8 {
		px: [4]u8
		tex->getBytes(&px[0], 16 * 4, MTL.Region{{8, 8, 0}, {1, 1, 1}}, 0)
		return px
	}

	tex_a := make_shared_tex(device)
	tex_b := make_shared_tex(device)
	tex_c := make_shared_tex(device)
	testing.expect(t, tex_a != nil && tex_b != nil && tex_c != nil)
	defer tex_a->release()
	defer tex_b->release()
	defer tex_c->release()

	cmd_a := queue_a->commandBuffer()
	cmd_b := queue_b->commandBuffer()
	testing.expect(t, cmd_a != nil && cmd_b != nil)
	clear_tex(cmd_a, tex_a)
	clear_tex(cmd_b, tex_b)

	// Encode one RED batch into cmd_a (queue_a) twice and also into cmd_b (queue_b).
	overlay_begin(ov, {16, 16})
	overlay_rect(ov, {0, 0, 16, 16}, COLOR_RED)
	red_slot := ov.active_slot
	testing.expect(t, overlay_encode(ov, cmd_a, tex_a))
	testing.expect(t, overlay_encode(ov, cmd_a, tex_a))
	testing.expect(t, overlay_encode(ov, cmd_b, tex_b))

	// Complete cmd_b while cmd_a is still uncommitted.
	cmd_b->commit()
	cmd_b->waitUntilCompleted()

	// Starting a new BLUE batch must NOT reuse red_slot while cmd_a is still pending.
	overlay_begin(ov, {16, 16})
	testing.expect(t, ov.active_slot != red_slot)
	overlay_rect(ov, {0, 0, 16, 16}, COLOR_BLUE)
	cmd_c := queue_b->commandBuffer()
	clear_tex(cmd_c, tex_c)
	testing.expect(t, overlay_encode(ov, cmd_c, tex_c))
	cmd_c->commit()
	cmd_c->waitUntilCompleted()

	// Now execute cmd_a and verify its RED vertex data was preserved intact.
	cmd_a->commit()
	cmd_a->waitUntilCompleted()

	px_a := read_center(tex_a)
	px_b := read_center(tex_b)
	px_c := read_center(tex_c)
	testing.expect(t, px_a[0] >= 240 && px_a[1] <= 10 && px_a[2] <= 10)
	testing.expect(t, px_b[0] >= 240 && px_b[1] <= 10 && px_b[2] <= 10)
	testing.expect(t, px_c[0] <= 10 && px_c[1] <= 10 && px_c[2] >= 240)

	// Once all readers complete, red_slot becomes reusable without growing ov.slots.
	slots_before := len(ov.slots)
	overlay_begin(ov, {16, 16})
	testing.expect_value(t, len(ov.slots), slots_before)
	testing.expect_value(t, ov.active_slot, red_slot)
}

@(test)
test_overlay_slot_allocation_failure_and_recovery :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	// Verify overlay_create cleans up without leaks if allocator fails immediately.
	ca_fail := Controlled_Allocator {
		backing    = context.allocator,
		fail_alloc = true,
		allow_left = 0,
	}
	bad_ov, bad_ok := overlay_create(device, .RGBA8Unorm, 64, controlled_allocator(&ca_fail))
	testing.expect(t, !bad_ok && bad_ov == nil)

	ca := Controlled_Allocator {
		backing    = context.allocator,
		fail_alloc = false,
	}
	ov, ok := overlay_create(device, .RGBA8Unorm, 64, controlled_allocator(&ca))
	testing.expect(t, ok)
	defer overlay_destroy(&ov)

	desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(.RGBA8Unorm, 16, 16, false)
	desc->setUsage({.RenderTarget, .ShaderRead})
	desc->setStorageMode(.Shared)
	tex := device->newTextureWithDescriptor(desc)
	testing.expect(t, tex != nil)
	defer tex->release()

	clear_tex :: proc(cmd: ^MTL.CommandBuffer, target: ^MTL.Texture) {
		rpd := MTL.RenderPassDescriptor.renderPassDescriptor()
		att := rpd->colorAttachments()->objectAtIndexedSubscript(0)
		att->setTexture(target)
		att->setLoadAction(.Clear)
		att->setStoreAction(.Store)
		att->setClearColor(MTL.ClearColor{0, 0, 0, 1})
		enc := cmd->renderCommandEncoderWithDescriptor(rpd)
		enc->endEncoding()
	}

	// Legitimate empty batch succeeds when a slot was acquired.
	cmd_empty := queue->commandBuffer()
	overlay_begin(ov, {16, 16})
	testing.expect(t, overlay_encode(ov, cmd_empty, tex))
	cmd_empty->commit()
	cmd_empty->waitUntilCompleted()

	// Occupy every initial ring slot with uncommitted GPU command buffers; last slot draws GREEN.
	busy_cmds: [OVERLAY_RING_BUFFERS]^MTL.CommandBuffer
	for i in 0 ..< OVERLAY_RING_BUFFERS {
		busy_cmds[i] = queue->commandBuffer()
		clear_tex(busy_cmds[i], tex)
		overlay_begin(ov, {16, 16})
		col := COLOR_GREEN if i == OVERLAY_RING_BUFFERS - 1 else COLOR_BLUE
		overlay_rect(ov, {0, 0, 16, 16}, col)
		testing.expect(t, overlay_encode(ov, busy_cmds[i], tex))
	}
	testing.expect_value(t, len(ov.slots), OVERLAY_RING_BUFFERS)

	// Force allocation failure when growing ov.slots.
	ca.fail_alloc = true
	ca.allow_left = 0

	overlay_begin_rect(ov, {0, 0, 16, 16})
	testing.expect_value(t, len(ov.slots), OVERLAY_RING_BUFFERS)
	testing.expect_value(t, ov.active_slot, -1)
	overlay_rect(ov, {0, 0, 16, 16}, COLOR_RED)
	cmd_failed := queue->commandBuffer()
	testing.expect(t, !overlay_encode(ov, cmd_failed, tex))

	sc := scene_create({16, 16})
	defer scene_destroy(&sc)
	testing.expect(t, !overlay_begin_camera(ov, Camera{}, sc, {16, 16}))
	testing.expect_value(t, ov.active_slot, -1)
	testing.expect(t, !overlay_encode(ov, cmd_failed, tex))
	cmd_failed->commit()
	cmd_failed->waitUntilCompleted()

	// Commit all busy command buffers; the final slot's GREEN geometry must be intact.
	for i in 0 ..< OVERLAY_RING_BUFFERS {
		busy_cmds[i]->commit()
		busy_cmds[i]->waitUntilCompleted()
	}
	px_green: [4]u8
	tex->getBytes(&px_green[0], 16 * 4, MTL.Region{{8, 8, 0}, {1, 1, 1}}, 0)
	testing.expect(t, px_green[0] <= 10 && px_green[1] >= 240 && px_green[2] <= 10)

	// Recovery: re-enabling allocation restores normal rendering and camera batches.
	ca.fail_alloc = false
	cmd_rec := queue->commandBuffer()
	clear_tex(cmd_rec, tex)
	testing.expect(t, overlay_begin_camera(ov, Camera{}, sc, {16, 16}))
	overlay_rect(ov, {0, 0, 16, 16}, COLOR_RED)
	testing.expect(t, overlay_encode(ov, cmd_rec, tex))
	cmd_rec->commit()
	cmd_rec->waitUntilCompleted()

	px_red: [4]u8
	tex->getBytes(&px_red[0], 16 * 4, MTL.Region{{8, 8, 0}, {1, 1, 1}}, 0)
	testing.expect(t, px_red[0] >= 240 && px_red[1] <= 10 && px_red[2] <= 10)
}

@(test)
test_mutable_texture_allocation_failures_and_snapshot_isolation :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	mut, ok := mutable_texture_create({4, 4})
	testing.expect(t, ok)
	defer texture_destroy(&mut)

	// 1. Failing internal context allocation returns nil cleanly.
	ca := Controlled_Allocator {
		backing    = context.allocator,
		fail_alloc = true,
		allow_left = 0,
	}
	writer_ran := false
	testing.expect(t, mutable_texture_alloc_write_ctx(proc(_: []u8, ud: rawptr) {
				(^bool)(ud)^ = true
			}, &writer_ran, controlled_allocator(&ca)) == nil)
	testing.expect(t, !writer_ran)

	// 2. Failing upload context or partial snapshot clone releases partial allocations cleanly.
	src := [4 * 4 * 4]u8{}
	for i in 0 ..< len(src) {
		src[i] = u8((i * 17 + 3) & 0xFF)
	}
	ca.fail_alloc = true
	ca.allow_left = 0
	testing.expect(t, mutable_texture_alloc_upload_ctx(src[:], controlled_allocator(&ca)) == nil)

	ca.fail_alloc = true
	ca.allow_left = 1
	testing.expect(t, mutable_texture_alloc_upload_ctx(src[:], controlled_allocator(&ca)) == nil)

	// 3. Public mutable_texture_write / mutable_texture_upload_rgba8 use the thread-safe heap
	// allocator rather than context.allocator, so they remain safe even with a failing/short-lived
	// caller allocator.
	{
		prev_alloc := context.allocator
		context.allocator = controlled_allocator(&ca)
		defer context.allocator = prev_alloc

		ca.fail_alloc = true
		ca.allow_left = 0
		ran_heap := false
		testing.expect(t, mutable_texture_write(mut, proc(_: []u8, ud: rawptr) {
					(^bool)(ud)^ = true
				}, &ran_heap))
		testing.expect(t, ran_heap)
		testing.expect(t, mutable_texture_upload_rgba8(mut, src[:]))
	}

	// 4. Objective-C block copy/dispose frees context + snapshot even if SpriteKit drops the
	// copied block without ever invoking it (verified by Odin's test memory tracker).
	ca.fail_alloc = false
	drop_ctx := mutable_texture_alloc_upload_ctx(src[:], controlled_allocator(&ca))
	testing.expect(t, drop_ctx != nil)
	drop_block := mutable_texture_make_block(drop_ctx)
	copied_drop := _Block_copy(&drop_block)
	testing.expect(t, copied_drop != nil)
	mutable_texture_write_ctx_release(drop_ctx) // Caller drops its ref; block still owns it.
	testing.expect_value(t, sync.atomic_load_explicit(&drop_ctx.ref_count, .Acquire), i32(1))
	_Block_release(copied_drop) // Block disposed without invocation -> frees ctx + owned_buf.

	// 5. Deferred copied block retains an independent snapshot across caller mutation and frees
	// once disposed after execution.
	scratch := src
	ctx := mutable_texture_alloc_upload_ctx(scratch[:], controlled_allocator(&ca))
	testing.expect(t, ctx != nil)
	for i in 0 ..< len(scratch) {
		scratch[i] = 0xAA
	}
	run_block := mutable_texture_make_block(ctx)
	copied_run := (^Mutable_Texture_Block)(_Block_copy(&run_block))
	testing.expect(t, copied_run != nil)
	mutable_texture_write_ctx_release(ctx)
	dst := [4 * 4 * 4]u8{}
	copied_run.invoke(copied_run, &dst[0], len(dst))
	testing.expect(t, dst == src)
	_Block_release(copied_run)

	// 6. Lighting_2D upload ring reuses slots with zero per-frame allocations and safely outlives
	// lighting_2d_destroy when a copied block is still pending.
	ring := lighting_2d_upload_ring_create(controlled_allocator(&ca))
	testing.expect(t, ring != nil)
	slot, claimed := lighting_2d_upload_ring_acquire(ring)
	testing.expect(t, claimed && slot == 0)
	copy(ring.bufs[slot][:len(src)], src[:])
	ring_block := mutable_texture_make_block(&ring.ctxs[slot])
	copied_ring := (^Mutable_Texture_Block)(_Block_copy(&ring_block))
	testing.expect(t, copied_ring != nil)
	mutable_texture_write_ctx_release(&ring.ctxs[slot])
	// Simulate lighting_2d_destroy while the async block is still in flight.
	lighting_2d_upload_ring_release(ring)
	testing.expect_value(t, sync.atomic_load_explicit(&ring.ref_count, .Acquire), i32(1))
	ring_dst := [4 * 4 * 4]u8{}
	copied_ring.invoke(copied_ring, &ring_dst[0], len(ring_dst))
	testing.expect(t, ring_dst == src)
	_Block_release(copied_ring) // Disposes slot and frees ring cleanly.

	// Steady-state lighting_2d_upload succeeds repeatedly even with context.allocator failing.
	lighting, l_ok := lighting_2d_create(LIGHTING_2D_DEFAULT_CONFIG)
	testing.expect(t, l_ok)
	defer lighting_2d_destroy(&lighting)
	lighting_2d_add(lighting, Light_2D{position = {64, 64}, radius = 120, color = {1, 0.8, 0.5}})
	{
		prev_alloc := context.allocator
		context.allocator = controlled_allocator(&ca)
		defer context.allocator = prev_alloc
		ca.fail_alloc = true
		ca.allow_left = 0
		for _ in 0 ..< 8 {
			testing.expect(t, lighting_2d_upload(lighting, {128, 128}))
		}
	}
}

@(test)
test_gamepad_virtual_controller_with_occupied_slot_zero_and_full_slots :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	Events :: struct {
		connects:    int,
		disconnects: int,
		last_slot:   int,
	}
	ev: Events
	mgr := gamepad_manager_create(Gamepad_Callbacks {
		on_connected = proc(slot: int, _: Gamepad_Glyph_Family, _: string, ud: rawptr) {
			e := (^Events)(ud)
			e.connects += 1
			e.last_slot = slot
		},
		on_disconnected = proc(slot: int, ud: rawptr) {
			e := (^Events)(ud)
			e.disconnects += 1
			e.last_slot = slot
		},
		user_data = &ev,
	})
	defer gamepad_manager_destroy(&mgr)

	initial_count := gamepad_connected_count(mgr)
	testing.expect_value(t, ev.connects, initial_count)
	if initial_count + 2 > MAX_GAMEPADS {
		log.warn("SKIP: insufficient free gamepad slots to simulate occupied slot 0")
		return
	}

	// Simulate an already-connected controller occupying slot 0 when none is physically present.
	occupier: ^GC.Controller
	if !gamepad_is_connected(mgr, 0) {
		occupier = GC.Controller.controllerWithExtendedGamepad()
		testing.expect(t, occupier != nil)
		occ_slot, occ_ok := gamepad_manager_attach(mgr, occupier)
		testing.expect(t, occ_ok && occ_slot == 0)
	}
	testing.expect(t, gamepad_is_connected(mgr, 0))

	connect_baseline := ev.connects
	disconnect_baseline := ev.disconnects

	// Virtual controller must be assigned a non-zero slot and deliver relative callback counts.
	virt := GC.Controller.controllerWithExtendedGamepad()
	testing.expect(t, virt != nil)
	center := NS.NotificationCenter.defaultCenter()
	center->postNotificationName(GC.ControllerDidConnectNotification, virt)
	testing.expect_value(t, ev.connects, connect_baseline + 1)
	virt_slot := ev.last_slot
	testing.expect(t, virt_slot > 0 && virt_slot < MAX_GAMEPADS)
	testing.expect(t, gamepad_is_connected(mgr, virt_slot))

	// Disconnect fires only for the virtual controller's slot, leaving slot 0 untouched.
	center->postNotificationName(GC.ControllerDidDisconnectNotification, virt)
	testing.expect_value(t, ev.disconnects, disconnect_baseline + 1)
	testing.expect_value(t, ev.last_slot, virt_slot)
	testing.expect(t, !gamepad_is_connected(mgr, virt_slot))
	testing.expect(t, gamepad_is_connected(mgr, 0))

	gamepad_manager_poll(mgr)
	testing.expect(t, gamepad_was_disconnected(mgr, virt_slot))
	testing.expect(t, !gamepad_was_disconnected(mgr, 0))

	// Fill every remaining slot and verify overflow attachment fails cleanly without corrupting slots.
	fillers: [MAX_GAMEPADS]^GC.Controller
	filler_count := 0
	for gamepad_connected_count(mgr) < MAX_GAMEPADS {
		c := GC.Controller.controllerWithExtendedGamepad()
		testing.expect(t, c != nil)
		_, ok := gamepad_manager_attach(mgr, c)
		testing.expect(t, ok)
		fillers[filler_count] = c
		filler_count += 1
	}
	testing.expect_value(t, gamepad_connected_count(mgr), MAX_GAMEPADS)

	connects_when_full := ev.connects
	overflow := GC.Controller.controllerWithExtendedGamepad()
	testing.expect(t, overflow != nil)
	overflow_slot, overflow_ok := gamepad_manager_attach(mgr, overflow)
	testing.expect(t, !overflow_ok && overflow_slot == -1)
	testing.expect_value(t, ev.connects, connects_when_full)

	// Clean up only the virtual controllers we attached.
	for i in 0 ..< filler_count {
		gamepad_manager_detach(mgr, fillers[i])
	}
	if occupier != nil {
		gamepad_manager_detach(mgr, occupier)
	}
	testing.expect_value(t, gamepad_connected_count(mgr), initial_count)
}

@(test)
test_metal_host_post_overlay_survives_mid_frame_scene_swap :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	host, ok := metal_host_create(Rect{0, 0, 64, 64}, 60, true, false)
	testing.expect(t, ok)
	if !ok {
		return
	}
	defer metal_host_destroy(&host)
	testing.expect(t, post_pipeline_resize(host.post, 64, 64))

	out_desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.BGRA8Unorm,
		64,
		64,
		false,
	)
	out_desc->setUsage({.RenderTarget, .ShaderRead})
	out_desc->setStorageMode(.Shared)
	out_tex := device->newTextureWithDescriptor(out_desc)
	testing.expect(t, out_tex != nil)
	defer out_tex->release()

	out_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := out_pass->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(out_tex)
	att->setLoadAction(.Clear)
	att->setStoreAction(.Store)

	Swap_Frame_State :: struct {
		host:        ^Metal_Host,
		next_scene:  Scene,
		pre_called:  bool,
		post_called: bool,
		pre_bounds:  Rect,
		post_bounds: Rect,
	}

	sc1 := scene_create({64, 64})
	cam1 := camera_create()
	node_set_position(cam1, {100, 200})
	node_add_child(sc1, cam1)
	scene_set_camera(sc1, cam1)

	sc2 := scene_create({64, 64})
	defer scene_destroy(&sc2)
	cam2 := camera_create()
	defer node_destroy(&cam2)
	node_set_position(cam2, {-500, -500})
	node_add_child(sc2, cam2)
	scene_set_camera(sc2, cam2)

	metal_host_present_scene(host, sc1)
	// Drop caller handles so host/scene hold the only references to sc1 and cam1.
	node_destroy(&cam1)
	scene_destroy(&sc1)

	state := Swap_Frame_State {
		host       = host,
		next_scene = sc2,
	}
	app := App {
		metal     = host,
		user_data = &state,
	}
	host.app = &app
	host.on_render_overlay = proc(a: ^App, ov: ^Overlay) {
		st := (^Swap_Frame_State)(a.user_data)
		st.pre_called = true
		st.pre_bounds = overlay_bounds(ov)
		overlay_rect(ov, {68, 168, 64, 64}, COLOR_RED)
		// Swap to sc2 mid-frame, releasing the host's references to sc1 and cam1.
		metal_host_present_scene(st.host, st.next_scene)
	}
	host.on_render_post_overlay = proc(a: ^App, ov: ^Overlay) {
		st := (^Swap_Frame_State)(a.user_data)
		st.post_called = true
		st.post_bounds = overlay_bounds(ov)
		overlay_rect(ov, {68, 168, 64, 64}, COLOR_GREEN)
	}

	cmd := host.queue->commandBuffer()
	testing.expect(t, cmd != nil)
	testing.expect(t, metal_host_encode_frame(host, cmd, out_pass, 64, 64))
	cmd->commit()
	cmd->waitUntilCompleted()

	testing.expect(t, state.pre_called)
	testing.expect(t, state.post_called)
	// Post-overlay must match the rendered frame's camera (100, 200), not sc2's (-500, -500).
	testing.expect_value(t, state.post_bounds, state.pre_bounds)
	testing.expect(t, math.abs((state.post_bounds.x + state.post_bounds.width * 0.5) - 100) < 1e-3)
	testing.expect(
		t,
		math.abs((state.post_bounds.y + state.post_bounds.height * 0.5) - 200) < 1e-3,
	)
	// Next frame now uses sc2.
	testing.expect(t, host.scene.raw == sc2.raw)
}

@(test)
test_input_modifier_sibling_key_released_when_flag_drops :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	make_flags_event :: proc(key: Key_Code, mods: Key_Modifiers) -> ^NS.Event {
		return NS.Event.keyEventWithType(
			.FlagsChanged,
			NS.Point{0, 0},
			mods,
			NS.TimeInterval(0),
			0,
			nil,
			NS.AT(""),
			NS.AT(""),
			false,
			u16(key),
		)
	}

	// Part 1: Focus-loss repro (hold Left Shift across focus loss, press Right Shift, release
	// Left Shift, then release Right Shift) must not leave Shift stuck down in Input_State.
	Capture :: struct {
		input: Input_State,
		ups:   int,
	}
	cap: Capture
	sc := scene_create({128, 128})
	defer scene_destroy(&sc)
	scene_set_input_callbacks(sc, Input_Callbacks {
		on_key_down = proc(_: Scene, ev: Key_Event, ud: rawptr) {
			input_state_record_key_down(&(^Capture)(ud).input, ev)
		},
		on_key_up = proc(_: Scene, ev: Key_Event, ud: rawptr) {
			c := (^Capture)(ud)
			c.ups += 1
			input_state_record_key_up(&c.input, ev)
		},
		user_data = &cap,
	})

	// Left Shift held while window loses focus -> both Input_State and mod_down are reset.
	intrinsics.objc_send(nil, scene_raw(sc), "flagsChanged:", make_flags_event(.Shift, {.Shift}))
	input_reset(&cap.input)
	scene_reset_input_modifiers(sc)

	// Refocus and press Right Shift while Left Shift is still physically held.
	intrinsics.objc_send(
		nil,
		scene_raw(sc),
		"flagsChanged:",
		make_flags_event(.Right_Shift, {.Shift}),
	)
	testing.expect(t, input_is_key_down(&cap.input, .Right_Shift))

	// Release Left Shift while Right Shift still keeps .Shift active -> synthesizes Shift down.
	intrinsics.objc_send(nil, scene_raw(sc), "flagsChanged:", make_flags_event(.Shift, {.Shift}))
	testing.expect(t, input_is_key_down(&cap.input, .Shift))

	// Release Right Shift (.Shift flag drops) -> BOTH Right_Shift and Shift must release.
	ups_before := cap.ups
	intrinsics.objc_send(nil, scene_raw(sc), "flagsChanged:", make_flags_event(.Right_Shift, {}))
	testing.expect(t, !input_is_key_down(&cap.input, .Right_Shift))
	testing.expect(t, !input_is_key_down(&cap.input, .Shift))
	testing.expect_value(t, cap.ups, ups_before + 2)

	// Part 2: If the first on_key_up clears callbacks, the sibling on_key_up must not fire on
	// the retired handler.
	Retire_Capture :: struct {
		ups: int,
	}
	rcap: Retire_Capture
	sc2 := scene_create({128, 128})
	defer scene_destroy(&sc2)
	scene_set_input_callbacks(sc2, Input_Callbacks {
		on_key_up = proc(s: Scene, _: Key_Event, ud: rawptr) {
			(^Retire_Capture)(ud).ups += 1
			scene_clear_input_callbacks(s)
		},
		user_data = &rcap,
	})
	intrinsics.objc_send(nil, scene_raw(sc2), "flagsChanged:", make_flags_event(.Shift, {.Shift}))
	intrinsics.objc_send(
		nil,
		scene_raw(sc2),
		"flagsChanged:",
		make_flags_event(.Right_Shift, {.Shift}),
	)
	intrinsics.objc_send(nil, scene_raw(sc2), "flagsChanged:", make_flags_event(.Right_Shift, {}))
	testing.expect_value(t, rcap.ups, 1)

	// Part 3: Direct input_state_record_flags_changed helper also clears sibling modifier keys.
	st: Input_State
	input_state_record_flags_changed(&st, u16(Key_Code.Right_Shift), {.Shift})
	input_state_record_flags_changed(&st, u16(Key_Code.Shift), {.Shift})
	testing.expect(t, input_is_key_down(&st, .Shift))
	testing.expect(t, input_is_key_down(&st, .Right_Shift))
	input_state_record_flags_changed(&st, u16(Key_Code.Right_Shift), {})
	testing.expect(t, !input_is_key_down(&st, .Right_Shift))
	testing.expect(t, !input_is_key_down(&st, .Shift))
}

@(test)
test_lighting_2d_tint_packed_texture_and_pool_slot_reset_gpu :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Validation: packed texture rejects invalid dimensions and inset >= width/2.
	small_px: [4 * 4 * 4]u8
	_, _, bad_inset := lighting_2d_create_packed_texture(
		small_px[:],
		small_px[:],
		4,
		4,
		inset_px = 2.0,
	)
	testing.expect(t, !bad_inset)
	_, _, bad_size := lighting_2d_create_packed_texture(small_px[:8], small_px[:], 4, 4)
	testing.expect(t, !bad_size)

	// Valid packed texture: white albedo + flat Z-out normal with low coverage alpha (50),
	// paired with an opaque-normal reference (alpha 255) to verify normal alpha is forced opaque
	// rather than darkened by premultiplication.
	albedo_px: [8 * 8 * 4]u8
	normal_px: [8 * 8 * 4]u8
	normal_ref_px: [8 * 8 * 4]u8
	for i in 0 ..< 8 * 8 {
		albedo_px[i * 4 + 0] = 255
		albedo_px[i * 4 + 1] = 255
		albedo_px[i * 4 + 2] = 255
		albedo_px[i * 4 + 3] = 255
		normal_px[i * 4 + 0] = 128
		normal_px[i * 4 + 1] = 128
		normal_px[i * 4 + 2] = 255
		normal_px[i * 4 + 3] = 50
		normal_ref_px[i * 4 + 0] = 128
		normal_ref_px[i * 4 + 1] = 128
		normal_ref_px[i * 4 + 2] = 255
		normal_ref_px[i * 4 + 3] = 255
	}
	pack_opts := Texture_Options {
		filter      = .Nearest,
		mipmaps     = false,
		flipped     = false,
		premultiply = true,
	}
	sheet, sub, packed_ok := lighting_2d_create_packed_texture(
		albedo_px[:],
		normal_px[:],
		8,
		8,
		pack_opts,
		inset_px = 0.5,
	)
	testing.expect(t, packed_ok)
	defer texture_destroy(&sheet)
	defer texture_destroy(&sub)

	ref_sheet, ref_sub, ref_ok := lighting_2d_create_packed_texture(
		albedo_px[:],
		normal_ref_px[:],
		8,
		8,
		pack_opts,
		inset_px = 0.5,
	)
	testing.expect(t, ref_ok)
	defer texture_destroy(&ref_sheet)
	defer texture_destroy(&ref_sub)
	sub_rect := texture_rect(sub)
	testing.expect(t, math.abs(sub_rect.x - 0.5 / 16.0) < 1e-4)
	testing.expect(t, math.abs(sub_rect.width - 7.0 / 16.0) < 1e-4)

	// Subtexture returned for rendering must honor requested filtering and mipmap options.
	mip_opts := Texture_Options {
		filter      = .Nearest,
		mipmaps     = true,
		flipped     = false,
		premultiply = true,
	}
	mip_sheet, mip_sub, mip_ok := lighting_2d_create_packed_texture(
		albedo_px[:],
		normal_ref_px[:],
		8,
		8,
		mip_opts,
	)
	testing.expect(t, mip_ok)
	defer texture_destroy(&mip_sheet)
	defer texture_destroy(&mip_sub)
	testing.expect_value(t, texture_filtering(mip_sub), Texture_Filter.Nearest)
	testing.expect_value(t, texture_uses_mipmaps(mip_sub), true)

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	ren, ren_ok := renderer_create(device)
	testing.expect(t, ren_ok)
	defer renderer_destroy(&ren)

	sc := scene_create({64, 64})
	defer scene_destroy(&sc)
	scene_set_background_color(sc, COLOR_BLACK)

	// Use pure directional lighting (zero ambient) so premultiplied/darkened normals fail visibly.
	cfg := LIGHTING_2D_DEFAULT_CONFIG
	cfg.ambient = {0.0, 0.0, 0.0}
	cfg.key_dir = {0, 0, 1}
	cfg.key_color = {1.0, 1.0, 1.0}
	cfg.normal_uv_offset = {0.5, 0.0}
	l, lok := lighting_2d_create(cfg)
	testing.expect(t, lok)
	defer lighting_2d_destroy(&l)

	// Setters reject invalid values and apply valid updates.
	lighting_2d_set_light_height(l, -5.0)
	lighting_2d_set_light_height(l, math.nan_f32())
	testing.expect(t, l.config.light_height == cfg.light_height)
	lighting_2d_set_light_height(l, 42.0)
	testing.expect(t, l.config.light_height == 42.0)

	lighting_2d_set_max_radius(l, 0.0)
	testing.expect(t, l.config.max_radius == cfg.max_radius)
	lighting_2d_set_max_radius(l, 2048.0)
	testing.expect(t, l.config.max_radius == 2048.0)
	testing.expect_value(t, uniform_float(l.u_max_radius), cfg.max_radius)
	testing.expect(t, lighting_2d_upload(l, {64, 64}))
	testing.expect_value(t, uniform_float(l.u_max_radius), 2048.0)

	pool, pool_ok := sprite_pool_create(2)
	testing.expect(t, pool_ok)
	defer sprite_pool_destroy(&pool)
	node_add_child(sc, sprite_pool_root(pool))
	renderer_set_scene(ren, sc)

	out_desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA8Unorm,
		64,
		64,
		false,
	)
	out_desc->setUsage({.RenderTarget, .ShaderRead})
	out_desc->setStorageMode(.Shared)
	out_tex := device->newTextureWithDescriptor(out_desc)
	testing.expect(t, out_tex != nil)
	defer out_tex->release()

	render_center :: proc(
		ren: Renderer,
		queue: ^MTL.CommandQueue,
		out_tex: ^MTL.Texture,
		t_sec: f64,
		clear_color := MTL.ClearColor{0, 0, 0, 1},
	) -> [4]u8 {
		renderer_update(ren, t_sec)
		out_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
		att := out_pass->colorAttachments()->objectAtIndexedSubscript(0)
		att->setTexture(out_tex)
		att->setLoadAction(.Clear)
		att->setStoreAction(.Store)
		att->setClearColor(clear_color)
		cmd := queue->commandBuffer()
		renderer_render(ren, Rect{0, 0, 64, 64}, cmd, out_pass)
		cmd->commit()
		cmd->waitUntilCompleted()
		px: [64 * 64 * 4]u8
		out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
		ci := (32 * 64 + 32) * 4
		return {px[ci + 0], px[ci + 1], px[ci + 2], px[ci + 3]}
	}

	// Frame 1: Slot 0 emitted with lighting_2d = true, flipped and tinted lime.
	sprite_pool_begin_frame(pool)
	p1 := SPRITE_EMIT_DEFAULT
	p1.texture = sub
	p1.position = {32, 32}
	p1.size = {64, 64}
	p1.scale = {-1, 1}
	p1.color = color_rgba(0.15, 1.0, 0.2, 1.0)
	p1.color_blend = 1.0
	p1.shader = lighting_2d_shader(l)
	p1.lighting_2d = true
	_, ok1 := sprite_pool_emit(pool, p1)
	testing.expect(t, ok1)
	sprite_pool_end_frame(pool)

	lime_px := render_center(ren, queue, out_tex, 0.0)
	testing.expect(t, lime_px[1] > 180 && lime_px[0] < 70 && lime_px[2] < 80)

	// Frame 2: Same Slot 0 reused untinted (color_blend = 0) -> stale lime tint must clear!
	sprite_pool_begin_frame(pool)
	p2 := SPRITE_EMIT_DEFAULT
	p2.texture = sub
	p2.position = {32, 32}
	p2.size = {64, 64}
	p2.shader = lighting_2d_shader(l)
	p2.lighting_2d = true
	_, ok2 := sprite_pool_emit(pool, p2)
	testing.expect(t, ok2)
	sprite_pool_end_frame(pool)

	white_px := render_center(ren, queue, out_tex, 0.016)
	testing.expect(t, white_px[0] > 240 && white_px[1] > 240 && white_px[2] > 240)

	// Low-alpha packed normal must light identically to the opaque-normal reference.
	sprite_pool_begin_frame(pool)
	p_ref := p2
	p_ref.texture = ref_sub
	_, ok_ref := sprite_pool_emit(pool, p_ref)
	testing.expect(t, ok_ref)
	sprite_pool_end_frame(pool)

	ref_px := render_center(ren, queue, out_tex, 0.024)
	testing.expect(t, ref_px[0] > 240 && ref_px[1] > 240 && ref_px[2] > 240)
	for c in 0 ..< 3 {
		testing.expect(t, math.abs(int(white_px[c]) - int(ref_px[c])) <= 2)
	}

	// Distinguish true normal-map sampling (and forced-opaque normal alpha) from the shader's
	// flat (0,0,1) fallback: under a +X directional light with zero ambient, a flat (0,0,1)
	// normal renders black while tilted +X normals (both alpha=50 and alpha=255) render white.
	{
		tilt_low_px: [8 * 8 * 4]u8
		tilt_opaque_px: [8 * 8 * 4]u8
		for i in 0 ..< 8 * 8 {
			tilt_low_px[i * 4 + 0] = 255
			tilt_low_px[i * 4 + 1] = 128
			tilt_low_px[i * 4 + 2] = 128
			tilt_low_px[i * 4 + 3] = 50
			tilt_opaque_px[i * 4 + 0] = 255
			tilt_opaque_px[i * 4 + 1] = 128
			tilt_opaque_px[i * 4 + 2] = 128
			tilt_opaque_px[i * 4 + 3] = 255
		}
		tl_sheet, tl_sub, tl_ok := lighting_2d_create_packed_texture(
			albedo_px[:],
			tilt_low_px[:],
			8,
			8,
			pack_opts,
			inset_px = 0.5,
		)
		testing.expect(t, tl_ok)
		defer texture_destroy(&tl_sheet)
		defer texture_destroy(&tl_sub)

		to_sheet, to_sub, to_ok := lighting_2d_create_packed_texture(
			albedo_px[:],
			tilt_opaque_px[:],
			8,
			8,
			pack_opts,
			inset_px = 0.5,
		)
		testing.expect(t, to_ok)
		defer texture_destroy(&to_sheet)
		defer texture_destroy(&to_sub)

		x_cfg := cfg
		x_cfg.key_dir = {1, 0, 0}
		lx, lx_ok := lighting_2d_create(x_cfg)
		testing.expect(t, lx_ok)
		defer lighting_2d_destroy(&lx)
		testing.expect(t, lighting_2d_upload(lx, {64, 64}))

		p_x := p2
		p_x.shader = lighting_2d_shader(lx)

		// Flat (0,0,1) normal under +X light -> ~0 (proves +X light rejects flat fallback).
		sprite_pool_begin_frame(pool)
		p_x.texture = ref_sub
		_, ok_flat := sprite_pool_emit(pool, p_x)
		testing.expect(t, ok_flat)
		sprite_pool_end_frame(pool)
		flat_x_px := render_center(ren, queue, out_tex, 0.026)
		testing.expectf(
			t,
			flat_x_px[0] < 10 && flat_x_px[1] < 10 && flat_x_px[2] < 10,
			"flat normal under +X light should be dark, got %v",
			flat_x_px,
		)

		// Tilted +X low-alpha normal must sample the tilted normal without premul darkening.
		sprite_pool_begin_frame(pool)
		p_x.texture = tl_sub
		_, ok_tl := sprite_pool_emit(pool, p_x)
		testing.expect(t, ok_tl)
		sprite_pool_end_frame(pool)
		tilt_low_out := render_center(ren, queue, out_tex, 0.028)

		sprite_pool_begin_frame(pool)
		p_x.texture = to_sub
		_, ok_to := sprite_pool_emit(pool, p_x)
		testing.expect(t, ok_to)
		sprite_pool_end_frame(pool)
		tilt_opaque_out := render_center(ren, queue, out_tex, 0.030)

		testing.expectf(
			t,
			tilt_low_out[0] > 240 && tilt_low_out[1] > 240 && tilt_low_out[2] > 240,
			"tilted low-alpha packed normal failed under +X light: got %v",
			tilt_low_out,
		)
		testing.expectf(
			t,
			tilt_opaque_out[0] > 240 && tilt_opaque_out[1] > 240 && tilt_opaque_out[2] > 240,
			"tilted opaque packed normal failed under +X light: got %v",
			tilt_opaque_out,
		)
		for c in 0 ..< 3 {
			testing.expect(t, math.abs(int(tilt_low_out[c]) - int(tilt_opaque_out[c])) <= 2)
		}
	}

	// Render transparency checks over a solid blue clear color so opaque black cannot masquerade
	// as transparent output (SKRenderer honors the Metal pass clearColor, not SKScene.backgroundColor).
	blue_bg := MTL.ClearColor{0, 0, 1, 1}

	// Frame 3: Explicit COLOR_CLEAR tint must reveal the blue background rather than opaque black or white.
	sprite_pool_begin_frame(pool)
	p3 := SPRITE_EMIT_DEFAULT
	p3.texture = sub
	p3.position = {32, 32}
	p3.size = {64, 64}
	p3.color = COLOR_CLEAR
	p3.color_blend = 1.0
	p3.shader = lighting_2d_shader(l)
	p3.lighting_2d = true
	_, ok3 := sprite_pool_emit(pool, p3)
	testing.expect(t, ok3)
	sprite_pool_end_frame(pool)

	clear_px := render_center(ren, queue, out_tex, 0.032, blue_bg)
	testing.expect(t, clear_px[0] < 5 && clear_px[1] < 5 && clear_px[2] > 240)

	// Pooled semi-transparent tint (both full and partial color_blend) must apply tint alpha
	// once rather than squaring it through SpriteKit's v_color_mix.a.
	sprite_pool_begin_frame(pool)
	p4 := SPRITE_EMIT_DEFAULT
	p4.texture = sub
	p4.position = {32, 32}
	p4.size = {64, 64}
	p4.color = color_rgba(1.0, 0.0, 0.0, 0.5)
	p4.color_blend = 1.0
	p4.shader = lighting_2d_shader(l)
	p4.lighting_2d = true
	_, ok4 := sprite_pool_emit(pool, p4)
	testing.expect(t, ok4)
	sprite_pool_end_frame(pool)

	pooled_semi_red_px := render_center(ren, queue, out_tex, 0.036, blue_bg)

	sprite_pool_begin_frame(pool)
	p5 := p4
	p5.color = color_rgba(1.0, 0.0, 0.0, 0.0)
	p5.color_blend = 0.5
	_, ok5 := sprite_pool_emit(pool, p5)
	testing.expect(t, ok5)
	sprite_pool_end_frame(pool)

	pooled_half_blend_px := render_center(ren, queue, out_tex, 0.040, blue_bg)
	// tint = mix((1,1,1,1), (1,0,0,0), 0.5) = (1, 0.5, 0.5, 0.5) over blue (0,0,255):
	// expected ~(127, 64, 191), not double-applied ~(63, 32, 223).
	testing.expectf(
		t,
		pooled_half_blend_px[0] > 110 &&
		pooled_half_blend_px[0] < 145 &&
		pooled_half_blend_px[1] > 50 &&
		pooled_half_blend_px[1] < 80 &&
		pooled_half_blend_px[2] > 175 &&
		pooled_half_blend_px[2] < 208,
		"pooled partial color_blend double-applied alpha: got %v",
		pooled_half_blend_px,
	)

	// Reusing the same pool slot for an unlit sprite must restore sprite color and blend factor.
	sprite_pool_begin_frame(pool)
	p6 := SPRITE_EMIT_DEFAULT
	p6.texture = sub
	p6.position = {32, 32}
	p6.size = {64, 64}
	p6.color = COLOR_GREEN
	p6.color_blend = 1.0
	p6.lighting_2d = false
	_, ok6 := sprite_pool_emit(pool, p6)
	testing.expect(t, ok6)
	sprite_pool_end_frame(pool)

	unlit_green_px := render_center(ren, queue, out_tex, 0.044, blue_bg)
	testing.expectf(
		t,
		unlit_green_px[0] < 10 && unlit_green_px[1] > 240 && unlit_green_px[2] < 10,
		"unlit slot reuse failed to restore sprite color/blend: got %v",
		unlit_green_px,
	)

	// Direct attribute overrides on a pooled lit sprite must be overwritten when the slot is
	// reused next frame with untinted/identity parameters.
	p7 := SPRITE_EMIT_DEFAULT
	p7.texture = sub
	p7.position = {32, 32}
	p7.size = {64, 64}
	p7.shader = lighting_2d_shader(l)
	p7.lighting_2d = true

	sprite_pool_begin_frame(pool)
	sp7, ok7 := sprite_pool_emit(pool, p7)
	testing.expect(t, ok7)
	lighting_2d_set_sprite_tint(sp7, COLOR_RED)
	lighting_2d_set_sprite_orientation(sp7, math.PI * 0.5, flip_x = true)
	sprite_pool_end_frame(pool)

	sprite_pool_begin_frame(pool)
	sp8, ok8 := sprite_pool_emit(pool, p7)
	testing.expect(t, ok8)
	sprite_pool_end_frame(pool)

	restored_white_px := render_center(ren, queue, out_tex, 0.046, blue_bg)
	testing.expectf(
		t,
		restored_white_px[0] > 240 && restored_white_px[1] > 240 && restored_white_px[2] > 240,
		"direct tint override leaked into reused pool slot: got %v",
		restored_white_px,
	)
	orient_val := sprite_raw(sp8)->valueForAttributeNamed(NS.AT("a_orientation"))
	testing.expect(t, orient_val != nil)
	if orient_val != nil {
		ov4 := transmute([4]f32)orient_val->vectorFloat4Value()
		testing.expectf(
			t,
			math.abs(ov4[0] - 1.0) < 1e-4 &&
			math.abs(ov4[1]) < 1e-4 &&
			math.abs(ov4[2]) < 1e-4 &&
			math.abs(ov4[3] - 1.0) < 1e-4,
			"direct orientation override leaked into reused pool slot: got %v",
			ov4,
		)
	}

	// Direct sprite_set_color / sprite_set_color_blend_factor overrides on a pooled lit sprite
	// must also be reconciled on reuse so leftover sprite alpha does not leak into v_color_mix.a.
	sprite_set_color(sp8, color_rgba(1, 0, 0, 0.2))
	sprite_set_color_blend_factor(sp8, 1.0)

	sprite_pool_begin_frame(pool)
	sp9, ok9 := sprite_pool_emit(pool, p7)
	testing.expect(t, ok9)
	sprite_pool_end_frame(pool)

	restored_opaque_px := render_center(ren, queue, out_tex, 0.052, blue_bg)
	testing.expectf(
		t,
		restored_opaque_px[0] > 240 && restored_opaque_px[1] > 240 && restored_opaque_px[2] > 240,
		"direct sprite color/blend override leaked into reused lit pool slot: got %v",
		restored_opaque_px,
	)
	testing.expectf(
		t,
		math.abs(sprite_color_blend_factor(sp9)) < 1e-5,
		"reused lit pool slot kept stale color_blend_factor: got %f",
		sprite_color_blend_factor(sp9),
	)
	live_c := sprite_color(sp9)
	testing.expectf(
		t,
		live_c.r > 0.99 && live_c.g > 0.99 && live_c.b > 0.99 && live_c.a > 0.99,
		"reused lit pool slot kept stale sprite color: got %v",
		live_c,
	)

	// Unlit pool slots that never used Lighting_2D must preserve custom shader attributes
	// (such as a custom shader using `a_tint` directly as an RGBA multiplier).
	unlit_pool, unlit_pool_ok := sprite_pool_create(1)
	testing.expect(t, unlit_pool_ok)
	defer sprite_pool_destroy(&unlit_pool)

	unlit_p := SPRITE_EMIT_DEFAULT
	unlit_p.texture = sub
	unlit_p.size = {16, 16}
	unlit_p.lighting_2d = false

	sprite_pool_begin_frame(unlit_pool)
	usp1, uok1 := sprite_pool_emit(unlit_pool, unlit_p)
	testing.expect(t, uok1)
	custom_tint := attribute_value_create_vec4({1, 0, 0, 1})
	defer attribute_value_destroy(&custom_tint)
	sprite_set_attribute_value(usp1, "a_tint", custom_tint)
	sprite_pool_end_frame(unlit_pool)

	sprite_pool_begin_frame(unlit_pool)
	usp2, uok2 := sprite_pool_emit(unlit_pool, unlit_p)
	testing.expect(t, uok2)
	sprite_pool_end_frame(unlit_pool)

	custom_got := sprite_raw(usp2)->valueForAttributeNamed(NS.AT("a_tint"))
	testing.expect(t, custom_got != nil)
	if custom_got != nil {
		cv4 := transmute([4]f32)custom_got->vectorFloat4Value()
		testing.expectf(
			t,
			cv4 == [4]f32{1, 0, 0, 1},
			"unlit pool slot clobbered custom a_tint attribute: got %v",
			cv4,
		)
	}

	// Direct sprite path: keep sprite color opaque white (v_color_mix.a == 1) so the shader's
	// a_tint handling alone determines opacity for clear, low-alpha, and semi-transparent tints.
	sprite_pool_clear(pool)
	direct := sprite_create_texture_sized(sub, COLOR_WHITE, {64, 64})
	defer node_destroy(&direct)
	node_set_position(direct, {32, 32})
	sprite_set_shader(direct, lighting_2d_shader(l))
	node_add_child(sc, direct)

	lighting_2d_set_sprite_tint(direct, COLOR_WHITE)
	set_white_px := render_center(ren, queue, out_tex, 0.048, blue_bg)
	testing.expect(t, set_white_px[0] > 180 && set_white_px[1] > 180 && set_white_px[2] > 180)

	lighting_2d_set_sprite_tint(direct, COLOR_CLEAR)
	direct_clear_px := render_center(ren, queue, out_tex, 0.056, blue_bg)
	testing.expect(t, direct_clear_px[0] < 5 && direct_clear_px[1] < 5 && direct_clear_px[2] > 240)

	lighting_2d_set_sprite_tint(direct, color_rgba(0.0, 0.0, 0.0, 0.02))
	dark_low_alpha_px := render_center(ren, queue, out_tex, 0.064, blue_bg)
	testing.expect(
		t,
		dark_low_alpha_px[0] < 5 && dark_low_alpha_px[1] < 5 && dark_low_alpha_px[2] > 235,
	)

	lighting_2d_set_sprite_tint(direct, color_rgba(1.0, 0.0, 0.0, 0.5))
	semi_red_px := render_center(ren, queue, out_tex, 0.072, blue_bg)
	testing.expect(
		t,
		semi_red_px[0] > 90 &&
		semi_red_px[0] < 170 &&
		semi_red_px[1] < 15 &&
		semi_red_px[2] > 90 &&
		semi_red_px[2] < 170,
	)
	testing.expectf(
		t,
		abs(int(pooled_semi_red_px[0]) - int(semi_red_px[0])) <= 2 &&
		abs(int(pooled_semi_red_px[1]) - int(semi_red_px[1])) <= 2 &&
		abs(int(pooled_semi_red_px[2]) - int(semi_red_px[2])) <= 2,
		"pooled semi-red %v did not match direct sprite %v",
		pooled_semi_red_px,
		semi_red_px,
	)

	// Default packed texture options (linear filtering, no mipmaps, 0.5 px inset) must not bleed
	// opaque normal-map pixels into transparent albedo edges under magnification or minification.
	node_remove_from_parent(direct)
	clear_albedo: [8 * 8 * 4]u8
	edge_sheet, edge_sub, edge_ok := lighting_2d_create_packed_texture(
		clear_albedo[:],
		normal_ref_px[:],
		8,
		8,
	)
	testing.expect(t, edge_ok)
	defer texture_destroy(&edge_sheet)
	defer texture_destroy(&edge_sub)

	edge_sp := sprite_create_texture_sized(edge_sub, COLOR_WHITE, {16, 16})
	defer node_destroy(&edge_sp)
	node_set_position(edge_sp, {32, 32})
	sprite_set_shader(edge_sp, lighting_2d_shader(l))
	lighting_2d_set_sprite_tint(edge_sp, COLOR_WHITE)
	node_add_child(sc, edge_sp)

	render_pixel :: proc(
		ren: Renderer,
		queue: ^MTL.CommandQueue,
		out_tex: ^MTL.Texture,
		t_sec: f64,
		x, y_up: int,
	) -> [4]u8 {
		renderer_update(ren, t_sec)
		out_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
		att := out_pass->colorAttachments()->objectAtIndexedSubscript(0)
		att->setTexture(out_tex)
		att->setLoadAction(.Clear)
		att->setStoreAction(.Store)
		att->setClearColor(MTL.ClearColor{0, 0, 0, 1})
		cmd := queue->commandBuffer()
		renderer_render(ren, Rect{0, 0, 64, 64}, cmd, out_pass)
		cmd->commit()
		cmd->waitUntilCompleted()
		px: [64 * 64 * 4]u8
		out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
		row := 63 - y_up
		ci := (row * 64 + x) * 4
		return {px[ci + 0], px[ci + 1], px[ci + 2], px[ci + 3]}
	}

	// 16x16 magnified sprite spans x in [24..39]; rightmost fragment must stay completely clear.
	mag_right := render_pixel(ren, queue, out_tex, 0.080, 39, 32)
	testing.expect(t, mag_right[0] < 5 && mag_right[1] < 5 && mag_right[2] < 5)

	// 4x4 minified sprite spans x in [30..33]; no mipmap bleed across the albedo/normal seam.
	sprite_set_size(edge_sp, {4, 4})
	min_right := render_pixel(ren, queue, out_tex, 0.088, 33, 32)
	testing.expect(t, min_right[0] < 5 && min_right[1] < 5 && min_right[2] < 5)

	// Straight semi-transparent albedo must be premultiplied for Lighting_2D even when
	// opts.premultiply is false (e.g. partial Texture_Options{filter = .Nearest} literals).
	node_remove_from_parent(edge_sp)
	semi_red_albedo: [8 * 8 * 4]u8
	for i in 0 ..< 8 * 8 {
		semi_red_albedo[i * 4 + 0] = 255
		semi_red_albedo[i * 4 + 1] = 0
		semi_red_albedo[i * 4 + 2] = 0
		semi_red_albedo[i * 4 + 3] = 128
	}
	no_premul_opts := Texture_Options {
		filter      = .Nearest,
		mipmaps     = false,
		flipped     = false,
		premultiply = false,
	}
	semi_sheet, semi_sub, semi_ok := lighting_2d_create_packed_texture(
		semi_red_albedo[:],
		normal_ref_px[:],
		8,
		8,
		no_premul_opts,
	)
	testing.expect(t, semi_ok)
	defer texture_destroy(&semi_sheet)
	defer texture_destroy(&semi_sub)

	semi_sp := sprite_create_texture_sized(semi_sub, COLOR_WHITE, {16, 16})
	defer node_destroy(&semi_sp)
	node_set_position(semi_sp, {32, 32})
	sprite_set_shader(semi_sp, lighting_2d_shader(l))
	lighting_2d_set_sprite_tint(semi_sp, COLOR_WHITE)
	node_add_child(sc, semi_sp)

	// Over black under unit light, half-transparent straight red {255,0,0,128} must contribute
	// ~128 red rather than saturating to ~255 from un-premultiplied division in the shader.
	semi_packed_px := render_pixel(ren, queue, out_tex, 0.096, 32, 32)
	testing.expectf(
		t,
		semi_packed_px[0] > 100 &&
		semi_packed_px[0] < 155 &&
		semi_packed_px[1] < 5 &&
		semi_packed_px[2] < 5,
		"expected half-red (~128,0,0) for straight semi-transparent packed albedo, got %v",
		semi_packed_px,
	)
}

@(test)
test_overlay_scissor_clipping_and_new_primitives_gpu :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Pixel-aligned scissor rects must not expand due to non-binary projection scale precision.
	proj_ov: Overlay
	overlay_set_bounds(&proj_ov, {0, 0, 100, 100})
	sr100, vis100 := overlay_scissor_to_metal(&proj_ov, {10, 10, 20, 20}, 100, 100)
	testing.expect(t, vis100)
	testing.expect_value(t, sr100, MTL.ScissorRect{x = 10, y = 70, width = 20, height = 20})

	overlay_set_bounds(&proj_ov, {0, 0, 300, 300})
	sr300, vis300 := overlay_scissor_to_metal(&proj_ov, {100, 100, 100, 100}, 300, 300)
	testing.expect(t, vis300)
	testing.expect_value(t, sr300, MTL.ScissorRect{x = 100, y = 100, width = 100, height = 100})

	// Genuine fractional coordinates still round outward conservatively.
	overlay_set_bounds(&proj_ov, {0, 0, 100, 100})
	sr_frac, vis_frac := overlay_scissor_to_metal(&proj_ov, {10.25, 10.25, 20.5, 20.5}, 100, 100)
	testing.expect(t, vis_frac)
	testing.expect_value(t, sr_frac, MTL.ScissorRect{x = 10, y = 69, width = 21, height = 21})

	// Invalid (NaN or non-positive) scissors must not allocate draw runs or exhaust OVERLAY_MAX_RUNS
	// and drop subsequent valid draws after overlay_clear_scissor.
	sc_verts: [1024]Overlay_Vertex
	sc_ov: Overlay
	sc_ov.vertices = sc_verts[:]
	overlay_set_bounds(&sc_ov, {0, 0, 100, 100})
	overlay_set_scissor(&sc_ov, {math.nan_f64(), 0, 10, 10})
	for _ in 0 ..< 200 {
		overlay_triangle(&sc_ov, {0, 0}, {10, 0}, {0, 10}, COLOR_RED)
	}
	overlay_set_scissor(&sc_ov, {0, 0, 0, 10})
	overlay_triangle(&sc_ov, {0, 0}, {10, 0}, {0, 10}, COLOR_RED)
	testing.expect_value(t, sc_ov.run_count, 0)
	testing.expect_value(t, sc_ov.vertex_count, 0)

	overlay_clear_scissor(&sc_ov)
	overlay_triangle(&sc_ov, {0, 0}, {10, 0}, {0, 10}, COLOR_GREEN)
	testing.expect_value(t, sc_ov.run_count, 1)
	testing.expect_value(t, sc_ov.vertex_count, 3)

	// Valid scissor rectangles wholly outside the active projection must also be rejected before
	// allocating draw runs so > OVERLAY_MAX_RUNS distinct offscreen clips cannot drop later draws.
	off_ov: Overlay
	off_ov.vertices = sc_verts[:]
	overlay_set_bounds(&off_ov, {0, 0, 100, 100})
	for i in 0 ..< 200 {
		off_rect: Rect
		switch i % 4 {
		case 0:
			off_rect = {-20 - f64(i), 10, 10, 10}
		case 1:
			off_rect = {100 + f64(i), 10, 10, 10}
		case 2:
			off_rect = {10, -20 - f64(i), 10, 10}
		case 3:
			off_rect = {10, 100 + f64(i), 10, 10}
		}
		overlay_set_scissor(&off_ov, off_rect)
		overlay_triangle(&off_ov, {0, 0}, {10, 0}, {0, 10}, COLOR_RED)
	}
	// Edge-touching scissors (zero intersection area) are also offscreen.
	overlay_set_scissor(&off_ov, {-10, 0, 10, 100})
	overlay_triangle(&off_ov, {0, 0}, {10, 0}, {0, 10}, COLOR_RED)
	testing.expect_value(t, off_ov.run_count, 0)
	testing.expect_value(t, off_ov.vertex_count, 0)

	overlay_clear_scissor(&off_ov)
	overlay_triangle(&off_ov, {0, 0}, {10, 0}, {0, 10}, COLOR_GREEN)
	testing.expect_value(t, off_ov.run_count, 1)
	testing.expect_value(t, off_ov.vertex_count, 3)

	// Partially overlapping scissors must still allocate a run and emit geometry.
	overlay_set_scissor(&off_ov, {-5, -5, 10, 10})
	overlay_triangle(&off_ov, {0, 0}, {10, 0}, {0, 10}, COLOR_BLUE)
	testing.expect_value(t, off_ov.run_count, 2)
	testing.expect_value(t, off_ov.vertex_count, 6)

	// Under a 45-degree rotated projection, a scissor projecting to a diamond centered at
	// (1.5, 1.5) in NDC with half-diagonals 0.7 overlaps the NDC AABB [0.8..2.2]^2 while lying
	// wholly outside [-1,1]^2 (x + y >= 2.3 > 2.0); it must not consume OVERLAY_MAX_RUNS.
	rot_ov: Overlay
	rot_ov.vertices = sc_verts[:]
	s45 := math.SQRT_TWO * 0.5
	rot_ov.proj_row0 = {s45, -s45, 0, 0}
	rot_ov.proj_row1 = {s45, s45, 0, 0}
	rot_ov.proj_valid = true
	diamond_cu := 1.5 / s45
	diamond_hw := 0.7 * s45
	for i in 0 ..< 200 {
		cu := diamond_cu + f64(i) * 0.001
		overlay_set_scissor(
			&rot_ov,
			{cu - diamond_hw, -diamond_hw, diamond_hw * 2, diamond_hw * 2},
		)
		overlay_triangle(&rot_ov, {0, 0}, {1, 0}, {0, 1}, COLOR_RED)
	}
	testing.expect_value(t, rot_ov.run_count, 0)
	testing.expect_value(t, rot_ov.vertex_count, 0)

	overlay_clear_scissor(&rot_ov)
	overlay_triangle(&rot_ov, {0, 0}, {1, 0}, {0, 1}, COLOR_GREEN)
	testing.expect_value(t, rot_ov.run_count, 1)
	testing.expect_value(t, rot_ov.vertex_count, 3)

	// A rotated diamond that genuinely intersects the viewport corner (center (0.9, 0.9),
	// half-diagonal 0.7 -> min x+y = 1.1 < 2.0) must still allocate a run.
	hit_cu := 0.9 / s45
	overlay_set_scissor(
		&rot_ov,
		{hit_cu - diamond_hw, -diamond_hw, diamond_hw * 2, diamond_hw * 2},
	)
	overlay_triangle(&rot_ov, {0, 0}, {1, 0}, {0, 1}, COLOR_BLUE)
	testing.expect_value(t, rot_ov.run_count, 2)
	testing.expect_value(t, rot_ov.vertex_count, 6)

	// With bounds {0, 0, 784, 784}, x=784 projects to 0.9999999999999998 in f64; edge-touching
	// scissors starting at x=784 must still be rejected before exhausting OVERLAY_MAX_RUNS.
	edge_ov: Overlay
	edge_ov.vertices = sc_verts[:]
	overlay_set_bounds(&edge_ov, {0, 0, 784, 784})
	for i in 0 ..< 200 {
		overlay_set_scissor(&edge_ov, {784, 0, 10 + f64(i), 100})
		overlay_triangle(&edge_ov, {0, 0}, {100, 0}, {0, 100}, COLOR_RED)
	}
	testing.expect_value(t, edge_ov.run_count, 0)
	testing.expect_value(t, edge_ov.vertex_count, 0)

	overlay_clear_scissor(&edge_ov)
	overlay_triangle(&edge_ov, {0, 0}, {100, 0}, {0, 100}, COLOR_GREEN)
	testing.expect_value(t, edge_ov.run_count, 1)
	testing.expect_value(t, edge_ov.vertex_count, 3)

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	ov, ov_ok := overlay_create(device, .RGBA8Unorm, 4096)
	testing.expect(t, ov_ok)
	defer overlay_destroy(&ov)

	out_desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA8Unorm,
		64,
		64,
		false,
	)
	out_desc->setUsage({.RenderTarget, .ShaderRead})
	out_desc->setStorageMode(.Shared)
	out_tex := device->newTextureWithDescriptor(out_desc)
	testing.expect(t, out_tex != nil)
	defer out_tex->release()

	// Clear texture to black first.
	clear_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := clear_pass->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(out_tex)
	att->setLoadAction(.Clear)
	att->setStoreAction(.Store)
	att->setClearColor(MTL.ClearColor{0, 0, 0, 1})

	cmd := queue->commandBuffer()
	testing.expect(t, cmd != nil)
	enc := cmd->renderCommandEncoderWithDescriptor(clear_pass)
	enc->endEncoding()

	overlay_begin(ov, {64, 64})
	// 1. Scissored red full-screen rect: must appear ONLY inside [16..48] x [16..48].
	overlay_set_scissor(ov, {16, 16, 32, 32})
	overlay_rect(ov, {0, 0, 64, 64}, COLOR_RED)
	// Off-screen scissor must skip safely without Metal validation failure.
	overlay_set_scissor(ov, {200, 200, 32, 32})
	overlay_rect(ov, {0, 0, 64, 64}, COLOR_BLUE)
	// 2. Unscissored green arc in quadrant 1 (0..PI/2) centered at (32, 32), radius 20..26.
	overlay_clear_scissor(ov)
	overlay_arc(ov, {32, 32}, 20, 26, 0, math.PI * 0.5, COLOR_GREEN, 32)
	// 3. Tapered gradient ribbon along top strip (y = 58), blending blue -> yellow with round caps.
	pts := [3]Vec2{{6, 58}, {32, 58}, {58, 58}}
	overlay_ribbon_tapered(ov, pts[:], 8, 4, COLOR_BLUE, COLOR_YELLOW, true)
	// 4. Ellipse and rounded rect smoke checks (exercise vertex emission + valid GPU draw).
	overlay_ellipse(ov, {10, 10}, 5, 3, COLOR_CYAN, 16)
	overlay_rounded_rect(ov, {48, 4, 12, 12}, 4, COLOR_MAGENTA, 4)

	testing.expect(t, overlay_encode(ov, cmd, out_tex))
	cmd->commit()
	cmd->waitUntilCompleted()

	px: [64 * 64 * 4]u8
	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)

	at_yup :: proc(px: []u8, x, y_up: int) -> [4]u8 {
		row := 63 - y_up
		i := (row * 64 + x) * 4
		return {px[i + 0], px[i + 1], px[i + 2], px[i + 3]}
	}

	// Inside scissor -> red; outside scissor at (2, 32) -> black.
	inside := at_yup(px[:], 32, 32)
	outside := at_yup(px[:], 2, 32)
	testing.expect(t, inside[0] > 220 && inside[1] < 15 && inside[2] < 15)
	testing.expect(t, outside[0] < 10 && outside[1] < 10 && outside[2] < 10)

	// Quadrant 1 of arc (45 deg at r=23 -> x=48, y=48) is green; opposite quadrant (16, 16 -> outside arc) is not green.
	arc_hit := at_yup(px[:], 48, 48)
	arc_miss := at_yup(px[:], 16, 16)
	testing.expect(t, arc_hit[1] > 220)
	testing.expect(t, arc_miss[1] < 20)

	// Tapered ribbon gradient: left end (10, 58) is blue, right end (54, 58) is yellow.
	rib_start := at_yup(px[:], 10, 58)
	rib_end := at_yup(px[:], 54, 58)
	testing.expect(t, rib_start[2] > 180 && rib_start[0] < 80)
	testing.expect(t, rib_end[0] > 180 && rib_end[1] > 180 && rib_end[2] < 80)

	// Ellipse centered at (10, 10) with rx=5, ry=3 is cyan inside its horizontal span and
	// black outside its curved boundary (including inside its bounding-box corner at (14, 12)).
	ell_center := at_yup(px[:], 10, 10)
	ell_horiz := at_yup(px[:], 13, 10)
	ell_above := at_yup(px[:], 10, 14)
	ell_corner := at_yup(px[:], 14, 12)
	testing.expect(t, ell_center[0] < 15 && ell_center[1] > 200 && ell_center[2] > 200)
	testing.expect(t, ell_horiz[0] < 15 && ell_horiz[1] > 200 && ell_horiz[2] > 200)
	testing.expect(t, ell_above[0] < 10 && ell_above[1] < 10 && ell_above[2] < 10)
	testing.expect(t, ell_corner[0] < 10 && ell_corner[1] < 10 && ell_corner[2] < 10)

	// Rounded rect center (54, 10) is magenta, while clipped corner (48, 4) remains black.
	rr_center := at_yup(px[:], 54, 10)
	rr_corner := at_yup(px[:], 48, 4)
	testing.expect(t, rr_center[0] > 200 && rr_center[2] > 200)
	testing.expect(t, rr_corner[0] < 10 && rr_corner[2] < 10)

	// 5. Rounded ribbon caps must emit outward semicircles without double-blending over the body.
	cmd2 := queue->commandBuffer()
	testing.expect(t, cmd2 != nil)
	enc2 := cmd2->renderCommandEncoderWithDescriptor(clear_pass)
	enc2->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	cap_pts := [2]Vec2{{16, 32}, {48, 32}}
	half_white := color_rgba(1, 1, 1, 0.5)
	overlay_ribbon_tapered(ov, cap_pts[:], 16, 16, half_white, half_white, round_caps = true)
	testing.expect(t, overlay_encode(ov, cmd2, out_tex))
	cmd2->commit()
	cmd2->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	body_mid := at_yup(px[:], 32, 32)
	near_start := at_yup(px[:], 18, 32)
	near_end := at_yup(px[:], 46, 32)
	cap_start := at_yup(px[:], 11, 32)
	cap_end := at_yup(px[:], 53, 32)
	outside_left := at_yup(px[:], 4, 32)
	outside_right := at_yup(px[:], 60, 32)

	testing.expect(t, body_mid[0] >= 122 && body_mid[0] <= 134)
	testing.expect(t, near_start[0] >= 122 && near_start[0] <= 134)
	testing.expect(t, near_end[0] >= 122 && near_end[0] <= 134)
	testing.expect(t, cap_start[0] >= 122 && cap_start[0] <= 134)
	testing.expect(t, cap_end[0] >= 122 && cap_end[0] <= 134)
	testing.expect(t, outside_left[0] < 5 && outside_right[0] < 5)

	// 5b. Short right-angle turn at 50% opacity must neither double-blend on the inside nor
	// leave a gap at the outside corner.
	cmd2b := queue->commandBuffer()
	testing.expect(t, cmd2b != nil)
	enc2b := cmd2b->renderCommandEncoderWithDescriptor(clear_pass)
	enc2b->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	turn_pts := [3]Vec2{{32, 52}, {32, 32}, {35, 32}}
	overlay_ribbon_tapered(ov, turn_pts[:], 8, 8, half_white, half_white, round_caps = false)
	testing.expect(t, overlay_encode(ov, cmd2b, out_tex))
	cmd2b->commit()
	cmd2b->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	turn_leg := at_yup(px[:], 32, 42)
	turn_inside := at_yup(px[:], 34, 34)
	turn_bevel := at_yup(px[:], 31, 31)
	turn_stub := at_yup(px[:], 33, 30)
	turn_miss := at_yup(px[:], 24, 24)
	testing.expect(t, turn_leg[0] >= 122 && turn_leg[0] <= 134)
	testing.expect(t, turn_inside[0] >= 122 && turn_inside[0] <= 134)
	testing.expect(t, turn_bevel[0] >= 122 && turn_bevel[0] <= 134)
	testing.expect(t, turn_stub[0] >= 122 && turn_stub[0] <= 134)
	testing.expect(t, turn_miss[0] < 5)

	// 5c. Reverse direction (short incoming -> long outgoing) must keep full width on both
	// sides of the long outgoing leg above the join while still avoiding overlap inside the join.
	cmd2c := queue->commandBuffer()
	testing.expect(t, cmd2c != nil)
	enc2c := cmd2c->renderCommandEncoderWithDescriptor(clear_pass)
	enc2c->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	rev_turn_pts := [3]Vec2{{30, 32}, {32, 32}, {32, 52}}
	overlay_ribbon_tapered(ov, rev_turn_pts[:], 8, 8, half_white, half_white, round_caps = false)
	testing.expect(t, overlay_encode(ov, cmd2c, out_tex))
	cmd2c->commit()
	cmd2c->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	rev_leg_left := at_yup(px[:], 30, 44)
	rev_leg_right := at_yup(px[:], 34, 44)
	rev_inside := at_yup(px[:], 31, 34)
	rev_bevel := at_yup(px[:], 33, 31)
	rev_miss := at_yup(px[:], 24, 24)
	testing.expect(t, rev_leg_left[0] >= 122 && rev_leg_left[0] <= 134)
	testing.expect(t, rev_leg_right[0] >= 122 && rev_leg_right[0] <= 134)
	testing.expect(t, rev_inside[0] >= 122 && rev_inside[0] <= 134)
	testing.expect(t, rev_bevel[0] >= 122 && rev_bevel[0] <= 134)
	testing.expect(t, rev_miss[0] < 5)

	// 5d. Round caps on short turns must be clipped against the adjacent leg so neither the
	// end cap at (35,34) nor the start cap at (29,34) double-blends over the incoming/outgoing leg.
	cmd2d := queue->commandBuffer()
	testing.expect(t, cmd2d != nil)
	enc2d := cmd2d->renderCommandEncoderWithDescriptor(clear_pass)
	enc2d->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, turn_pts[:], 8, 8, half_white, half_white, round_caps = true)
	testing.expect(t, overlay_encode(ov, cmd2d, out_tex))
	cmd2d->commit()
	cmd2d->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	end_cap_overlap := at_yup(px[:], 35, 34)
	end_cap_outer := at_yup(px[:], 37, 32)
	testing.expect(t, end_cap_overlap[0] >= 122 && end_cap_overlap[0] <= 134)
	testing.expect(t, end_cap_outer[0] >= 122 && end_cap_outer[0] <= 134)

	cmd2e := queue->commandBuffer()
	testing.expect(t, cmd2e != nil)
	enc2e := cmd2e->renderCommandEncoderWithDescriptor(clear_pass)
	enc2e->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, rev_turn_pts[:], 8, 8, half_white, half_white, round_caps = true)
	testing.expect(t, overlay_encode(ov, cmd2e, out_tex))
	cmd2e->commit()
	cmd2e->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	start_cap_overlap := at_yup(px[:], 29, 34)
	start_cap_outer := at_yup(px[:], 27, 32)
	testing.expect(t, start_cap_overlap[0] >= 122 && start_cap_overlap[0] <= 134)
	testing.expect(t, start_cap_outer[0] >= 122 && start_cap_outer[0] <= 134)

	// 5e. When both legs are short, the start and end round caps overlap outside both segment
	// quads (e.g. at pixel (29,35)) and must not double-blend in either traversal order.
	both_short_pts := [3]Vec2{{30, 32}, {32, 32}, {32, 34}}
	cmd2f := queue->commandBuffer()
	testing.expect(t, cmd2f != nil)
	enc2f := cmd2f->renderCommandEncoderWithDescriptor(clear_pass)
	enc2f->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, both_short_pts[:], 8, 8, half_white, half_white, round_caps = true)
	testing.expect(t, overlay_encode(ov, cmd2f, out_tex))
	cmd2f->commit()
	cmd2f->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	caps_overlap := at_yup(px[:], 29, 35)
	caps_start_outer := at_yup(px[:], 27, 32)
	caps_end_outer := at_yup(px[:], 32, 36)
	caps_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > caps_max {
				caps_max = v
			}
		}
	}
	testing.expectf(
		t,
		caps_overlap[0] >= 122 && caps_overlap[0] <= 134,
		"overlapping caps double-blended at (29,35): got %d",
		caps_overlap[0],
	)
	testing.expectf(t, caps_max <= 134, "short-legs ribbon double-blended: max=%d", caps_max)
	testing.expect(t, caps_start_outer[0] >= 122 && caps_start_outer[0] <= 134)
	testing.expect(t, caps_end_outer[0] >= 122 && caps_end_outer[0] <= 134)

	rev_both_short_pts := [3]Vec2{{32, 34}, {32, 32}, {30, 32}}
	cmd2g := queue->commandBuffer()
	testing.expect(t, cmd2g != nil)
	enc2g := cmd2g->renderCommandEncoderWithDescriptor(clear_pass)
	enc2g->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(
		ov,
		rev_both_short_pts[:],
		8,
		8,
		half_white,
		half_white,
		round_caps = true,
	)
	testing.expect(t, overlay_encode(ov, cmd2g, out_tex))
	cmd2g->commit()
	cmd2g->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	rev_caps_overlap := at_yup(px[:], 29, 35)
	rev_caps_start_outer := at_yup(px[:], 32, 36)
	rev_caps_end_outer := at_yup(px[:], 27, 32)
	rev_caps_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > rev_caps_max {
				rev_caps_max = v
			}
		}
	}
	testing.expectf(
		t,
		rev_caps_overlap[0] >= 122 && rev_caps_overlap[0] <= 134,
		"reversed overlapping caps double-blended at (29,35): got %d",
		rev_caps_overlap[0],
	)
	testing.expectf(
		t,
		rev_caps_max <= 134,
		"reversed short-legs ribbon double-blended: max=%d",
		rev_caps_max,
	)
	testing.expect(t, rev_caps_start_outer[0] >= 122 && rev_caps_start_outer[0] <= 134)
	testing.expect(t, rev_caps_end_outer[0] >= 122 && rev_caps_end_outer[0] <= 134)

	// 5f. Wide joins where an adjacent cross-section endpoint crosses the bisector line must
	// split rather than double-blend (e.g. (22,25)->(37,25)->(37,50), width 40, pixel (22,40)).
	wide_join_pts := [3]Vec2{{22, 25}, {37, 25}, {37, 50}}
	cmd2h := queue->commandBuffer()
	testing.expect(t, cmd2h != nil)
	enc2h := cmd2h->renderCommandEncoderWithDescriptor(clear_pass)
	enc2h->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(
		ov,
		wide_join_pts[:],
		40,
		40,
		half_white,
		half_white,
		round_caps = false,
	)
	testing.expect(t, overlay_encode(ov, cmd2h, out_tex))
	cmd2h->commit()
	cmd2h->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	wide_overlap := at_yup(px[:], 22, 40)
	wide_in_leg := at_yup(px[:], 24, 15)
	wide_out_leg := at_yup(px[:], 37, 48)
	wide_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > wide_max {
				wide_max = v
			}
		}
	}
	testing.expectf(
		t,
		wide_overlap[0] >= 122 && wide_overlap[0] <= 134,
		"wide join double-blended at (22,40): got %d",
		wide_overlap[0],
	)
	testing.expectf(t, wide_max <= 134, "wide join ribbon double-blended: max=%d", wide_max)
	testing.expect(t, wide_in_leg[0] >= 122 && wide_in_leg[0] <= 134)
	testing.expect(t, wide_out_leg[0] >= 122 && wide_out_leg[0] <= 134)

	rev_wide_join_pts := [3]Vec2{{37, 50}, {37, 25}, {22, 25}}
	cmd2i := queue->commandBuffer()
	testing.expect(t, cmd2i != nil)
	enc2i := cmd2i->renderCommandEncoderWithDescriptor(clear_pass)
	enc2i->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(
		ov,
		rev_wide_join_pts[:],
		40,
		40,
		half_white,
		half_white,
		round_caps = false,
	)
	testing.expect(t, overlay_encode(ov, cmd2i, out_tex))
	cmd2i->commit()
	cmd2i->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	rev_wide_overlap := at_yup(px[:], 22, 40)
	rev_wide_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > rev_wide_max {
				rev_wide_max = v
			}
		}
	}
	testing.expectf(
		t,
		rev_wide_overlap[0] >= 122 && rev_wide_overlap[0] <= 134,
		"reversed wide join double-blended at (22,40): got %d",
		rev_wide_overlap[0],
	)
	testing.expectf(
		t,
		rev_wide_max <= 134,
		"reversed wide join ribbon double-blended: max=%d",
		rev_wide_max,
	)

	// 5g. Consecutive bisector joins on a 4-point path must reject a second bisector when either
	// endpoint crosses the previous join line, and must not double-blend over the prior segment.
	four_pts := [4]Vec2{{8, 44}, {28, 44}, {28, 31}, {8, 11}}
	cmd2j := queue->commandBuffer()
	testing.expect(t, cmd2j != nil)
	enc2j := cmd2j->renderCommandEncoderWithDescriptor(clear_pass)
	enc2j->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, four_pts[:], 24, 24, half_white, half_white, round_caps = false)
	testing.expect(t, overlay_encode(ov, cmd2j, out_tex))
	cmd2j->commit()
	cmd2j->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	four_p1 := at_yup(px[:], 17, 35)
	four_p2 := at_yup(px[:], 18, 35)
	four_leg0 := at_yup(px[:], 10, 44)
	four_leg2 := at_yup(px[:], 12, 15)
	four_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > four_max {
				four_max = v
			}
		}
	}
	testing.expectf(
		t,
		four_p1[0] >= 122 && four_p1[0] <= 134,
		"4-point ribbon double-blended at (17,35): got %d",
		four_p1[0],
	)
	testing.expectf(
		t,
		four_p2[0] >= 122 && four_p2[0] <= 134,
		"4-point ribbon double-blended at (18,35): got %d",
		four_p2[0],
	)
	testing.expectf(t, four_max <= 134, "4-point ribbon double-blended: max=%d", four_max)
	testing.expect(t, four_leg0[0] >= 122 && four_leg0[0] <= 134)
	testing.expect(t, four_leg2[0] >= 122 && four_leg2[0] <= 134)

	rev_four_pts := [4]Vec2{{8, 11}, {28, 31}, {28, 44}, {8, 44}}
	cmd2k := queue->commandBuffer()
	testing.expect(t, cmd2k != nil)
	enc2k := cmd2k->renderCommandEncoderWithDescriptor(clear_pass)
	enc2k->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, rev_four_pts[:], 24, 24, half_white, half_white, round_caps = false)
	testing.expect(t, overlay_encode(ov, cmd2k, out_tex))
	cmd2k->commit()
	cmd2k->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	rev_four_p1 := at_yup(px[:], 17, 35)
	rev_four_p2 := at_yup(px[:], 18, 35)
	rev_four_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > rev_four_max {
				rev_four_max = v
			}
		}
	}
	testing.expectf(
		t,
		rev_four_p1[0] >= 122 && rev_four_p1[0] <= 134,
		"reversed 4-point ribbon double-blended at (17,35): got %d",
		rev_four_p1[0],
	)
	testing.expectf(
		t,
		rev_four_p2[0] >= 122 && rev_four_p2[0] <= 134,
		"reversed 4-point ribbon double-blended at (18,35): got %d",
		rev_four_p2[0],
	)
	testing.expectf(
		t,
		rev_four_max <= 134,
		"reversed 4-point ribbon double-blended: max=%d",
		rev_four_max,
	)

	// 5h. Round caps on a tight U-turn must also clip against the leg two segments away so
	// neither end cap nor start cap double-blends over an earlier/later leg (pixel (12,11)).
	uturn_pts := [4]Vec2{{10, 10}, {20, 10}, {20, 12}, {14, 12}}
	cmd2l := queue->commandBuffer()
	testing.expect(t, cmd2l != nil)
	enc2l := cmd2l->renderCommandEncoderWithDescriptor(clear_pass)
	enc2l->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, uturn_pts[:], 10, 10, half_white, half_white, round_caps = true)
	testing.expect(t, overlay_encode(ov, cmd2l, out_tex))
	cmd2l->commit()
	cmd2l->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	uturn_overlap := at_yup(px[:], 12, 11)
	uturn_start_cap := at_yup(px[:], 7, 10)
	uturn_end_cap := at_yup(px[:], 11, 15)
	uturn_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > uturn_max {
				uturn_max = v
			}
		}
	}
	testing.expectf(
		t,
		uturn_overlap[0] >= 122 && uturn_overlap[0] <= 134,
		"U-turn cap double-blended at (12,11): got %d",
		uturn_overlap[0],
	)
	testing.expectf(t, uturn_max <= 134, "U-turn ribbon double-blended: max=%d", uturn_max)
	testing.expect(t, uturn_start_cap[0] >= 122 && uturn_start_cap[0] <= 134)
	testing.expect(t, uturn_end_cap[0] >= 122 && uturn_end_cap[0] <= 134)

	rev_uturn_pts := [4]Vec2{{14, 12}, {20, 12}, {20, 10}, {10, 10}}
	cmd2m := queue->commandBuffer()
	testing.expect(t, cmd2m != nil)
	enc2m := cmd2m->renderCommandEncoderWithDescriptor(clear_pass)
	enc2m->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, rev_uturn_pts[:], 10, 10, half_white, half_white, round_caps = true)
	testing.expect(t, overlay_encode(ov, cmd2m, out_tex))
	cmd2m->commit()
	cmd2m->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	rev_uturn_overlap := at_yup(px[:], 12, 11)
	rev_uturn_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > rev_uturn_max {
				rev_uturn_max = v
			}
		}
	}
	testing.expectf(
		t,
		rev_uturn_overlap[0] >= 122 && rev_uturn_overlap[0] <= 134,
		"reversed U-turn cap double-blended at (12,11): got %d",
		rev_uturn_overlap[0],
	)
	testing.expectf(
		t,
		rev_uturn_max <= 134,
		"reversed U-turn ribbon double-blended: max=%d",
		rev_uturn_max,
	)

	// 5i. Split clipping must persist across short collinear segments until the outgoing ribbon
	// clears the incoming leg (e.g. (10,10)->(30,10)->(30,12)->(30,30), width 10, pixel (27,13)).
	collinear_pts := [4]Vec2{{10, 10}, {30, 10}, {30, 12}, {30, 30}}
	cmd2n := queue->commandBuffer()
	testing.expect(t, cmd2n != nil)
	enc2n := cmd2n->renderCommandEncoderWithDescriptor(clear_pass)
	enc2n->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(
		ov,
		collinear_pts[:],
		10,
		10,
		half_white,
		half_white,
		round_caps = false,
	)
	testing.expect(t, overlay_encode(ov, cmd2n, out_tex))
	cmd2n->commit()
	cmd2n->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	col_overlap := at_yup(px[:], 27, 13)
	col_out_left := at_yup(px[:], 27, 24)
	col_out_right := at_yup(px[:], 33, 24)
	col_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > col_max {
				col_max = v
			}
		}
	}
	testing.expectf(
		t,
		col_overlap[0] >= 122 && col_overlap[0] <= 134,
		"collinear split double-blended at (27,13): got %d",
		col_overlap[0],
	)
	testing.expectf(t, col_max <= 134, "collinear split ribbon double-blended: max=%d", col_max)
	testing.expect(t, col_out_left[0] >= 122 && col_out_left[0] <= 134)
	testing.expect(t, col_out_right[0] >= 122 && col_out_right[0] <= 134)

	rev_collinear_pts := [4]Vec2{{30, 30}, {30, 12}, {30, 10}, {10, 10}}
	cmd2o := queue->commandBuffer()
	testing.expect(t, cmd2o != nil)
	enc2o := cmd2o->renderCommandEncoderWithDescriptor(clear_pass)
	enc2o->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(
		ov,
		rev_collinear_pts[:],
		10,
		10,
		half_white,
		half_white,
		round_caps = false,
	)
	testing.expect(t, overlay_encode(ov, cmd2o, out_tex))
	cmd2o->commit()
	cmd2o->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	rev_col_overlap := at_yup(px[:], 27, 13)
	rev_col_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > rev_col_max {
				rev_col_max = v
			}
		}
	}
	testing.expectf(
		t,
		rev_col_overlap[0] >= 122 && rev_col_overlap[0] <= 134,
		"reversed collinear split double-blended at (27,13): got %d",
		rev_col_overlap[0],
	)
	testing.expectf(
		t,
		rev_col_max <= 134,
		"reversed collinear split ribbon double-blended: max=%d",
		rev_col_max,
	)

	// 5j. Densely subdivided incoming legs (>3 quads before a split) must still clip the outgoing
	// leg cleanly in both directions (pixel (26,13)).
	dense_in_pts := [6]Vec2{{10, 10}, {27, 10}, {28, 10}, {29, 10}, {30, 10}, {30, 30}}
	rev_dense_in_pts := [6]Vec2{{30, 30}, {30, 10}, {29, 10}, {28, 10}, {27, 10}, {10, 10}}
	dense_in_cases := [2][]Vec2{dense_in_pts[:], rev_dense_in_pts[:]}
	for pts, ci in dense_in_cases {
		cmd_di := queue->commandBuffer()
		testing.expect(t, cmd_di != nil)
		enc_di := cmd_di->renderCommandEncoderWithDescriptor(clear_pass)
		enc_di->endEncoding()

		overlay_begin(ov, {64, 64})
		overlay_set_blend_mode(ov, .Alpha)
		overlay_ribbon_tapered(ov, pts, 10, 10, half_white, half_white, round_caps = false)
		testing.expect(t, overlay_encode(ov, cmd_di, out_tex))
		cmd_di->commit()
		cmd_di->waitUntilCompleted()

		out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
		p_ov := at_yup(px[:], 26, 13)
		p_max: u8 = 0
		for y in 0 ..< 64 {
			for x in 0 ..< 64 {
				v := at_yup(px[:], x, y)[0]
				if v > p_max {
					p_max = v
				}
			}
		}
		testing.expectf(
			t,
			p_ov[0] >= 122 && p_ov[0] <= 134,
			"dense incoming leg[%d] double-blended at (26,13): got %d",
			ci,
			p_ov[0],
		)
		testing.expectf(
			t,
			p_max <= 134,
			"dense incoming leg[%d] double-blended: max=%d",
			ci,
			p_max,
		)
	}

	// 5k. Round caps must clip against all intersecting nearby segments, not just the 2 nearest
	// quads (pixel (28,35) in both directions).
	dense_cap_pts := [5]Vec2{{30, 32}, {32, 32}, {32, 33}, {32, 34}, {32, 50}}
	rev_dense_cap_pts := [5]Vec2{{32, 50}, {32, 34}, {32, 33}, {32, 32}, {30, 32}}
	dense_cap_cases := [2][]Vec2{dense_cap_pts[:], rev_dense_cap_pts[:]}
	for pts, ci in dense_cap_cases {
		cmd_dc := queue->commandBuffer()
		testing.expect(t, cmd_dc != nil)
		enc_dc := cmd_dc->renderCommandEncoderWithDescriptor(clear_pass)
		enc_dc->endEncoding()

		overlay_begin(ov, {64, 64})
		overlay_set_blend_mode(ov, .Alpha)
		overlay_ribbon_tapered(ov, pts, 10, 10, half_white, half_white, round_caps = true)
		testing.expect(t, overlay_encode(ov, cmd_dc, out_tex))
		cmd_dc->commit()
		cmd_dc->waitUntilCompleted()

		out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
		p_ov := at_yup(px[:], 28, 35)
		p_cap := at_yup(px[:], 26, 32)
		p_max: u8 = 0
		for y in 0 ..< 64 {
			for x in 0 ..< 64 {
				v := at_yup(px[:], x, y)[0]
				if v > p_max {
					p_max = v
				}
			}
		}
		testing.expectf(
			t,
			p_ov[0] >= 122 && p_ov[0] <= 134,
			"dense cap[%d] double-blended at (28,35): got %d",
			ci,
			p_ov[0],
		)
		testing.expectf(t, p_max <= 134, "dense cap[%d] double-blended: max=%d", ci, p_max)
		testing.expect(t, p_cap[0] >= 122 && p_cap[0] <= 134)
	}

	// 5l. Split-turn bevel triangles must clip against earlier segments and be included when
	// clipping later segments and caps (e.g. (10,10)->(30,10)->(30,12)->(50,12), width 10).
	bevel_s_pts := [4]Vec2{{10, 10}, {30, 10}, {30, 12}, {50, 12}}
	rev_bevel_s_pts := [4]Vec2{{50, 12}, {30, 12}, {30, 10}, {10, 10}}
	bevel_s_cases := [2][]Vec2{bevel_s_pts[:], rev_bevel_s_pts[:]}
	for pts, ci in bevel_s_cases {
		cmd_bs := queue->commandBuffer()
		testing.expect(t, cmd_bs != nil)
		enc_bs := cmd_bs->renderCommandEncoderWithDescriptor(clear_pass)
		enc_bs->endEncoding()

		overlay_begin(ov, {64, 64})
		overlay_set_blend_mode(ov, .Alpha)
		overlay_ribbon_tapered(ov, pts, 10, 10, half_white, half_white, round_caps = false)
		testing.expect(t, overlay_encode(ov, cmd_bs, out_tex))
		cmd_bs->commit()
		cmd_bs->waitUntilCompleted()

		out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
		p_b1 := at_yup(px[:], 31, 9)
		p_b2 := at_yup(px[:], 28, 13)
		p_max: u8 = 0
		for y in 0 ..< 64 {
			for x in 0 ..< 64 {
				v := at_yup(px[:], x, y)[0]
				if v > p_max {
					p_max = v
				}
			}
		}
		testing.expectf(
			t,
			p_b1[0] >= 122 && p_b1[0] <= 134,
			"bevel S-turn[%d] double-blended at (31,9): got %d",
			ci,
			p_b1[0],
		)
		testing.expectf(
			t,
			p_b2[0] >= 122 && p_b2[0] <= 134,
			"bevel S-turn[%d] double-blended at (28,13): got %d",
			ci,
			p_b2[0],
		)
		testing.expectf(t, p_max <= 134, "bevel S-turn[%d] double-blended: max=%d", ci, p_max)
	}

	// 5m. Near-reversals (including long legs with tiny angle deviation like 1000 px / 1 px)
	// must keep overlap clipping active rather than resetting clip_floor (pixel (30,10)).
	near_rev_pts := [3]Vec2{{10, 10}, {50, 10}, {10, 11}}
	rev_near_rev_pts := [3]Vec2{{10, 11}, {50, 10}, {10, 10}}
	long_near_rev_pts := [3]Vec2{{10, 10}, {1010, 10}, {10, 11}}
	rev_long_near_rev_pts := [3]Vec2{{10, 11}, {1010, 10}, {10, 10}}
	near_rev_cases := [4][]Vec2 {
		near_rev_pts[:],
		rev_near_rev_pts[:],
		long_near_rev_pts[:],
		rev_long_near_rev_pts[:],
	}
	for pts, ci in near_rev_cases {
		cmd_nr := queue->commandBuffer()
		testing.expect(t, cmd_nr != nil)
		enc_nr := cmd_nr->renderCommandEncoderWithDescriptor(clear_pass)
		enc_nr->endEncoding()

		overlay_begin(ov, {64, 64})
		overlay_set_blend_mode(ov, .Alpha)
		overlay_ribbon_tapered(ov, pts, 8, 8, half_white, half_white, round_caps = false)
		testing.expect(t, overlay_encode(ov, cmd_nr, out_tex))
		cmd_nr->commit()
		cmd_nr->waitUntilCompleted()

		out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
		p_ov := at_yup(px[:], 30, 10)
		p_max: u8 = 0
		for y in 0 ..< 64 {
			for x in 0 ..< 64 {
				v := at_yup(px[:], x, y)[0]
				if v > p_max {
					p_max = v
				}
			}
		}
		testing.expectf(
			t,
			p_ov[0] >= 122 && p_ov[0] <= 134,
			"near-reversal[%d] double-blended at (30,10): got %d",
			ci,
			p_ov[0],
		)
		testing.expectf(t, p_max <= 134, "near-reversal[%d] double-blended: max=%d", ci, p_max)
	}

	// 5n. An exact foldback must exempt only the retraced segment while preserving earlier
	// geometry so a subsequent leg crossing an earlier segment near (36,16) does not double-blend.
	post_rev_pts := [5]Vec2{{4, 16}, {48, 16}, {48, 56}, {48, 36}, {28, 2}}
	cmd_pr := queue->commandBuffer()
	testing.expect(t, cmd_pr != nil)
	enc_pr := cmd_pr->renderCommandEncoderWithDescriptor(clear_pass)
	enc_pr->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, post_rev_pts[:], 8, 8, half_white, half_white, round_caps = false)
	testing.expect(t, overlay_encode(ov, cmd_pr, out_tex))
	cmd_pr->commit()
	cmd_pr->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	pr_cross := at_yup(px[:], 36, 16)
	pr_cross_max: u8 = 0
	for y in 0 ..< 32 {
		for x in 0 ..< 42 {
			v := at_yup(px[:], x, y)[0]
			if v > pr_cross_max {
				pr_cross_max = v
			}
		}
	}
	testing.expectf(
		t,
		pr_cross[0] >= 122 && pr_cross[0] <= 134,
		"post-reversal crossing double-blended at (36,16): got %d",
		pr_cross[0],
	)
	testing.expectf(
		t,
		pr_cross_max <= 134,
		"post-reversal crossing region double-blended: max=%d",
		pr_cross_max,
	)

	// 5o. When a segment is fully clipped by earlier geometry (S4 inside S0) and skipped from
	// indexing, the next segment (S5) must still clip against the prior indexed segment (S3)
	// rather than falsely exempting it as adjacent (crossing at (22,29)).
	skip_adj_pts := [7]Vec2{{10, 20}, {50, 20}, {50, 44}, {22, 44}, {22, 20}, {36, 20}, {12, 36}}
	cmd_sa := queue->commandBuffer()
	testing.expect(t, cmd_sa != nil)
	enc_sa := cmd_sa->renderCommandEncoderWithDescriptor(clear_pass)
	enc_sa->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, skip_adj_pts[:], 8, 8, half_white, half_white, round_caps = false)
	testing.expect(t, overlay_encode(ov, cmd_sa, out_tex))
	cmd_sa->commit()
	cmd_sa->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	sa_cross := at_yup(px[:], 22, 29)
	sa_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > sa_max {
				sa_max = v
			}
		}
	}
	testing.expectf(
		t,
		sa_cross[0] >= 122 && sa_cross[0] <= 134,
		"post-clipped crossing double-blended at (22,29): got %d",
		sa_cross[0],
	)
	testing.expectf(t, sa_max <= 134, "post-clipped crossing frame double-blended: max=%d", sa_max)

	// 5p. Retracing a collinear-subdivided leg (10,20)->(26,20)->(42,20)->(10,20) must apply one
	// consistent clipping policy on both sides of the collinear sample (no bright seam on x=26..42).
	retrace_pts := [4]Vec2{{10, 20}, {26, 20}, {42, 20}, {10, 20}}
	cmd_rt := queue->commandBuffer()
	testing.expect(t, cmd_rt != nil)
	enc_rt := cmd_rt->renderCommandEncoderWithDescriptor(clear_pass)
	enc_rt->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, retrace_pts[:], 8, 8, half_white, half_white, round_caps = false)
	testing.expect(t, overlay_encode(ov, cmd_rt, out_tex))
	cmd_rt->commit()
	cmd_rt->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	rt_left := at_yup(px[:], 18, 20)
	rt_right := at_yup(px[:], 34, 20)
	rt_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > rt_max {
				rt_max = v
			}
		}
	}
	testing.expectf(
		t,
		rt_left[0] >= 122 && rt_left[0] <= 134,
		"retraced ribbon left side (18,20) wrong opacity: got %d",
		rt_left[0],
	)
	testing.expectf(
		t,
		rt_right[0] >= 122 && rt_right[0] <= 134,
		"retraced ribbon right side (34,20) double-blended: got %d",
		rt_right[0],
	)
	testing.expectf(t, rt_max <= 134, "retraced ribbon double-blended: max=%d", rt_max)

	// 5q. Widening oscillating ribbon (with round caps) retires subsumed earlier segments
	// while preserving uniform single-layer alpha across the widened body and caps.
	widen_gpu_pts: [10]Vec2
	for i in 0 ..< len(widen_gpu_pts) {
		widen_gpu_pts[i] = {16, 32} if i % 2 == 0 else {48, 32}
	}
	cmd_wg := queue->commandBuffer()
	testing.expect(t, cmd_wg != nil)
	enc_wg := cmd_wg->renderCommandEncoderWithDescriptor(clear_pass)
	enc_wg->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, widen_gpu_pts[:], 4, 16, half_white, half_white, round_caps = true)
	testing.expect(t, overlay_encode(ov, cmd_wg, out_tex))
	cmd_wg->commit()
	cmd_wg->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	wg_center := at_yup(px[:], 32, 32)
	wg_wide := at_yup(px[:], 32, 38)
	wg_cap := at_yup(px[:], 52, 32)
	wg_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > wg_max {
				wg_max = v
			}
		}
	}
	testing.expectf(
		t,
		wg_center[0] >= 122 && wg_center[0] <= 134,
		"widening oscillating center wrong opacity: got %d",
		wg_center[0],
	)
	testing.expectf(
		t,
		wg_wide[0] >= 122 && wg_wide[0] <= 134,
		"widening oscillating outer strip missing or double-blended: got %d",
		wg_wide[0],
	)
	testing.expectf(
		t,
		wg_cap[0] >= 122 && wg_cap[0] <= 134,
		"widening oscillating end cap wrong opacity: got %d",
		wg_cap[0],
	)
	testing.expectf(t, wg_max <= 134, "widening oscillating ribbon double-blended: max=%d", wg_max)

	// 5r. Constant-width A->B->A retrace with round caps leaves emitted_n == 1 (return leg fully
	// clipped), yet start and end caps coincide at A and must not double-blend.
	aba_pts := [3]Vec2{{16, 32}, {48, 32}, {16, 32}}
	cmd_aba := queue->commandBuffer()
	testing.expect(t, cmd_aba != nil)
	enc_aba := cmd_aba->renderCommandEncoderWithDescriptor(clear_pass)
	enc_aba->endEncoding()

	overlay_begin(ov, {64, 64})
	overlay_set_blend_mode(ov, .Alpha)
	overlay_ribbon_tapered(ov, aba_pts[:], 16, 16, half_white, half_white, round_caps = true)
	testing.expect(t, overlay_encode(ov, cmd_aba, out_tex))
	cmd_aba->commit()
	cmd_aba->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	aba_cap := at_yup(px[:], 11, 32)
	aba_body := at_yup(px[:], 32, 32)
	aba_max: u8 = 0
	for y in 0 ..< 64 {
		for x in 0 ..< 64 {
			v := at_yup(px[:], x, y)[0]
			if v > aba_max {
				aba_max = v
			}
		}
	}
	testing.expectf(
		t,
		aba_cap[0] >= 122 && aba_cap[0] <= 134,
		"retraced A->B->A coincident cap double-blended at (11,32): got %d",
		aba_cap[0],
	)
	testing.expectf(
		t,
		aba_body[0] >= 122 && aba_body[0] <= 134,
		"retraced A->B->A body wrong opacity at (32,32): got %d",
		aba_body[0],
	)
	testing.expectf(t, aba_max <= 134, "retraced A->B->A ribbon double-blended: max=%d", aba_max)

	// 6. Rotated camera scissor must clip to the rotated scene rect rather than its framebuffer AABB.
	rot_sc := scene_create({64, 64})
	defer scene_destroy(&rot_sc)
	rot_cam := camera_create()
	defer node_destroy(&rot_cam)
	node_set_rotation(rot_cam, math.PI * 0.25)
	node_add_child(rot_sc, rot_cam)

	cmd3 := queue->commandBuffer()
	testing.expect(t, cmd3 != nil)
	enc3 := cmd3->renderCommandEncoderWithDescriptor(clear_pass)
	enc3->endEncoding()

	testing.expect(t, overlay_begin_camera(ov, rot_cam, rot_sc, {64, 64}))
	overlay_set_blend_mode(ov, .Alpha)
	overlay_set_scissor(ov, {-16, -16, 32, 32})
	overlay_rect(ov, {-64, -64, 128, 128}, COLOR_RED)
	testing.expect(t, overlay_encode(ov, cmd3, out_tex))
	cmd3->commit()
	cmd3->waitUntilCompleted()

	out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
	rot_center := at_yup(px[:], 32, 32)
	rot_in_diamond := at_yup(px[:], 32 + 18, 32)
	testing.expect(t, rot_center[0] > 220 && rot_center[1] < 10)
	testing.expect(t, rot_in_diamond[0] > 220 && rot_in_diamond[1] < 10)

	// The four corners at (32 +/- 16, 32 +/- 16) lie inside the projected AABB (~22.6 px half-extent)
	// but outside the 45-degree-rotated scene clip rectangle [-16..16]^2.
	corners := [4][2]int {
		{32 + 16, 32 + 16},
		{32 - 16, 32 + 16},
		{32 + 16, 32 - 16},
		{32 - 16, 32 - 16},
	}
	for c in corners {
		corner_px := at_yup(px[:], c[0], c[1])
		testing.expect(t, corner_px[0] < 10 && corner_px[1] < 10 && corner_px[2] < 10)
	}
}

@(test)
test_overlay_ribbon_tapered_preserves_endpoints_with_repeated_points :: proc(t: ^testing.T) {
	expect_cw_winding :: proc(t: ^testing.T, verts: []Overlay_Vertex) {
		testing.expect(t, len(verts) > 0 && len(verts) % 3 == 0)
		for i := 0; i < len(verts); i += 3 {
			a := verts[i + 0].pos
			b := verts[i + 1].pos
			c := verts[i + 2].pos
			cross := f64(b.x - a.x) * f64(c.y - a.y) - f64(b.y - a.y) * f64(c.x - a.x)
			testing.expect(t, cross < -1e-4)
		}
	}

	check_endpoints :: proc(t: ^testing.T, pts: []Vec2) {
		verts: [64]Overlay_Vertex
		ov: Overlay
		ov.vertices = verts[:]
		overlay_ribbon_tapered(&ov, pts, 10.0, 2.0, COLOR_RED, COLOR_BLUE, round_caps = false)
		emitted := ov.vertices[:ov.vertex_count]
		testing.expect_value(t, len(emitted), 6)
		expect_cw_winding(t, emitted)

		start_n, end_n: int
		start_min_y, start_max_y := max(f64), min(f64)
		end_min_y, end_max_y := max(f64), min(f64)
		for v in emitted {
			x, y := f64(v.pos.x), f64(v.pos.y)
			if math.abs(x - 0.0) < 1e-4 {
				start_n += 1
				start_min_y = min(start_min_y, y)
				start_max_y = max(start_max_y, y)
				testing.expect(t, math.abs(v.color[0] - 1.0) < 1e-4 && v.color[2] < 1e-4)
			} else if math.abs(x - 20.0) < 1e-4 {
				end_n += 1
				end_min_y = min(end_min_y, y)
				end_max_y = max(end_max_y, y)
				testing.expect(t, math.abs(v.color[2] - 1.0) < 1e-4 && v.color[0] < 1e-4)
			} else {
				testing.expectf(t, false, "unexpected endpoint x=%f", x)
			}
		}
		testing.expect(t, start_n >= 2 && end_n >= 2)
		testing.expect(t, math.abs(start_min_y - (-5.0)) < 1e-4)
		testing.expect(t, math.abs(start_max_y - 5.0) < 1e-4)
		testing.expect(t, math.abs(end_min_y - (-1.0)) < 1e-4)
		testing.expect(t, math.abs(end_max_y - 1.0) < 1e-4)
	}

	// Leading and trailing repeated positions must still emit full start (t=0) and end (t=1) values.
	lead_dup := [3]Vec2{{0, 0}, {0, 0}, {20, 0}}
	check_endpoints(t, lead_dup[:])

	trail_dup := [3]Vec2{{0, 0}, {20, 0}, {20, 0}}
	check_endpoints(t, trail_dup[:])

	both_dup := [5]Vec2{{0, 0}, {0, 0}, {0, 0}, {20, 0}, {20, 0}}
	check_endpoints(t, both_dup[:])

	// All-identical points collapse to fewer than two distinct positions and emit nothing.
	all_dup := [3]Vec2{{5, 5}, {5, 5}, {5, 5}}
	verts: [16]Overlay_Vertex
	ov: Overlay
	ov.vertices = verts[:]
	overlay_ribbon_tapered(&ov, all_dup[:], 10.0, 2.0, COLOR_RED, COLOR_BLUE, round_caps = true)
	testing.expect_value(t, ov.vertex_count, 0)

	// Narrowing reversal (0,0)->(20,0)->(0,0) must preserve the turning point at x=20 (width 6,
	// midpoint color) without double-blending the occluded return leg; extending past the origin
	// to (-20,0) must emit the non-overlapping return extension down to end width 2 (blue).
	rev_pts := [3]Vec2{{0, 0}, {20, 0}, {0, 0}}
	rev_verts: [64]Overlay_Vertex
	rev_ov: Overlay
	rev_ov.vertices = rev_verts[:]
	overlay_ribbon_tapered(
		&rev_ov,
		rev_pts[:],
		10.0,
		2.0,
		COLOR_RED,
		COLOR_BLUE,
		round_caps = false,
	)
	rev_emitted := rev_ov.vertices[:rev_ov.vertex_count]
	testing.expect_value(t, len(rev_emitted), 6)
	expect_cw_winding(t, rev_emitted)

	turn_n, start_n: int
	turn_min_y, turn_max_y := max(f64), min(f64)
	start_min_y, start_max_y := max(f64), min(f64)
	for v in rev_emitted {
		x, y := f64(v.pos.x), f64(v.pos.y)
		if math.abs(x - 20.0) < 1e-4 {
			turn_n += 1
			turn_min_y = min(turn_min_y, y)
			turn_max_y = max(turn_max_y, y)
			testing.expect(t, math.abs(v.color[0] - 0.5) < 1e-4)
			testing.expect(t, math.abs(v.color[2] - 0.5) < 1e-4)
		} else if math.abs(x - 0.0) < 1e-4 {
			testing.expect(t, v.color[0] > 0.9 && v.color[2] < 0.1)
			start_n += 1
			start_min_y = min(start_min_y, y)
			start_max_y = max(start_max_y, y)
		} else {
			testing.expectf(t, false, "unexpected reversal vertex x=%f", x)
		}
	}
	testing.expect(t, turn_n >= 2 && start_n >= 2)
	testing.expect(t, math.abs(turn_min_y - (-3.0)) < 1e-4)
	testing.expect(t, math.abs(turn_max_y - 3.0) < 1e-4)
	testing.expect(t, math.abs(start_min_y - (-5.0)) < 1e-4)
	testing.expect(t, math.abs(start_max_y - 5.0) < 1e-4)

	ext_rev_pts := [3]Vec2{{0, 0}, {20, 0}, {-20, 0}}
	ext_rev_verts: [64]Overlay_Vertex
	ext_rev_ov: Overlay
	ext_rev_ov.vertices = ext_rev_verts[:]
	overlay_ribbon_tapered(
		&ext_rev_ov,
		ext_rev_pts[:],
		10.0,
		2.0,
		COLOR_RED,
		COLOR_BLUE,
		round_caps = false,
	)
	ext_emitted := ext_rev_ov.vertices[:ext_rev_ov.vertex_count]
	testing.expect_value(t, len(ext_emitted), 12)
	expect_cw_winding(t, ext_emitted)
	end_n: int
	end_min_y, end_max_y := max(f64), min(f64)
	for v in ext_emitted {
		if math.abs(f64(v.pos.x) - (-20.0)) < 1e-4 {
			end_n += 1
			end_min_y = min(end_min_y, f64(v.pos.y))
			end_max_y = max(end_max_y, f64(v.pos.y))
			testing.expect(t, v.color[2] > 0.9 && v.color[0] < 0.1)
		}
	}
	testing.expect(t, end_n >= 2)
	testing.expect(t, math.abs(end_min_y - (-1.0)) < 1e-4)
	testing.expect(t, math.abs(end_max_y - 1.0) < 1e-4)

	// Unevenly spaced sharp turns must keep consistent winding on every emitted triangle.
	expect_untwisted :: proc(t: ^testing.T, pts: []Vec2, w0, w1: f64) {
		v: [64]Overlay_Vertex
		o: Overlay
		o.vertices = v[:]
		overlay_ribbon_tapered(&o, pts, w0, w1, COLOR_RED, COLOR_BLUE, round_caps = false)
		testing.expect(t, o.vertex_count >= 12)
		expect_cw_winding(t, o.vertices[:o.vertex_count])
	}

	uneven_turn := [3]Vec2{{0, 0}, {100, 0}, {90, 10}}
	expect_untwisted(t, uneven_turn[:], 4.0, 2.0)

	short_acute := [3]Vec2{{0, 0}, {100, 0}, {98, 2}}
	expect_untwisted(t, short_acute[:], 10.0, 10.0)

	short_right_turn := [3]Vec2{{0, 20}, {0, 0}, {3, 0}}
	expect_untwisted(t, short_right_turn[:], 8.0, 8.0)

	short_in_long_out := [3]Vec2{{30, 32}, {32, 32}, {32, 52}}
	expect_untwisted(t, short_in_long_out[:], 8.0, 8.0)

	// Sharp turns and 90-degree corners must preserve full ribbon width instead of pinching
	// along an unscaled bisector (testing point containment independently of vertex order).
	ribbon_covers_point :: proc(verts: []Overlay_Vertex, p: Vec2) -> bool {
		for i := 0; i + 2 < len(verts); i += 3 {
			a := Vec2{f64(verts[i + 0].pos.x), f64(verts[i + 0].pos.y)}
			b := Vec2{f64(verts[i + 1].pos.x), f64(verts[i + 1].pos.y)}
			c := Vec2{f64(verts[i + 2].pos.x), f64(verts[i + 2].pos.y)}
			e0 := (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
			e1 := (c.x - b.x) * (p.y - b.y) - (c.y - b.y) * (p.x - b.x)
			e2 := (a.x - c.x) * (p.y - c.y) - (a.y - c.y) * (p.x - c.x)
			if (e0 <= 1e-6 && e1 <= 1e-6 && e2 <= 1e-6) ||
			   (e0 >= -1e-6 && e1 >= -1e-6 && e2 >= -1e-6) {
				return true
			}
		}
		return false
	}
	{
		hairpin := [3]Vec2{{0, 0}, {500, 0}, {400, 11}}
		hv: [64]Overlay_Vertex
		ho: Overlay
		ho.vertices = hv[:]
		overlay_ribbon_tapered(
			&ho,
			hairpin[:],
			10.0,
			10.0,
			COLOR_RED,
			COLOR_BLUE,
			round_caps = false,
		)
		testing.expect(t, ho.vertex_count >= 12)
		expect_cw_winding(t, ho.vertices[:ho.vertex_count])
		testing.expect(
			t,
			ribbon_covers_point(ho.vertices[:ho.vertex_count], {395, 4.5}),
			"sharp hairpin pinched top edge of incoming leg at x=395",
		)
		testing.expect(
			t,
			ribbon_covers_point(ho.vertices[:ho.vertex_count], {395, -4.5}),
			"sharp hairpin pinched bottom edge of incoming leg at x=395",
		)
	}
	{
		right_angle := [3]Vec2{{0, 0}, {50, 0}, {50, 50}}
		rv: [64]Overlay_Vertex
		ro: Overlay
		ro.vertices = rv[:]
		overlay_ribbon_tapered(
			&ro,
			right_angle[:],
			10.0,
			10.0,
			COLOR_RED,
			COLOR_BLUE,
			round_caps = false,
		)
		testing.expect(t, ro.vertex_count >= 12)
		expect_cw_winding(t, ro.vertices[:ro.vertex_count])
		testing.expect(
			t,
			ribbon_covers_point(ro.vertices[:ro.vertex_count], {45, -4.5}),
			"90-degree turn pinched incoming leg before corner",
		)
		testing.expect(
			t,
			ribbon_covers_point(ro.vertices[:ro.vertex_count], {54.5, -4.5}),
			"90-degree turn did not scale miter to preserve corner width",
		)
	}

	// Small-coordinate ribbons (e.g. viewport bounds {0,0,1e-4,1e-4}, width 5e-6) must not be
	// discarded by an absolute triangle-area cutoff, while zero-width tips still skip collapsed tris.
	{
		small_v: [12]Overlay_Vertex
		small_ov: Overlay
		small_ov.vertices = small_v[:]
		overlay_set_bounds(&small_ov, {0, 0, 0.0001, 0.0001})
		small_pts := [2]Vec2{{0, 0.00005}, {0.0001, 0.00005}}
		overlay_ribbon(&small_ov, small_pts[:], 0.000005, COLOR_WHITE)
		testing.expect_value(t, small_ov.vertex_count, 6)

		small_tip_v: [3]Overlay_Vertex
		small_tip_ov: Overlay
		small_tip_ov.vertices = small_tip_v[:]
		overlay_set_bounds(&small_tip_ov, {0, 0, 0.0001, 0.0001})
		overlay_ribbon_tapered(
			&small_tip_ov,
			small_pts[:],
			0.0,
			0.000005,
			COLOR_WHITE,
			COLOR_WHITE,
			round_caps = false,
		)
		testing.expect_value(t, small_tip_ov.vertex_count, 3)

		// Small-coordinate A->B->A retrace of width 5e-7 in 1e-4 bounds (and 5e-8 in 1e-6 bounds)
		// must clip the return leg instead of skipping overlap checks due to fixed 1e-6 margins.
		small_ret_v: [24]Overlay_Vertex
		small_ret_ov: Overlay
		small_ret_ov.vertices = small_ret_v[:]
		overlay_set_bounds(&small_ret_ov, {0, 0, 1e-4, 1e-4})
		small_ret_pts := [3]Vec2{{0, 5e-5}, {1e-4, 5e-5}, {0, 5e-5}}
		overlay_ribbon(&small_ret_ov, small_ret_pts[:], 5e-7, color_rgba(1, 1, 1, 0.5))
		testing.expect_value(t, small_ret_ov.vertex_count, 6)

		tiny_ret_v: [24]Overlay_Vertex
		tiny_ret_ov: Overlay
		tiny_ret_ov.vertices = tiny_ret_v[:]
		overlay_set_bounds(&tiny_ret_ov, {0, 0, 1e-6, 1e-6})
		tiny_ret_pts := [3]Vec2{{1e-7, 5e-7}, {9e-7, 5e-7}, {1e-7, 5e-7}}
		overlay_ribbon(&tiny_ret_ov, tiny_ret_pts[:], 5e-8, color_rgba(1, 1, 1, 0.5))
		testing.expect_value(t, tiny_ret_ov.vertex_count, 6)
	}

	// Zero-width ribbon tips must skip the collapsed triangle instead of consuming vertex
	// capacity and dropping the visible triangle (both 0->8 and 8->0 must fit in 3 vertices).
	tip_pts := [2]Vec2{{0, 0}, {10, 0}}
	for widths in ([2][2]f64{{0.0, 8.0}, {8.0, 0.0}}) {
		tip_v3: [3]Overlay_Vertex
		tip_ov3: Overlay
		tip_ov3.vertices = tip_v3[:]
		overlay_ribbon_tapered(
			&tip_ov3,
			tip_pts[:],
			widths[0],
			widths[1],
			COLOR_RED,
			COLOR_BLUE,
			round_caps = false,
		)
		testing.expect_value(t, tip_ov3.vertex_count, 3)
		if tip_ov3.vertex_count == 3 {
			a := tip_v3[0].pos
			b := tip_v3[1].pos
			c := tip_v3[2].pos
			cross := f64(b.x - a.x) * f64(c.y - a.y) - f64(b.y - a.y) * f64(c.x - a.x)
			testing.expectf(
				t,
				math.abs(math.abs(cross) - 80.0) < 1e-4,
				"taper %v->%v emitted degenerate/wrong-area triangle (|cross|=%f)",
				widths[0],
				widths[1],
				math.abs(cross),
			)
			expect_cw_winding(t, tip_v3[:])
		}

		tip_v6: [6]Overlay_Vertex
		tip_ov6: Overlay
		tip_ov6.vertices = tip_v6[:]
		overlay_ribbon_tapered(
			&tip_ov6,
			tip_pts[:],
			widths[0],
			widths[1],
			COLOR_RED,
			COLOR_BLUE,
			round_caps = false,
		)
		testing.expect_value(t, tip_ov6.vertex_count, 3)
	}

	// overlay_arc requires at least 3 full-circle segments (matching overlay_ring) so a 270-deg
	// or full-circle arc cannot invert or collapse into degenerate triangles.
	arc_verts: [64]Overlay_Vertex
	arc_ov: Overlay
	arc_ov.vertices = arc_verts[:]
	overlay_arc(&arc_ov, {0, 0}, 5, 10, 0, math.PI * 1.5, COLOR_WHITE, segments = 1)
	overlay_arc(&arc_ov, {0, 0}, 5, 10, 0, math.TAU, COLOR_WHITE, segments = 2)
	testing.expect_value(t, arc_ov.vertex_count, 0)

	overlay_arc(&arc_ov, {0, 0}, 5, 10, 0, math.PI * 1.5, COLOR_WHITE, segments = 3)
	testing.expect_value(t, arc_ov.vertex_count, 18)

	// Filled arc (inner_radius == 0) must emit only the 1 visible wedge triangle per step so a
	// segments=8 half-circle (4 wedges) fits completely in 12 vertices with no collapsed triangles.
	filled_v12: [12]Overlay_Vertex
	filled_ov12: Overlay
	filled_ov12.vertices = filled_v12[:]
	overlay_arc(&filled_ov12, {0, 0}, 0, 10, 0, math.PI, COLOR_WHITE, segments = 8)
	testing.expect_value(t, filled_ov12.vertex_count, 12)
	min_x := max(f64)
	for i := 0; i + 2 < filled_ov12.vertex_count; i += 3 {
		a := filled_v12[i + 0].pos
		b := filled_v12[i + 1].pos
		c := filled_v12[i + 2].pos
		cross := f64(b.x - a.x) * f64(c.y - a.y) - f64(b.y - a.y) * f64(c.x - a.x)
		testing.expectf(
			t,
			math.abs(cross) > 1e-4,
			"filled overlay_arc emitted collapsed triangle at %d (cross=%f)",
			i,
			cross,
		)
		min_x = min(min_x, min(f64(a.x), min(f64(b.x), f64(c.x))))
	}
	testing.expectf(t, min_x < -9.9, "filled half-circle truncated before -X: min_x=%f", min_x)

	filled_v24: [24]Overlay_Vertex
	filled_ov24: Overlay
	filled_ov24.vertices = filled_v24[:]
	overlay_arc(&filled_ov24, {0, 0}, 0, 10, 0, math.PI, COLOR_WHITE, segments = 8)
	testing.expect_value(t, filled_ov24.vertex_count, 12)

	// Full-turn overlay_arc with segments=13 must emit exactly 13 quads (78 vertices) and close
	// back to start_angle within a 78-vertex budget, without f64 ceil rounding 13*TAU/TAU up to 14.
	full_v96: [96]Overlay_Vertex
	full_ov96: Overlay
	full_ov96.vertices = full_v96[:]
	overlay_arc(&full_ov96, {0, 0}, 5, 10, 0, math.TAU, COLOR_WHITE, segments = 13)
	testing.expect_value(t, full_ov96.vertex_count, 78)

	full_v78: [78]Overlay_Vertex
	full_ov78: Overlay
	full_ov78.vertices = full_v78[:]
	overlay_arc(&full_ov78, {0, 0}, 5, 10, 0, math.TAU, COLOR_WHITE, segments = 13)
	testing.expect_value(t, full_ov78.vertex_count, 78)
	closed_outer := false
	for i in 72 ..< 78 {
		p := full_v78[i].pos
		if math.abs(f64(p.x) - 10.0) < 1e-4 && math.abs(f64(p.y)) < 1e-4 {
			closed_outer = true
		}
	}
	testing.expect(t, closed_outer, "full-turn segments=13 arc failed to close in 78 vertices")

	// Rotated partial arc (start=20, end=20+PI/2, segments=28) must snap near-integral step
	// counts (7.000000000000008 -> 7) so it emits 42 vertices and completes in a 42-vertex budget.
	rot_start := 20.0
	rot_end := 20.0 + math.PI * 0.5
	q_v64: [64]Overlay_Vertex
	q_ov64: Overlay
	q_ov64.vertices = q_v64[:]
	overlay_arc(&q_ov64, {0, 0}, 5, 10, rot_start, rot_end, COLOR_WHITE, segments = 28)
	testing.expect_value(t, q_ov64.vertex_count, 42)

	q_v42: [42]Overlay_Vertex
	q_ov42: Overlay
	q_ov42.vertices = q_v42[:]
	overlay_arc(&q_ov42, {0, 0}, 5, 10, rot_start, rot_end, COLOR_WHITE, segments = 28)
	testing.expect_value(t, q_ov42.vertex_count, 42)
	end_x := 10.0 * math.cos(rot_end)
	end_y := 10.0 * math.sin(rot_end)
	reached_end := false
	for i in 36 ..< 42 {
		p := q_v42[i].pos
		if math.abs(f64(p.x) - end_x) < 1e-4 && math.abs(f64(p.y) - end_y) < 1e-4 {
			reached_end = true
		}
	}
	testing.expect(
		t,
		reached_end,
		"rotated quarter-circle arc truncated before end_angle in 42 verts",
	)

	// Fully rounded rectangle (10x10, radius 5, 1 segment/corner) has 4 distinct corners
	// (4 triangles = 12 verts) and must skip coincident corner/closing edges.
	rr_v12: [12]Overlay_Vertex
	rr_ov12: Overlay
	rr_ov12.vertices = rr_v12[:]
	overlay_rounded_rect(&rr_ov12, {0, 0, 10, 10}, 5, COLOR_WHITE, corner_segments = 1)
	testing.expect_value(t, rr_ov12.vertex_count, 12)
	rr_min_x, rr_max_x := max(f64), min(f64)
	rr_min_y, rr_max_y := max(f64), min(f64)
	for i := 0; i + 2 < rr_ov12.vertex_count; i += 3 {
		a := rr_v12[i + 0].pos
		b := rr_v12[i + 1].pos
		c := rr_v12[i + 2].pos
		cross := f64(b.x - a.x) * f64(c.y - a.y) - f64(b.y - a.y) * f64(c.x - a.x)
		testing.expectf(
			t,
			math.abs(cross) > 1e-4,
			"overlay_rounded_rect emitted collapsed triangle at %d (cross=%f)",
			i,
			cross,
		)
		for p in ([3][2]f32{a, b, c}) {
			rr_min_x = min(rr_min_x, f64(p.x))
			rr_max_x = max(rr_max_x, f64(p.x))
			rr_min_y = min(rr_min_y, f64(p.y))
			rr_max_y = max(rr_max_y, f64(p.y))
		}
	}
	testing.expectf(
		t,
		rr_min_x < 0.1 && rr_max_x > 9.9 && rr_min_y < 0.1 && rr_max_y > 9.9,
		"fully rounded 10x10 rect truncated: x=[%f..%f] y=[%f..%f]",
		rr_min_x,
		rr_max_x,
		rr_min_y,
		rr_max_y,
	)

	rr_v24: [24]Overlay_Vertex
	rr_ov24: Overlay
	rr_ov24.vertices = rr_v24[:]
	overlay_rounded_rect(&rr_ov24, {0, 0, 10, 10}, 5, COLOR_WHITE, corner_segments = 1)
	testing.expect_value(t, rr_ov24.vertex_count, 12)

	// Small-coordinate rounded rect ({1e-7, 1e-7, 8e-7, 8e-7}, r=4e-7) must emit its 4 visible
	// triangles instead of dropping all vertices under an absolute 1e-12 distance cutoff.
	small_rr_v24: [24]Overlay_Vertex
	small_rr_ov: Overlay
	small_rr_ov.vertices = small_rr_v24[:]
	overlay_set_bounds(&small_rr_ov, {0, 0, 1e-6, 1e-6})
	overlay_rounded_rect(
		&small_rr_ov,
		{1e-7, 1e-7, 8e-7, 8e-7},
		4e-7,
		COLOR_WHITE,
		corner_segments = 1,
	)
	testing.expect_value(t, small_rr_ov.vertex_count, 12)
}

@(test)
test_overlay_ribbon_tapered_dense_diagonal_does_not_overflow_stack :: proc(t: ^testing.T) {
	// Run on a worker thread (512 KB stack on macOS) so unbounded per-sample recursion in
	// ribbon clipping would immediately overflow the stack.
	Work :: struct {
		pts:             []Vec2,
		verts:           []Overlay_Vertex,
		width:           f64,
		end_width:       f64,
		out_vtxs:        int,
		out_checks:      int,
		out_clip_visits: int,
	}
	run_ribbon :: proc(w: ^Work) {
		ov: Overlay
		ov.vertices = w.verts
		ew := w.end_width if w.end_width > 0 else w.width
		overlay_ribbon_tapered_impl(
			&ov,
			w.pts,
			w.width,
			ew,
			COLOR_RED,
			COLOR_BLUE,
			round_caps = false,
			out_pair_checks = &w.out_checks,
			out_clip_visits = &w.out_clip_visits,
		)
		w.out_vtxs = ov.vertex_count
	}

	// 1. 2,500-sample width-40 diagonal trail whose segment AABBs all overlap despite disjoint quads.
	diag_pts := make([]Vec2, 2500)
	defer delete(diag_pts)
	for i in 0 ..< len(diag_pts) {
		diag_pts[i] = {f64(i) * 0.005, f64(i) * 0.005}
	}
	diag_verts := make([]Overlay_Vertex, 20000)
	defer delete(diag_verts)
	w1 := Work {
		pts   = diag_pts,
		verts = diag_verts,
		width = 40.0,
	}
	t1 := thread.create_and_start_with_poly_data(&w1, run_ribbon)
	testing.expect(t, t1 != nil)
	if t1 != nil {
		thread.join(t1)
		thread.destroy(t1)
	}
	testing.expect_value(t, w1.out_vtxs, 2499 * 6)
	testing.expectf(
		t,
		w1.out_checks <= 25000,
		"2500-point diagonal trail performed quadratic pair checks: %d",
		w1.out_checks,
	)

	// 1b. Early-stop once the vertex buffer is full AND bound scratch capacity by remaining
	// vertices so a 2,500-point trail into a 12-vertex buffer does zero heap allocations.
	Alloc_Counter :: struct {
		backing: runtime.Allocator,
		calls:   int,
	}
	counter := Alloc_Counter {
		backing = context.allocator,
	}
	counting_alloc := runtime.Allocator {
		procedure = proc(
			allocator_data: rawptr,
			mode: runtime.Allocator_Mode,
			size, alignment: int,
			old_memory: rawptr,
			old_size: int,
			loc := #caller_location,
		) -> (
			[]byte,
			runtime.Allocator_Error,
		) {
			c := (^Alloc_Counter)(allocator_data)
			#partial switch mode {
			case .Alloc, .Alloc_Non_Zeroed, .Resize, .Resize_Non_Zeroed:
				c.calls += 1
			}
			return c.backing.procedure(
				c.backing.data,
				mode,
				size,
				alignment,
				old_memory,
				old_size,
				loc,
			)
		},
		data = &counter,
	}
	tiny_verts: [12]Overlay_Vertex
	w_full := Work {
		pts   = diag_pts,
		verts = tiny_verts[:],
		width = 40.0,
	}
	prev_alloc := context.allocator
	context.allocator = counting_alloc
	run_ribbon(&w_full)
	context.allocator = prev_alloc
	testing.expect_value(t, w_full.out_vtxs, 12)
	testing.expectf(
		t,
		counter.calls == 0,
		"12-vertex ribbon unexpectedly made %d heap allocations",
		counter.calls,
	)
	testing.expectf(
		t,
		w_full.out_checks <= 8,
		"full vertex buffer kept scanning pairs: %d",
		w_full.out_checks,
	)

	// 1c. L-shaped monotone trail (500 +X samples then 500 +Y samples) must stay linear via
	// prefix_aabb pruning after clearing the bend.
	l_pts := make([]Vec2, 1001)
	defer delete(l_pts)
	for i in 0 ..= 500 {
		l_pts[i] = {f64(i) * 2.0, 0.0}
	}
	for i in 1 ..= 500 {
		l_pts[500 + i] = {1000.0, f64(i) * 2.0}
	}
	w_l := Work {
		pts   = l_pts,
		verts = diag_verts,
		width = 10.0,
	}
	run_ribbon(&w_l)
	testing.expect(t, w_l.out_vtxs >= 1000 * 6)
	testing.expectf(
		t,
		w_l.out_checks <= 5000,
		"L-shaped trail performed quadratic pair checks: %d",
		w_l.out_checks,
	)

	// 1d. Bent trail changing from +X to a dense 2,500-sample diagonal must re-align monotone
	// pruning to the new travel direction and avoid quadratic pair checks. Run concurrently with
	// a second independent overlay draw to verify per-draw instrumentation isolation.
	bent_pts := make([]Vec2, 2503)
	defer delete(bent_pts)
	bent_pts[0] = {-100.0, 0.0}
	bent_pts[1] = {0.0, 0.0}
	bent_pts[2] = {100.0, 100.0}
	for i in 1 ..= 2500 {
		bent_pts[2 + i] = {100.0 + f64(i) * 0.005, 100.0 + f64(i) * 0.005}
	}
	bent_verts := make([]Overlay_Vertex, 20000)
	defer delete(bent_verts)
	w_bent := Work {
		pts   = bent_pts,
		verts = bent_verts,
		width = 40.0,
	}
	w_conc := Work {
		pts   = diag_pts,
		verts = diag_verts,
		width = 40.0,
	}
	t_bent := thread.create_and_start_with_poly_data(&w_bent, run_ribbon)
	t_conc := thread.create_and_start_with_poly_data(&w_conc, run_ribbon)
	testing.expect(t, t_bent != nil && t_conc != nil)
	if t_bent != nil {
		thread.join(t_bent)
		thread.destroy(t_bent)
	}
	if t_conc != nil {
		thread.join(t_conc)
		thread.destroy(t_conc)
	}
	testing.expect_value(t, w_bent.out_vtxs, 2502 * 6)
	testing.expect_value(t, w_conc.out_vtxs, 2499 * 6)
	testing.expectf(
		t,
		w_bent.out_checks <= 25000,
		"bent diagonal trail performed quadratic pair checks: %d",
		w_bent.out_checks,
	)
	testing.expectf(
		t,
		w_conc.out_checks == w1.out_checks,
		"concurrent diagonal trail pair checks corrupted: got %d, want %d",
		w_conc.out_checks,
		w1.out_checks,
	)

	// 1e. Shallow bends (26.6 deg and 0.5 deg) into a dense 2,500-sample leg must stay O(N log N)
	// instead of falling back to O(N^2).
	shallow_pts := make([]Vec2, 2503)
	defer delete(shallow_pts)
	shallow_pts[0] = {-100.0, 0.0}
	shallow_pts[1] = {0.0, 0.0}
	shallow_pts[2] = {100.0, 50.0}
	for i in 1 ..= 2500 {
		shallow_pts[2 + i] = {100.0 + f64(i) * 0.005, 50.0 + f64(i) * 0.0025}
	}
	w_shallow := Work {
		pts   = shallow_pts,
		verts = diag_verts,
		width = 40.0,
	}
	run_ribbon(&w_shallow)
	testing.expect_value(t, w_shallow.out_vtxs, 2502 * 6)
	testing.expectf(
		t,
		w_shallow.out_checks <= 25000,
		"shallow 26.6-deg bend trail performed quadratic pair checks: %d",
		w_shallow.out_checks,
	)

	shallow_pts[2] = {100.0, 0.873}
	for i in 1 ..= 2500 {
		shallow_pts[2 + i] = {100.0 + f64(i) * 0.005, 0.873 + f64(i) * 0.00004365}
	}
	w_ultra := Work {
		pts   = shallow_pts,
		verts = diag_verts,
		width = 40.0,
	}
	run_ribbon(&w_ultra)
	testing.expect_value(t, w_ultra.out_vtxs, 2502 * 6)
	testing.expectf(
		t,
		w_ultra.out_checks <= 25000,
		"ultra-shallow 0.5-deg bend trail performed quadratic pair checks: %d",
		w_ultra.out_checks,
	)

	// 1f. Smooth curves (both a gently curving radius-700 dense arc starting at 45 deg and a
	// 180-deg macro-curvature arc) must stay O(N log N) rather than degrading to quadratic scans.
	arc_pts := make([]Vec2, 2500)
	defer delete(arc_pts)
	for i in 0 ..< len(arc_pts) {
		a := -math.PI * 0.25 + f64(i) * 0.00001
		arc_pts[i] = {700.0 * math.cos(a), 700.0 * math.sin(a)}
	}
	w_arc := Work {
		pts   = arc_pts,
		verts = diag_verts,
		width = 40.0,
	}
	run_ribbon(&w_arc)
	testing.expect_value(t, w_arc.out_vtxs, 2499 * 6)
	testing.expectf(
		t,
		w_arc.out_checks <= 40000,
		"smooth radius-700 arc performed quadratic pair checks: %d",
		w_arc.out_checks,
	)

	for i in 0 ..< len(arc_pts) {
		a := f64(i) * (math.PI / f64(len(arc_pts) - 1))
		arc_pts[i] = {100.0 * math.cos(a), 100.0 * math.sin(a)}
	}
	w_semicircle := Work {
		pts   = arc_pts,
		verts = diag_verts,
		width = 20.0,
	}
	run_ribbon(&w_semicircle)
	testing.expect_value(t, w_semicircle.out_vtxs, 2499 * 6)
	testing.expectf(
		t,
		w_semicircle.out_checks <= 40000,
		"smooth 180-deg arc performed quadratic pair checks: %d",
		w_semicircle.out_checks,
	)

	// 1g. Constant-width trail oscillating between two points must not index fully clipped
	// duplicate segments into the overlap forest (otherwise pair checks grow quadratically
	// while vertex_count stays at 6 and never hits the buffer cap).
	osc_pts := make([]Vec2, 2500)
	defer delete(osc_pts)
	for i in 0 ..< len(osc_pts) {
		osc_pts[i] = {0.0, 0.0} if i % 2 == 0 else {20.0, 0.0}
	}
	w_osc := Work {
		pts   = osc_pts,
		verts = diag_verts,
		width = 10.0,
	}
	run_ribbon(&w_osc)
	testing.expect_value(t, w_osc.out_vtxs, 6)
	testing.expectf(
		t,
		w_osc.out_checks <= 20000,
		"oscillating fully-clipped ribbon performed quadratic pair checks: %d",
		w_osc.out_checks,
	)

	// 1h. Widening trail oscillating between two points must retire fully subsumed earlier
	// segments from the overlap forest so pair checks stay O(N log N) instead of O(N^2).
	widen_osc_pts := make([]Vec2, 1000)
	defer delete(widen_osc_pts)
	for i in 0 ..< len(widen_osc_pts) {
		widen_osc_pts[i] = {0.0, 0.0} if i % 2 == 0 else {20.0, 0.0}
	}
	w_widen_osc := Work {
		pts       = widen_osc_pts,
		verts     = diag_verts,
		width     = 2.0,
		end_width = 12.0,
	}
	run_ribbon(&w_widen_osc)
	testing.expect(t, w_widen_osc.out_vtxs > 6 && w_widen_osc.out_vtxs % 3 == 0)
	testing.expectf(
		t,
		w_widen_osc.out_checks <= 25000,
		"widening oscillating ribbon performed quadratic pair checks: %d",
		w_widen_osc.out_checks,
	)

	// 2. 500-sample dense incoming leg feeding into a 90-degree split turn so hundreds of
	// segments genuinely overlap the outgoing quad and exercise the iterative clipping worklist.
	turn_pts := make([]Vec2, 502)
	defer delete(turn_pts)
	for i in 0 ..< 501 {
		turn_pts[i] = {f64(i) * 0.04, 10.0}
	}
	turn_pts[501] = {20.0, 40.0}
	w2 := Work {
		pts   = turn_pts,
		verts = diag_verts,
		width = 40.0,
	}
	t2 := thread.create_and_start_with_poly_data(&w2, run_ribbon)
	testing.expect(t, t2 != nil)
	if t2 != nil {
		thread.join(t2)
		thread.destroy(t2)
	}
	testing.expect(t, w2.out_vtxs > 500 * 6 && w2.out_vtxs % 3 == 0)
	testing.expectf(
		t,
		w2.out_clip_visits <= 5000,
		"500-segment dense 90-deg turn performed quadratic clip worklist visits: %d",
		w2.out_clip_visits,
	)

	// 3. A width-2 trail along 40 long tangents to a circle of radius 1.5 leaves an uncovered
	// 40-sided regular polygon of inradius 0.5 (area = 40 * 0.25 * tan(PI/40) ~= 0.7870). A final
	// diameter crossing must fill the entire 40-gon without truncating vertices at 32.
	{
		N_TANGENTS :: 40
		circle_pts: [N_TANGENTS * 2 + 2]Vec2
		idx := 0
		for k in 0 ..< N_TANGENTS {
			ang := f64(k) * (math.TAU / f64(N_TANGENTS))
			nx := math.cos(ang)
			ny := math.sin(ang)
			tx := -ny
			ty := nx
			cx := nx * 1.5
			cy := ny * 1.5
			p0 := Vec2{cx - tx * 20.0, cy - ty * 20.0}
			p1 := Vec2{cx + tx * 20.0, cy + ty * 20.0}
			if k % 2 == 0 {
				circle_pts[idx] = p0
				circle_pts[idx + 1] = p1
			} else {
				circle_pts[idx] = p1
				circle_pts[idx + 1] = p0
			}
			idx += 2
		}
		// Step cleanly outside to (-20, 0) and cross the diameter to (20, 0).
		circle_pts[idx] = {-20.0, 0.0}
		circle_pts[idx + 1] = {20.0, 0.0}

		// Measure the prefix vertex count before the final diameter pass so we sum ONLY the
		// triangles emitted by the diameter crossing inside the 40-gon hole (r <= 1.0; the
		// tangents completely cover the surrounding annulus 0.50..2.50).
		ov_pre: Overlay
		ov_pre.vertices = diag_verts
		overlay_ribbon(&ov_pre, circle_pts[:idx + 1], 2.0, COLOR_WHITE)
		vtx_before := ov_pre.vertex_count

		ov_c: Overlay
		ov_c.vertices = diag_verts
		overlay_ribbon(&ov_c, circle_pts[:], 2.0, COLOR_WHITE)
		testing.expect(t, ov_c.vertex_count > vtx_before && ov_c.vertex_count % 3 == 0)

		inner_area := 0.0
		for i := vtx_before; i + 2 < ov_c.vertex_count; i += 3 {
			a := Vec2{f64(diag_verts[i + 0].pos.x), f64(diag_verts[i + 0].pos.y)}
			b := Vec2{f64(diag_verts[i + 1].pos.x), f64(diag_verts[i + 1].pos.y)}
			c := Vec2{f64(diag_verts[i + 2].pos.x), f64(diag_verts[i + 2].pos.y)}
			mx := (a.x + b.x + c.x) / 3.0
			my := (a.y + b.y + c.y) / 3.0
			if mx * mx + my * my <= 1.0 {
				cross := (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
				inner_area += 0.5 * math.abs(cross)
			}
		}
		expected_area := f64(N_TANGENTS) * 0.25 * math.tan(math.PI / f64(N_TANGENTS))
		testing.expectf(
			t,
			math.abs(inner_area - expected_area) < 1e-3,
			"40-sided clipped ribbon hole lost area due to 32-vertex cap: got %f, want %f",
			inner_area,
			expected_area,
		)
	}
}

@(test)
test_shape_path_in_place_updates_and_stroke_styles :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Create arc shape and mutate its path in place without reallocating the node.
	sh := shape_create_arc(20, 0, math.PI * 0.5)
	defer node_destroy(&sh)
	testing.expect(t, sh.raw != nil)

	f1 := node_frame(sh)
	testing.expect(t, f1.width > 15 && f1.height > 15)

	shape_set_arc(sh, 50, 0, math.TAU)
	f2 := node_frame(sh)
	testing.expect(t, f2.width > 90 && f2.height > 90)

	// In-place polygon update via shape_set_points must replace the radius-50 circle geometry.
	tri := [3]Vec2{{0, 0}, {30, 0}, {15, 40}}
	shape_set_points(sh, tri[:], closed = true)
	f3 := node_frame(sh)
	testing.expect(t, f3.width >= 29 && f3.width <= 35)
	testing.expect(t, f3.height >= 39 && f3.height <= 45)

	// Stroke cap/join/miter setters.
	shape_set_line_cap(sh, .Round)
	shape_set_line_join(sh, .Bevel)
	shape_set_miter_limit(sh, 4.0)
	shape_set_miter_limit(sh, -1.0) // non-positive ignored
	testing.expect_value(t, shape_line_cap(sh), Line_Cap.Round)
	testing.expect_value(t, shape_line_join(sh), Line_Join.Bevel)
	testing.expect(t, math.abs(f64(shape_raw(sh)->miterLimit()) - 4.0) < 1e-4)

	// Polygon constructor must match the in-place shape_set_points frame.
	poly := shape_create_polygon(tri[:])
	defer node_destroy(&poly)
	poly_frame := node_frame(poly)
	testing.expect(t, math.abs(f3.x - poly_frame.x) < 1e-3)
	testing.expect(t, math.abs(f3.y - poly_frame.y) < 1e-3)
	testing.expect(t, math.abs(f3.width - poly_frame.width) < 1e-3)
	testing.expect(t, math.abs(f3.height - poly_frame.height) < 1e-3)
}

@(test)
test_audio_engine_config_change_observer_recovery_and_reentrant_destroy :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	Capture :: struct {
		calls:          int,
		last_restarted: bool,
		destroy_on_cb:  bool,
		eng_ptr:        ^Audio_Engine,
	}

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 512))
	// Starting an offline engine before registering a callback creates the observer after
	// enable_offline; offline mode must be preserved so recovery never reports restarted=true.
	testing.expect(t, audio_engine_start(eng))

	cap := Capture {
		eng_ptr = &eng,
	}
	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			c := (^Capture)(ud)
			c.calls += 1
			c.last_restarted = restarted
			if c.destroy_on_cb && c.eng_ptr != nil {
				audio_engine_destroy(c.eng_ptr)
			}
		},
		&cap,
	)

	center := NS.NotificationCenter.defaultCenter()
	// 1. Running offline engine must invoke callback without attempting a live restart.
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng.raw)
	testing.expect_value(t, cap.calls, 1)
	testing.expect(t, !cap.last_restarted)

	// 2. Reentrant destroy inside the config-change callback must not deadlock and must detach
	// the observer so subsequent notifications are not delivered.
	raw_ref := eng.raw
	raw_ref->retain()
	defer raw_ref->release()

	cap.destroy_on_cb = true
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, raw_ref)
	testing.expect_value(t, cap.calls, 2)
	testing.expect(t, eng.raw == nil)

	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, raw_ref)
	testing.expect_value(t, cap.calls, 2)

	// 3. Reentrant destroy without an extra external retain must defer final AVAudioEngine
	// deallocation off the notification handler and onto a background queue without leaking.
	Dealloc_State :: struct {
		ref_count:   i32,
		notify_tid:  int,
		in_callback: bool,
		dealloc_cb:  bool,
		same_thread: bool,
		deallocated: bool,
	}
	dealloc_state_release :: proc "c" (s: ^Dealloc_State) {
		if s == nil {
			return
		}
		if sync.atomic_sub_explicit(&s.ref_count, 1, .Acq_Rel) == 1 {
			context = runtime.default_context()
			free(s, runtime.heap_allocator())
		}
	}
	Dealloc_Probe_Ivars :: struct {
		state: ^Dealloc_State,
	}
	probe_class :: proc() -> ObjC.Class {
		on_dealloc :: proc "c" (self: ObjC.id, cmd: ObjC.SEL) {
			context = runtime.default_context()
			ivars := (^Dealloc_Probe_Ivars)(ObjC.object_getIndexedIvars(self))
			if s := ivars.state; s != nil {
				ivars.state = nil
				s.dealloc_cb = sync.atomic_load_explicit(&s.in_callback, .Acquire)
				s.same_thread = sync.current_thread_id() == s.notify_tid
				sync.atomic_store_explicit(&s.deallocated, true, .Release)
				dealloc_state_release(s)
			}
			sup := ObjC.objc_super {
				receiver    = self,
				super_class = intrinsics.objc_find_class("NSObject"),
			}
			ObjC.objc_msgSendSuper(&sup, cmd)
		}
		cls := ObjC.objc_lookUpClass("SkadiTestDeallocProbe")
		if cls == nil {
			cls = ObjC.objc_allocateClassPair(
				intrinsics.objc_find_class("NSObject"),
				"SkadiTestDeallocProbe",
				0,
			)
			ObjC.class_addMethod(
				cls,
				intrinsics.objc_find_selector("dealloc"),
				auto_cast on_dealloc,
				"v@:",
			)
			ObjC.objc_registerClassPair(cls)
		}
		return cls
	}

	eng2, ok2 := audio_engine_create()
	testing.expect(t, ok2)
	testing.expect(t, audio_engine_enable_offline(eng2, 48000, 2, 512))
	testing.expect(t, audio_engine_start(eng2))

	// Share heap-backed state between the test and the probe so a delayed background release
	// cannot touch a dead stack frame if the timeout expires first.
	state, state_err := new(Dealloc_State, runtime.heap_allocator())
	testing.expect(t, state_err == nil && state != nil)
	state.ref_count = 1
	state.notify_tid = sync.current_thread_id()
	defer dealloc_state_release(state)

	probe_key: u8
	probe := (^NS.Object)(ObjC.class_createInstance(probe_class(), size_of(Dealloc_Probe_Ivars)))
	testing.expect(t, probe != nil)
	if probe != nil {
		sync.atomic_add_explicit(&state.ref_count, 1, .Relaxed)
		(^Dealloc_Probe_Ivars)(ObjC.object_getIndexedIvars(probe)).state = state
		ObjC.objc_setAssociatedObject(eng2.raw, &probe_key, probe, .Retain)
		probe->release()
	}

	Destroy_Capture :: struct {
		calls:   int,
		eng_ptr: ^Audio_Engine,
		state:   ^Dealloc_State,
	}
	cap2 := Destroy_Capture {
		eng_ptr = &eng2,
		state   = state,
	}
	audio_engine_set_config_change_callback(
		eng2,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			_ = restarted
			c := (^Destroy_Capture)(ud)
			sync.atomic_store_explicit(&c.state.in_callback, true, .Release)
			defer sync.atomic_store_explicit(&c.state.in_callback, false, .Release)
			c.calls += 1
			audio_engine_destroy(c.eng_ptr)
		},
		&cap2,
	)

	{
		scoped_autoreleasepool()
		audio_engine_config_observer_deliver_for_test(eng2.raw)
	}
	testing.expect_value(t, cap2.calls, 1)
	testing.expect(t, eng2.raw == nil)

	deadline := time.tick_now()
	for !sync.atomic_load_explicit(&state.deallocated, .Acquire) &&
	    time.tick_since(deadline) < time.Second {
		time.sleep(time.Millisecond)
	}
	deallocated := sync.atomic_load_explicit(&state.deallocated, .Acquire)
	testing.expect(t, deallocated)
	if !deallocated {
		return
	}
	testing.expect(t, !state.dealloc_cb)
	testing.expect(t, !state.same_thread)

	// 4. Cross-engine destroy from inside engine A's callback must also defer stop/release off
	// A's notification thread even when target engine B is idle or never installed an observer.
	eng_a, ok_a := audio_engine_create()
	testing.expect(t, ok_a)
	defer audio_engine_destroy(&eng_a)
	testing.expect(t, audio_engine_enable_offline(eng_a, 48000, 2, 512))
	testing.expect(t, audio_engine_start(eng_a))

	for variant in 0 ..< 3 {
		eng_b: Audio_Engine
		switch variant {
		case 0:
			// Standalone engine with no observer attached.
			eb, ok_b := audio_engine_create()
			testing.expect(t, ok_b)
			eng_b = eb
		case 1:
			// Standalone engine with an idle observer attached (delivery_depth == 0).
			eb, ok_b := audio_engine_create()
			testing.expect(t, ok_b)
			testing.expect(t, audio_engine_enable_offline(eb, 48000, 2, 512))
			testing.expect(t, audio_engine_start(eb))
			eng_b = eb
		case 2:
			// Shared handle owning the sole remaining reference with no active delivery.
			raw_b := AV.AudioEngine.alloc()->init()
			testing.expect(t, raw_b != nil)
			eng_b = Audio_Engine {
				raw      = raw_b,
				shared   = true,
				owner_id = 42,
			}
		}

		b_state, b_err := new(Dealloc_State, runtime.heap_allocator())
		testing.expect(t, b_err == nil && b_state != nil)
		b_state.ref_count = 1
		b_state.notify_tid = sync.current_thread_id()
		defer dealloc_state_release(b_state)

		b_probe_key: u8
		b_probe := (^NS.Object)(
			ObjC.class_createInstance(probe_class(), size_of(Dealloc_Probe_Ivars)),
		)
		testing.expect(t, b_probe != nil)
		if b_probe != nil {
			sync.atomic_add_explicit(&b_state.ref_count, 1, .Relaxed)
			(^Dealloc_Probe_Ivars)(ObjC.object_getIndexedIvars(b_probe)).state = b_state
			ObjC.objc_setAssociatedObject(eng_b.raw, &b_probe_key, b_probe, .Retain)
			b_probe->release()
		}

		cap_b := Destroy_Capture {
			eng_ptr = &eng_b,
			state   = b_state,
		}
		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				c := (^Destroy_Capture)(ud)
				c.calls += 1
				audio_engine_destroy(c.eng_ptr)
			},
			&cap_b,
		)

		{
			scoped_autoreleasepool()
			audio_engine_config_observer_deliver_for_test(eng_a.raw)
		}
		testing.expect_value(t, cap_b.calls, 1)
		testing.expect(t, eng_b.raw == nil)

		b_deadline := time.tick_now()
		for !sync.atomic_load_explicit(&b_state.deallocated, .Acquire) &&
		    time.tick_since(b_deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		b_deallocated := sync.atomic_load_explicit(&b_state.deallocated, .Acquire)
		testing.expectf(
			t,
			b_deallocated,
			"idle cross-engine variant %d did not deallocate",
			variant,
		)
		if !b_deallocated {
			return
		}
		// Idle cross-engine teardown submits stop/release to a background queue immediately, so
		// the worker thread may legitimately deallocate B while A's callback is still returning;
		// thread identity is the race-free check for the off-queue guarantee.
		testing.expectf(
			t,
			!b_state.same_thread,
			"idle cross-engine variant %d deallocated on A's notification thread",
			variant,
		)
	}
}

@(test)
test_audio_engine_final_release_stays_off_notification_queue_on_concurrent_destroy :: proc(
	t: ^testing.T,
) {
	scoped_autoreleasepool()

	Dealloc_State :: struct {
		ref_count:   i32,
		notify_tid:  int,
		same_thread: bool,
		deallocated: bool,
	}
	dealloc_state_release :: proc "c" (s: ^Dealloc_State) {
		if s == nil {
			return
		}
		if sync.atomic_sub_explicit(&s.ref_count, 1, .Acq_Rel) == 1 {
			context = runtime.default_context()
			free(s, runtime.heap_allocator())
		}
	}
	Dealloc_Probe_Ivars :: struct {
		state: ^Dealloc_State,
	}
	probe_class :: proc() -> ObjC.Class {
		on_dealloc :: proc "c" (self: ObjC.id, cmd: ObjC.SEL) {
			context = runtime.default_context()
			ivars := (^Dealloc_Probe_Ivars)(ObjC.object_getIndexedIvars(self))
			if s := ivars.state; s != nil {
				ivars.state = nil
				s.same_thread = sync.current_thread_id() == s.notify_tid
				sync.atomic_store_explicit(&s.deallocated, true, .Release)
				dealloc_state_release(s)
			}
			sup := ObjC.objc_super {
				receiver    = self,
				super_class = intrinsics.objc_find_class("NSObject"),
			}
			ObjC.objc_msgSendSuper(&sup, cmd)
		}
		cls := ObjC.objc_lookUpClass("SkadiTestConcurrentReleaseProbe")
		if cls == nil {
			cls = ObjC.objc_allocateClassPair(
				intrinsics.objc_find_class("NSObject"),
				"SkadiTestConcurrentReleaseProbe",
				0,
			)
			ObjC.class_addMethod(
				cls,
				intrinsics.objc_find_selector("dealloc"),
				auto_cast on_dealloc,
				"v@:",
			)
			ObjC.objc_registerClassPair(cls)
		}
		return cls
	}

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 512))
	testing.expect(t, audio_engine_start(eng))

	state, state_err := new(Dealloc_State, runtime.heap_allocator())
	testing.expect(t, state_err == nil && state != nil)
	state.ref_count = 1
	state.notify_tid = sync.current_thread_id()
	defer dealloc_state_release(state)

	probe_key: u8
	probe := (^NS.Object)(ObjC.class_createInstance(probe_class(), size_of(Dealloc_Probe_Ivars)))
	testing.expect(t, probe != nil)
	if probe != nil {
		sync.atomic_add_explicit(&state.ref_count, 1, .Relaxed)
		(^Dealloc_Probe_Ivars)(ObjC.object_getIndexedIvars(probe)).state = state
		ObjC.objc_setAssociatedObject(eng.raw, &probe_key, probe, .Retain)
		probe->release()
	}

	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			_ = restarted
			_ = ud
		},
	)

	@(static) hook_eng: ^Audio_Engine
	@(static) hook_raw: ^AV.AudioEngine
	hook_eng = &eng
	hook_raw = eng.raw
	audio_config_observer_before_release_hook = proc(raw: ^AV.AudioEngine) {
		if raw != hook_raw {
			return
		}
		audio_config_observer_before_release_hook = nil
		// Destroy the caller handle on another thread right after delivery_depth reaches 0
		// and before the handler releases its temporary retain, simulating a concurrent destroy
		// while `was_closing` was still false.
		t_destroy := thread.create_and_start_with_poly_data(hook_eng, proc(ep: ^Audio_Engine) {
				scoped_autoreleasepool()
				audio_engine_destroy(ep)
			})
		if t_destroy != nil {
			thread.join(t_destroy)
			thread.destroy(t_destroy)
		}
	}
	defer {
		audio_config_observer_before_release_hook = nil
		hook_eng = nil
		hook_raw = nil
	}

	{
		scoped_autoreleasepool()
		audio_engine_config_observer_deliver_for_test(eng.raw)
	}
	testing.expect(t, eng.raw == nil)

	deadline := time.tick_now()
	for !sync.atomic_load_explicit(&state.deallocated, .Acquire) &&
	    time.tick_since(deadline) < time.Second {
		time.sleep(time.Millisecond)
	}
	deallocated := sync.atomic_load_explicit(&state.deallocated, .Acquire)
	testing.expect(t, deallocated)
	if !deallocated {
		return
	}
	testing.expect(t, !state.same_thread)
}

@(test)
test_audio_engine_config_change_serializes_with_pause_and_stop :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)

	// Attach a silent stream so AVAudioEngine has a valid audio graph on live hardware.
	stream, sok := audio_stream_create(eng, proc(out: [][2]f32, sr: f64, ud: rawptr) {
		_ = out
		_ = sr
		_ = ud
	})
	testing.expect(t, sok)
	defer audio_stream_destroy(&stream, eng)

	// Reentrant pause/stop inside the callback must never deadlock on state_lock.
	cb_calls := 0
	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = restarted
			audio_engine_pause(e)
			audio_engine_stop(e)
			(^int)(ud)^ += 1
		},
		&cb_calls,
	)

	center := NS.NotificationCenter.defaultCenter()
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng.raw)
	testing.expect_value(t, cb_calls, 1)

	// Clear callback before testing concurrent stop/pause serialization with recovery.
	audio_engine_set_config_change_callback(eng, nil)

	if !audio_engine_has_output_hardware(eng.raw) {
		log.warn("SKIP: live audio output unavailable for concurrent recovery test")
		return
	}
	if !testing.expect(t, audio_engine_start(eng)) {
		return
	}

	// Report restarted=true only when recovery actually restarted a stopped engine, not when
	// the engine was already running (e.g., duplicate notification).
	Restart_Capture :: struct {
		calls:     int,
		restarted: bool,
	}
	rcap: Restart_Capture
	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			c := (^Restart_Capture)(ud)
			c.calls += 1
			c.restarted = restarted
		},
		&rcap,
	)

	testing.expect(t, audio_engine_is_running(eng))
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng.raw)
	testing.expect_value(t, rcap.calls, 1)
	testing.expect(t, !rcap.restarted)

	eng.raw->stop()
	testing.expect(t, !audio_engine_is_running(eng))
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng.raw)
	testing.expect_value(t, rcap.calls, 2)
	testing.expect(t, rcap.restarted)
	testing.expect(t, audio_engine_is_running(eng))

	audio_engine_set_config_change_callback(eng, nil)

	Notify_Ctx :: struct {
		raw:   ^AV.AudioEngine,
		ready: Test_Rendezvous,
	}

	// Race recovery against explicit stop and pause across multiple iterations.
	for iter in 0 ..< 8 {
		testing.expect(t, audio_engine_start(eng))
		// Simulate macOS stopping the engine on hardware configuration change while want_active is true.
		eng.raw->stop()

		ctx := Notify_Ctx {
			raw = eng.raw,
		}
		th := thread.create_and_start_with_poly_data(&ctx, proc(c: ^Notify_Ctx) {
			scoped_autoreleasepool()
			if !test_rendezvous_wait(&c.ready) {
				return
			}
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				c.raw,
			)
		})
		if !testing.expect(t, th != nil) {
			return
		}

		if !testing.expect(t, test_rendezvous_wait(&ctx.ready)) {
			test_rendezvous_cancel(&ctx.ready)
			thread.join(th)
			thread.destroy(th)
			return
		}
		if iter % 2 == 0 {
			audio_engine_stop(eng)
		} else {
			audio_engine_pause(eng)
		}
		thread.join(th)
		thread.destroy(th)

		// Recovery must never leave the engine running after an explicit stop or pause.
		testing.expect(t, !audio_engine_is_running(eng))
	}
}

@(test)
test_audio_engine_shared_config_callback_unregisters_on_handle_destroy :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	sc := scene_create({320, 240})
	defer scene_destroy(&sc)

	eng1, ok1 := audio_engine_from_scene(sc)
	testing.expect(t, ok1)
	eng2, ok2 := audio_engine_from_scene(sc)
	testing.expect(t, ok2)
	defer audio_engine_destroy(&eng2)

	testing.expect(t, audio_engine_enable_offline(eng1, 48000, 2, 512))
	testing.expect(t, audio_engine_start(eng1))
	testing.expect(t, audio_engine_is_running(eng2))

	calls1 := 0
	last_restarted := true
	Ctx1 :: struct {
		calls:          ^int,
		last_restarted: ^bool,
	}
	ctx1 := Ctx1{&calls1, &last_restarted}
	audio_engine_set_config_change_callback(
		eng1,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			c := (^Ctx1)(ud)
			c.calls^ += 1
			c.last_restarted^ = restarted
		},
		&ctx1,
	)

	center := NS.NotificationCenter.defaultCenter()
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng2.raw)
	testing.expect_value(t, calls1, 1)
	testing.expect(t, !last_restarted)

	// Destroying the owning shared handle must unregister its callback without stopping scene playback.
	testing.expect(t, audio_engine_start(eng2))
	testing.expect(t, audio_engine_is_running(eng2))
	audio_engine_destroy(&eng1)
	testing.expect(t, audio_engine_is_running(eng2))

	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng2.raw)
	testing.expect_value(t, calls1, 1)

	// Destroying a non-owning shared handle must leave another handle's callback intact.
	eng3, ok3 := audio_engine_from_scene(sc)
	testing.expect(t, ok3)
	calls2 := 0
	audio_engine_set_config_change_callback(
		eng2,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			_ = restarted
			(^int)(ud)^ += 1
		},
		&calls2,
	)
	audio_engine_destroy(&eng3)
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng2.raw)
	testing.expect_value(t, calls2, 1)

	raw_ref := eng2.raw
	raw_ref->retain()
	defer raw_ref->release()
	audio_engine_destroy(&eng2)
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, raw_ref)
	testing.expect_value(t, calls2, 1)
}

@(test)
test_audio_engine_concurrent_callbacks_clear_and_replace_no_deadlock :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)
	testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 512))

	Post_Ctx :: struct {
		raw:   ^AV.AudioEngine,
		ready: Test_Rendezvous,
	}

	post_pair :: proc(t: ^testing.T, raw: ^AV.AudioEngine) -> bool {
		ctx := Post_Ctx {
			raw = raw,
		}
		th := thread.create_and_start_with_poly_data(&ctx, proc(c: ^Post_Ctx) {
			scoped_autoreleasepool()
			if !test_rendezvous_wait(&c.ready) {
				return
			}
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				c.raw,
			)
		})
		if !testing.expect(t, th != nil) {
			return false
		}
		if !testing.expect(t, test_rendezvous_wait(&ctx.ready)) {
			test_rendezvous_cancel(&ctx.ready)
			thread.join(th)
			thread.destroy(th)
			return false
		}
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			raw,
		)
		thread.join(th)
		thread.destroy(th)
		return true
	}

	// 1. Two concurrent notifications whose callback clears itself must serialize cleanly
	// instead of waiting on each other.
	clear_calls := 0
	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = restarted
			sync.atomic_add_explicit((^int)(ud), 1, .Relaxed)
			time.sleep(15 * time.Millisecond)
			audio_engine_set_config_change_callback(e, nil)
		},
		&clear_calls,
	)
	if !post_pair(t, eng.raw) {
		return
	}
	testing.expect_value(t, sync.atomic_load_explicit(&clear_calls, .Acquire), 1)

	// 2. Two concurrent notifications whose callback replaces itself must also complete
	// without mutual waiting, delivering the second notification to the replacement callback.
	Replace_State :: struct {
		first_calls:  int,
		second_calls: int,
	}
	rep_state: Replace_State
	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = restarted
			s := (^Replace_State)(ud)
			sync.atomic_add_explicit(&s.first_calls, 1, .Relaxed)
			time.sleep(15 * time.Millisecond)
			audio_engine_set_config_change_callback(
				e,
				proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
					_ = e2
					_ = r2
					s2 := (^Replace_State)(ud2)
					sync.atomic_add_explicit(&s2.second_calls, 1, .Relaxed)
				},
				s,
			)
		},
		&rep_state,
	)
	if !post_pair(t, eng.raw) {
		return
	}
	testing.expect_value(t, sync.atomic_load_explicit(&rep_state.first_calls, .Acquire), 1)
	testing.expect_value(t, sync.atomic_load_explicit(&rep_state.second_calls, .Acquire), 1)
}

@(private = "file")
test_wait_cond_flag :: proc(
	lock: ^sync.Mutex,
	cond: ^sync.Cond,
	flag: ^bool,
	timeout := 2 * time.Second,
) -> bool {
	deadline := time.tick_now()
	sync.mutex_lock(lock)
	defer sync.mutex_unlock(lock)
	for !flag^ {
		elapsed := time.tick_since(deadline)
		if elapsed >= timeout {
			return false
		}
		sync.cond_wait_with_timeout(cond, lock, timeout - elapsed)
	}
	return true
}

@(private = "file")
test_release_cond_and_join :: proc(
	lock: ^sync.Mutex,
	cond: ^sync.Cond,
	release: ^bool,
	threads: ..^thread.Thread,
) {
	sync.mutex_lock(lock)
	release^ = true
	sync.cond_broadcast(cond)
	sync.mutex_unlock(lock)
	for th in threads {
		if th != nil {
			thread.join(th)
			thread.destroy(th)
		}
	}
}

@(private = "file")
test_release_sema_and_join :: proc(proceed: ^sync.Sema, threads: ..^thread.Thread) {
	sync.sema_post(proceed)
	for th in threads {
		if th != nil {
			thread.join(th)
			thread.destroy(th)
		}
	}
}

@(test)
test_audio_engine_shared_destroy_drains_previous_owner_after_replacement :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Verify the bounded wait helper returns false cleanly on timeout rather than hanging.
	{
		mu: sync.Mutex
		cv: sync.Cond
		flag := false
		testing.expect(t, !test_wait_cond_flag(&mu, &cv, &flag, 5 * time.Millisecond))
		flag = true
		testing.expect(t, test_wait_cond_flag(&mu, &cv, &flag, 5 * time.Millisecond))
	}

	sc := scene_create({320, 240})
	defer scene_destroy(&sc)

	// Case 1: Handle B replaces Handle A's callback on another thread while A's callback is
	// in-flight, and a third thread destroys Handle A before A's callback returns.
	{
		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		owner_a := eng_a.owner_id
		eng_b, ok_b := audio_engine_from_scene(sc)
		testing.expect(t, ok_b)
		defer audio_engine_destroy(&eng_b)

		State :: struct {
			lock:         sync.Mutex,
			cond:         sync.Cond,
			entered_a:    bool,
			release_a:    bool,
			finished_a:   bool,
			destroy_done: bool,
			b_calls:      int,
			eng_a:        ^Audio_Engine,
			eng_b:        Audio_Engine,
		}
		st := State {
			eng_a = &eng_a,
			eng_b = eng_b,
		}

		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^State)(ud)
				sync.mutex_lock(&s.lock)
				s.entered_a = true
				sync.cond_broadcast(&s.cond)
				for !s.release_a {
					sync.cond_wait(&s.cond, &s.lock)
				}
				s.finished_a = true
				sync.mutex_unlock(&s.lock)
			},
			&st,
		)

		t_notify := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.eng_b.raw,
			)
		})
		if t_notify == nil || !test_wait_cond_flag(&st.lock, &st.cond, &st.entered_a) {
			testing.expect(t, false, "timed out waiting for A callback entry")
			test_release_cond_and_join(&st.lock, &st.cond, &st.release_a, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		t_replace := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(
				s.eng_b,
				proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
					_ = e
					_ = restarted
					sync.atomic_add_explicit(&(^State)(ud).b_calls, 1, .Relaxed)
				},
				s,
			)
		})
		if !testing.expect(t, t_replace != nil) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release_a, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		replace_deadline := time.tick_now()
		for audio_engine_config_observer_pending_setters(eng_b.raw) == 0 &&
		    time.tick_since(replace_deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect_value(t, audio_engine_config_observer_pending_setters(eng_b.raw), 1)

		t_destroy := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_destroy(s.eng_a)
			sync.atomic_store_explicit(&s.destroy_done, true, .Release)
		})
		if !testing.expect(t, t_destroy != nil) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release_a, t_notify, t_replace)
			audio_engine_destroy(&eng_a)
			return
		}

		destroy_deadline := time.tick_now()
		for !audio_engine_config_observer_owner_is_destroying(eng_b.raw, owner_a) &&
		    time.tick_since(destroy_deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, audio_engine_config_observer_owner_is_destroying(eng_b.raw, owner_a))

		// Destroy of A must still be waiting while A's callback has not returned.
		testing.expect(t, !sync.atomic_load_explicit(&st.destroy_done, .Acquire))

		sync.mutex_lock(&st.lock)
		st.release_a = true
		sync.cond_broadcast(&st.cond)
		sync.mutex_unlock(&st.lock)

		thread.join(t_notify)
		thread.destroy(t_notify)
		thread.join(t_destroy)
		thread.destroy(t_destroy)
		thread.join(t_replace)
		thread.destroy(t_replace)

		testing.expect(t, st.finished_a)
		testing.expect(t, sync.atomic_load_explicit(&st.destroy_done, .Acquire))

		// B's replacement callback must remain active after A is destroyed.
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_b.raw,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.b_calls, .Acquire), 1)
	}

	// Case 2: A's callback itself hands ownership to B reentrantly, then another thread destroys A
	// while A's callback is still running. Destroy of A must drain A without detaching B.
	{
		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		owner_a := eng_a.owner_id
		eng_b, ok_b := audio_engine_from_scene(sc)
		testing.expect(t, ok_b)
		defer audio_engine_destroy(&eng_b)

		Handover_State :: struct {
			lock:         sync.Mutex,
			cond:         sync.Cond,
			handed_over:  bool,
			release_a:    bool,
			finished_a:   bool,
			destroy_done: bool,
			b_calls:      int,
			eng_a:        ^Audio_Engine,
			eng_b:        Audio_Engine,
		}
		st := Handover_State {
			eng_a = &eng_a,
			eng_b = eng_b,
		}

		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^Handover_State)(ud)
				audio_engine_set_config_change_callback(
					s.eng_b,
					proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
						_ = e2
						_ = r2
						sync.atomic_add_explicit(&(^Handover_State)(ud2).b_calls, 1, .Relaxed)
					},
					s,
				)
				sync.mutex_lock(&s.lock)
				s.handed_over = true
				sync.cond_broadcast(&s.cond)
				for !s.release_a {
					sync.cond_wait(&s.cond, &s.lock)
				}
				s.finished_a = true
				sync.mutex_unlock(&s.lock)
			},
			&st,
		)

		t_notify := thread.create_and_start_with_poly_data(&st, proc(s: ^Handover_State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.eng_b.raw,
			)
		})
		if t_notify == nil || !test_wait_cond_flag(&st.lock, &st.cond, &st.handed_over) {
			testing.expect(t, false, "timed out waiting for handover callback entry")
			test_release_cond_and_join(&st.lock, &st.cond, &st.release_a, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		t_destroy := thread.create_and_start_with_poly_data(&st, proc(s: ^Handover_State) {
			scoped_autoreleasepool()
			audio_engine_destroy(s.eng_a)
			sync.atomic_store_explicit(&s.destroy_done, true, .Release)
		})
		if !testing.expect(t, t_destroy != nil) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release_a, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		deadline := time.tick_now()
		for !audio_engine_config_observer_owner_is_destroying(eng_b.raw, owner_a) &&
		    time.tick_since(deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, audio_engine_config_observer_owner_is_destroying(eng_b.raw, owner_a))
		testing.expect(t, !sync.atomic_load_explicit(&st.destroy_done, .Acquire))

		sync.mutex_lock(&st.lock)
		st.release_a = true
		sync.cond_broadcast(&st.cond)
		sync.mutex_unlock(&st.lock)

		thread.join(t_notify)
		thread.destroy(t_notify)
		thread.join(t_destroy)
		thread.destroy(t_destroy)

		testing.expect(t, st.finished_a)
		testing.expect(t, sync.atomic_load_explicit(&st.destroy_done, .Acquire))

		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_b.raw,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.b_calls, .Acquire), 1)
	}

	// Case 3: A shared callback clears itself reentrantly via set_config_change_callback(e, nil)
	// while still executing, and another thread destroys the owning handle before the callback
	// returns. Destroy must still discover and drain the active callback, and the observer must
	// detach once the outermost frame exits.
	{
		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		owner_a := eng_a.owner_id
		raw_ref := eng_a.raw
		raw_ref->retain()
		defer raw_ref->release()

		Clear_State :: struct {
			lock:         sync.Mutex,
			cond:         sync.Cond,
			cleared:      bool,
			release_a:    bool,
			finished_a:   bool,
			destroy_done: bool,
			calls:        int,
			eng_a:        ^Audio_Engine,
			raw:          ^AV.AudioEngine,
		}
		st := Clear_State {
			eng_a = &eng_a,
			raw   = raw_ref,
		}

		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = restarted
				s := (^Clear_State)(ud)
				sync.atomic_add_explicit(&s.calls, 1, .Relaxed)
				audio_engine_set_config_change_callback(e, nil)
				sync.mutex_lock(&s.lock)
				s.cleared = true
				sync.cond_broadcast(&s.cond)
				for !s.release_a {
					sync.cond_wait(&s.cond, &s.lock)
				}
				s.finished_a = true
				sync.mutex_unlock(&s.lock)
			},
			&st,
		)

		t_notify := thread.create_and_start_with_poly_data(&st, proc(s: ^Clear_State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw,
			)
		})
		if t_notify == nil || !test_wait_cond_flag(&st.lock, &st.cond, &st.cleared) {
			testing.expect(t, false, "timed out waiting for clear callback entry")
			test_release_cond_and_join(&st.lock, &st.cond, &st.release_a, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		t_destroy := thread.create_and_start_with_poly_data(&st, proc(s: ^Clear_State) {
			scoped_autoreleasepool()
			audio_engine_destroy(s.eng_a)
			sync.atomic_store_explicit(&s.destroy_done, true, .Release)
		})
		if !testing.expect(t, t_destroy != nil) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release_a, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		deadline := time.tick_now()
		for !audio_engine_config_observer_owner_is_destroying(raw_ref, owner_a) &&
		    time.tick_since(deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, audio_engine_config_observer_owner_is_destroying(raw_ref, owner_a))
		testing.expect(t, !sync.atomic_load_explicit(&st.destroy_done, .Acquire))

		sync.mutex_lock(&st.lock)
		st.release_a = true
		sync.cond_broadcast(&st.cond)
		sync.mutex_unlock(&st.lock)

		thread.join(t_notify)
		thread.destroy(t_notify)
		thread.join(t_destroy)
		thread.destroy(t_destroy)

		testing.expect(t, st.finished_a)
		testing.expect(t, sync.atomic_load_explicit(&st.destroy_done, .Acquire))

		// Observer must be detached after the outermost frame exited.
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			raw_ref,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.calls, .Acquire), 1)
	}
}

@(test)
test_audio_engine_shared_destroy_blocks_callback_reregistration :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	sc := scene_create({320, 240})
	defer scene_destroy(&sc)

	// Case 1: Another thread destroys eng_a while its callback is running; the callback tries to
	// re-register a replacement using its `e` argument before returning. The replacement must be
	// ignored so no callback remains registered after destroy returns.
	{
		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		owner_a := eng_a.owner_id
		raw_ref := eng_a.raw
		raw_ref->retain()
		defer raw_ref->release()

		Reregister_State :: struct {
			lock:           sync.Mutex,
			cond:           sync.Cond,
			entered:        bool,
			release:        bool,
			destroy_done:   bool,
			original_calls: int,
			replaced_calls: int,
			eng_a:          ^Audio_Engine,
			raw:            ^AV.AudioEngine,
		}
		st := Reregister_State {
			eng_a = &eng_a,
			raw   = raw_ref,
		}

		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = restarted
				s := (^Reregister_State)(ud)
				sync.atomic_add_explicit(&s.original_calls, 1, .Relaxed)
				sync.mutex_lock(&s.lock)
				s.entered = true
				sync.cond_broadcast(&s.cond)
				for !s.release {
					sync.cond_wait(&s.cond, &s.lock)
				}
				sync.mutex_unlock(&s.lock)
				audio_engine_set_config_change_callback(
					e,
					proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
						_ = e2
						_ = r2
						sync.atomic_add_explicit(
							&(^Reregister_State)(ud2).replaced_calls,
							1,
							.Relaxed,
						)
					},
					s,
				)
			},
			&st,
		)

		t_notify := thread.create_and_start_with_poly_data(&st, proc(s: ^Reregister_State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw,
			)
		})
		if t_notify == nil || !test_wait_cond_flag(&st.lock, &st.cond, &st.entered) {
			testing.expect(t, false, "timed out waiting for reregister callback entry")
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		t_destroy := thread.create_and_start_with_poly_data(&st, proc(s: ^Reregister_State) {
			scoped_autoreleasepool()
			audio_engine_destroy(s.eng_a)
			sync.atomic_store_explicit(&s.destroy_done, true, .Release)
		})
		if !testing.expect(t, t_destroy != nil) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		deadline := time.tick_now()
		for !audio_engine_config_observer_owner_is_destroying(raw_ref, owner_a) &&
		    time.tick_since(deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, audio_engine_config_observer_owner_is_destroying(raw_ref, owner_a))
		testing.expect(t, !sync.atomic_load_explicit(&st.destroy_done, .Acquire))

		sync.mutex_lock(&st.lock)
		st.release = true
		sync.cond_broadcast(&st.cond)
		sync.mutex_unlock(&st.lock)

		thread.join(t_notify)
		thread.destroy(t_notify)
		thread.join(t_destroy)
		thread.destroy(t_destroy)

		testing.expect(t, sync.atomic_load_explicit(&st.destroy_done, .Acquire))
		testing.expect_value(t, sync.atomic_load_explicit(&st.original_calls, .Acquire), 1)

		// Subsequent notifications must not invoke the rejected replacement callback.
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			raw_ref,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.replaced_calls, .Acquire), 0)
	}

	// Case 2: eng_a hands over to eng_b, another thread starts destroying eng_a while eng_a's
	// callback is still running, and eng_a's callback tries to re-register `e` before exiting.
	// eng_b's callback must remain installed and eng_a's replacement must be rejected.
	{
		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		owner_a := eng_a.owner_id
		eng_b, ok_b := audio_engine_from_scene(sc)
		testing.expect(t, ok_b)
		defer audio_engine_destroy(&eng_b)

		Preserve_State :: struct {
			lock:           sync.Mutex,
			cond:           sync.Cond,
			handed_over:    bool,
			release:        bool,
			destroy_done:   bool,
			b_calls:        int,
			replaced_calls: int,
			eng_a:          ^Audio_Engine,
			eng_b:          Audio_Engine,
		}
		st := Preserve_State {
			eng_a = &eng_a,
			eng_b = eng_b,
		}

		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = restarted
				s := (^Preserve_State)(ud)
				audio_engine_set_config_change_callback(
					s.eng_b,
					proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
						_ = e2
						_ = r2
						sync.atomic_add_explicit(&(^Preserve_State)(ud2).b_calls, 1, .Relaxed)
					},
					s,
				)
				sync.mutex_lock(&s.lock)
				s.handed_over = true
				sync.cond_broadcast(&s.cond)
				for !s.release {
					sync.cond_wait(&s.cond, &s.lock)
				}
				sync.mutex_unlock(&s.lock)
				audio_engine_set_config_change_callback(
					e,
					proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
						_ = e2
						_ = r2
						sync.atomic_add_explicit(
							&(^Preserve_State)(ud2).replaced_calls,
							1,
							.Relaxed,
						)
					},
					s,
				)
			},
			&st,
		)

		t_notify := thread.create_and_start_with_poly_data(&st, proc(s: ^Preserve_State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.eng_b.raw,
			)
		})
		if t_notify == nil || !test_wait_cond_flag(&st.lock, &st.cond, &st.handed_over) {
			testing.expect(t, false, "timed out waiting for preserve-handover callback entry")
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		t_destroy := thread.create_and_start_with_poly_data(&st, proc(s: ^Preserve_State) {
			scoped_autoreleasepool()
			audio_engine_destroy(s.eng_a)
			sync.atomic_store_explicit(&s.destroy_done, true, .Release)
		})
		if !testing.expect(t, t_destroy != nil) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		deadline := time.tick_now()
		for !audio_engine_config_observer_owner_is_destroying(eng_b.raw, owner_a) &&
		    time.tick_since(deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, audio_engine_config_observer_owner_is_destroying(eng_b.raw, owner_a))
		testing.expect(t, !sync.atomic_load_explicit(&st.destroy_done, .Acquire))

		sync.mutex_lock(&st.lock)
		st.release = true
		sync.cond_broadcast(&st.cond)
		sync.mutex_unlock(&st.lock)

		thread.join(t_notify)
		thread.destroy(t_notify)
		thread.join(t_destroy)
		thread.destroy(t_destroy)

		testing.expect(t, sync.atomic_load_explicit(&st.destroy_done, .Acquire))

		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_b.raw,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.b_calls, .Acquire), 1)
		testing.expect_value(t, sync.atomic_load_explicit(&st.replaced_calls, .Acquire), 0)
	}
}

@(test)
test_audio_engine_recovery_reenabled_after_leaving_offline_mode :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)

	stream, sok := audio_stream_create(eng, proc(out: [][2]f32, sr: f64, ud: rawptr) {
		_ = out
		_ = sr
		_ = ud
	})
	testing.expect(t, sok)
	defer audio_stream_destroy(&stream, eng)

	// Start in offline mode first so the observer sees manual rendering mode.
	testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 512))
	testing.expect(t, audio_engine_start(eng))

	Capture :: struct {
		calls:     int,
		restarted: bool,
	}
	cap: Capture
	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			c := (^Capture)(ud)
			c.calls += 1
			c.restarted = restarted
		},
		&cap,
	)

	center := NS.NotificationCenter.defaultCenter()
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng.raw)
	testing.expect_value(t, cap.calls, 1)
	testing.expect(t, !cap.restarted)

	// Return to live rendering and start again.
	audio_engine_stop(eng)
	eng.raw->disableManualRenderingMode()
	testing.expect(t, !eng.raw->isInManualRenderingMode())

	if !audio_engine_has_output_hardware(eng.raw) {
		log.warn("SKIP: live audio output unavailable for offline-to-live recovery test")
		return
	}
	if !testing.expect(t, audio_engine_start(eng)) {
		return
	}
	testing.expect(t, audio_engine_is_running(eng))

	// Simulate macOS stopping the live engine on a hardware route change.
	eng.raw->stop()
	testing.expect(t, !audio_engine_is_running(eng))

	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng.raw)
	testing.expect_value(t, cap.calls, 2)
	testing.expect(t, cap.restarted)
	testing.expect(t, audio_engine_is_running(eng))
}

@(test)
test_audio_engine_standalone_destroy_blocks_callback_reregistration :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 512))
	testing.expect(t, audio_engine_start(eng))

	// Hold an extra reference so AVAudioEngine outlives audio_engine_destroy, exposing any
	// leaked replacement observer registered during teardown.
	raw_ref := eng.raw
	raw_ref->retain()
	defer raw_ref->release()

	State :: struct {
		lock:           sync.Mutex,
		cond:           sync.Cond,
		entered:        bool,
		release:        bool,
		destroy_done:   bool,
		original_calls: int,
		replaced_calls: int,
		eng:            ^Audio_Engine,
		raw:            ^AV.AudioEngine,
	}
	st := State {
		eng = &eng,
		raw = raw_ref,
	}

	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = restarted
			s := (^State)(ud)
			sync.atomic_add_explicit(&s.original_calls, 1, .Relaxed)
			sync.mutex_lock(&s.lock)
			s.entered = true
			sync.cond_broadcast(&s.cond)
			for !s.release {
				sync.cond_wait(&s.cond, &s.lock)
			}
			sync.mutex_unlock(&s.lock)
			audio_engine_set_config_change_callback(
				e,
				proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
					_ = e2
					_ = r2
					sync.atomic_add_explicit(&(^State)(ud2).replaced_calls, 1, .Relaxed)
				},
				s,
			)
		},
		&st,
	)

	t_notify := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
		scoped_autoreleasepool()
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			s.raw,
		)
	})
	if t_notify == nil || !test_wait_cond_flag(&st.lock, &st.cond, &st.entered) {
		testing.expect(t, false, "timed out waiting for standalone callback entry")
		test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
		audio_engine_destroy(&eng)
		return
	}

	t_destroy := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
		scoped_autoreleasepool()
		audio_engine_destroy(s.eng)
		sync.atomic_store_explicit(&s.destroy_done, true, .Release)
	})
	if !testing.expect(t, t_destroy != nil) {
		test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
		audio_engine_destroy(&eng)
		return
	}

	deadline := time.tick_now()
	for !audio_engine_config_observer_is_closing(raw_ref) &&
	    time.tick_since(deadline) < time.Second {
		time.sleep(time.Millisecond)
	}
	testing.expect(t, audio_engine_config_observer_is_closing(raw_ref))
	testing.expect(t, !sync.atomic_load_explicit(&st.destroy_done, .Acquire))

	sync.mutex_lock(&st.lock)
	st.release = true
	sync.cond_broadcast(&st.cond)
	sync.mutex_unlock(&st.lock)

	thread.join(t_notify)
	thread.destroy(t_notify)
	thread.join(t_destroy)
	thread.destroy(t_destroy)

	testing.expect(t, sync.atomic_load_explicit(&st.destroy_done, .Acquire))
	testing.expect_value(t, sync.atomic_load_explicit(&st.original_calls, .Acquire), 1)

	// A subsequent notification on the retained engine must not invoke the replacement callback.
	NS.NotificationCenter.defaultCenter()->postNotificationName(
		AV.AudioEngineConfigurationChangeNotification,
		raw_ref,
	)
	testing.expect_value(t, sync.atomic_load_explicit(&st.replaced_calls, .Acquire), 0)
}

@(test)
test_audio_engine_pending_registration_cancelled_when_callback_destroys_engine :: proc(
	t: ^testing.T,
) {
	scoped_autoreleasepool()

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 512))
	testing.expect(t, audio_engine_start(eng))

	// Keep an extra retain so any leaked post-destroy observer can still receive notifications.
	raw_ref := eng.raw
	raw_ref->retain()
	defer raw_ref->release()

	State :: struct {
		lock:          sync.Mutex,
		cond:          sync.Cond,
		entered:       bool,
		release:       bool,
		pending_calls: int,
		eng:           ^Audio_Engine,
		eng_val:       Audio_Engine,
		raw:           ^AV.AudioEngine,
	}
	st := State {
		eng     = &eng,
		eng_val = eng,
		raw     = raw_ref,
	}

	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			_ = restarted
			s := (^State)(ud)
			sync.mutex_lock(&s.lock)
			s.entered = true
			sync.cond_broadcast(&s.cond)
			for !s.release {
				sync.cond_wait(&s.cond, &s.lock)
			}
			sync.mutex_unlock(&s.lock)
			audio_engine_destroy(s.eng)
		},
		&st,
	)

	t_notify := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
		scoped_autoreleasepool()
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			s.raw,
		)
	})
	if t_notify == nil || !test_wait_cond_flag(&st.lock, &st.cond, &st.entered) {
		testing.expect(t, false, "timed out waiting for standalone callback entry")
		test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
		audio_engine_destroy(&eng)
		return
	}

	t_register := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
		scoped_autoreleasepool()
		audio_engine_set_config_change_callback(
			s.eng_val,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				sync.atomic_add_explicit(&(^State)(ud).pending_calls, 1, .Relaxed)
			},
			s,
		)
	})
	if !testing.expect(t, t_register != nil) {
		test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
		return
	}

	deadline := time.tick_now()
	for audio_engine_config_observer_pending_setters(raw_ref) == 0 &&
	    time.tick_since(deadline) < time.Second {
		time.sleep(time.Millisecond)
	}
	testing.expect_value(t, audio_engine_config_observer_pending_setters(raw_ref), 1)

	sync.mutex_lock(&st.lock)
	st.release = true
	sync.cond_broadcast(&st.cond)
	sync.mutex_unlock(&st.lock)

	thread.join(t_notify)
	thread.destroy(t_notify)
	thread.join(t_register)
	thread.destroy(t_register)

	testing.expect(t, eng.raw == nil)
	NS.NotificationCenter.defaultCenter()->postNotificationName(
		AV.AudioEngineConfigurationChangeNotification,
		raw_ref,
	)
	testing.expect_value(t, sync.atomic_load_explicit(&st.pending_calls, .Acquire), 0)

	// Scene-owned shared handle: while eng_a's callback is running and another thread is waiting
	// to replace eng_a's callback, eng_a's callback hands off to eng_b and destroys eng_a.
	// The waiting eng_a registration must be cancelled without overwriting eng_b.
	{
		sc := scene_create({320, 240})
		defer scene_destroy(&sc)

		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		eng_b, ok_b := audio_engine_from_scene(sc)
		testing.expect(t, ok_b)
		defer audio_engine_destroy(&eng_b)

		Shared_State :: struct {
			lock:          sync.Mutex,
			cond:          sync.Cond,
			entered:       bool,
			release:       bool,
			pending_calls: int,
			b_calls:       int,
			eng_a:         ^Audio_Engine,
			eng_a_val:     Audio_Engine,
			eng_b:         Audio_Engine,
		}
		sst := Shared_State {
			eng_a     = &eng_a,
			eng_a_val = eng_a,
			eng_b     = eng_b,
		}

		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^Shared_State)(ud)
				sync.mutex_lock(&s.lock)
				s.entered = true
				sync.cond_broadcast(&s.cond)
				for !s.release {
					sync.cond_wait(&s.cond, &s.lock)
				}
				sync.mutex_unlock(&s.lock)
				audio_engine_set_config_change_callback(
					s.eng_b,
					proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
						_ = e2
						_ = r2
						sync.atomic_add_explicit(&(^Shared_State)(ud2).b_calls, 1, .Relaxed)
					},
					s,
				)
				audio_engine_destroy(s.eng_a)
			},
			&sst,
		)

		t_snotify := thread.create_and_start_with_poly_data(&sst, proc(s: ^Shared_State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.eng_b.raw,
			)
		})
		if t_snotify == nil || !test_wait_cond_flag(&sst.lock, &sst.cond, &sst.entered) {
			testing.expect(t, false, "timed out waiting for shared pending-cancel callback entry")
			test_release_cond_and_join(&sst.lock, &sst.cond, &sst.release, t_snotify)
			audio_engine_destroy(&eng_a)
			return
		}

		t_sreg := thread.create_and_start_with_poly_data(&sst, proc(s: ^Shared_State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(
				s.eng_a_val,
				proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
					_ = e
					_ = restarted
					sync.atomic_add_explicit(&(^Shared_State)(ud).pending_calls, 1, .Relaxed)
				},
				s,
			)
		})
		if !testing.expect(t, t_sreg != nil) {
			test_release_cond_and_join(&sst.lock, &sst.cond, &sst.release, t_snotify)
			return
		}

		s_deadline := time.tick_now()
		for audio_engine_config_observer_pending_setters(eng_b.raw) == 0 &&
		    time.tick_since(s_deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect_value(t, audio_engine_config_observer_pending_setters(eng_b.raw), 1)

		sync.mutex_lock(&sst.lock)
		sst.release = true
		sync.cond_broadcast(&sst.cond)
		sync.mutex_unlock(&sst.lock)

		thread.join(t_snotify)
		thread.destroy(t_snotify)
		thread.join(t_sreg)
		thread.destroy(t_sreg)

		testing.expect(t, eng_a.raw == nil)
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_b.raw,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&sst.pending_calls, .Acquire), 0)
		testing.expect_value(t, sync.atomic_load_explicit(&sst.b_calls, .Acquire), 1)
	}

	// Scene-owned shared handle with no successor: eng_a's callback clears itself and destroys
	// eng_a while another thread is waiting to replace eng_a. The observer stays discoverable
	// until the cancelled waiter unlinks and detaches it, leaving no callback installed.
	{
		sc := scene_create({320, 240})
		defer scene_destroy(&sc)

		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		solo_raw := eng_a.raw
		solo_raw->retain()
		defer solo_raw->release()

		Solo_Shared_State :: struct {
			lock:          sync.Mutex,
			cond:          sync.Cond,
			entered:       bool,
			release:       bool,
			pending_calls: int,
			eng_a:         ^Audio_Engine,
			eng_a_val:     Audio_Engine,
			raw:           ^AV.AudioEngine,
		}
		sst := Solo_Shared_State {
			eng_a     = &eng_a,
			eng_a_val = eng_a,
			raw       = solo_raw,
		}

		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = restarted
				s := (^Solo_Shared_State)(ud)
				sync.mutex_lock(&s.lock)
				s.entered = true
				sync.cond_broadcast(&s.cond)
				for !s.release {
					sync.cond_wait(&s.cond, &s.lock)
				}
				sync.mutex_unlock(&s.lock)
				audio_engine_set_config_change_callback(e, nil)
				audio_engine_destroy(s.eng_a)
			},
			&sst,
		)

		t_snotify := thread.create_and_start_with_poly_data(&sst, proc(s: ^Solo_Shared_State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw,
			)
		})
		if t_snotify == nil || !test_wait_cond_flag(&sst.lock, &sst.cond, &sst.entered) {
			testing.expect(t, false, "timed out waiting for solo shared callback entry")
			test_release_cond_and_join(&sst.lock, &sst.cond, &sst.release, t_snotify)
			audio_engine_destroy(&eng_a)
			return
		}

		t_sreg := thread.create_and_start_with_poly_data(&sst, proc(s: ^Solo_Shared_State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(
				s.eng_a_val,
				proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
					_ = e
					_ = restarted
					sync.atomic_add_explicit(&(^Solo_Shared_State)(ud).pending_calls, 1, .Relaxed)
				},
				s,
			)
		})
		if !testing.expect(t, t_sreg != nil) {
			test_release_cond_and_join(&sst.lock, &sst.cond, &sst.release, t_snotify)
			return
		}

		s_deadline := time.tick_now()
		for audio_engine_config_observer_pending_setters(solo_raw) == 0 &&
		    time.tick_since(s_deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect_value(t, audio_engine_config_observer_pending_setters(solo_raw), 1)

		sync.mutex_lock(&sst.lock)
		sst.release = true
		sync.cond_broadcast(&sst.cond)
		sync.mutex_unlock(&sst.lock)

		thread.join(t_snotify)
		thread.destroy(t_snotify)
		thread.join(t_sreg)
		thread.destroy(t_sreg)

		testing.expect(t, eng_a.raw == nil)
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			solo_raw,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&sst.pending_calls, .Acquire), 0)
	}

	// Sole-owner shared handle after scene teardown (no extra retain): pending setter must retain
	// the engine through cancelled cleanup and balance the retain so AVAudioEngine deallocates.
	{
		Sole_Dealloc :: struct {
			ref_count:   i32,
			deallocated: bool,
		}
		sole_dealloc_release :: proc "c" (s: ^Sole_Dealloc) {
			if s == nil {
				return
			}
			if sync.atomic_sub_explicit(&s.ref_count, 1, .Acq_Rel) == 1 {
				context = runtime.default_context()
				free(s, runtime.heap_allocator())
			}
		}
		Sole_Probe_Ivars :: struct {
			state: ^Sole_Dealloc,
		}
		sole_probe_class :: proc() -> ObjC.Class {
			on_dealloc :: proc "c" (self: ObjC.id, cmd: ObjC.SEL) {
				context = runtime.default_context()
				ivars := (^Sole_Probe_Ivars)(ObjC.object_getIndexedIvars(self))
				if s := ivars.state; s != nil {
					ivars.state = nil
					sync.atomic_store_explicit(&s.deallocated, true, .Release)
					sole_dealloc_release(s)
				}
				sup := ObjC.objc_super {
					receiver    = self,
					super_class = intrinsics.objc_find_class("NSObject"),
				}
				ObjC.objc_msgSendSuper(&sup, cmd)
			}
			cls := ObjC.objc_lookUpClass("SkadiTestSoleSharedDeallocProbe")
			if cls == nil {
				cls = ObjC.objc_allocateClassPair(
					intrinsics.objc_find_class("NSObject"),
					"SkadiTestSoleSharedDeallocProbe",
					0,
				)
				ObjC.class_addMethod(
					cls,
					intrinsics.objc_find_selector("dealloc"),
					auto_cast on_dealloc,
					"v@:",
				)
				ObjC.objc_registerClassPair(cls)
			}
			return cls
		}

		// Construct a shared handle owning the sole reference to AVAudioEngine so any unbalanced
		// retain or early deallocation before cancelled cleanup is caught directly by the probe.
		sole_raw := AV.AudioEngine.alloc()->init()
		testing.expect(t, sole_raw != nil)
		eng_a := Audio_Engine {
			raw      = sole_raw,
			shared   = true,
			owner_id = 1,
		}

		dstate, derr := new(Sole_Dealloc, runtime.heap_allocator())
		testing.expect(t, derr == nil && dstate != nil)
		dstate.ref_count = 1
		defer sole_dealloc_release(dstate)

		probe_key: u8
		probe := (^NS.Object)(
			ObjC.class_createInstance(sole_probe_class(), size_of(Sole_Probe_Ivars)),
		)
		testing.expect(t, probe != nil)
		if probe != nil {
			sync.atomic_add_explicit(&dstate.ref_count, 1, .Relaxed)
			(^Sole_Probe_Ivars)(ObjC.object_getIndexedIvars(probe)).state = dstate
			ObjC.objc_setAssociatedObject(eng_a.raw, &probe_key, probe, .Retain)
			probe->release()
		}

		Sole_State :: struct {
			lock:          sync.Mutex,
			cond:          sync.Cond,
			entered:       bool,
			release:       bool,
			destroy_in_cb: bool,
			pending_calls: int,
			eng_a:         ^Audio_Engine,
			eng_a_val:     Audio_Engine,
		}
		sst := Sole_State {
			eng_a     = &eng_a,
			eng_a_val = eng_a,
		}

		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = restarted
				s := (^Sole_State)(ud)
				sync.mutex_lock(&s.lock)
				s.entered = true
				sync.cond_broadcast(&s.cond)
				for !s.release {
					sync.cond_wait(&s.cond, &s.lock)
				}
				should_destroy := s.destroy_in_cb
				sync.mutex_unlock(&s.lock)
				audio_engine_set_config_change_callback(e, nil)
				if should_destroy {
					audio_engine_destroy(s.eng_a)
				}
			},
			&sst,
		)

		t_snotify := thread.create_and_start_with_poly_data(&sst, proc(s: ^Sole_State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.eng_a_val.raw,
			)
		})
		if t_snotify == nil || !test_wait_cond_flag(&sst.lock, &sst.cond, &sst.entered) {
			testing.expect(t, false, "timed out waiting for sole shared callback entry")
			test_release_cond_and_join(&sst.lock, &sst.cond, &sst.release, t_snotify)
			audio_engine_destroy(&eng_a)
			return
		}

		t_sreg := thread.create_and_start_with_poly_data(&sst, proc(s: ^Sole_State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(
				s.eng_a_val,
				proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
					_ = e
					_ = restarted
					sync.atomic_add_explicit(&(^Sole_State)(ud).pending_calls, 1, .Relaxed)
				},
				s,
			)
		})
		if !testing.expect(t, t_sreg != nil) {
			test_release_cond_and_join(&sst.lock, &sst.cond, &sst.release, t_snotify)
			audio_engine_destroy(&eng_a)
			return
		}

		s_deadline := time.tick_now()
		for audio_engine_config_observer_pending_setters(eng_a.raw) == 0 &&
		    time.tick_since(s_deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		if !testing.expect_value(t, audio_engine_config_observer_pending_setters(eng_a.raw), 1) {
			// Keep eng_a alive until t_sreg exits so a delayed worker cannot touch a freed engine.
			test_release_cond_and_join(&sst.lock, &sst.cond, &sst.release, t_snotify)
			thread.join(t_sreg)
			thread.destroy(t_sreg)
			audio_engine_destroy(&eng_a)
			return
		}

		sync.mutex_lock(&sst.lock)
		sst.destroy_in_cb = true
		sst.release = true
		sync.cond_broadcast(&sst.cond)
		sync.mutex_unlock(&sst.lock)

		thread.join(t_snotify)
		thread.destroy(t_snotify)
		thread.join(t_sreg)
		thread.destroy(t_sreg)

		testing.expect(t, eng_a.raw == nil)
		testing.expect_value(t, sync.atomic_load_explicit(&sst.pending_calls, .Acquire), 0)

		dealloc_deadline := time.tick_now()
		for !sync.atomic_load_explicit(&dstate.deallocated, .Acquire) &&
		    time.tick_since(dealloc_deadline) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, sync.atomic_load_explicit(&dstate.deallocated, .Acquire))
	}
}

@(test)
test_audio_engine_cancelled_external_replacement_drains_active_same_owner :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Case 1: Standalone external replacement waiting on an active callback (plus an external
	// replacement arriving after teardown sets `closing`) must still drain the active callback
	// before returning so callers never free `user_data` while the callback is still running.
	{
		eng, ok := audio_engine_create()
		testing.expect(t, ok)
		testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng))

		raw_ref := eng.raw
		raw_ref->retain()
		defer raw_ref->release()

		State :: struct {
			lock:                    sync.Mutex,
			cond:                    sync.Cond,
			entered:                 bool,
			release:                 bool,
			cb_finished:             bool,
			replace_done:            bool,
			replace_saw_cb_finished: bool,
			early_done:              bool,
			early_saw_cb_finished:   bool,
			replaced_calls:          int,
			eng:                     ^Audio_Engine,
			eng_val:                 Audio_Engine,
			raw:                     ^AV.AudioEngine,
		}
		st := State {
			eng     = &eng,
			eng_val = eng,
			raw     = raw_ref,
		}

		audio_engine_set_config_change_callback(
			eng,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^State)(ud)
				sync.mutex_lock(&s.lock)
				s.entered = true
				sync.cond_broadcast(&s.cond)
				for !s.release {
					sync.cond_wait(&s.cond, &s.lock)
				}
				sync.mutex_unlock(&s.lock)
				sync.atomic_store_explicit(&s.cb_finished, true, .Release)
			},
			&st,
		)

		t_notify := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw,
			)
		})
		if t_notify == nil || !test_wait_cond_flag(&st.lock, &st.cond, &st.entered) {
			testing.expect(t, false, "timed out waiting for standalone callback entry")
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
			audio_engine_destroy(&eng)
			return
		}

		t_replace := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(
				s.eng_val,
				proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
					_ = e
					_ = restarted
					sync.atomic_add_explicit(&(^State)(ud).replaced_calls, 1, .Relaxed)
				},
				s,
			)
			finished := sync.atomic_load_explicit(&s.cb_finished, .Acquire)
			sync.atomic_store_explicit(&s.replace_saw_cb_finished, finished, .Release)
			sync.atomic_store_explicit(&s.replace_done, true, .Release)
		})
		if !testing.expect(t, t_replace != nil) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
			audio_engine_destroy(&eng)
			return
		}

		d1 := time.tick_now()
		for audio_engine_config_observer_pending_setters(raw_ref) == 0 &&
		    time.tick_since(d1) < time.Second {
			time.sleep(time.Millisecond)
		}
		if !testing.expect_value(t, audio_engine_config_observer_pending_setters(raw_ref), 1) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify, t_replace)
			audio_engine_destroy(&eng)
			return
		}

		t_destroy := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_destroy(s.eng)
		})
		if !testing.expect(t, t_destroy != nil) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify, t_replace)
			audio_engine_destroy(&eng)
			return
		}

		// Wait until teardown marks `closing` and `t_replace` wakes and unlinks its pending node.
		d2 := time.tick_now()
		for (!audio_engine_config_observer_is_closing(raw_ref) ||
			    audio_engine_config_observer_pending_setters(raw_ref) != 0) &&
		    time.tick_since(d2) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, audio_engine_config_observer_is_closing(raw_ref))
		testing.expect_value(t, audio_engine_config_observer_pending_setters(raw_ref), 0)

		// Also spawn a second external replacement after `closing` is already set.
		t_early := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(
				s.eng_val,
				proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
					_ = e
					_ = restarted
					sync.atomic_add_explicit(&(^State)(ud).replaced_calls, 1, .Relaxed)
				},
				s,
			)
			finished := sync.atomic_load_explicit(&s.cb_finished, .Acquire)
			sync.atomic_store_explicit(&s.early_saw_cb_finished, finished, .Release)
			sync.atomic_store_explicit(&s.early_done, true, .Release)
		})
		if !testing.expect(t, t_early != nil) {
			test_release_cond_and_join(
				&st.lock,
				&st.cond,
				&st.release,
				t_notify,
				t_destroy,
				t_replace,
			)
			return
		}

		// Wait until both cancelled/post-closing replacements are blocked draining the callback.
		d3 := time.tick_now()
		for audio_engine_config_observer_draining_setters(raw_ref) < 2 &&
		    time.tick_since(d3) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect_value(t, audio_engine_config_observer_draining_setters(raw_ref), 2)
		testing.expect(
			t,
			!sync.atomic_load_explicit(&st.replace_done, .Acquire),
			"cancelled standalone replacement returned while active callback was still running",
		)
		testing.expect(
			t,
			!sync.atomic_load_explicit(&st.early_done, .Acquire),
			"post-closing standalone replacement returned while active callback was still running",
		)

		test_release_cond_and_join(
			&st.lock,
			&st.cond,
			&st.release,
			t_notify,
			t_destroy,
			t_replace,
			t_early,
		)

		testing.expect_value(t, audio_engine_config_observer_draining_setters(raw_ref), 0)
		testing.expect(t, sync.atomic_load_explicit(&st.cb_finished, .Acquire))
		testing.expect(t, sync.atomic_load_explicit(&st.replace_done, .Acquire))
		testing.expect(t, sync.atomic_load_explicit(&st.replace_saw_cb_finished, .Acquire))
		testing.expect(t, sync.atomic_load_explicit(&st.early_done, .Acquire))
		testing.expect(t, sync.atomic_load_explicit(&st.early_saw_cb_finished, .Acquire))

		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			raw_ref,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.replaced_calls, .Acquire), 0)
	}

	// Case 2: Shared same-owner external replacement cancelled by destroy must drain active
	// deliveries for that same owner before returning.
	{
		sc := scene_create({320, 240})
		defer scene_destroy(&sc)

		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		owner_a := eng_a.owner_id
		raw_ref := eng_a.raw
		raw_ref->retain()
		defer raw_ref->release()

		Shared_State :: struct {
			lock:                    sync.Mutex,
			cond:                    sync.Cond,
			entered:                 bool,
			release:                 bool,
			cb_finished:             bool,
			replace_done:            bool,
			replace_saw_cb_finished: bool,
			early_done:              bool,
			early_saw_cb_finished:   bool,
			replaced_calls:          int,
			eng_a:                   ^Audio_Engine,
			eng_a_val:               Audio_Engine,
			raw:                     ^AV.AudioEngine,
		}
		st := Shared_State {
			eng_a     = &eng_a,
			eng_a_val = eng_a,
			raw       = raw_ref,
		}

		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^Shared_State)(ud)
				sync.mutex_lock(&s.lock)
				s.entered = true
				sync.cond_broadcast(&s.cond)
				for !s.release {
					sync.cond_wait(&s.cond, &s.lock)
				}
				sync.mutex_unlock(&s.lock)
				sync.atomic_store_explicit(&s.cb_finished, true, .Release)
			},
			&st,
		)

		t_notify := thread.create_and_start_with_poly_data(&st, proc(s: ^Shared_State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw,
			)
		})
		if t_notify == nil || !test_wait_cond_flag(&st.lock, &st.cond, &st.entered) {
			testing.expect(t, false, "timed out waiting for shared callback entry")
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		t_replace := thread.create_and_start_with_poly_data(&st, proc(s: ^Shared_State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(
				s.eng_a_val,
				proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
					_ = e
					_ = restarted
					sync.atomic_add_explicit(&(^Shared_State)(ud).replaced_calls, 1, .Relaxed)
				},
				s,
			)
			finished := sync.atomic_load_explicit(&s.cb_finished, .Acquire)
			sync.atomic_store_explicit(&s.replace_saw_cb_finished, finished, .Release)
			sync.atomic_store_explicit(&s.replace_done, true, .Release)
		})
		if !testing.expect(t, t_replace != nil) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify)
			audio_engine_destroy(&eng_a)
			return
		}

		d1 := time.tick_now()
		for audio_engine_config_observer_pending_setters(raw_ref) == 0 &&
		    time.tick_since(d1) < time.Second {
			time.sleep(time.Millisecond)
		}
		if !testing.expect_value(t, audio_engine_config_observer_pending_setters(raw_ref), 1) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify, t_replace)
			audio_engine_destroy(&eng_a)
			return
		}

		t_destroy := thread.create_and_start_with_poly_data(&st, proc(s: ^Shared_State) {
			scoped_autoreleasepool()
			audio_engine_destroy(s.eng_a)
		})
		if !testing.expect(t, t_destroy != nil) {
			test_release_cond_and_join(&st.lock, &st.cond, &st.release, t_notify, t_replace)
			audio_engine_destroy(&eng_a)
			return
		}

		d2 := time.tick_now()
		for (!audio_engine_config_observer_owner_is_destroying(raw_ref, owner_a) ||
			    audio_engine_config_observer_pending_setters(raw_ref) != 0) &&
		    time.tick_since(d2) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, audio_engine_config_observer_owner_is_destroying(raw_ref, owner_a))
		testing.expect_value(t, audio_engine_config_observer_pending_setters(raw_ref), 0)

		t_early := thread.create_and_start_with_poly_data(&st, proc(s: ^Shared_State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(
				s.eng_a_val,
				proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
					_ = e
					_ = restarted
					sync.atomic_add_explicit(&(^Shared_State)(ud).replaced_calls, 1, .Relaxed)
				},
				s,
			)
			finished := sync.atomic_load_explicit(&s.cb_finished, .Acquire)
			sync.atomic_store_explicit(&s.early_saw_cb_finished, finished, .Release)
			sync.atomic_store_explicit(&s.early_done, true, .Release)
		})
		if !testing.expect(t, t_early != nil) {
			test_release_cond_and_join(
				&st.lock,
				&st.cond,
				&st.release,
				t_notify,
				t_destroy,
				t_replace,
			)
			return
		}

		d3 := time.tick_now()
		for audio_engine_config_observer_draining_setters(raw_ref) < 2 &&
		    time.tick_since(d3) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect_value(t, audio_engine_config_observer_draining_setters(raw_ref), 2)
		testing.expect(
			t,
			!sync.atomic_load_explicit(&st.replace_done, .Acquire),
			"cancelled shared replacement returned while same-owner callback was still running",
		)
		testing.expect(
			t,
			!sync.atomic_load_explicit(&st.early_done, .Acquire),
			"post-destroy shared replacement returned while same-owner callback was still running",
		)

		test_release_cond_and_join(
			&st.lock,
			&st.cond,
			&st.release,
			t_notify,
			t_destroy,
			t_replace,
			t_early,
		)

		testing.expect_value(t, audio_engine_config_observer_draining_setters(raw_ref), 0)
		testing.expect(t, sync.atomic_load_explicit(&st.cb_finished, .Acquire))
		testing.expect(t, sync.atomic_load_explicit(&st.replace_done, .Acquire))
		testing.expect(t, sync.atomic_load_explicit(&st.replace_saw_cb_finished, .Acquire))
		testing.expect(t, sync.atomic_load_explicit(&st.early_done, .Acquire))
		testing.expect(t, sync.atomic_load_explicit(&st.early_saw_cb_finished, .Acquire))

		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			raw_ref,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.replaced_calls, .Acquire), 0)
	}
}

@(test)
test_audio_engine_shared_destroy_of_idle_owner_does_not_wait_on_active_other_owner :: proc(
	t: ^testing.T,
) {
	scoped_autoreleasepool()

	sc := scene_create({320, 240})
	defer scene_destroy(&sc)

	eng_a, ok_a := audio_engine_from_scene(sc)
	testing.expect(t, ok_a)
	defer audio_engine_destroy(&eng_a)

	eng_b, ok_b := audio_engine_from_scene(sc)
	testing.expect(t, ok_b)
	defer audio_engine_destroy(&eng_b)

	State :: struct {
		lock:           sync.Mutex,
		cond:           sync.Cond,
		eng_b:          ^Audio_Engine,
		destroy_thread: ^thread.Thread,
		b_calls:        int,
		b_destroy_done: bool,
		joined_in_cb:   bool,
	}
	st := State {
		eng_b = &eng_b,
	}

	// A's callback hands ownership to B, then waits for another thread to destroy B. Because no
	// callback belonging to B is running, destroying B must return without waiting for A.
	audio_engine_set_config_change_callback(
		eng_a,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			_ = restarted
			s := (^State)(ud)
			audio_engine_set_config_change_callback(
				s.eng_b^,
				proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
					_ = e2
					_ = r2
					sync.atomic_add_explicit(&(^State)(ud2).b_calls, 1, .Relaxed)
				},
				s,
			)
			t_destroy_b := thread.create_and_start_with_poly_data(s, proc(st_b: ^State) {
				scoped_autoreleasepool()
				audio_engine_destroy(st_b.eng_b)
				sync.mutex_lock(&st_b.lock)
				st_b.b_destroy_done = true
				sync.cond_broadcast(&st_b.cond)
				sync.mutex_unlock(&st_b.lock)
			})
			if t_destroy_b == nil {
				return
			}
			// Bound the in-callback wait so a regression where destroying idle B waits for A
			// exits delivery and fails cleanly instead of deadlocking the test runner.
			if test_wait_cond_flag(&s.lock, &s.cond, &s.b_destroy_done) {
				thread.join(t_destroy_b)
				thread.destroy(t_destroy_b)
				s.joined_in_cb = true
			} else {
				s.destroy_thread = t_destroy_b
			}
		},
		&st,
	)

	NS.NotificationCenter.defaultCenter()->postNotificationName(
		AV.AudioEngineConfigurationChangeNotification,
		eng_a.raw,
	)

	if st.destroy_thread != nil {
		thread.join(st.destroy_thread)
		thread.destroy(st.destroy_thread)
	}

	testing.expect(t, st.joined_in_cb)
	testing.expect(t, st.b_destroy_done)
	testing.expect(t, eng_b.raw == nil)

	// Observer must have detached when A exited with B's callback already cleared.
	NS.NotificationCenter.defaultCenter()->postNotificationName(
		AV.AudioEngineConfigurationChangeNotification,
		eng_a.raw,
	)
	testing.expect_value(t, sync.atomic_load_explicit(&st.b_calls, .Acquire), 0)
}

@(private = "file")
Pending_Reg_Cancel_Result :: struct {
	ok_setup:      bool,
	timed_out:     bool,
	worker_joined: bool,
	eng_b_cleared: bool,
	a_calls:       int,
	b_calls:       int,
}

@(private = "file")
run_pending_registration_cancel_case :: proc(
	wait_budget: time.Duration,
	worker_gate: ^sync.Sema = nil,
	abort_worker: ^bool = nil,
	delivery_exited: ^bool = nil,
	post_second_notification := true,
) -> Pending_Reg_Cancel_Result {
	scoped_autoreleasepool()

	sc := scene_create({320, 240})
	defer scene_destroy(&sc)

	eng_a, ok_a := audio_engine_from_scene(sc)
	defer audio_engine_destroy(&eng_a)

	eng_b, ok_b := audio_engine_from_scene(sc)
	defer audio_engine_destroy(&eng_b)
	if !ok_a || !ok_b {
		return {}
	}

	State :: struct {
		lock:           sync.Mutex,
		cond:           sync.Cond,
		eng_b:          ^Audio_Engine,
		eng_b_val:      Audio_Engine,
		wait_budget:    time.Duration,
		worker_gate:    ^sync.Sema,
		abort_worker:   ^bool,
		pending_thread: ^thread.Thread,
		worker_done:    bool,
		timed_out:      bool,
		a_calls:        int,
		b_calls:        int,
		worker_joined:  bool,
	}
	st := State {
		eng_b        = &eng_b,
		eng_b_val    = eng_b,
		wait_budget  = wait_budget,
		worker_gate  = worker_gate,
		abort_worker = abort_worker,
	}

	// While A's callback is executing, spawn a worker registering B, wait until it is pending,
	// destroy B, and join the worker before A returns. Cancelling B must wake the worker so A
	// never deadlocks on join.
	audio_engine_set_config_change_callback(
		eng_a,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = restarted
			s := (^State)(ud)
			if sync.atomic_add_explicit(&s.a_calls, 1, .Acq_Rel) != 0 {
				return
			}
			t_reg := thread.create_and_start_with_poly_data(s, proc(st_b: ^State) {
					scoped_autoreleasepool()
					defer {
						sync.mutex_lock(&st_b.lock)
						st_b.worker_done = true
						sync.cond_broadcast(&st_b.cond)
						sync.mutex_unlock(&st_b.lock)
					}
					if st_b.worker_gate != nil {
						sync.sema_wait(st_b.worker_gate)
					}
					if st_b.abort_worker != nil &&
					   sync.atomic_load_explicit(st_b.abort_worker, .Acquire) {
						return
					}
					audio_engine_set_config_change_callback(
						st_b.eng_b_val,
						proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
							_ = e2
							_ = r2
							sync.atomic_add_explicit(&(^State)(ud2).b_calls, 1, .Relaxed)
						},
						st_b,
					)
				})
			if t_reg == nil {
				return
			}
			deadline := time.tick_now()
			for audio_engine_config_observer_pending_setters(e.raw) == 0 &&
			    time.tick_since(deadline) < s.wait_budget {
				time.sleep(time.Millisecond)
			}
			// On timeout, return from delivery before joining so a delayed worker calling
			// audio_engine_set_config_change_callback cannot deadlock waiting for A to finish.
			if audio_engine_config_observer_pending_setters(e.raw) == 0 {
				s.pending_thread = t_reg
				sync.atomic_store_explicit(&s.timed_out, true, .Release)
				return
			}
			audio_engine_destroy(s.eng_b)
			// Bound the post-cancel wait too so a regression that fails to wake t_reg exits
			// delivery and fails cleanly rather than hanging on thread.join.
			if test_wait_cond_flag(&s.lock, &s.cond, &s.worker_done, s.wait_budget) {
				thread.join(t_reg)
				thread.destroy(t_reg)
				sync.atomic_store_explicit(&s.worker_joined, true, .Release)
			} else {
				s.pending_thread = t_reg
				sync.atomic_store_explicit(&s.timed_out, true, .Release)
			}
		},
		&st,
	)

	NS.NotificationCenter.defaultCenter()->postNotificationName(
		AV.AudioEngineConfigurationChangeNotification,
		eng_a.raw,
	)
	if delivery_exited != nil {
		sync.atomic_store_explicit(delivery_exited, true, .Release)
	}

	if st.pending_thread != nil {
		thread.join(st.pending_thread)
		thread.destroy(st.pending_thread)
		audio_engine_destroy(&eng_b)
	}

	timed_out := sync.atomic_load_explicit(&st.timed_out, .Acquire)
	if post_second_notification && !timed_out {
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_a.raw,
		)
	}

	return Pending_Reg_Cancel_Result {
		ok_setup = true,
		timed_out = timed_out,
		worker_joined = sync.atomic_load_explicit(&st.worker_joined, .Acquire),
		eng_b_cleared = eng_b.raw == nil,
		a_calls = sync.atomic_load_explicit(&st.a_calls, .Acquire),
		b_calls = sync.atomic_load_explicit(&st.b_calls, .Acquire),
	}
}

@(test)
test_audio_engine_cancelled_pending_registration_wakes_during_active_callback :: proc(
	t: ^testing.T,
) {
	res := run_pending_registration_cancel_case(time.Second)
	testing.expect(t, res.ok_setup)
	testing.expect(t, !res.timed_out)
	testing.expect(t, res.worker_joined)
	testing.expect(t, res.eng_b_cleared)
	// A's callback must still be active and B's cancelled registration must never fire.
	testing.expect_value(t, res.a_calls, 2)
	testing.expect_value(t, res.b_calls, 0)
}

@(test)
test_audio_engine_cancelled_pending_registration_timeout_does_not_deadlock :: proc(t: ^testing.T) {
	Run_Ctx :: struct {
		worker_gate:     sync.Sema,
		abort_worker:    bool,
		delivery_exited: bool,
		res:             Pending_Reg_Cancel_Result,
	}
	ctx: Run_Ctx

	t_run := thread.create_and_start_with_poly_data(&ctx, proc(c: ^Run_Ctx) {
		c.res = run_pending_registration_cancel_case(
			10 * time.Millisecond,
			&c.worker_gate,
			&c.abort_worker,
			&c.delivery_exited,
			post_second_notification = false,
		)
	})
	testing.expect(t, t_run != nil)
	if t_run == nil {
		return
	}

	// Keep the registration worker delayed past wait_budget. On timeout, A's callback must return
	// from delivery before joining the worker; blocking on join inside delivery would deadlock
	// once the delayed worker calls audio_engine_set_config_change_callback.
	wait_start := time.tick_now()
	for !sync.atomic_load_explicit(&ctx.delivery_exited, .Acquire) &&
	    time.tick_since(wait_start) < 200 * time.Millisecond {
		time.sleep(time.Millisecond)
	}
	exited_delivery := sync.atomic_load_explicit(&ctx.delivery_exited, .Acquire)
	if !exited_delivery {
		// Unblock the delayed worker cleanly on failure so the test runner does not hang.
		sync.atomic_store_explicit(&ctx.abort_worker, true, .Release)
	}
	sync.sema_post(&ctx.worker_gate)
	thread.join(t_run)
	thread.destroy(t_run)

	testing.expect(t, exited_delivery)
	testing.expect(t, ctx.res.ok_setup)
	testing.expect(t, ctx.res.timed_out)
	testing.expect(t, !ctx.res.worker_joined)
	testing.expect(t, ctx.res.eng_b_cleared)
	testing.expect_value(t, ctx.res.a_calls, 1)
}

@(private = "file")
Test_Rendezvous :: struct {
	lock:    sync.Mutex,
	cond:    sync.Cond,
	arrived: int,
	failed:  bool,
}

@(private = "file")
test_rendezvous_wait :: proc(
	rv: ^Test_Rendezvous,
	target := 2,
	timeout := 2 * time.Second,
) -> bool {
	deadline := time.tick_now()
	sync.mutex_lock(&rv.lock)
	defer sync.mutex_unlock(&rv.lock)
	rv.arrived += 1
	if rv.arrived >= target {
		sync.cond_broadcast(&rv.cond)
		return !rv.failed
	}
	for rv.arrived < target && !rv.failed {
		elapsed := time.tick_since(deadline)
		if elapsed >= timeout {
			rv.failed = true
			sync.cond_broadcast(&rv.cond)
			return false
		}
		sync.cond_wait_with_timeout(&rv.cond, &rv.lock, timeout - elapsed)
	}
	return !rv.failed
}

@(private = "file")
test_rendezvous_cancel :: proc(rv: ^Test_Rendezvous) {
	sync.mutex_lock(&rv.lock)
	rv.failed = true
	sync.cond_broadcast(&rv.cond)
	sync.mutex_unlock(&rv.lock)
}

@(test)
test_audio_engine_cross_engine_callback_replacement_does_not_deadlock :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Verify timed rendezvous returns false cleanly when a peer never arrives.
	{
		rv: Test_Rendezvous
		testing.expect(t, !test_rendezvous_wait(&rv, 2, 5 * time.Millisecond))
		testing.expect(t, rv.failed)
	}

	eng1, ok1 := audio_engine_create()
	testing.expect(t, ok1)
	defer audio_engine_destroy(&eng1)
	testing.expect(t, audio_engine_enable_offline(eng1, 48000, 2, 512))
	testing.expect(t, audio_engine_start(eng1))

	eng2, ok2 := audio_engine_create()
	testing.expect(t, ok2)
	defer audio_engine_destroy(&eng2)
	testing.expect(t, audio_engine_enable_offline(eng2, 48000, 2, 512))
	testing.expect(t, audio_engine_start(eng2))

	Cross_State :: struct {
		ready:     Test_Rendezvous,
		eng1:      Audio_Engine,
		eng2:      Audio_Engine,
		new1_hits: int,
		new2_hits: int,
	}
	st := Cross_State {
		eng1 = eng1,
		eng2 = eng2,
	}

	// Both callbacks rendezvous via timed barrier and simultaneously replace each other's callback.
	audio_engine_set_config_change_callback(
		eng1,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			_ = restarted
			s := (^Cross_State)(ud)
			if !test_rendezvous_wait(&s.ready) {
				return
			}
			audio_engine_set_config_change_callback(
				s.eng2,
				proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
					_ = e2
					_ = r2
					sync.atomic_add_explicit(&(^Cross_State)(ud2).new2_hits, 1, .Relaxed)
				},
				s,
			)
		},
		&st,
	)
	audio_engine_set_config_change_callback(
		eng2,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			_ = restarted
			s := (^Cross_State)(ud)
			if !test_rendezvous_wait(&s.ready) {
				return
			}
			audio_engine_set_config_change_callback(
				s.eng1,
				proc(e1: Audio_Engine, r1: bool, ud1: rawptr) {
					_ = e1
					_ = r1
					sync.atomic_add_explicit(&(^Cross_State)(ud1).new1_hits, 1, .Relaxed)
				},
				s,
			)
		},
		&st,
	)

	t1 := thread.create_and_start_with_poly_data(&st, proc(s: ^Cross_State) {
		scoped_autoreleasepool()
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			s.eng1.raw,
		)
	})
	t2 := thread.create_and_start_with_poly_data(&st, proc(s: ^Cross_State) {
		scoped_autoreleasepool()
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			s.eng2.raw,
		)
	})
	testing.expect(t, t1 != nil && t2 != nil)
	if t1 == nil || t2 == nil {
		test_rendezvous_cancel(&st.ready)
	}
	if t1 != nil {
		thread.join(t1)
		thread.destroy(t1)
	}
	if t2 != nil {
		thread.join(t2)
		thread.destroy(t2)
	}
	testing.expect(t, !st.ready.failed)
	if st.ready.failed {
		return
	}

	// Both replacements must be installed and active on subsequent notifications.
	center := NS.NotificationCenter.defaultCenter()
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng1.raw)
	center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, eng2.raw)
	testing.expect_value(t, sync.atomic_load_explicit(&st.new1_hits, .Acquire), 1)
	testing.expect_value(t, sync.atomic_load_explicit(&st.new2_hits, .Acquire), 1)
}

@(test)
test_audio_engine_cross_engine_destroy_does_not_deadlock :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Case 1: Two standalone engines deliver concurrently and each callback destroys the other.
	{
		eng1, ok1 := audio_engine_create()
		testing.expect(t, ok1)
		defer audio_engine_destroy(&eng1)
		testing.expect(t, audio_engine_enable_offline(eng1, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng1))

		eng2, ok2 := audio_engine_create()
		testing.expect(t, ok2)
		defer audio_engine_destroy(&eng2)
		testing.expect(t, audio_engine_enable_offline(eng2, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng2))

		raw1 := eng1.raw
		raw1->retain()
		defer raw1->release()
		raw2 := eng2.raw
		raw2->retain()
		defer raw2->release()

		Cross_Destroy :: struct {
			ready: Test_Rendezvous,
			eng1:  ^Audio_Engine,
			eng2:  ^Audio_Engine,
			raw1:  ^AV.AudioEngine,
			raw2:  ^AV.AudioEngine,
			hits1: int,
			hits2: int,
		}
		st := Cross_Destroy {
			eng1 = &eng1,
			eng2 = &eng2,
			raw1 = raw1,
			raw2 = raw2,
		}

		audio_engine_set_config_change_callback(
			eng1,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^Cross_Destroy)(ud)
				sync.atomic_add_explicit(&s.hits1, 1, .Relaxed)
				if !test_rendezvous_wait(&s.ready) {
					return
				}
				audio_engine_destroy(s.eng2)
			},
			&st,
		)
		audio_engine_set_config_change_callback(
			eng2,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^Cross_Destroy)(ud)
				sync.atomic_add_explicit(&s.hits2, 1, .Relaxed)
				if !test_rendezvous_wait(&s.ready) {
					return
				}
				audio_engine_destroy(s.eng1)
			},
			&st,
		)

		t1 := thread.create_and_start_with_poly_data(&st, proc(s: ^Cross_Destroy) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw1,
			)
		})
		t2 := thread.create_and_start_with_poly_data(&st, proc(s: ^Cross_Destroy) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw2,
			)
		})
		testing.expect(t, t1 != nil && t2 != nil)
		if t1 == nil || t2 == nil {
			test_rendezvous_cancel(&st.ready)
		}
		if t1 != nil {
			thread.join(t1)
			thread.destroy(t1)
		}
		if t2 != nil {
			thread.join(t2)
			thread.destroy(t2)
		}
		testing.expect(t, !st.ready.failed)
		if st.ready.failed {
			return
		}

		testing.expect(t, eng1.raw == nil)
		testing.expect(t, eng2.raw == nil)

		// Both observers must be detached after the deliveries exit.
		center := NS.NotificationCenter.defaultCenter()
		center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, raw1)
		center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, raw2)
		testing.expect_value(t, sync.atomic_load_explicit(&st.hits1, .Acquire), 1)
		testing.expect_value(t, sync.atomic_load_explicit(&st.hits2, .Acquire), 1)
	}

	// Case 2: Two scene-owned shared handles deliver concurrently and each destroys the other.
	{
		sc1 := scene_create({320, 240})
		defer scene_destroy(&sc1)
		sc2 := scene_create({320, 240})
		defer scene_destroy(&sc2)

		eng1, ok1 := audio_engine_from_scene(sc1)
		testing.expect(t, ok1)
		defer audio_engine_destroy(&eng1)
		eng2, ok2 := audio_engine_from_scene(sc2)
		testing.expect(t, ok2)
		defer audio_engine_destroy(&eng2)

		raw1 := eng1.raw
		raw1->retain()
		defer raw1->release()
		raw2 := eng2.raw
		raw2->retain()
		defer raw2->release()

		Shared_Destroy :: struct {
			ready: Test_Rendezvous,
			eng1:  ^Audio_Engine,
			eng2:  ^Audio_Engine,
			raw1:  ^AV.AudioEngine,
			raw2:  ^AV.AudioEngine,
			hits1: int,
			hits2: int,
		}
		st := Shared_Destroy {
			eng1 = &eng1,
			eng2 = &eng2,
			raw1 = raw1,
			raw2 = raw2,
		}

		audio_engine_set_config_change_callback(
			eng1,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^Shared_Destroy)(ud)
				sync.atomic_add_explicit(&s.hits1, 1, .Relaxed)
				if !test_rendezvous_wait(&s.ready) {
					return
				}
				audio_engine_destroy(s.eng2)
			},
			&st,
		)
		audio_engine_set_config_change_callback(
			eng2,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^Shared_Destroy)(ud)
				sync.atomic_add_explicit(&s.hits2, 1, .Relaxed)
				if !test_rendezvous_wait(&s.ready) {
					return
				}
				audio_engine_destroy(s.eng1)
			},
			&st,
		)

		t1 := thread.create_and_start_with_poly_data(&st, proc(s: ^Shared_Destroy) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw1,
			)
		})
		t2 := thread.create_and_start_with_poly_data(&st, proc(s: ^Shared_Destroy) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw2,
			)
		})
		testing.expect(t, t1 != nil && t2 != nil)
		if t1 == nil || t2 == nil {
			test_rendezvous_cancel(&st.ready)
		}
		if t1 != nil {
			thread.join(t1)
			thread.destroy(t1)
		}
		if t2 != nil {
			thread.join(t2)
			thread.destroy(t2)
		}
		testing.expect(t, !st.ready.failed)
		if st.ready.failed {
			return
		}

		testing.expect(t, eng1.raw == nil)
		testing.expect(t, eng2.raw == nil)

		center := NS.NotificationCenter.defaultCenter()
		center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, raw1)
		center->postNotificationName(AV.AudioEngineConfigurationChangeNotification, raw2)
		testing.expect_value(t, sync.atomic_load_explicit(&st.hits1, .Acquire), 1)
		testing.expect_value(t, sync.atomic_load_explicit(&st.hits2, .Acquire), 1)
	}
}

@(test)
test_audio_engine_revalidates_callback_after_recovery :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Case 1: Engine B captures its callback on entry and pauses before recovery finishes; Engine A's
	// callback destroys B. B must suppress its stale callback once recovery unblocks.
	{
		eng_a, ok_a := audio_engine_create()
		testing.expect(t, ok_a)
		defer audio_engine_destroy(&eng_a)
		testing.expect(t, audio_engine_enable_offline(eng_a, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng_a))

		eng_b, ok_b := audio_engine_create()
		testing.expect(t, ok_b)
		testing.expect(t, audio_engine_enable_offline(eng_b, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng_b))

		raw_b := eng_b.raw
		raw_b->retain()
		defer raw_b->release()

		Destroy_During_Recovery :: struct {
			eng_b:   ^Audio_Engine,
			raw_a:   ^AV.AudioEngine,
			raw_b:   ^AV.AudioEngine,
			b_calls: int,
		}
		st := Destroy_During_Recovery {
			eng_b = &eng_b,
			raw_a = eng_a.raw,
			raw_b = raw_b,
		}

		audio_engine_set_config_change_callback(
			eng_b,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				sync.atomic_add_explicit(&(^Destroy_During_Recovery)(ud).b_calls, 1, .Relaxed)
			},
			&st,
		)
		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				audio_engine_destroy((^Destroy_During_Recovery)(ud).eng_b)
			},
			&st,
		)

		// Hold B's state_lock so B's on_config_change snapshots cb and pauses in recovery.
		locked_obs := audio_engine_config_observer_lock_state(raw_b)
		if !testing.expect(t, locked_obs != nil) {
			audio_engine_destroy(&eng_b)
			return
		}

		t_b := thread.create_and_start_with_poly_data(&st, proc(s: ^Destroy_During_Recovery) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw_b,
			)
		})
		if !testing.expect(t, t_b != nil) {
			audio_engine_config_observer_unlock_state(locked_obs)
			audio_engine_destroy(&eng_b)
			return
		}

		d1 := time.tick_now()
		for audio_engine_config_observer_delivery_depth(raw_b) == 0 &&
		    time.tick_since(d1) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect_value(t, audio_engine_config_observer_delivery_depth(raw_b), 1)

		// Destroy B from inside A's callback while B is paused before invoking its callback.
		t_a := thread.create_and_start_with_poly_data(&st, proc(s: ^Destroy_During_Recovery) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw_a,
			)
		})
		if !testing.expect(t, t_a != nil) {
			audio_engine_config_observer_unlock_state(locked_obs)
			thread.join(t_b)
			thread.destroy(t_b)
			audio_engine_destroy(&eng_b)
			return
		}

		d2 := time.tick_now()
		for !audio_engine_config_observer_is_closing(raw_b) && time.tick_since(d2) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, audio_engine_config_observer_is_closing(raw_b))

		audio_engine_config_observer_unlock_state(locked_obs)

		thread.join(t_a)
		thread.destroy(t_a)
		thread.join(t_b)
		thread.destroy(t_b)

		testing.expect(t, eng_b.raw == nil)
		testing.expect_value(t, sync.atomic_load_explicit(&st.b_calls, .Acquire), 0)
	}

	// Case 2: Engine A's callback replaces B's callback while B is paused in recovery; B must not
	// invoke the replaced callback.
	{
		eng_a, ok_a := audio_engine_create()
		testing.expect(t, ok_a)
		defer audio_engine_destroy(&eng_a)
		testing.expect(t, audio_engine_enable_offline(eng_a, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng_a))

		eng_b, ok_b := audio_engine_create()
		testing.expect(t, ok_b)
		defer audio_engine_destroy(&eng_b)
		testing.expect(t, audio_engine_enable_offline(eng_b, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng_b))

		Replace_During_Recovery :: struct {
			eng_b:     Audio_Engine,
			raw_a:     ^AV.AudioEngine,
			raw_b:     ^AV.AudioEngine,
			old_calls: int,
			new_calls: int,
		}
		st := Replace_During_Recovery {
			eng_b = eng_b,
			raw_a = eng_a.raw,
			raw_b = eng_b.raw,
		}

		audio_engine_set_config_change_callback(
			eng_b,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				sync.atomic_add_explicit(&(^Replace_During_Recovery)(ud).old_calls, 1, .Relaxed)
			},
			&st,
		)
		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^Replace_During_Recovery)(ud)
				audio_engine_set_config_change_callback(
					s.eng_b,
					proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
						_ = e2
						_ = r2
						sync.atomic_add_explicit(
							&(^Replace_During_Recovery)(ud2).new_calls,
							1,
							.Relaxed,
						)
					},
					s,
				)
			},
			&st,
		)

		locked_obs := audio_engine_config_observer_lock_state(eng_b.raw)
		if !testing.expect(t, locked_obs != nil) {
			return
		}

		t_b := thread.create_and_start_with_poly_data(&st, proc(s: ^Replace_During_Recovery) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.raw_b,
			)
		})
		if !testing.expect(t, t_b != nil) {
			audio_engine_config_observer_unlock_state(locked_obs)
			return
		}

		d1 := time.tick_now()
		for audio_engine_config_observer_delivery_depth(eng_b.raw) == 0 &&
		    time.tick_since(d1) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect_value(t, audio_engine_config_observer_delivery_depth(eng_b.raw), 1)

		// Replace B's callback synchronously from A's callback while B is paused in recovery.
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_a.raw,
		)

		audio_engine_config_observer_unlock_state(locked_obs)
		thread.join(t_b)
		thread.destroy(t_b)

		testing.expect_value(t, sync.atomic_load_explicit(&st.old_calls, .Acquire), 0)
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_b.raw,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.new_calls, .Acquire), 1)
	}

	// Case 3: Engine A's callback re-registers B with the same proc and user_data while changing
	// only cb_context during B's recovery; B must suppress the stale context snapshot.
	{
		eng_a, ok_a := audio_engine_create()
		testing.expect(t, ok_a)
		defer audio_engine_destroy(&eng_a)
		testing.expect(t, audio_engine_enable_offline(eng_a, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng_a))

		eng_b, ok_b := audio_engine_create()
		testing.expect(t, ok_b)
		defer audio_engine_destroy(&eng_b)
		testing.expect(t, audio_engine_enable_offline(eng_b, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng_b))

		Context_Replace_During_Recovery :: struct {
			eng_b:         Audio_Engine,
			raw_b:         ^AV.AudioEngine,
			cb:            Audio_Config_Change_Proc,
			old_tag:       int,
			new_tag:       int,
			old_ctx_calls: int,
			new_ctx_calls: int,
		}
		shared_cb :: proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			_ = restarted
			s := (^Context_Replace_During_Recovery)(ud)
			if context.user_ptr == &s.old_tag {
				sync.atomic_add_explicit(&s.old_ctx_calls, 1, .Relaxed)
			} else if context.user_ptr == &s.new_tag {
				sync.atomic_add_explicit(&s.new_ctx_calls, 1, .Relaxed)
			}
		}
		st := Context_Replace_During_Recovery {
			eng_b = eng_b,
			raw_b = eng_b.raw,
			cb    = shared_cb,
		}

		old_ctx := context
		old_ctx.user_ptr = &st.old_tag
		audio_engine_set_config_change_callback(eng_b, shared_cb, &st, old_ctx)
		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^Context_Replace_During_Recovery)(ud)
				new_ctx := context
				new_ctx.user_ptr = &s.new_tag
				audio_engine_set_config_change_callback(s.eng_b, s.cb, s, new_ctx)
			},
			&st,
		)

		locked_obs := audio_engine_config_observer_lock_state(eng_b.raw)
		if !testing.expect(t, locked_obs != nil) {
			return
		}

		t_b := thread.create_and_start_with_poly_data(
			&st,
			proc(s: ^Context_Replace_During_Recovery) {
				scoped_autoreleasepool()
				NS.NotificationCenter.defaultCenter()->postNotificationName(
					AV.AudioEngineConfigurationChangeNotification,
					s.raw_b,
				)
			},
		)
		if !testing.expect(t, t_b != nil) {
			audio_engine_config_observer_unlock_state(locked_obs)
			return
		}

		d1 := time.tick_now()
		for audio_engine_config_observer_delivery_depth(eng_b.raw) == 0 &&
		    time.tick_since(d1) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect_value(t, audio_engine_config_observer_delivery_depth(eng_b.raw), 1)

		// Re-register B with a new cb_context only from A's callback while B is in recovery.
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_a.raw,
		)

		audio_engine_config_observer_unlock_state(locked_obs)
		thread.join(t_b)
		thread.destroy(t_b)

		testing.expect_value(t, sync.atomic_load_explicit(&st.old_ctx_calls, .Acquire), 0)
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_b.raw,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.old_ctx_calls, .Acquire), 0)
		testing.expect_value(t, sync.atomic_load_explicit(&st.new_ctx_calls, .Acquire), 1)
	}
}

@(test)
test_audio_engine_external_clear_beats_in_flight_reregistration :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Case 1: Standalone callback re-registers itself while an external clear is draining it.
	{
		eng, ok := audio_engine_create()
		testing.expect(t, ok)
		defer audio_engine_destroy(&eng)
		testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng))

		State :: struct {
			eng:     Audio_Engine,
			cb:      Audio_Config_Change_Proc,
			entered: sync.Sema,
			proceed: sync.Sema,
			calls:   int,
		}
		self_cb :: proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = restarted
			s := (^State)(ud)
			if sync.atomic_add_explicit(&s.calls, 1, .Acq_Rel) == 0 {
				sync.sema_post(&s.entered)
				sync.sema_wait(&s.proceed)
				audio_engine_set_config_change_callback(e, s.cb, s)
			}
		}
		st := State {
			eng = eng,
			cb  = self_cb,
		}
		audio_engine_set_config_change_callback(eng, self_cb, &st)

		t_cb := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.eng.raw,
			)
		})
		testing.expect(t, t_cb != nil)
		if t_cb == nil || !sync.sema_wait_with_timeout(&st.entered, 2 * time.Second) {
			testing.expect(t, false, "timed out waiting for external-clear callback entry")
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		t_clear := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(s.eng, nil)
		})
		if !testing.expect(t, t_clear != nil) {
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		d := time.tick_now()
		for audio_engine_config_observer_has_callback(eng.raw) &&
		    time.tick_since(d) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, !audio_engine_config_observer_has_callback(eng.raw))

		sync.sema_post(&st.proceed)
		thread.join(t_cb)
		thread.destroy(t_cb)
		thread.join(t_clear)
		thread.destroy(t_clear)

		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng.raw,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.calls, .Acquire), 1)
	}

	// Case 2: Shared handle A re-registers itself while an external clear on A is draining it.
	{
		sc := scene_create({320, 240})
		defer scene_destroy(&sc)

		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		defer audio_engine_destroy(&eng_a)

		State :: struct {
			eng_a:   Audio_Engine,
			cb:      Audio_Config_Change_Proc,
			entered: sync.Sema,
			proceed: sync.Sema,
			calls:   int,
		}
		self_cb :: proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = restarted
			s := (^State)(ud)
			if sync.atomic_add_explicit(&s.calls, 1, .Acq_Rel) == 0 {
				sync.sema_post(&s.entered)
				sync.sema_wait(&s.proceed)
				audio_engine_set_config_change_callback(e, s.cb, s)
			}
		}
		st := State {
			eng_a = eng_a,
			cb    = self_cb,
		}
		audio_engine_set_config_change_callback(eng_a, self_cb, &st)

		t_cb := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.eng_a.raw,
			)
		})
		testing.expect(t, t_cb != nil)
		if t_cb == nil || !sync.sema_wait_with_timeout(&st.entered, 2 * time.Second) {
			testing.expect(t, false, "timed out waiting for external-clear callback entry")
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		t_clear := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(s.eng_a, nil)
		})
		if !testing.expect(t, t_clear != nil) {
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		d := time.tick_now()
		for audio_engine_config_observer_has_callback(eng_a.raw) &&
		    time.tick_since(d) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, !audio_engine_config_observer_has_callback(eng_a.raw))

		sync.sema_post(&st.proceed)
		thread.join(t_cb)
		thread.destroy(t_cb)
		thread.join(t_clear)
		thread.destroy(t_clear)

		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_a.raw,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.calls, .Acquire), 1)
	}

	// Case 3: Shared handle A hands off to handle B while an external clear on A is draining it;
	// B's callback must be preserved.
	{
		sc := scene_create({320, 240})
		defer scene_destroy(&sc)

		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		defer audio_engine_destroy(&eng_a)

		eng_b, ok_b := audio_engine_from_scene(sc)
		testing.expect(t, ok_b)
		defer audio_engine_destroy(&eng_b)

		State :: struct {
			eng_a:   Audio_Engine,
			eng_b:   Audio_Engine,
			entered: sync.Sema,
			proceed: sync.Sema,
			a_calls: int,
			b_calls: int,
		}
		st := State {
			eng_a = eng_a,
			eng_b = eng_b,
		}
		audio_engine_set_config_change_callback(
			eng_a,
			proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
				_ = e
				_ = restarted
				s := (^State)(ud)
				if sync.atomic_add_explicit(&s.a_calls, 1, .Acq_Rel) == 0 {
					sync.sema_post(&s.entered)
					sync.sema_wait(&s.proceed)
					audio_engine_set_config_change_callback(
						s.eng_b,
						proc(e2: Audio_Engine, r2: bool, ud2: rawptr) {
							_ = e2
							_ = r2
							sync.atomic_add_explicit(&(^State)(ud2).b_calls, 1, .Relaxed)
						},
						s,
					)
				}
			},
			&st,
		)

		t_cb := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.eng_a.raw,
			)
		})
		testing.expect(t, t_cb != nil)
		if t_cb == nil || !sync.sema_wait_with_timeout(&st.entered, 2 * time.Second) {
			testing.expect(t, false, "timed out waiting for external-clear callback entry")
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		t_clear := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(s.eng_a, nil)
		})
		if !testing.expect(t, t_clear != nil) {
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		d := time.tick_now()
		for audio_engine_config_observer_has_callback(eng_a.raw) &&
		    time.tick_since(d) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, !audio_engine_config_observer_has_callback(eng_a.raw))

		sync.sema_post(&st.proceed)
		thread.join(t_cb)
		thread.destroy(t_cb)
		thread.join(t_clear)
		thread.destroy(t_clear)

		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			eng_a.raw,
		)
		testing.expect_value(t, sync.atomic_load_explicit(&st.a_calls, .Acquire), 1)
		testing.expect_value(t, sync.atomic_load_explicit(&st.b_calls, .Acquire), 1)
	}

	// Case 4: Shared handle A re-registers itself during an external clear's drain wait, and a
	// second notification races right after the drain unlocks. Clearing A must happen atomically
	// under ivars.lock before unlocking so no second delivery for A can commit.
	{
		sc := scene_create({320, 240})
		defer scene_destroy(&sc)

		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		defer audio_engine_destroy(&eng_a)

		State :: struct {
			eng_a:   Audio_Engine,
			cb:      Audio_Config_Change_Proc,
			entered: sync.Sema,
			proceed: sync.Sema,
			calls:   int,
		}
		self_cb :: proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = restarted
			s := (^State)(ud)
			if sync.atomic_add_explicit(&s.calls, 1, .Acq_Rel) == 0 {
				sync.sema_post(&s.entered)
				sync.sema_wait(&s.proceed)
				audio_engine_set_config_change_callback(e, s.cb, s)
			}
		}
		st := State {
			eng_a = eng_a,
			cb    = self_cb,
		}
		audio_engine_set_config_change_callback(eng_a, self_cb, &st)

		@(static) drain_hook_raw: ^AV.AudioEngine
		drain_hook_raw = eng_a.raw
		audio_config_observer_after_owner_drain_hook = proc(raw: ^AV.AudioEngine) {
			if raw != drain_hook_raw {
				return
			}
			audio_config_observer_after_owner_drain_hook = nil
			t_race := thread.create_and_start_with_poly_data(raw, proc(r: ^AV.AudioEngine) {
				scoped_autoreleasepool()
				NS.NotificationCenter.defaultCenter()->postNotificationName(
					AV.AudioEngineConfigurationChangeNotification,
					r,
				)
			})
			if t_race != nil {
				thread.join(t_race)
				thread.destroy(t_race)
			}
		}
		defer {
			audio_config_observer_after_owner_drain_hook = nil
			drain_hook_raw = nil
		}

		t_cb := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			NS.NotificationCenter.defaultCenter()->postNotificationName(
				AV.AudioEngineConfigurationChangeNotification,
				s.eng_a.raw,
			)
		})
		testing.expect(t, t_cb != nil)
		if t_cb == nil || !sync.sema_wait_with_timeout(&st.entered, 2 * time.Second) {
			testing.expect(t, false, "timed out waiting for external-clear callback entry")
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		t_clear := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(s.eng_a, nil)
		})
		if !testing.expect(t, t_clear != nil) {
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		d := time.tick_now()
		for audio_engine_config_observer_has_callback(eng_a.raw) &&
		    time.tick_since(d) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, !audio_engine_config_observer_has_callback(eng_a.raw))

		sync.sema_post(&st.proceed)
		thread.join(t_cb)
		thread.destroy(t_cb)
		thread.join(t_clear)
		thread.destroy(t_clear)

		testing.expect_value(t, sync.atomic_load_explicit(&st.calls, .Acquire), 1)
	}

	// Case 5: Standalone callback re-registers itself while an external clear is draining, and
	// a second notification arrives right after delivery_depth drops to 0 before cond_broadcast
	// wakes the clearer. The second delivery must not commit the cleared callback.
	{
		eng, ok := audio_engine_create()
		testing.expect(t, ok)
		defer audio_engine_destroy(&eng)
		testing.expect(t, audio_engine_enable_offline(eng, 48000, 2, 512))
		testing.expect(t, audio_engine_start(eng))

		State :: struct {
			eng:     Audio_Engine,
			cb:      Audio_Config_Change_Proc,
			entered: sync.Sema,
			proceed: sync.Sema,
			calls:   int,
		}
		self_cb :: proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = restarted
			s := (^State)(ud)
			if sync.atomic_add_explicit(&s.calls, 1, .Acq_Rel) == 0 {
				sync.sema_post(&s.entered)
				sync.sema_wait(&s.proceed)
				audio_engine_set_config_change_callback(e, s.cb, s)
			}
		}
		st := State {
			eng = eng,
			cb  = self_cb,
		}
		audio_engine_set_config_change_callback(eng, self_cb, &st)

		@(static) gap_solo_raw: ^AV.AudioEngine
		gap_solo_raw = eng.raw
		audio_config_observer_before_release_hook = proc(raw: ^AV.AudioEngine) {
			if raw != gap_solo_raw {
				return
			}
			audio_config_observer_before_release_hook = nil
			t_race := thread.create_and_start_with_poly_data(raw, proc(r: ^AV.AudioEngine) {
				scoped_autoreleasepool()
				audio_engine_config_observer_deliver_for_test(r)
			})
			if t_race != nil {
				thread.join(t_race)
				thread.destroy(t_race)
			}
		}
		defer {
			audio_config_observer_before_release_hook = nil
			gap_solo_raw = nil
		}

		t_cb := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_config_observer_deliver_for_test(s.eng.raw)
		})
		testing.expect(t, t_cb != nil)
		if t_cb == nil || !sync.sema_wait_with_timeout(&st.entered, 2 * time.Second) {
			testing.expect(t, false, "timed out waiting for external-clear gap callback entry")
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		t_clear := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(s.eng, nil)
		})
		if !testing.expect(t, t_clear != nil) {
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		d := time.tick_now()
		for audio_engine_config_observer_has_callback(eng.raw) &&
		    time.tick_since(d) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, !audio_engine_config_observer_has_callback(eng.raw))

		sync.sema_post(&st.proceed)
		if t_cb != nil {
			thread.join(t_cb)
			thread.destroy(t_cb)
		}
		if t_clear != nil {
			thread.join(t_clear)
			thread.destroy(t_clear)
		}

		testing.expect_value(t, sync.atomic_load_explicit(&st.calls, .Acquire), 1)
	}

	// Case 6: Shared handle A re-registers itself while an external clear on A is draining, and
	// a second notification arrives in the unlock-before-broadcast gap on delivery exit.
	{
		sc := scene_create({320, 240})
		defer scene_destroy(&sc)

		eng_a, ok_a := audio_engine_from_scene(sc)
		testing.expect(t, ok_a)
		defer audio_engine_destroy(&eng_a)

		State :: struct {
			eng_a:   Audio_Engine,
			cb:      Audio_Config_Change_Proc,
			entered: sync.Sema,
			proceed: sync.Sema,
			calls:   int,
		}
		self_cb :: proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = restarted
			s := (^State)(ud)
			if sync.atomic_add_explicit(&s.calls, 1, .Acq_Rel) == 0 {
				sync.sema_post(&s.entered)
				sync.sema_wait(&s.proceed)
				audio_engine_set_config_change_callback(e, s.cb, s)
			}
		}
		st := State {
			eng_a = eng_a,
			cb    = self_cb,
		}
		audio_engine_set_config_change_callback(eng_a, self_cb, &st)

		@(static) gap_shared_raw: ^AV.AudioEngine
		gap_shared_raw = eng_a.raw
		audio_config_observer_before_release_hook = proc(raw: ^AV.AudioEngine) {
			if raw != gap_shared_raw {
				return
			}
			audio_config_observer_before_release_hook = nil
			t_race := thread.create_and_start_with_poly_data(raw, proc(r: ^AV.AudioEngine) {
				scoped_autoreleasepool()
				audio_engine_config_observer_deliver_for_test(r)
			})
			if t_race != nil {
				thread.join(t_race)
				thread.destroy(t_race)
			}
		}
		defer {
			audio_config_observer_before_release_hook = nil
			gap_shared_raw = nil
		}

		t_cb := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_config_observer_deliver_for_test(s.eng_a.raw)
		})
		testing.expect(t, t_cb != nil)
		if t_cb == nil || !sync.sema_wait_with_timeout(&st.entered, 2 * time.Second) {
			testing.expect(t, false, "timed out waiting for external-clear gap callback entry")
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		t_clear := thread.create_and_start_with_poly_data(&st, proc(s: ^State) {
			scoped_autoreleasepool()
			audio_engine_set_config_change_callback(s.eng_a, nil)
		})
		if !testing.expect(t, t_clear != nil) {
			test_release_sema_and_join(&st.proceed, t_cb)
			return
		}

		d := time.tick_now()
		for audio_engine_config_observer_has_callback(eng_a.raw) &&
		    time.tick_since(d) < time.Second {
			time.sleep(time.Millisecond)
		}
		testing.expect(t, !audio_engine_config_observer_has_callback(eng_a.raw))

		sync.sema_post(&st.proceed)
		if t_cb != nil {
			thread.join(t_cb)
			thread.destroy(t_cb)
		}
		if t_clear != nil {
			thread.join(t_clear)
			thread.destroy(t_clear)
		}

		testing.expect_value(t, sync.atomic_load_explicit(&st.calls, .Acquire), 1)
	}
}

@(test)
test_bitmap_font_pooled_and_outlined_emission :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	px: [16 * 16 * 4]u8
	for &b in px {
		b = 255
	}
	tex, tex_ok := texture_create_rgba8(px[:], 16, 16)
	testing.expect(t, tex_ok)
	defer texture_destroy(&tex)

	font, font_ok := bitmap_font_create_grid(tex, 4, 4, 'A', 16, 16.0, 0.75)
	testing.expect(t, font_ok)
	defer bitmap_font_destroy(&font)

	pool, pool_ok := sprite_pool_create(64)
	testing.expect(t, pool_ok)
	defer sprite_pool_destroy(&pool)

	sprite_pool_begin_frame(pool)
	n1 := bitmap_font_emit(
		font,
		pool,
		"A B",
		{100, 50},
		16.0,
		COLOR_WHITE,
		.Left,
		z_position = 5.0,
	)
	// Spaces emit no sprite -> 2 glyph sprites.
	testing.expect_value(t, n1, 2)

	n2 := bitmap_font_emit_outlined(
		font,
		pool,
		"CD",
		{200, 50},
		16.0,
		COLOR_YELLOW,
		COLOR_BLACK,
		2.0,
		.Center,
		z_position = 10.0,
		outline_copies = 6,
	)
	// 6 outline rings * 2 glyphs + 2 foreground glyphs = 14 sprites.
	testing.expect_value(t, n2, 14)
	sprite_pool_end_frame(pool)

	testing.expect_value(t, sprite_pool_active_count(pool), 16)
	// Foreground glyphs are emitted first at z_position, followed by outline glyphs behind them.
	testing.expect(t, math.abs(node_z_position(pool.slots[2].sprite) - 10.0) < 1e-6)
	testing.expect(t, node_z_position(pool.slots[15].sprite) < 10.0)

	// Partially occupied pool (8 free slots for 1 glyph + 8 outline copies): foreground glyph must
	// still be emitted rather than starved by outline copies.
	tight, tight_ok := sprite_pool_create(10)
	testing.expect(t, tight_ok)
	defer sprite_pool_destroy(&tight)

	sprite_pool_begin_frame(tight)
	testing.expect_value(
		t,
		bitmap_font_emit(font, tight, "AB", {0, 0}, 16.0, COLOR_WHITE, z_position = 1.0),
		2,
	)
	n3 := bitmap_font_emit_outlined(
		font,
		tight,
		"E",
		{100, 50},
		16.0,
		COLOR_YELLOW,
		COLOR_BLACK,
		2.0,
		.Left,
		z_position = 10.0,
		outline_copies = 8,
	)
	sprite_pool_end_frame(tight)

	testing.expect_value(t, n3, 8)
	fg_count := 0
	outline_count := 0
	for i in 2 ..< 10 {
		z := node_z_position(tight.slots[i].sprite)
		if math.abs(z - 10.0) < 1e-6 {
			fg_count += 1
		} else if z < 10.0 {
			outline_count += 1
		}
	}
	testing.expect_value(t, fg_count, 1)
	testing.expect_value(t, outline_count, 7)

	// Once the pool fills (or foreground emits nothing), outline copies must exit immediately
	// instead of repeatedly re-measuring and scanning text for every remaining copy.
	full_passes := 0
	sprite_pool_begin_frame(tight)
	testing.expect_value(
		t,
		bitmap_font_emit_outlined_impl(
			font,
			tight,
			"ABCDE",
			{100, 50},
			16.0,
			COLOR_YELLOW,
			COLOR_BLACK,
			2.0,
			.Center,
			z_position = 10.0,
			outline_copies = 24,
			out_passes = &full_passes,
		),
		10,
	)
	// Capacity 10 holds 5 foreground glyphs + 1 outline pass (5 glyphs); loop must stop after
	// 2 passes rather than scanning all 25.
	testing.expect_value(t, full_passes, 2)

	// Emitting into an already-full pool must not scan any outline copies.
	zero_passes := 0
	testing.expect_value(
		t,
		bitmap_font_emit_outlined_impl(
			font,
			tight,
			"ABCDE",
			{100, 50},
			16.0,
			COLOR_YELLOW,
			COLOR_BLACK,
			2.0,
			.Center,
			z_position = 10.0,
			outline_copies = 24,
			out_passes = &zero_passes,
		),
		0,
	)
	testing.expect_value(t, zero_passes, 0)
	sprite_pool_end_frame(tight)

	// Whitespace-only text emits no foreground glyphs and must skip outline copies.
	ws_passes := 0
	sprite_pool_begin_frame(tight)
	testing.expect_value(
		t,
		bitmap_font_emit_outlined_impl(
			font,
			tight,
			"   ",
			{100, 50},
			16.0,
			COLOR_YELLOW,
			COLOR_BLACK,
			2.0,
			.Center,
			z_position = 10.0,
			outline_copies = 8,
			out_passes = &ws_passes,
		),
		0,
	)
	testing.expect_value(t, ws_passes, 1)
	sprite_pool_end_frame(tight)
}

@(test)
test_post_pipeline_bloom_upsample_spread_and_app_helpers :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// App helper nil-safety and menu command customization.
	testing.expect(t, app_fps(nil) == 0)

	find_menu_item_by_action :: proc(menu: ^NS.Menu, sel: ObjC.SEL) -> ^NS.MenuItem {
		if menu == nil {
			return nil
		}
		n := int(menu->numberOfItems())
		for i in 0 ..< n {
			item := menu->itemAtIndex(NS.Integer(i))
			if item == nil {
				continue
			}
			if item->action() == sel {
				return item
			}
			if sub := item->submenu(); sub != nil {
				if found := find_menu_item_by_action(sub, sel); found != nil {
					return found
				}
			}
		}
		return nil
	}

	terminate_sel := intrinsics.objc_find_selector("terminate:")
	fs_sel := intrinsics.objc_find_selector("toggleFullScreen:")

	menu_no_fs := build_default_menu("TestGame", true)
	defer menu_no_fs->release()
	testing.expect(t, menu_no_fs != nil)
	quit_no_fs := find_menu_item_by_action(menu_no_fs, terminate_sel)
	testing.expect(t, quit_no_fs != nil)
	if quit_no_fs != nil {
		testing.expect_value(t, quit_no_fs->title()->odinString(), "Quit TestGame")
		testing.expect_value(t, quit_no_fs->keyEquivalent()->odinString(), "q")
	}
	testing.expect(t, find_menu_item_by_action(menu_no_fs, fs_sel) == nil)

	menu_with_fs := build_default_menu("TestGame", false)
	defer menu_with_fs->release()
	testing.expect(t, menu_with_fs != nil)
	quit_with_fs := find_menu_item_by_action(menu_with_fs, terminate_sel)
	testing.expect(t, quit_with_fs != nil)
	if quit_with_fs != nil {
		testing.expect_value(t, quit_with_fs->title()->odinString(), "Quit TestGame")
	}
	fs_item := find_menu_item_by_action(menu_with_fs, fs_sel)
	testing.expect(t, fs_item != nil)
	if fs_item != nil {
		testing.expect_value(t, fs_item->keyEquivalent()->odinString(), "f")
		testing.expect_value(
			t,
			fs_item->keyEquivalentModifierMask(),
			NS.EventModifierFlags{.Command, .Control},
		)
	}

	// Empty app title must fall back to "Quit" without a trailing space.
	menu_empty := build_default_menu("", true)
	defer menu_empty->release()
	testing.expect(t, menu_empty != nil)
	quit_empty := find_menu_item_by_action(menu_empty, terminate_sel)
	testing.expect(t, quit_empty != nil)
	if quit_empty != nil {
		testing.expect_value(t, quit_empty->title()->odinString(), "Quit")
	}
	testing.expect(t, find_menu_item_by_action(menu_empty, fs_sel) == nil)

	device, has_metal := test_metal_device(t)
	if !has_metal {
		return
	}
	defer device->release()

	queue := device->newCommandQueue()
	testing.expect(t, queue != nil)
	defer queue->release()

	pp, pp_ok := post_pipeline_create(device, .RGBA8Unorm)
	testing.expect(t, pp_ok)
	defer post_pipeline_destroy(&pp)
	testing.expect(t, post_pipeline_resize(pp, 64, 64))

	ov, ov_ok := overlay_create(device, .RGBA16Float, 256)
	testing.expect(t, ov_ok)
	defer overlay_destroy(&ov)

	out_desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA8Unorm,
		64,
		64,
		false,
	)
	out_desc->setUsage({.RenderTarget, .ShaderRead})
	out_desc->setStorageMode(.Shared)
	out_tex := device->newTextureWithDescriptor(out_desc)
	testing.expect(t, out_tex != nil)
	defer out_tex->release()

	sample_halo :: proc(
		pp: ^Post_Pipeline,
		ov: ^Overlay,
		queue: ^MTL.CommandQueue,
		out_tex: ^MTL.Texture,
		spread: f32,
	) -> u8 {
		bloom := POST_BLOOM_DEFAULT
		bloom.levels = 4
		bloom.threshold = 0.5
		bloom.intensity = 1.5
		bloom.upsample_spread = spread
		post_pipeline_set_bloom(pp, bloom)

		cmd := queue->commandBuffer()
		sp := post_pipeline_scene_render_pass(pp, COLOR_BLACK)
		enc := cmd->renderCommandEncoderWithDescriptor(sp)
		enc->endEncoding()

		overlay_begin(ov, {64, 64})
		overlay_rect(ov, {30, 30, 4, 4}, color_rgba(4.0, 4.0, 4.0, 1.0))
		overlay_encode(ov, cmd, post_pipeline_scene_texture(pp))

		out_pass := MTL.RenderPassDescriptor.renderPassDescriptor()
		att := out_pass->colorAttachments()->objectAtIndexedSubscript(0)
		att->setTexture(out_tex)
		att->setLoadAction(.Clear)
		att->setStoreAction(.Store)
		post_pipeline_execute(pp, cmd, out_pass)
		cmd->commit()
		cmd->waitUntilCompleted()

		px: [64 * 64 * 4]u8
		out_tex->getBytes(&px[0], 64 * 4, MTL.Region{{0, 0, 0}, {64, 64, 1}}, 0)
		// Sample 14 pixels out from the center bright dot.
		return px[(32 * 64 + 46) * 4]
	}

	tight := sample_halo(pp, ov, queue, out_tex, 0.5)
	wide := sample_halo(pp, ov, queue, out_tex, 1.25)
	testing.expect(t, wide > tight)
}

@(test)
test_sprite_pool_release_unused_textures_detaches_hidden_slots_only :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	px: [4 * 4 * 4]u8
	for &b in px {
		b = 255
	}
	tex_a, ok_a := texture_create_rgba8(px[:], 4, 4)
	tex_b, ok_b := texture_create_rgba8(px[:], 4, 4)
	testing.expect(t, ok_a && ok_b)
	defer texture_destroy(&tex_a)
	defer texture_destroy(&tex_b)

	pool, pool_ok := sprite_pool_create(3)
	testing.expect(t, pool_ok)
	defer sprite_pool_destroy(&pool)

	// Frame 1: emit 2 sprites using tex_a.
	sprite_pool_begin_frame(pool)
	p := SPRITE_EMIT_DEFAULT
	p.texture = tex_a
	p.size = {8, 8}
	_, e0 := sprite_pool_emit(pool, p)
	_, e1 := sprite_pool_emit(pool, p)
	testing.expect(t, e0 && e1)
	sprite_pool_end_frame(pool)

	// Frame 2: emit only 1 sprite using tex_b -> slot 1 is hidden and still holds tex_a.
	sprite_pool_begin_frame(pool)
	p.texture = tex_b
	_, e2 := sprite_pool_emit(pool, p)
	testing.expect(t, e2)
	sprite_pool_end_frame(pool)

	// Releasing unused textures after end_frame clears hidden slot 1 without disturbing active slot 0.
	sprite_pool_release_unused_textures(pool)
	t0, has0 := sprite_texture(pool.slots[0].sprite)
	_, has1 := sprite_texture(pool.slots[1].sprite)
	testing.expect(t, has0 && t0.raw == tex_b.raw)
	testing.expect(t, !has1)
	testing.expect(t, pool.slots[1].texture == nil)

	// Releasing after begin_frame (active == 0) clears every slot, and re-emitting tex_a rebinds cleanly.
	sprite_pool_begin_frame(pool)
	sprite_pool_release_unused_textures(pool)
	_, has0_after := sprite_texture(pool.slots[0].sprite)
	testing.expect(t, !has0_after)
	testing.expect(t, pool.slots[0].texture == nil)

	p.texture = tex_a
	sp_rebound, ok_rebound := sprite_pool_emit(pool, p)
	testing.expect(t, ok_rebound)
	t_rebound, has_rebound := sprite_texture(sp_rebound)
	testing.expect(t, has_rebound && t_rebound.raw == tex_a.raw)
	sprite_pool_end_frame(pool)

	// Directly swapping a pooled sprite's texture (e.g. via sprite_set_texture or texture action)
	// must still be reset by sprite_pool_release_unused_textures AND by subsequent default emits.
	def_pool, def_ok := sprite_pool_create(1, default_texture = tex_a)
	testing.expect(t, def_ok)
	defer sprite_pool_destroy(&def_pool)

	def_p := SPRITE_EMIT_DEFAULT
	def_p.size = {8, 8}
	sprite_pool_begin_frame(def_pool)
	dsp1, dok1 := sprite_pool_emit(def_pool, def_p)
	testing.expect(t, dok1)
	sprite_set_texture(dsp1, tex_b)
	sprite_pool_end_frame(def_pool)

	sprite_pool_clear(def_pool)
	sprite_pool_release_unused_textures(def_pool)
	td_rel, has_rel := sprite_texture(dsp1)
	testing.expect(t, has_rel && td_rel.raw == tex_a.raw)

	// Direct swap followed by next-frame default emit (without explicit release) must also restore.
	sprite_pool_begin_frame(def_pool)
	dsp2, dok2 := sprite_pool_emit(def_pool, def_p)
	testing.expect(t, dok2)
	sprite_set_texture(dsp2, tex_b)
	sprite_pool_end_frame(def_pool)

	sprite_pool_begin_frame(def_pool)
	dsp3, dok3 := sprite_pool_emit(def_pool, def_p)
	testing.expect(t, dok3)
	sprite_pool_end_frame(def_pool)
	td_reemit, has_reemit := sprite_texture(dsp3)
	testing.expect(t, has_reemit && td_reemit.raw == tex_a.raw)
}

@(test)
test_sprite_pool_steady_state_avoids_color_conversion :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	tex, tex_ok := texture_create_rgba8([]u8{255, 255, 255, 255}, 1, 1)
	testing.expect(t, tex_ok)
	defer texture_destroy(&tex)

	pool, ok := sprite_pool_create(2, tex)
	testing.expect(t, ok)
	defer sprite_pool_destroy(&pool)

	p_unlit := SPRITE_EMIT_DEFAULT
	p_unlit.color = Color{0.25, 0.5, 0.75, 1.0}
	p_unlit.color_blend = 0.5

	p_lit := SPRITE_EMIT_DEFAULT
	p_lit.color = Color{1.0, 0.2, 0.3, 0.5}
	p_lit.color_blend = 1.0
	p_lit.lighting_2d = true

	// Frame 1: initial emits sync each slot once.
	sprite_pool_begin_frame(pool)
	sp0, ok0 := sprite_pool_emit(pool, p_unlit)
	sp1, ok1 := sprite_pool_emit(pool, p_lit)
	sprite_pool_end_frame(pool)
	testing.expect(t, ok0 && ok1)
	testing.expect_value(t, pool.color_write_count, 2)

	// Frame 2: steady-state emits match the cached native color with zero writes.
	sprite_pool_begin_frame(pool)
	_, _ = sprite_pool_emit(pool, p_unlit)
	_, _ = sprite_pool_emit(pool, p_lit)
	sprite_pool_end_frame(pool)
	testing.expect_value(t, pool.color_write_count, 2)

	// Frame 3: changing params.color writes only the changed slot.
	p_unlit.color = Color{0.8, 0.6, 0.4, 1.0}
	sprite_pool_begin_frame(pool)
	_, _ = sprite_pool_emit(pool, p_unlit)
	_, _ = sprite_pool_emit(pool, p_lit)
	sprite_pool_end_frame(pool)
	testing.expect_value(t, pool.color_write_count, 3)

	// Direct overrides (including a non-sRGB grayscale NSColor) must be detected and reconciled.
	sprite_set_color(sp0, Color{0.1, 0.9, 0.2, 0.4})
	sprite_raw(sp1)->setColor(NS.Color.blackColor())
	sprite_pool_begin_frame(pool)
	_, _ = sprite_pool_emit(pool, p_unlit)
	_, _ = sprite_pool_emit(pool, p_lit)
	sprite_pool_end_frame(pool)
	testing.expect_value(t, pool.color_write_count, 5)

	c0 := sprite_color(sp0)
	testing.expect(t, math.abs(c0.r - 0.8) < 1e-4 && math.abs(c0.a - 1.0) < 1e-4)
	c1 := sprite_color(sp1)
	testing.expect(t, math.abs(c1.r - 1.0) < 1e-4 && math.abs(c1.a - 1.0) < 1e-4)

	// Frame 5: back in steady state after reconciliation, no further color writes occur.
	sprite_pool_begin_frame(pool)
	_, _ = sprite_pool_emit(pool, p_unlit)
	_, _ = sprite_pool_emit(pool, p_lit)
	sprite_pool_end_frame(pool)
	testing.expect_value(t, pool.color_write_count, 5)
}

@(test)
test_gamepad_raw_stick_preserves_unrescaled_axes_under_deadzone :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	mgr := gamepad_manager_create()
	defer gamepad_manager_destroy(&mgr)
	gamepad_manager_set_stick_config(mgr, Gamepad_Stick_Config{deadzone = 0.2, mode = .Axial})

	snap := Gamepad_Snapshot {
		connected   = true,
		left_stick  = {0.15, -0.60},
		right_stick = {-0.50, 0.10},
	}
	gamepad_slot_apply_snapshot(&mgr.slots[0], snap, mgr.stick_config, mgr.trigger_deadzone)

	// Deadzone-filtered sticks clamp small axes to 0 and rescale active axes.
	ls := gamepad_left_stick(mgr, 0)
	rs := gamepad_right_stick(mgr, 0)
	testing.expect(t, ls.x == 0 && math.abs(ls.y - (-0.50)) < 1e-5)
	testing.expect(t, math.abs(rs.x - (-0.375)) < 1e-5 && rs.y == 0)

	// Raw stick queries return the physical unrescaled coordinates.
	ls_raw := gamepad_left_stick_raw(mgr, 0)
	rs_raw := gamepad_right_stick_raw(mgr, 0)
	testing.expect(t, math.abs(ls_raw.x - 0.15) < 1e-5 && math.abs(ls_raw.y - (-0.60)) < 1e-5)
	testing.expect(t, math.abs(rs_raw.x - (-0.50)) < 1e-5 && math.abs(rs_raw.y - 0.10) < 1e-5)

	// Out-of-range and nil queries safely return zero.
	testing.expect_value(t, gamepad_left_stick_raw(nil, 0), [2]f32{})
	testing.expect_value(t, gamepad_right_stick_raw(mgr, MAX_GAMEPADS), [2]f32{})
}

@(test)
test_metal_host_fps_smooths_frame_durations :: proc(t: ^testing.T) {
	// Alternating 8.33ms (1/120s) and 25ms (1/40s) frames average 2 frames per 33.33ms = 60 FPS.
	// Smoothing frame durations before taking the reciprocal avoids Jensen's-inequality inflation.
	h: Metal_Host
	for i in 0 ..< 200 {
		dt := (1.0 / 120.0) if i % 2 == 0 else (1.0 / 40.0)
		metal_host_record_frame_dt(&h, dt)
	}
	testing.expectf(
		t,
		h.fps >= 57.0 && h.fps <= 63.0,
		"uneven 60 FPS pacing reported %.2f FPS",
		h.fps,
	)

	// Out-of-range durations must be ignored without altering the reported FPS.
	before := h.fps
	metal_host_record_frame_dt(&h, 0.0)
	metal_host_record_frame_dt(&h, -0.01)
	metal_host_record_frame_dt(&h, 1.5)
	testing.expect_value(t, h.fps, before)

	// Constant 60 Hz pacing settles to 60 FPS.
	h_const: Metal_Host
	for _ in 0 ..< 100 {
		metal_host_record_frame_dt(&h_const, 1.0 / 60.0)
	}
	testing.expect(t, math.abs(h_const.fps - 60.0) < 1e-4)
}

@(private = "file")
test_oom_allocator :: proc() -> runtime.Allocator {
	oom_proc :: proc(
		allocator_data: rawptr,
		mode: runtime.Allocator_Mode,
		size, alignment: int,
		old_memory: rawptr,
		old_size: int,
		loc := #caller_location,
	) -> (
		[]byte,
		runtime.Allocator_Error,
	) {
		_ = allocator_data
		_ = size
		_ = alignment
		_ = old_memory
		_ = old_size
		_ = loc
		#partial switch mode {
		case .Free, .Free_All:
			return nil, nil
		}
		return nil, .Out_Of_Memory
	}
	return runtime.Allocator{procedure = oom_proc}
}

@(test)
test_lighting_2d_packed_texture_handles_temp_alloc_failure :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	albedo: [4 * 4 * 4]u8
	normal: [4 * 4 * 4]u8
	prev_temp := context.temp_allocator
	context.temp_allocator = test_oom_allocator()
	defer context.temp_allocator = prev_temp

	sheet, sub, ok := lighting_2d_create_packed_texture(albedo[:], normal[:], 4, 4)
	testing.expect(t, !ok)
	testing.expect(t, sheet.raw == nil)
	testing.expect(t, sub.raw == nil)
}

@(test)
test_overlay_ribbon_tapered_handles_allocator_failure :: proc(t: ^testing.T) {
	// 1. >64 distinct points triggers heap scratch allocation; OOM must degrade cleanly to
	// unclipped emission without panicking.
	pts_70: [70]Vec2
	for i in 0 ..< len(pts_70) {
		pts_70[i] = {f64(i) * 4.0, 10.0}
	}
	verts_70: [1024]Overlay_Vertex
	ov1: Overlay
	ov1.vertices = verts_70[:]

	prev_alloc := context.allocator
	context.allocator = test_oom_allocator()
	defer context.allocator = prev_alloc

	overlay_ribbon_tapered(&ov1, pts_70[:], 8.0, 8.0, COLOR_RED, COLOR_BLUE, round_caps = true)
	testing.expect(t, ov1.vertex_count >= 69 * 6)

	// 2. Overlapping turn inside the stack scratch threshold triggers worklist appends; OOM in
	// worklist growth must preserve the polygon rather than silently omitting it.
	turn_pts := [4]Vec2{{10, 10}, {30, 10}, {30, 12}, {14, 12}}
	verts_turn: [256]Overlay_Vertex
	ov2: Overlay
	ov2.vertices = verts_turn[:]
	overlay_ribbon_tapered(&ov2, turn_pts[:], 10.0, 10.0, COLOR_RED, COLOR_BLUE, round_caps = true)
	// 3 body quads (18 verts) + 2 bevels (6 verts) + 2 6-segment caps (30 verts) >= 54 verts.
	testing.expect(t, ov2.vertex_count >= 54 && ov2.vertex_count % 3 == 0)
}

@(test)
test_audio_engine_config_change_skips_restart_without_output_hardware :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	// Format validation rejects zero/non-finite sample rates and zero channels.
	testing.expect(t, !audio_output_format_is_available(0, 2))
	testing.expect(t, !audio_output_format_is_available(-48000, 2))
	testing.expect(t, !audio_output_format_is_available(math.nan_f64(), 2))
	testing.expect(t, !audio_output_format_is_available(math.inf_f64(1), 2))
	testing.expect(t, !audio_output_format_is_available(48000, 0))
	testing.expect(t, audio_output_format_is_available(48000, 2))

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)

	stream, sok := audio_stream_create(eng, proc(out: [][2]f32, sample_rate: f64, ud: rawptr) {
		_ = sample_rate
		_ = ud
		for &s in out {
			s = {0, 0}
		}
	})
	testing.expect(t, sok)
	defer audio_stream_destroy(&stream, eng)

	if !audio_engine_has_output_hardware(eng.raw) {
		log.warn("SKIP: live audio output unavailable for hardware-availability recovery test")
		return
	}
	if !testing.expect(t, audio_engine_start(eng)) {
		return
	}

	Capture :: struct {
		calls:     int,
		restarted: bool,
	}
	cap: Capture
	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			c := (^Capture)(ud)
			c.calls += 1
			c.restarted = restarted
		},
		&cap,
	)

	// Simulate route loss stopping the engine while no output hardware is available.
	eng.raw->stop()
	testing.expect(t, !audio_engine_is_running(eng))

	audio_engine_output_hardware_available_hook = proc(_: ^AV.AudioEngine) -> bool {
		return false
	}
	defer {
		audio_engine_output_hardware_available_hook = nil
	}

	testing.expect(t, !audio_engine_start(eng))
	testing.expect(t, !audio_engine_is_running(eng))

	audio_engine_config_observer_deliver_for_test(eng.raw)
	testing.expect_value(t, cap.calls, 1)
	testing.expect(t, !cap.restarted)
	testing.expect(t, !audio_engine_is_running(eng))

	// Once output hardware returns, a subsequent route change must retry and restart playback
	// because want_active remained true.
	audio_engine_output_hardware_available_hook = nil
	audio_engine_config_observer_deliver_for_test(eng.raw)
	testing.expect_value(t, cap.calls, 2)
	testing.expect(t, cap.restarted)
	testing.expect(t, audio_engine_is_running(eng))
}

@(test)
test_audio_engine_input_only_bypasses_output_hardware_guard :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)

	@(static) output_guard_calls: int
	output_guard_calls = 0
	audio_engine_output_hardware_available_hook = proc(_: ^AV.AudioEngine) -> bool {
		output_guard_calls += 1
		return false
	}
	defer {
		audio_engine_output_hardware_available_hook = nil
		audio_engine_graph_io_hook = nil
		audio_engine_input_route_valid_hook = nil
	}

	// An empty live graph (neither inputNode nor outputNode attached) must fail cleanly without
	// invoking the output-hardware guard or lazily instantiating outputNode.
	testing.expect_value(t, audio_engine_inspect_graph_io(eng.raw), Audio_Engine_Graph_IO{})
	testing.expect(t, !audio_engine_start(eng))
	testing.expect_value(t, output_guard_calls, 0)
	attached := eng.raw->attachedNodes()
	testing.expect(t, attached == nil || attached->count() == 0)

	// Accessing mainMixerNode attaches and connects outputNode; the output guard must now run.
	_ = eng.raw->mainMixerNode()
	testing.expect_value(
		t,
		audio_engine_inspect_graph_io(eng.raw),
		Audio_Engine_Graph_IO{has_output = true, has_output_connection = true},
	)
	testing.expect(t, !audio_engine_start(eng))
	testing.expect_value(t, output_guard_calls, 1)
	testing.expect(t, !audio_engine_is_running(eng))

	// Disconnecting outputNode clears has_output_connection while keeping outputNode attached.
	eng.raw->disconnectNodeInput(eng.raw->outputNode())
	testing.expect_value(
		t,
		audio_engine_inspect_graph_io(eng.raw),
		Audio_Engine_Graph_IO{has_output = true, has_output_connection = false},
	)
	// With no inputNode, outputNode is still the sole IO node so the output guard still applies.
	testing.expect(t, !audio_engine_start(eng))
	testing.expect_value(t, output_guard_calls, 2)

	// Reconnect mainMixerNode -> outputNode so AVAudioEngine has a real live graph to start
	// without accessing inputNode (which would prompt for microphone permission on macOS).
	audio_engine_output_hardware_available_hook = nil
	if !audio_engine_has_output_hardware(eng.raw) {
		log.warn("SKIP: live audio hardware unavailable for input-only start/recovery check")
		return
	}
	eng.raw->connect(eng.raw->mainMixerNode(), eng.raw->outputNode(), nil)

	audio_engine_output_hardware_available_hook = proc(_: ^AV.AudioEngine) -> bool {
		output_guard_calls += 1
		return false
	}

	// Input-only graph (inputNode attached, no outputNode): bypasses output-hardware guard on
	// both initial start and route-change recovery when the input route is valid.
	audio_engine_graph_io_hook = proc(_: ^AV.AudioEngine) -> Audio_Engine_Graph_IO {
		return {has_input = true, has_output = false, has_output_connection = false}
	}
	audio_engine_input_route_valid_hook = proc(_: ^AV.AudioEngine) -> bool {
		return true
	}
	calls_before := output_guard_calls
	testing.expect(t, audio_engine_start(eng))
	testing.expect_value(t, output_guard_calls, calls_before)
	testing.expect(t, audio_engine_is_running(eng))

	Capture :: struct {
		calls:     int,
		restarted: bool,
	}
	cap: Capture
	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			c := (^Capture)(ud)
			c.calls += 1
			c.restarted = restarted
		},
		&cap,
	)
	eng.raw->stop()
	testing.expect(t, !audio_engine_is_running(eng))

	audio_engine_config_observer_deliver_for_test(eng.raw)
	testing.expect_value(t, cap.calls, 1)
	testing.expect(t, cap.restarted)
	testing.expect_value(t, output_guard_calls, calls_before)
	testing.expect(t, audio_engine_is_running(eng))
	eng.raw->stop()

	// Input node plus unconnected outputNode still does not require output hardware.
	audio_engine_graph_io_hook = proc(_: ^AV.AudioEngine) -> Audio_Engine_Graph_IO {
		return {has_input = true, has_output = true, has_output_connection = false}
	}
	testing.expect(t, audio_engine_start(eng))
	testing.expect_value(t, output_guard_calls, calls_before)
	eng.raw->stop()

	// Input node plus connected outputNode does require output hardware.
	audio_engine_graph_io_hook = proc(_: ^AV.AudioEngine) -> Audio_Engine_Graph_IO {
		return {has_input = true, has_output = true, has_output_connection = true}
	}
	testing.expect(t, !audio_engine_start(eng))
	testing.expect_value(t, output_guard_calls, calls_before + 1)
}

@(test)
test_audio_engine_input_route_validation_and_recovery :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	eng, ok := audio_engine_create()
	testing.expect(t, ok)
	defer audio_engine_destroy(&eng)

	_ = eng.raw->mainMixerNode()
	if !audio_engine_has_output_hardware(eng.raw) {
		log.warn("SKIP: live audio hardware unavailable for input-route recovery test")
		return
	}

	defer {
		audio_engine_graph_io_hook = nil
		audio_engine_input_route_valid_hook = nil
		audio_engine_output_hardware_available_hook = nil
	}

	Capture :: struct {
		calls:     int,
		restarted: bool,
	}
	cap: Capture
	audio_engine_set_config_change_callback(
		eng,
		proc(e: Audio_Engine, restarted: bool, ud: rawptr) {
			_ = e
			c := (^Capture)(ud)
			c.calls += 1
			c.restarted = restarted
		},
		&cap,
	)

	// 1. Input-only graph: starts when input route is valid, skips restart when input route
	// becomes unavailable or incompatible, and recovers once input route is valid again.
	audio_engine_graph_io_hook = proc(_: ^AV.AudioEngine) -> Audio_Engine_Graph_IO {
		return {has_input = true, has_output = false, has_output_connection = false}
	}
	audio_engine_input_route_valid_hook = proc(_: ^AV.AudioEngine) -> bool {
		return true
	}
	audio_engine_output_hardware_available_hook = proc(_: ^AV.AudioEngine) -> bool {
		return false
	}
	testing.expect(t, audio_engine_start(eng))
	testing.expect(t, audio_engine_is_running(eng))

	eng.raw->stop()
	audio_engine_input_route_valid_hook = proc(_: ^AV.AudioEngine) -> bool {
		return false
	}
	testing.expect(t, !audio_engine_start(eng))
	testing.expect(t, !audio_engine_is_running(eng))

	audio_engine_config_observer_deliver_for_test(eng.raw)
	testing.expect_value(t, cap.calls, 1)
	testing.expect(t, !cap.restarted)
	testing.expect(t, !audio_engine_is_running(eng))

	audio_engine_input_route_valid_hook = proc(_: ^AV.AudioEngine) -> bool {
		return true
	}
	audio_engine_config_observer_deliver_for_test(eng.raw)
	testing.expect_value(t, cap.calls, 2)
	testing.expect(t, cap.restarted)
	testing.expect(t, audio_engine_is_running(eng))
	eng.raw->stop()

	// 2. Duplex graph (input + connected output): even when output hardware is available, an
	// invalid/mismatched input route must block start and automatic recovery.
	audio_engine_graph_io_hook = proc(_: ^AV.AudioEngine) -> Audio_Engine_Graph_IO {
		return {has_input = true, has_output = true, has_output_connection = true}
	}
	audio_engine_output_hardware_available_hook = proc(_: ^AV.AudioEngine) -> bool {
		return true
	}
	audio_engine_input_route_valid_hook = proc(_: ^AV.AudioEngine) -> bool {
		return false
	}
	testing.expect(t, !audio_engine_start(eng))
	testing.expect(t, !audio_engine_is_running(eng))

	audio_engine_config_observer_deliver_for_test(eng.raw)
	testing.expect_value(t, cap.calls, 3)
	testing.expect(t, !cap.restarted)
	testing.expect(t, !audio_engine_is_running(eng))

	audio_engine_input_route_valid_hook = proc(_: ^AV.AudioEngine) -> bool {
		return true
	}
	audio_engine_config_observer_deliver_for_test(eng.raw)
	testing.expect_value(t, cap.calls, 4)
	testing.expect(t, cap.restarted)
	testing.expect(t, audio_engine_is_running(eng))
	eng.raw->stop()

	// 3. Real AVAudioEngine node-chain validation: connect eq1 -> eq2 -> mainMixerNode at 48 kHz
	// stereo and verify hardware availability and format matching without accessing the mic.
	audio_engine_input_route_valid_hook = nil
	audio_engine_graph_io_hook = nil
	audio_engine_output_hardware_available_hook = nil

	chain_eng, chain_ok := audio_engine_create()
	testing.expect(t, chain_ok)
	defer audio_engine_destroy(&chain_eng)
	testing.expect(t, audio_engine_enable_offline(chain_eng, 44100, 2, 512))

	eq1 := AV.AudioUnitEQ.alloc()->initWithNumberOfBands(1)
	eq2 := AV.AudioUnitEQ.alloc()->initWithNumberOfBands(1)
	defer {
		eq1->release()
		eq2->release()
	}
	chain_eng.raw->attachNode(eq1)
	chain_eng.raw->attachNode(eq2)

	fmt_48k_2ch := AV.AudioFormat.alloc()->initStandardFormatWithSampleRate(48000, 2)
	fmt_44k_2ch := AV.AudioFormat.alloc()->initStandardFormatWithSampleRate(44100, 2)
	defer {
		fmt_48k_2ch->release()
		fmt_44k_2ch->release()
	}

	// eq1 -> eq2 -> mainMixerNode at 48 kHz stereo (while mainMixerNode -> outputNode is 44.1 kHz).
	chain_eng.raw->connect(eq1, eq2, fmt_48k_2ch)
	chain_eng.raw->connect(eq2, chain_eng.raw->mainMixerNode(), fmt_48k_2ch)

	// Matching hardware format succeeds, even though downstream of mainMixerNode is 44.1 kHz.
	testing.expect(t, audio_engine_validate_input_node_chain(chain_eng.raw, eq1, 48000, 2))

	// Unavailable input hardware (disconnected mic: 0 Hz or 0 channels) must fail.
	testing.expect(t, !audio_engine_validate_input_node_chain(chain_eng.raw, eq1, 0, 2))
	testing.expect(t, !audio_engine_validate_input_node_chain(chain_eng.raw, eq1, 48000, 0))

	// Sample-rate or channel-count switch leaving stale connection formats must fail.
	testing.expect(t, !audio_engine_validate_input_node_chain(chain_eng.raw, eq1, 44100, 2))
	testing.expect(t, !audio_engine_validate_input_node_chain(chain_eng.raw, eq1, 48000, 1))

	// A downstream hop mismatch (eq1->eq2 at 48 kHz, eq2->mixer at 44.1 kHz) must also fail.
	chain_eng.raw->connect(eq2, chain_eng.raw->mainMixerNode(), fmt_44k_2ch)
	testing.expect(t, !audio_engine_validate_input_node_chain(chain_eng.raw, eq1, 48000, 2))

	// Reconnecting the chain at the new 44.1 kHz hardware format restores compatibility.
	chain_eng.raw->connect(eq1, eq2, fmt_44k_2ch)
	chain_eng.raw->connect(eq2, chain_eng.raw->mainMixerNode(), fmt_44k_2ch)
	testing.expect(t, audio_engine_validate_input_node_chain(chain_eng.raw, eq1, 44100, 2))
}

@(test)
test_lighting_2d_create_rejects_incomplete_shader_attributes :: proc(t: ^testing.T) {
	scoped_autoreleasepool()

	defer {
		lighting_2d_attribute_create_hook = nil
	}

	// Missing a_tint must fail creation cleanly instead of succeeding with an incomplete shader.
	lighting_2d_attribute_create_hook = proc(
		name: string,
		type: Attribute_Type,
	) -> (
		Attribute,
		bool,
	) {
		if name == "a_tint" {
			return {}, false
		}
		return attribute_create(name, type)
	}
	l1, ok1 := lighting_2d_create()
	defer lighting_2d_destroy(&l1)
	testing.expect(t, !ok1)
	testing.expect(t, l1 == nil)

	// Missing a_orientation must also fail creation cleanly.
	lighting_2d_attribute_create_hook = proc(
		name: string,
		type: Attribute_Type,
	) -> (
		Attribute,
		bool,
	) {
		if name == "a_orientation" {
			return {}, false
		}
		return attribute_create(name, type)
	}
	l2, ok2 := lighting_2d_create()
	defer lighting_2d_destroy(&l2)
	testing.expect(t, !ok2)
	testing.expect(t, l2 == nil)
}
