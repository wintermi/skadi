#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:fmt"
import "core:math"
import "skadi:skadi"

CAT_WALL :: u32(1) << 0
CAT_BALL :: u32(1) << 1
CAT_BUMPER :: u32(1) << 2

Physics_Demo :: struct {
	hud_label:     skadi.Label,
	bumper_node:   skadi.Shape,
	contact_count: int,
}

@(private = "file")
demo: Physics_Demo

on_contact_begin :: proc(contact: skadi.Physics_Contact, user_data: rawptr) {
	defer free_all(context.temp_allocator)
	st := (^Physics_Demo)(user_data)
	st.contact_count += 1
	skadi.label_set_text(st.hud_label, fmt.tprintf("Contacts: %d", st.contact_count))

	if _, _, hit_bumper := skadi.physics_contact_match(contact, CAT_BALL, CAT_BUMPER); hit_bumper {
		pulse := skadi.action_sequence(
			skadi.action_scale_to(1.12, 0.06),
			skadi.action_scale_to(1.0, 0.14),
		)
		skadi.node_run_action(st.bumper_node, pulse)
	}
}

spawn_ball :: proc(
	scene: skadi.Scene,
	pos: skadi.Vec2,
	vel: skadi.Vec2,
	radius: f64,
	color: skadi.Color,
) {
	ball := skadi.shape_create_circle(radius)
	defer skadi.node_destroy(&ball)
	skadi.node_set_position(ball, pos)
	skadi.shape_set_fill_color(ball, color)
	skadi.shape_set_stroke_color(ball, skadi.COLOR_WHITE)
	skadi.shape_set_line_width(ball, 1.5)

	if body, ok := skadi.physics_body_create_circle(radius); ok {
		defer skadi.physics_body_destroy(&body)
		skadi.physics_body_set_restitution(body, 0.88)
		skadi.physics_body_set_friction(body, 0.08)
		skadi.physics_body_set_linear_damping(body, 0.05)
		skadi.physics_body_set_category_mask(body, CAT_BALL)
		skadi.physics_body_set_collision_mask(body, CAT_WALL | CAT_BALL | CAT_BUMPER)
		skadi.physics_body_set_contact_mask(body, CAT_BUMPER | CAT_BALL)
		skadi.physics_body_set_velocity(body, vel)
		skadi.node_set_physics_body(ball, body)
	}

	skadi.node_add_child(scene, ball)
}

