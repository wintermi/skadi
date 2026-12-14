#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:fmt"
import "skadi:skadi"

CANVAS_SIZE :: skadi.Size{1280, 720}

Window_Demo :: struct {
	app:         ^skadi.App,
	camera:      skadi.Camera,
	hud:         skadi.Label,
	status:      skadi.Label,
	focus_badge: skadi.Shape,
	focused:     bool,
	fullscreen:  bool,
}

@(private = "file")
demo: Window_Demo

refresh_layout :: proc(st: ^Window_Demo) {
	if st == nil || st.app == nil {
		return
	}
	scene, has_scene := skadi.view_scene(st.app.view)
	if !has_scene {
		return
	}
	logical := skadi.app_logical_size(st.app)
	drawable := skadi.app_drawable_size(st.app)
	fit, ok := skadi.camera_fit_canvas(st.camera, scene, CANVAS_SIZE, logical)
	if !ok {
		return
	}

	scale := skadi.app_backing_scale(st.app)
	hz := skadi.app_refresh_rate(st.app)
	skadi.label_set_text(
		st.hud,
		fmt.tprintf(
			"Logical %.0fx%.0f  |  Drawable %.0fx%.0f (%.1fx)  |  %d Hz  |  Visible %.0fx%.0f",
			logical.width,
			logical.height,
			drawable.width,
			drawable.height,
			scale,
			hz,
			fit.visible_rect.width,
			fit.visible_rect.height,
		),
	)
	skadi.label_set_text(
		st.status,
		fmt.tprintf(
			"Focus: %s  |  Fullscreen: %s  |  Borderless: %s  |  Cursor Hidden: %s",
			"YES" if st.focused else "NO",
			"ON" if st.fullscreen else "OFF",
			"ON" if skadi.app_is_borderless(st.app) else "OFF",
			"ON" if skadi.app_cursor_hidden(st.app) else "OFF",
		),
	)
	skadi.shape_set_fill_color(
		st.focus_badge,
		skadi.color_hex(0x22C55E) if st.focused else skadi.color_hex(0xF59E0B),
	)
}

on_key_down :: proc(scene: skadi.Scene, ev: skadi.Key_Event, user_data: rawptr) {
	_ = scene
	defer free_all(context.temp_allocator)
	if ev.is_repeat {
		return
	}
	st := (^Window_Demo)(user_data)
	#partial switch ev.key {
	case .Escape:
		skadi.app_quit(st.app)
	case .F:
		skadi.app_toggle_fullscreen(st.app)
	case .B:
		skadi.app_set_borderless(st.app, !skadi.app_is_borderless(st.app))
		refresh_layout(st)
	case .H:
		skadi.app_set_cursor_hidden(st.app, !skadi.app_cursor_hidden(st.app))
		refresh_layout(st)
	}
}

on_focus_changed :: proc(app: ^skadi.App, focused: bool) {
	_ = app
	defer free_all(context.temp_allocator)
	demo.focused = focused
	refresh_layout(&demo)
}

on_resize :: proc(app: ^skadi.App, logical_size: skadi.Size, drawable_size: skadi.Size) {
	_ = app
	_ = logical_size
	_ = drawable_size
	defer free_all(context.temp_allocator)
	refresh_layout(&demo)
}

on_fullscreen_changed :: proc(app: ^skadi.App, fullscreen: bool) {
	_ = app
	defer free_all(context.temp_allocator)
	demo.fullscreen = fullscreen
	refresh_layout(&demo)
}

