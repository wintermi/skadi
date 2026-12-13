#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:fmt"
import "core:math"
import "skadi:skadi"

Input_Demo :: struct {
	app:       ^skadi.App,
	input:     skadi.Input_State,
	player:    skadi.Shape,
	reticle:   skadi.Shape,
	camera:    skadi.Camera,
	hud:       skadi.Label,
	zoom:      f64,
	last_time: f64,
	has_time:  bool,
}

@(private = "file")
demo: Input_Demo

spawn_ripple :: proc(scene: skadi.Scene, pos: skadi.Vec2, color: skadi.Color) {
	ring := skadi.shape_create_circle(12)
	defer skadi.node_destroy(&ring)
	skadi.node_set_position(ring, pos)
	skadi.shape_set_fill_color(ring, skadi.COLOR_CLEAR)
	skadi.shape_set_stroke_color(ring, color)
	skadi.shape_set_line_width(ring, 2.5)
	skadi.shape_set_glow_width(ring, 4.0)
	skadi.node_add_child(scene, ring)

	expand := skadi.action_group(skadi.action_scale_to(4.5, 0.45), skadi.action_fade_out(0.45))
	skadi.node_run_action(ring, skadi.action_sequence(expand, skadi.action_remove_from_parent()))
}

on_key_down :: proc(scene: skadi.Scene, ev: skadi.Key_Event, user_data: rawptr) {
	st := (^Input_Demo)(user_data)
	skadi.input_state_record_key_down(&st.input, ev)

	if ev.key == .Escape {
		skadi.app_quit(st.app)
		return
	}
	if ev.key == .Space && !ev.is_repeat {
		spawn_ripple(scene, skadi.node_position(st.player), skadi.color_hex(0x38BDF8))
	}
}

on_key_up :: proc(scene: skadi.Scene, ev: skadi.Key_Event, user_data: rawptr) {
	_ = scene
	st := (^Input_Demo)(user_data)
	skadi.input_state_record_key_up(&st.input, ev)
}

on_mouse_down :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	st := (^Input_Demo)(user_data)
	skadi.input_state_record_mouse_down(&st.input, ev)

	if ev.button == .Right {
		skadi.node_set_position(st.player, {400, 300})
		spawn_ripple(scene, {400, 300}, skadi.color_hex(0xF59E0B))
		return
	}
	spawn_ripple(scene, ev.position, skadi.color_hex(0xF472B6))
}

on_mouse_up :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	_ = scene
	st := (^Input_Demo)(user_data)
	skadi.input_state_record_mouse_up(&st.input, ev)
}

on_mouse_move :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	_ = scene
	st := (^Input_Demo)(user_data)
	skadi.input_state_record_mouse_move(&st.input, ev)
	skadi.node_set_position(st.reticle, ev.position)
}

on_scroll :: proc(scene: skadi.Scene, ev: skadi.Scroll_Event, user_data: rawptr) {
	_ = scene
	st := (^Input_Demo)(user_data)
	st.zoom = clamp(st.zoom - ev.delta.y * 0.015, 0.5, 2.0)
	skadi.node_set_scale(st.camera, st.zoom)
}

on_update :: proc(scene: skadi.Scene, current_time: f64, user_data: rawptr) {
	_ = scene
	defer free_all(context.temp_allocator)
	st := (^Input_Demo)(user_data)
	dt := 0.0
	if st.has_time {
		dt = clamp(current_time - st.last_time, 0.0, 0.05)
	}
	st.last_time = current_time
	st.has_time = true

	dir := skadi.Vec2{0, 0}
	if skadi.input_is_key_down(&st.input, .W) || skadi.input_is_key_down(&st.input, .Up) {
		dir.y += 1
	}
	if skadi.input_is_key_down(&st.input, .S) || skadi.input_is_key_down(&st.input, .Down) {
		dir.y -= 1
	}
	if skadi.input_is_key_down(&st.input, .A) || skadi.input_is_key_down(&st.input, .Left) {
		dir.x -= 1
	}
	if skadi.input_is_key_down(&st.input, .D) || skadi.input_is_key_down(&st.input, .Right) {
		dir.x += 1
	}

	speed := 280.0
	if dir.x != 0 || dir.y != 0 {
		len_d := math.sqrt(dir.x * dir.x + dir.y * dir.y)
		dir /= len_d
		pos := skadi.node_position(st.player) + dir * (speed * dt)
		pos.x = clamp(pos.x, 40.0, 760.0)
		pos.y = clamp(pos.y, 40.0, 560.0)
		skadi.node_set_position(st.player, pos)
	}

	// Point player toward mouse cursor.
	p := skadi.node_position(st.player)
	to_mouse := st.input.mouse_position - p
	if to_mouse.x != 0 || to_mouse.y != 0 {
		skadi.node_set_rotation(st.player, math.atan2(to_mouse.y, to_mouse.x))
	}

	skadi.label_set_text(
		st.hud,
		fmt.tprintf(
			"Pos (%.0f, %.0f) | Mouse (%.0f, %.0f) | Zoom %.2fx",
			p.x,
			p.y,
			st.input.mouse_position.x,
			st.input.mouse_position.y,
			st.zoom,
		),
	)
}