on_ready :: proc(app: ^skadi.App) {
	size := skadi.Size{800, 600}
	scene := skadi.scene_create(size)
	defer skadi.scene_destroy(&scene)

	skadi.scene_set_scale_mode(scene, .AspectFit)
	skadi.scene_set_background_color(scene, skadi.color_hex(0x0B1020))

	world := skadi.scene_physics_world(scene)
	skadi.physics_world_set_gravity(world, {0, -6.5})

	// Arena walls via an edge loop around the scene bounds.
	walls := skadi.physics_body_create_edge_loop_rect(
		skadi.Rect{16, 16, size.width - 32, size.height - 32},
	)
	defer skadi.physics_body_destroy(&walls)
	skadi.physics_body_set_category_mask(walls, CAT_WALL)
	skadi.physics_body_set_restitution(walls, 0.9)
	skadi.node_set_physics_body(scene, walls)

	// Static anchor + pinned swinging bumper bar in the center.
	anchor_pos := skadi.Vec2{size.width * 0.5, size.height * 0.52}
	anchor := skadi.shape_create_circle(8)
	defer skadi.node_destroy(&anchor)
	skadi.node_set_position(anchor, anchor_pos)
	skadi.shape_set_fill_color(anchor, skadi.color_hex(0x94A3B8))
	anchor_body, anchor_ok := skadi.physics_body_create_circle(8)
	defer skadi.physics_body_destroy(&anchor_body)
	if anchor_ok {
		skadi.physics_body_set_dynamic(anchor_body, false)
		skadi.physics_body_set_category_mask(anchor_body, CAT_WALL)
		skadi.node_set_physics_body(anchor, anchor_body)
	}
	skadi.node_add_child(scene, anchor)

	bumper := skadi.shape_create_rect({220, 22}, 10)
	defer skadi.node_destroy(&bumper)
	skadi.node_set_position(bumper, anchor_pos)
	skadi.shape_set_fill_color(bumper, skadi.color_hex(0x38BDF8))
	skadi.shape_set_stroke_color(bumper, skadi.COLOR_WHITE)
	skadi.shape_set_line_width(bumper, 2)
	bumper_body, bumper_ok := skadi.physics_body_create_rect({220, 22})
	defer skadi.physics_body_destroy(&bumper_body)
	if bumper_ok {
		skadi.physics_body_set_restitution(bumper_body, 0.95)
		skadi.physics_body_set_category_mask(bumper_body, CAT_BUMPER)
		skadi.physics_body_set_collision_mask(bumper_body, CAT_BALL)
		skadi.physics_body_set_contact_mask(bumper_body, CAT_BALL)
		skadi.node_set_physics_body(bumper, bumper_body)
	}
	skadi.node_add_child(scene, bumper)

	if pin, ok := skadi.physics_joint_pin_create(anchor_body, bumper_body, anchor_pos); ok {
		defer skadi.physics_joint_destroy(&pin)
		skadi.physics_joint_pin_set_friction_torque(pin, 0.05)
		skadi.physics_joint_pin_set_limits(pin, true, -math.PI * 0.35, math.PI * 0.35)
		skadi.physics_world_add_joint(world, pin)
	}

	// Spring-suspended bob beneath the bumper.
	bob_pos := skadi.Vec2{size.width * 0.5, size.height * 0.28}
	bob := skadi.shape_create_circle(22)
	defer skadi.node_destroy(&bob)
	skadi.node_set_position(bob, bob_pos)
	skadi.shape_set_fill_color(bob, skadi.color_hex(0xF59E0B))
	skadi.shape_set_stroke_color(bob, skadi.COLOR_WHITE)
	skadi.shape_set_line_width(bob, 2)
	bob_body, bob_ok := skadi.physics_body_create_circle(22)
	defer skadi.physics_body_destroy(&bob_body)
	if bob_ok {
		skadi.physics_body_set_restitution(bob_body, 0.9)
		skadi.physics_body_set_category_mask(bob_body, CAT_BUMPER)
		skadi.physics_body_set_collision_mask(bob_body, CAT_WALL | CAT_BALL)
		skadi.physics_body_set_contact_mask(bob_body, CAT_BALL)
		skadi.node_set_physics_body(bob, bob_body)
	}
	skadi.node_add_child(scene, bob)

	if spring, ok := skadi.physics_joint_spring_create(anchor_body, bob_body, anchor_pos, bob_pos);
	   ok {
		defer skadi.physics_joint_destroy(&spring)
		skadi.physics_joint_spring_set_frequency(spring, 1.8)
		skadi.physics_joint_spring_set_damping(spring, 0.2)
		skadi.physics_world_add_joint(world, spring)
	}

	// Localized gentle updraft field on the bottom right to keep balls lively.
	updraft := skadi.field_create_linear_gravity({-1.0, 9.0})
	defer skadi.node_destroy(&updraft)
	skadi.node_set_position(updraft, {size.width - 140, 120})
	if region, ok := skadi.region_create_circle(130); ok {
		defer skadi.region_destroy(&region)
		skadi.field_set_region(updraft, region)
	}
	skadi.field_set_strength(updraft, 1.2)
	skadi.node_add_child(scene, updraft)

	// Spawn a handful of lively balls.
	colors := [5]skadi.Color {
		skadi.color_hex(0xF472B6),
		skadi.color_hex(0x34D399),
		skadi.color_hex(0xA78BFA),
		skadi.color_hex(0xFB7185),
		skadi.color_hex(0x60A5FA),
	}
	for i in 0 ..< len(colors) {
		x := 160.0 + f64(i) * 115.0
		vx := -140.0 + f64(i) * 70.0
		spawn_ball(scene, {x, size.height - 90.0}, {vx, -40.0}, 16.0 + f64(i % 3) * 3.0, colors[i])
	}

	// HUD label showing live contact count.
	hud := skadi.label_create("Contacts: 0", "AvenirNext-DemiBold")
	defer skadi.node_destroy(&hud)
	skadi.label_set_font_size(hud, 22)
	skadi.label_set_font_color(hud, skadi.color_hex(0xE2E8F0))
	skadi.label_set_alignment(hud, .Left, .Top)
	skadi.node_set_position(hud, {32, size.height - 32})
	skadi.node_add_child(scene, hud)

	demo = Physics_Demo {
		hud_label   = hud,
		bumper_node = bumper,
	}

	skadi.physics_world_set_contact_callbacks(
		world,
		skadi.Physics_Contact_Callbacks{on_begin = on_contact_begin, user_data = &demo},
	)

	skadi.app_present_scene(app, scene)
}

main :: proc() {
	skadi.run(
		skadi.App_Config {
			title = "Skadi — Physics & Collisions",
			size = {800, 600},
			resizable = true,
			shows_fps = true,
			shows_node_count = true,
			shows_physics = true,
			shows_fields = true,
			ignores_sibling_order = true,
			preferred_fps = 60,
			on_ready = on_ready,
		},
	)
}
