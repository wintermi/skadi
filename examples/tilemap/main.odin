#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:math"
import "skadi:skadi"

Tilemap_Demo :: struct {
	tile_map:    skadi.Tile_Map,
	water_group: skadi.Tile_Group,
	stone_group: skadi.Tile_Group,
	target:      skadi.Shape,
	card_3d:     skadi.Transform_Node,
	start_time:  f64,
	started:     bool,
}

@(private = "file")
demo: Tilemap_Demo

make_tile_texture :: proc(size: int, fill, border: [4]u8) -> (skadi.Texture, bool) {
	pixels := make([]u8, size * size * 4)
	defer delete(pixels)

	for y in 0 ..< size {
		for x in 0 ..< size {
			is_border := x == 0 || y == 0 || x == size - 1 || y == size - 1
			c := border if is_border else fill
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

make_tile_group :: proc(name: string, fill, border: [4]u8) -> (skadi.Tile_Group, bool) {
	tex, ok_tex := make_tile_texture(16, fill, border)
	if !ok_tex {
		return {}, false
	}
	defer skadi.texture_destroy(&tex)

	def, ok_def := skadi.tile_definition_create(tex, {36, 36})
	if !ok_def {
		return {}, false
	}
	defer skadi.tile_definition_destroy(&def)
	skadi.tile_definition_set_name(def, name)

	grp, ok_grp := skadi.tile_group_create(def)
	if !ok_grp {
		return {}, false
	}
	skadi.tile_group_set_name(grp, name)
	return grp, true
}

paint_at :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	st := (^Tilemap_Demo)(user_data)
	skadi.node_set_position(st.target, ev.position)

	local := skadi.node_convert_point_from(st.tile_map, ev.position, scene)
	if col, row, ok := skadi.tile_map_cell_at_position(st.tile_map, local); ok {
		grp := st.stone_group if ev.button == .Right else st.water_group
		skadi.tile_map_set_tile(st.tile_map, col, row, grp)
	}
}

on_mouse_move :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	_ = scene
	st := (^Tilemap_Demo)(user_data)
	skadi.node_set_position(st.target, ev.position)
}

on_update :: proc(scene: skadi.Scene, current_time: f64, user_data: rawptr) {
	_ = scene
	st := (^Tilemap_Demo)(user_data)
	if !st.started {
		st.start_time = current_time
		st.started = true
	}
	t := current_time - st.start_time
	skadi.transform_node_set_x_rotation(st.card_3d, math.sin(t * 1.4) * 0.45)
	skadi.transform_node_set_y_rotation(st.card_3d, math.cos(t * 1.1) * 0.55)
}

on_ready :: proc(app: ^skadi.App) {
	size := skadi.Size{800, 600}
	center := skadi.Vec2{size.width * 0.5, size.height * 0.5}

	scene := skadi.scene_create(size)
	defer skadi.scene_destroy(&scene)

	skadi.scene_set_scale_mode(scene, .AspectFit)
	skadi.scene_set_background_color(scene, skadi.color_hex(0x0B1020))

	grass, _ := make_tile_group("grass", {34, 120, 74, 255}, {22, 92, 56, 255})
	defer skadi.tile_group_destroy(&grass)
	water, _ := make_tile_group("water", {37, 132, 204, 255}, {28, 102, 168, 255})
	stone, _ := make_tile_group("stone", {120, 130, 145, 255}, {88, 96, 110, 255})

	set, set_ok := skadi.tile_set_create([]skadi.Tile_Group{grass, water, stone})
	defer skadi.tile_set_destroy(&set)

	tm: skadi.Tile_Map
	if set_ok {
		if created, tm_ok := skadi.tile_map_create(set, 16, 12, {36, 36}); tm_ok {
			tm = created
			skadi.node_set_position(tm, center)
			skadi.tile_map_fill(tm, grass)
			// Carve a small pond in the middle.
			for r in 4 ..< 8 {
				for c in 6 ..< 10 {
					skadi.tile_map_set_tile(tm, c, r, water)
				}
			}
			skadi.node_add_child(scene, tm)
		}
	}

	// Cursor target node.
	target := skadi.shape_create_circle(7)
	defer skadi.node_destroy(&target)
	skadi.node_set_position(target, center)
	skadi.shape_set_fill_color(target, skadi.color_hex(0xF472B6))
	skadi.shape_set_stroke_color(target, skadi.COLOR_WHITE)
	skadi.node_add_child(scene, target)

	// Follower constrained to orient toward and stay within [36, 96] points of the cursor target.
	follower := skadi.shape_create_rect({32, 14}, 4)
	defer skadi.node_destroy(&follower)
	skadi.node_set_position(follower, {center.x - 60, center.y})
	skadi.shape_set_fill_color(follower, skadi.color_hex(0xF59E0B))
	skadi.shape_set_stroke_color(follower, skadi.COLOR_WHITE)
	skadi.node_add_child(scene, follower)

	dist_range := skadi.range_create(36, 96)
	defer skadi.range_destroy(&dist_range)
	zero_range := skadi.range_create_constant(0)
	defer skadi.range_destroy(&zero_range)

	c_dist, _ := skadi.constraint_create_distance_to_node(dist_range, target)
	defer skadi.constraint_destroy(&c_dist)
	c_orient, _ := skadi.constraint_create_orient_to_node(target, zero_range)
	defer skadi.constraint_destroy(&c_orient)
	skadi.node_set_constraints(follower, []skadi.Constraint{c_dist, c_orient})

	// 3D-tilted badge powered by SKTransformNode.
	card_3d := skadi.transform_node_create()
	defer skadi.node_destroy(&card_3d)
	skadi.node_set_position(card_3d, {100, size.height - 62})
	badge := skadi.shape_create_rect({130, 52}, 10)
	defer skadi.node_destroy(&badge)
	skadi.shape_set_fill_color(badge, skadi.color_hex(0x1E293B))
	skadi.shape_set_stroke_color(badge, skadi.color_hex(0x38BDF8))
	skadi.shape_set_line_width(badge, 2)
	skadi.node_add_child(card_3d, badge)

	badge_lbl := skadi.label_create("3D TILT", "AvenirNext-Bold")
	defer skadi.node_destroy(&badge_lbl)
	skadi.label_set_font_size(badge_lbl, 16)
	skadi.label_set_font_color(badge_lbl, skadi.color_hex(0x38BDF8))
	skadi.label_set_alignment(badge_lbl, .Center, .Center)
	skadi.node_add_child(card_3d, badge_lbl)
	skadi.node_add_child(scene, card_3d)

	help := skadi.label_create(
		"Left-Click/Drag: Paint Water  |  Right-Click/Drag: Paint Stone  |  Move: Constrained Follower",
		"AvenirNext-Regular",
	)
	defer skadi.node_destroy(&help)
	skadi.label_set_font_size(help, 14)
	skadi.label_set_font_color(help, skadi.color_hex(0xCBD5E1))
	skadi.label_set_alignment(help, .Center, .Bottom)
	skadi.node_set_position(help, {center.x, 18})
	skadi.node_add_child(scene, help)

	demo = Tilemap_Demo {
		tile_map    = tm,
		water_group = water,
		stone_group = stone,
		target      = target,
		card_3d     = card_3d,
	}

	skadi.scene_set_callbacks(
		scene,
		skadi.Scene_Callbacks{on_update = on_update, user_data = &demo},
	)
	skadi.scene_set_input_callbacks(
		scene,
		skadi.Input_Callbacks {
			on_mouse_down = paint_at,
			on_mouse_dragged = paint_at,
			on_mouse_moved = on_mouse_move,
			user_data = &demo,
		},
	)

	skadi.app_present_scene(app, scene)
}

on_will_terminate :: proc(app: ^skadi.App) {
	_ = app
	skadi.node_destroy(&demo.tile_map)
	skadi.tile_group_destroy(&demo.water_group)
	skadi.tile_group_destroy(&demo.stone_group)
}

main :: proc() {
	skadi.run(
		skadi.App_Config {
			title = "Skadi — Tile Map, Constraints & 3D Transform",
			size = {800, 600},
			resizable = true,
			shows_fps = true,
			shows_node_count = true,
			ignores_sibling_order = true,
			preferred_fps = 60,
			on_ready = on_ready,
			on_will_terminate = on_will_terminate,
		},
	)
}