on_ready :: proc(app: ^skadi.App) {
	scene := skadi.scene_create(CANVAS_SIZE)
	defer skadi.scene_destroy(&scene)

	skadi.scene_set_scale_mode(scene, .ResizeFill)
	skadi.scene_set_background_color(scene, skadi.color_hex(0x090D16))

	cam := skadi.camera_create()
	defer skadi.node_destroy(&cam)
	skadi.node_add_child(scene, cam)
	skadi.scene_set_camera(scene, cam)

	// Wide full-bleed backdrop extending beyond the 16:9 logical canvas.
	bleed := skadi.shape_create_rect({CANVAS_SIZE.width * 2.0, CANVAS_SIZE.height * 2.0})
	defer skadi.node_destroy(&bleed)
	skadi.node_set_position(bleed, {CANVAS_SIZE.width * 0.5, CANVAS_SIZE.height * 0.5})
	skadi.shape_set_fill_color(bleed, skadi.color_hex(0x111827))
	skadi.shape_set_stroke_color(bleed, skadi.COLOR_CLEAR)
	skadi.node_add_child(scene, bleed)

	// Fixed 16:9 logical canvas outline centered inside any display aspect ratio.
	frame := skadi.shape_create_rect(CANVAS_SIZE, 16)
	defer skadi.node_destroy(&frame)
	skadi.node_set_position(frame, {CANVAS_SIZE.width * 0.5, CANVAS_SIZE.height * 0.5})
	skadi.shape_set_fill_color(frame, skadi.color_hex(0x0F172A))
	skadi.shape_set_stroke_color(frame, skadi.color_hex(0x38BDF8))
	skadi.shape_set_line_width(frame, 4)
	skadi.node_add_child(scene, frame)

	badge := skadi.shape_create_circle(10)
	defer skadi.node_destroy(&badge)
	skadi.node_set_position(badge, {CANVAS_SIZE.width * 0.5, CANVAS_SIZE.height * 0.5 + 80})
	skadi.shape_set_fill_color(badge, skadi.color_hex(0x22C55E))
	skadi.shape_set_stroke_color(badge, skadi.COLOR_WHITE)
	skadi.shape_set_line_width(badge, 2)
	skadi.node_add_child(scene, badge)

	hud := skadi.label_create("", "AvenirNext-DemiBold")
	defer skadi.node_destroy(&hud)
	skadi.label_set_font_size(hud, 22)
	skadi.label_set_font_color(hud, skadi.color_hex(0xE2E8F0))
	skadi.label_set_alignment(hud, .Center, .Center)
	skadi.node_set_position(hud, {CANVAS_SIZE.width * 0.5, CANVAS_SIZE.height * 0.5 + 20})
	skadi.node_add_child(scene, hud)

	status := skadi.label_create("", "AvenirNext-Regular")
	defer skadi.node_destroy(&status)
	skadi.label_set_font_size(status, 18)
	skadi.label_set_font_color(status, skadi.color_hex(0x94A3B8))
	skadi.label_set_alignment(status, .Center, .Center)
	skadi.node_set_position(status, {CANVAS_SIZE.width * 0.5, CANVAS_SIZE.height * 0.5 - 24})
	skadi.node_add_child(scene, status)

	help := skadi.label_create(
		"F: Toggle Fullscreen  |  B: Toggle Borderless  |  H: Hide Cursor  |  Resize Window  |  Esc: Quit",
		"AvenirNext-Regular",
	)
	defer skadi.node_destroy(&help)
	skadi.label_set_font_size(help, 16)
	skadi.label_set_font_color(help, skadi.color_hex(0x64748B))
	skadi.label_set_alignment(help, .Center, .Bottom)
	skadi.node_set_position(help, {CANVAS_SIZE.width * 0.5, 36})
	skadi.node_add_child(scene, help)

	demo = Window_Demo {
		app         = app,
		camera      = cam,
		hud         = hud,
		status      = status,
		focus_badge = badge,
		focused     = true,
		fullscreen  = skadi.app_is_fullscreen(app),
	}

	skadi.scene_set_input_callbacks(
		scene,
		skadi.Input_Callbacks{on_key_down = on_key_down, user_data = &demo},
	)

	skadi.app_present_scene(app, scene)
	refresh_layout(&demo)
}

main :: proc() {
	skadi.run(
		skadi.App_Config {
			title = "Skadi — Window & Display Lifecycle",
			size = {960, 540},
			min_size = {480, 270},
			resizable = true,
			fullscreen_behavior = .Primary,
			shows_fps = true,
			ignores_sibling_order = true,
			preferred_fps = 120,
			on_ready = on_ready,
			on_focus_changed = on_focus_changed,
			on_resize = on_resize,
			on_fullscreen_changed = on_fullscreen_changed,
		},
	)
}