on_ready :: proc(app: ^skadi.App) {
	size := skadi.Size{800, 600}
	center := skadi.Vec2{size.width * 0.5, size.height * 0.5}

	scene := skadi.scene_create(size)
	defer skadi.scene_destroy(&scene)

	skadi.scene_set_scale_mode(scene, .AspectFit)
	skadi.scene_set_background_color(scene, skadi.color_hex(0x0B1020))

	// Camera centered on the scene so scroll wheel zooms cleanly around the center.
	cam := skadi.camera_create()
	defer skadi.node_destroy(&cam)
	skadi.node_set_position(cam, center)
	skadi.node_add_child(scene, cam)
	skadi.scene_set_camera(scene, cam)

	// Arena outline.
	border := skadi.shape_create_rect({size.width - 40, size.height - 40}, 12)
	defer skadi.node_destroy(&border)
	skadi.node_set_position(border, center)
	skadi.shape_set_fill_color(border, skadi.COLOR_CLEAR)
	skadi.shape_set_stroke_color(border, skadi.color_hex(0x1E293B))
	skadi.shape_set_line_width(border, 2)
	skadi.node_add_child(scene, border)

	// Player triangle-like indicator (rounded rect + forward pointer dot).
	player := skadi.shape_create_circle(20)
	defer skadi.node_destroy(&player)
	skadi.node_set_position(player, center)
	skadi.shape_set_fill_color(player, skadi.color_hex(0x38BDF8))
	skadi.shape_set_stroke_color(player, skadi.COLOR_WHITE)
	skadi.shape_set_line_width(player, 2)
	skadi.node_add_child(scene, player)
	skadi.scene_set_listener(scene, player)

	nose := skadi.shape_create_circle(5)
	defer skadi.node_destroy(&nose)
	skadi.node_set_position(nose, {18, 0})
	skadi.shape_set_fill_color(nose, skadi.COLOR_WHITE)
	skadi.node_add_child(player, nose)

	// Cursor reticle.
	reticle := skadi.shape_create_circle(8)
	defer skadi.node_destroy(&reticle)
	skadi.node_set_position(reticle, center)
	skadi.shape_set_fill_color(reticle, skadi.COLOR_CLEAR)
	skadi.shape_set_stroke_color(reticle, skadi.color_hex(0xF472B6, 0.85))
	skadi.shape_set_line_width(reticle, 1.5)
	skadi.node_add_child(scene, reticle)

	// HUD labels attached to the camera so they stay pinned regardless of zoom.
	hud := skadi.label_create(
		"WASD/Arrows to move | Click for ripples | Scroll to zoom",
		"AvenirNext-DemiBold",
	)
	defer skadi.node_destroy(&hud)
	skadi.label_set_font_size(hud, 16)
	skadi.label_set_font_color(hud, skadi.color_hex(0xE2E8F0))
	skadi.label_set_alignment(hud, .Center, .Top)
	skadi.node_set_position(hud, {0, size.height * 0.5 - 28})
	skadi.node_add_child(cam, hud)

	help := skadi.label_create(
		"WASD / Arrows: Move  |  Left Click / Space: Pulse  |  Right Click: Reset  |  Scroll: Zoom  |  Esc: Quit",
		"AvenirNext-Regular",
	)
	defer skadi.node_destroy(&help)
	skadi.label_set_font_size(help, 13)
	skadi.label_set_font_color(help, skadi.color_hex(0x94A3B8))
	skadi.label_set_alignment(help, .Center, .Bottom)
	skadi.node_set_position(help, {0, -size.height * 0.5 + 24})
	skadi.node_add_child(cam, help)

	demo = Input_Demo {
		app     = app,
		player  = player,
		reticle = reticle,
		camera  = cam,
		hud     = hud,
		zoom    = 1.0,
	}

	skadi.scene_set_callbacks(
		scene,
		skadi.Scene_Callbacks{on_update = on_update, user_data = &demo},
	)
	skadi.scene_set_input_callbacks(
		scene,
		skadi.Input_Callbacks {
			on_key_down = on_key_down,
			on_key_up = on_key_up,
			on_mouse_down = on_mouse_down,
			on_mouse_up = on_mouse_up,
			on_mouse_moved = on_mouse_move,
			on_mouse_dragged = on_mouse_move,
			on_scroll = on_scroll,
			user_data = &demo,
		},
	)

	skadi.app_present_scene(app, scene)
}

main :: proc() {
	skadi.run(
		skadi.App_Config {
			title = "Skadi — Input & Events",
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
