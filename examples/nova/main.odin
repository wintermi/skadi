#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:fmt"
import "core:math"
import "skadi:skadi"

FIXED_DT :: 1.0 / 120.0

WAVE_GRADES := [4]skadi.Post_Grade {
	{
		lift = {0.01, 0.00, 0.03},
		gamma = {1.00, 1.00, 1.04},
		gain = {1.04, 1.00, 1.10},
		vignette = 0.34,
	},
	{
		lift = {0.02, 0.00, 0.02},
		gamma = {1.03, 0.98, 1.04},
		gain = {1.10, 0.98, 1.08},
		vignette = 0.36,
	},
	{
		lift = {0.00, 0.02, 0.03},
		gamma = {0.98, 1.04, 1.02},
		gain = {0.98, 1.08, 1.08},
		vignette = 0.36,
	},
	{
		lift = {0.03, 0.01, 0.00},
		gamma = {1.06, 1.00, 0.96},
		gain = {1.12, 1.02, 0.94},
		vignette = 0.38,
	},
}

Nova_App :: struct {
	app:          ^skadi.App,
	art:          Art_Assets,
	audio:        Game_Audio,
	game:         Game_State,
	input:        skadi.Input_State,
	gamepads:     ^skadi.Gamepad_Manager,
	lighting:     ^skadi.Lighting_2D,
	camera:       skadi.Camera,
	fit:          skadi.Canvas_Fit,
	// Sprite pools for zero-allocation retained rendering.
	star_pool:    ^skadi.Sprite_Pool,
	fx_pool:      ^skadi.Sprite_Pool,
	entity_pool:  ^skadi.Sprite_Pool,
	// Bitmap HUD & banners.
	score_text:   ^skadi.Bitmap_Text,
	wave_text:    ^skadi.Bitmap_Text,
	banner_text:  ^skadi.Bitmap_Text,
	sub_text:     ^skadi.Bitmap_Text,
	prompt_label: skadi.Label,
	mouse_canvas: skadi.Vec2,
	has_mouse:    bool,
	focused:      bool,
	show_debug:   bool,
	pending_dash: bool,
	pending_nova: bool,
	accum:        f64,
	last_time:    f64,
	has_time:     bool,
}

@(private = "file")
nova: Nova_App

hook_sfx :: proc(kind: Sfx_Kind, world_x: f64, volume: f32, semitones: f32, ud: rawptr) {
	n := (^Nova_App)(ud)
	audio_play_sfx(&n.audio, kind, world_x, volume, semitones)
}

hook_rumble :: proc(intensity: f32, sharpness: f32, duration: f64, ud: rawptr) {
	n := (^Nova_App)(ud)
	skadi.gamepad_rumble(n.gamepads, intensity, sharpness, duration, 0)
}

sync_camera :: proc(n: ^Nova_App) {
	if n == nil || n.app == nil || n.app.metal == nil {
		return
	}
	sc := n.app.metal.scene
	if sc.raw == nil {
		return
	}
	logical := skadi.app_logical_size(n.app)
	fit, ok := skadi.camera_fit_canvas(n.camera, sc, {ARENA_W, ARENA_H}, logical)
	if ok {
		n.fit = fit
		skadi.node_set_position(
			n.camera,
			skadi.Vec2{ARENA_W * 0.5, ARENA_H * 0.5} + n.game.shake_vec,
		)
	}
}

on_key_down :: proc(scene: skadi.Scene, ev: skadi.Key_Event, user_data: rawptr) {
	_ = scene
	n := (^Nova_App)(user_data)
	skadi.input_state_record_key_down(&n.input, ev)
}

on_key_up :: proc(scene: skadi.Scene, ev: skadi.Key_Event, user_data: rawptr) {
	_ = scene
	n := (^Nova_App)(user_data)
	skadi.input_state_record_key_up(&n.input, ev)
}

on_mouse_down :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	_ = scene
	n := (^Nova_App)(user_data)
	skadi.input_state_record_mouse_down(&n.input, ev)
	n.mouse_canvas = ev.position
	n.has_mouse = true
}

on_mouse_up :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	_ = scene
	n := (^Nova_App)(user_data)
	skadi.input_state_record_mouse_up(&n.input, ev)
	n.mouse_canvas = ev.position
}

on_mouse_move :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	_ = scene
	n := (^Nova_App)(user_data)
	skadi.input_state_record_mouse_move(&n.input, ev)
	n.mouse_canvas = ev.position
	n.has_mouse = true
}

on_focus_changed :: proc(app: ^skadi.App, focused: bool) {
	_ = app
	nova.focused = focused
	audio_set_focused(&nova.audio, focused)
	if !focused {
		skadi.input_reset(&nova.input)
		nova.pending_dash = false
		nova.pending_nova = false
		if nova.game.mode == .Playing {
			nova.game.mode = .Paused
		}
	}
}

on_resize :: proc(app: ^skadi.App, logical_size: skadi.Size, drawable_size: skadi.Size) {
	_ = app
	_ = logical_size
	_ = drawable_size
	sync_camera(&nova)
}

on_will_terminate :: proc(app: ^skadi.App) {
	_ = app
	audio_destroy(&nova.audio)
	skadi.gamepad_manager_destroy(&nova.gamepads)
	skadi.bitmap_text_destroy(&nova.score_text)
	skadi.bitmap_text_destroy(&nova.wave_text)
	skadi.bitmap_text_destroy(&nova.banner_text)
	skadi.bitmap_text_destroy(&nova.sub_text)
	skadi.sprite_pool_destroy(&nova.star_pool)
	skadi.sprite_pool_destroy(&nova.fx_pool)
	skadi.sprite_pool_destroy(&nova.entity_pool)
	skadi.lighting_2d_destroy(&nova.lighting)
	art_destroy(&nova.art)
}

prompt_string :: proc(n: ^Nova_App) -> string {
	if skadi.gamepad_last_input_source(n.gamepads) == .Gamepad &&
	   skadi.gamepad_is_connected(n.gamepads, 0) {
		switch skadi.gamepad_glyph_family(n.gamepads, 0) {
		case .PlayStation:
			return(
				"L-Stick: Move  |  R-Stick / R2: Shoot  |  Circle / L2: Dash  |  Triangle / R1: Nova  |  Options: Pause  |  F: Fullscreen" \
			)
		case .Nintendo:
			return(
				"L-Stick: Move  |  R-Stick / ZR: Shoot  |  A / ZL: Dash  |  X / R: Nova  |  +: Pause  |  F: Fullscreen" \
			)
		case .Xbox, .Generic:
			return(
				"L-Stick: Move  |  R-Stick / RT: Shoot  |  B / LT: Dash  |  Y / RB: Nova  |  Menu: Pause  |  F: Fullscreen" \
			)
		}
	}
	return(
		"WASD: Move  |  Mouse / Space: Shoot  |  Shift / Right-Click: Dash  |  E: Nova Blast  |  P: Pause  |  M: Mute  |  F: Fullscreen  |  F1: Hitboxes" \
	)
}

gather_control_input :: proc(n: ^Nova_App) -> (ctrl: Control_Input) {
	if skadi.input_is_key_down(&n.input, .W) || skadi.input_is_key_down(&n.input, .Up) {
		ctrl.move.y += 1
	}
	if skadi.input_is_key_down(&n.input, .S) || skadi.input_is_key_down(&n.input, .Down) {
		ctrl.move.y -= 1
	}
	if skadi.input_is_key_down(&n.input, .A) || skadi.input_is_key_down(&n.input, .Left) {
		ctrl.move.x -= 1
	}
	if skadi.input_is_key_down(&n.input, .D) || skadi.input_is_key_down(&n.input, .Right) {
		ctrl.move.x += 1
	}

	ls := skadi.gamepad_left_stick(n.gamepads, 0)
	if ctrl.move == {} && (ls.x != 0 || ls.y != 0) {
		ctrl.move = {f64(ls.x), f64(ls.y)}
	}

	rs := skadi.gamepad_right_stick(n.gamepads, 0)
	if rs.x != 0 || rs.y != 0 {
		ctrl.aim_dir = {f64(rs.x), f64(rs.y)}
		ctrl.has_aim_dir = true
		ctrl.firing = true
	} else if n.has_mouse {
		ctrl.aim_pos = n.mouse_canvas
		ctrl.has_aim_pos = true
	}

	ctrl.firing ||=
		skadi.input_is_mouse_down(&n.input, .Left) ||
		skadi.input_is_key_down(&n.input, .Space) ||
		skadi.gamepad_right_trigger(n.gamepads, 0) > 0.25 ||
		skadi.gamepad_is_button_down(n.gamepads, .South, 0)

	ctrl.dash_pressed =
		skadi.input_is_key_pressed(&n.input, .Shift) ||
		skadi.input_is_key_pressed(&n.input, .Right_Shift) ||
		skadi.input_is_mouse_pressed(&n.input, .Right) ||
		skadi.gamepad_is_button_pressed(n.gamepads, .East, 0) ||
		skadi.gamepad_is_button_pressed(n.gamepads, .Left_Trigger, 0)

	ctrl.nova_pressed =
		skadi.input_is_key_pressed(&n.input, .E) ||
		skadi.input_is_key_pressed(&n.input, .Q) ||
		skadi.input_is_mouse_pressed(&n.input, .Middle) ||
		skadi.gamepad_is_button_pressed(n.gamepads, .North, 0) ||
		skadi.gamepad_is_button_pressed(n.gamepads, .Right_Shoulder, 0)

	return
}

sync_visuals :: proc(n: ^Nova_App) {
	g := &n.game
	sync_camera(n)

	// Hide system cursor during active play (we draw a custom neon reticle).
	skadi.app_set_cursor_hidden(
		n.app,
		g.mode == .Playing && skadi.gamepad_last_input_source(n.gamepads) == .Keyboard_Mouse,
	)

	// 1. Background starfield pool (covers full-bleed space beyond the 16:9 arena).
	skadi.sprite_pool_begin_frame(n.star_pool)
	for s in g.stars {
		twinkle := 0.45 + 0.55 * math.sin(g.time * (1.2 + s.depth * 2.0) + s.phase)
		p := skadi.SPRITE_EMIT_DEFAULT
		p.position = s.pos
		p.size = {s.size, s.size}
		p.color = skadi.color_rgba(0.65, 0.80, 1.0, 1.0)
		p.color_blend = 1.0
		p.alpha = twinkle * (0.25 + 0.45 * s.depth)
		p.blend_mode = .Add
		skadi.sprite_pool_emit(n.star_pool, p)
	}
	skadi.sprite_pool_end_frame(n.star_pool)

	// 2. Lit entity pool (Player Ship + Enemies using Lighting_2D normal-mapped shader).
	skadi.sprite_pool_begin_frame(n.entity_pool)
	lit_shader := skadi.lighting_2d_shader(n.lighting)

	if g.mode != .Game_Over {
		blink_hide := g.player.invuln_time > 0 && int(g.time * 20) % 2 == 0
		if !blink_hide {
			sp := skadi.SPRITE_EMIT_DEFAULT
			sp.texture = n.art.ship_albedo
			sp.position = g.player.pos
			sp.size = {52, 52}
			sp.rotation = g.player.angle
			sp.shader = lit_shader
			if sprite, ok := skadi.sprite_pool_emit(n.entity_pool, sp); ok {
				skadi.lighting_2d_set_sprite_orientation(sprite, g.player.angle)
			}
		}
	}

	for e in g.enemies {
		if !e.active || e.spawn_time > 0 {
			continue
		}
		sp := skadi.SPRITE_EMIT_DEFAULT
		switch e.kind {
		case .Chaser:
			sp.texture = n.art.chaser_albedo
			sp.size = {46, 46}
		case .Orbiter:
			sp.texture = n.art.orbiter_albedo
			sp.size = {48, 48}
		case .Brute:
			sp.texture = n.art.brute_albedo
			sp.size = {66, 66}
		}
		sp.position = e.pos
		sp.rotation = e.angle
		if e.hit_flash > 0 {
			sp.color = skadi.COLOR_WHITE
			sp.color_blend = 0.85
		} else {
			sp.shader = lit_shader
		}
		if sprite, ok := skadi.sprite_pool_emit(n.entity_pool, sp); ok && e.hit_flash <= 0 {
			skadi.lighting_2d_set_sprite_orientation(sprite, e.angle)
		}
	}
	skadi.sprite_pool_end_frame(n.entity_pool)

	// 3. Additive FX sprite pool (crystals, bullets, glowing sparks).
	skadi.sprite_pool_begin_frame(n.fx_pool)
	for c in g.crystals {
		if !c.active {
			continue
		}
		pulse := 1.0 + 0.16 * math.sin(g.time * 9.0 + c.age * 4.0)
		fade := clamp((c.life - c.age) * 2.0, 0.0, 1.0)
		p := skadi.SPRITE_EMIT_DEFAULT
		p.texture = n.art.crystal_tex
		p.position = c.pos
		p.size = {22 * pulse, 22 * pulse}
		p.rotation = g.time * 2.8 + c.age
		p.alpha = fade
		p.blend_mode = .Add
		skadi.sprite_pool_emit(n.fx_pool, p)
	}
	for b in g.bullets {
		if !b.active {
			continue
		}
		p := skadi.SPRITE_EMIT_DEFAULT
		p.texture = n.art.bullet_tex
		p.position = b.pos
		p.size = {28, 12}
		p.rotation = b.angle
		p.blend_mode = .Add
		skadi.sprite_pool_emit(n.fx_pool, p)
	}
	for pt in g.particles {
		if !pt.active {
			continue
		}
		fade := 1.0 - pt.age / pt.life
		sz := pt.size * (0.4 + 0.6 * fade)
		p := skadi.SPRITE_EMIT_DEFAULT
		p.texture = n.art.glow_dot
		p.position = pt.pos
		p.size = {sz, sz}
		p.color = pt.color
		p.color_blend = 1.0
		p.alpha = fade * pt.color.a
		p.blend_mode = .Add
		skadi.sprite_pool_emit(n.fx_pool, p)
	}
	skadi.sprite_pool_end_frame(n.fx_pool)

	// 4. Upload up to 64 dynamic HDR point lights into Lighting_2D.
	drawable := skadi.app_drawable_size(n.app)
	fb_fit, fb_ok := skadi.canvas_fit({ARENA_W, ARENA_H}, drawable)
	if fb_ok {
		skadi.lighting_2d_clear(n.lighting)
		add_world_light :: proc(
			l: ^skadi.Lighting_2D,
			fit: skadi.Canvas_Fit,
			shake: skadi.Vec2,
			pos: skadi.Vec2,
			radius: f32,
			col: [3]f32,
		) {
			vp := skadi.canvas_to_viewport(fit, pos - shake)
			skadi.lighting_2d_add(
				l,
				skadi.Light_2D{position = vp, radius = radius * f32(fit.scale), color = col},
			)
		}

		if g.mode != .Game_Over {
			add_world_light(n.lighting, fb_fit, g.shake_vec, g.player.pos, 260, {0.5, 1.3, 1.8})
		}
		for r in g.rings {
			if !r.active {
				continue
			}
			fade := f32(1.0 - r.age / r.duration)
			add_world_light(
				n.lighting,
				fb_fit,
				g.shake_vec,
				r.pos,
				f32(r.max_radius * 1.1),
				{
					f32(r.color.r) * 2.2 * fade,
					f32(r.color.g) * 2.2 * fade,
					f32(r.color.b) * 2.2 * fade,
				},
			)
		}
		for e in g.enemies {
			if !e.active {
				continue
			}
			if e.spawn_time > 0 {
				add_world_light(n.lighting, fb_fit, g.shake_vec, e.pos, 180, {1.2, 0.4, 1.6})
			} else if e.kind == .Brute {
				add_world_light(n.lighting, fb_fit, g.shake_vec, e.pos, 150, {1.4, 0.85, 0.25})
			}
		}
		for b in g.bullets {
			if !b.active {
				continue
			}
			add_world_light(n.lighting, fb_fit, g.shake_vec, b.pos, 110, {0.4, 1.1, 1.5})
		}
		for c in g.crystals {
			if !c.active {
				continue
			}
			add_world_light(n.lighting, fb_fit, g.shake_vec, c.pos, 95, {1.4, 1.1, 0.3})
		}
		skadi.lighting_2d_upload(n.lighting, drawable)

		// 5. Update Post_Pipeline bloom, per-wave color grade, and shockwaves.
		if pp := skadi.app_post_pipeline(n.app); pp != nil {
			bloom := skadi.POST_BLOOM_DEFAULT
			bloom.threshold = 0.65
			bloom.intensity = 1.25
			skadi.post_pipeline_set_bloom(pp, bloom)
			skadi.post_pipeline_set_grade(pp, WAVE_GRADES[(max(g.wave, 1) - 1) % len(WAVE_GRADES)])

			skadi.post_pipeline_clear_shockwaves(pp)
			for w in g.waves {
				if !w.active {
					continue
				}
				progress := w.age / w.duration
				fade := 1.0 - progress
				vp := skadi.canvas_to_viewport(fb_fit, w.pos - g.shake_vec)
				uv := [2]f32{f32(vp.x / drawable.width), f32(1.0 - vp.y / drawable.height)}
				skadi.post_pipeline_add_shockwave(
					pp,
					skadi.Post_Shockwave {
						uv = uv,
						radius_px = f32(progress * w.max_radius * fb_fit.scale),
						strength_px = f32(w.strength * fade * fade * fb_fit.scale),
					},
				)
			}
		}
	}

	// 6. Update crisp Bitmap_Text HUD & banners (dirty-checked; zero work when unchanged).
	scale := skadi.app_backing_scale(n.app)
	skadi.bitmap_text_set(
		n.score_text,
		fmt.tprintf("SCORE %06d   X%d", g.score, g.multiplier),
		22,
		skadi.color_hex(0xE2E8F0),
		.Left,
		2.0,
		scale,
	)
	nova_pct := int(math.round(g.player.nova_charge * 100))
	nova_str := "NOVA READY!" if nova_pct >= 100 else fmt.tprintf("NOVA %d%%", nova_pct)
	skadi.bitmap_text_set(
		n.wave_text,
		fmt.tprintf("WAVE %d   HP %d   %s", g.wave, g.player.hp, nova_str),
		18,
		skadi.color_hex(0x38BDF8) if nova_pct >= 100 else skadi.color_hex(0x94A3B8),
		.Right,
		2.0,
		scale,
	)

	switch g.mode {
	case .Title:
		skadi.bitmap_text_set(
			n.banner_text,
			"NOVA ARENA",
			68,
			skadi.color_hex(0x38BDF8),
			.Center,
			6.0,
			scale,
		)
		skadi.bitmap_text_set(
			n.sub_text,
			"PRESS SPACE OR ENTER TO LAUNCH",
			20,
			skadi.color_hex(0xF8FAFC, 0.65 + 0.35 * math.sin(g.time * 4.0)),
			.Center,
			2.0,
			scale,
		)
	case .Paused:
		skadi.bitmap_text_set(
			n.banner_text,
			"PAUSED",
			58,
			skadi.color_hex(0xFBBF24),
			.Center,
			5.0,
			scale,
		)
		skadi.bitmap_text_set(
			n.sub_text,
			"PRESS P TO RESUME",
			20,
			skadi.color_hex(0xCBD5E1),
			.Center,
			2.0,
			scale,
		)
	case .Game_Over:
		skadi.bitmap_text_set(
			n.banner_text,
			"GAME OVER",
			64,
			skadi.color_hex(0xFB7185),
			.Center,
			5.0,
			scale,
		)
		skadi.bitmap_text_set(
			n.sub_text,
			fmt.tprintf("FINAL %d   BEST %d   PRESS SPACE", g.score, g.best_score),
			20,
			skadi.color_hex(0xF8FAFC),
			.Center,
			2.0,
			scale,
		)
	case .Playing:
		skadi.bitmap_text_set(n.banner_text, "", 24, skadi.COLOR_CLEAR, .Center, 0, scale)
		skadi.bitmap_text_set(n.sub_text, "", 20, skadi.COLOR_CLEAR, .Center, 0, scale)
	}

	skadi.label_set_text(n.prompt_label, prompt_string(n))
}

// Applies mode transitions while treating controller disconnects as one-way pause requests
// and preventing unfocused sessions from resuming gameplay.
apply_mode_transitions :: proc(
	n: ^Nova_App,
	pause_toggle: bool,
	disconnect_pause: bool,
	confirm_pressed: bool,
) {
	switch n.game.mode {
	case .Title, .Game_Over:
		if n.focused && confirm_pressed {
			game_reset_run(&n.game, start_playing = true)
		}
	case .Playing:
		if pause_toggle || disconnect_pause {
			n.game.mode = .Paused
		}
	case .Paused:
		if n.focused && !disconnect_pause && (pause_toggle || confirm_pressed) {
			n.game.mode = .Playing
		}
	}
}

on_update :: proc(scene: skadi.Scene, current_time: f64, user_data: rawptr) {
	_ = scene
	defer free_all(context.temp_allocator)
	n := (^Nova_App)(user_data)
	defer skadi.input_end_frame(&n.input)

	skadi.gamepad_manager_poll(n.gamepads)
	skadi.gamepad_manager_sync_input_source(n.gamepads, &n.input)

	// Global hotkeys.
	if skadi.input_is_key_pressed(&n.input, .Escape) {
		if n.game.mode == .Playing {
			n.game.mode = .Paused
		} else if n.game.mode == .Paused && n.focused {
			n.game.mode = .Playing
		} else if n.game.mode != .Paused {
			skadi.app_quit(n.app)
			return
		}
	}
	if skadi.input_is_key_pressed(&n.input, .F) {
		skadi.app_toggle_fullscreen(n.app)
	}
	if skadi.input_is_key_pressed(&n.input, .M) {
		audio_toggle_mute(&n.audio)
	}
	if skadi.input_is_key_pressed(&n.input, .F1) {
		n.show_debug = !n.show_debug
	}

	// Pause / Start / Restart transitions.
	pause_toggle :=
		skadi.input_is_key_pressed(&n.input, .P) ||
		skadi.gamepad_is_button_pressed(n.gamepads, .Menu, 0)
	disconnect_pause := skadi.gamepad_was_disconnected(n.gamepads, 0)
	confirm_pressed :=
		skadi.input_is_key_pressed(&n.input, .Space) ||
		skadi.input_is_key_pressed(&n.input, .Return) ||
		skadi.input_is_key_pressed(&n.input, .Keypad_Enter) ||
		skadi.gamepad_is_button_pressed(n.gamepads, .South, 0)

	apply_mode_transitions(n, pause_toggle, disconnect_pause, confirm_pressed)

	audio_set_intensity(&n.audio, 1.0 if n.game.mode == .Playing else 0.15)

	// Fixed-timestep simulation step.
	dt := 0.0
	if n.has_time {
		dt = clamp(current_time - n.last_time, 0.0, 0.05)
	}
	n.last_time = current_time
	n.has_time = true
	n.accum += dt

	ctrl := gather_control_input(n)
	if n.game.mode == .Playing {
		n.pending_dash ||= ctrl.dash_pressed
		n.pending_nova ||= ctrl.nova_pressed
	} else {
		n.pending_dash = false
		n.pending_nova = false
	}

	steps := 0
	for n.accum >= FIXED_DT && steps < 6 {
		step_ctrl := ctrl
		step_ctrl.dash_pressed = n.pending_dash
		step_ctrl.nova_pressed = n.pending_nova
		can_consume := n.game.mode == .Playing && n.game.hit_stop <= 0
		game_step(&n.game, FIXED_DT, step_ctrl)
		if can_consume {
			n.pending_dash = false
			n.pending_nova = false
		}
		n.accum -= FIXED_DT
		steps += 1
	}

	sync_visuals(n)
}

// HDR Additive Overlay: arena neon boundary, thruster ribbon, spawn portals, pulse rings, reticle.
on_render_overlay :: proc(app: ^skadi.App, ov: ^skadi.Overlay) {
	_ = app
	g := &nova.game

	// Arena glowing border frame.
	skadi.overlay_set_blend_mode(ov, .Add)
	arena := skadi.Rect {
		ARENA_MARGIN,
		ARENA_MARGIN,
		ARENA_W - ARENA_MARGIN * 2,
		ARENA_H - ARENA_MARGIN * 2,
	}
	skadi.overlay_rect_outline(ov, arena, 3.0, skadi.color_rgba(0.25, 0.72, 1.15, 0.75))
	skadi.overlay_rect_outline(
		ov,
		{arena.x - 4, arena.y - 4, arena.width + 8, arena.height + 8},
		1.5,
		skadi.color_rgba(0.20, 0.50, 0.95, 0.25),
	)

	// Subtle tactical grid lines inside the arena.
	grid_col := skadi.color_rgba(0.18, 0.35, 0.65, 0.12)
	for gx := ARENA_MARGIN + 80.0; gx < ARENA_W - ARENA_MARGIN; gx += 80.0 {
		skadi.overlay_line(ov, {gx, ARENA_MARGIN}, {gx, ARENA_H - ARENA_MARGIN}, 1.0, grid_col)
	}
	for gy := ARENA_MARGIN + 80.0; gy < ARENA_H - ARENA_MARGIN; gy += 80.0 {
		skadi.overlay_line(ov, {ARENA_MARGIN, gy}, {ARENA_W - ARENA_MARGIN, gy}, 1.0, grid_col)
	}

	// Player thruster ribbon + Nova-ready halo.
	if g.mode != .Game_Over {
		trail_col :=
			skadi.color_rgba(0.55, 1.4, 1.8, 0.65) if g.player.dash_time > 0 else skadi.color_rgba(0.25, 0.95, 1.35, 0.45)
		skadi.overlay_ribbon(
			ov,
			g.player.trail[:],
			10.0 if g.player.dash_time > 0 else 6.0,
			trail_col,
		)
		if g.player.nova_charge >= 1.0 {
			pulse := 26.0 + 4.0 * math.sin(g.time * 8.0)
			skadi.overlay_ring(
				ov,
				g.player.pos,
				pulse,
				pulse + 2.5,
				skadi.color_rgba(0.5, 1.3, 1.6, 0.65),
				24,
			)
		}
	}

	// Enemy spawn telegraph portals.
	for e in g.enemies {
		if !e.active || e.spawn_time <= 0 {
			continue
		}
		k := clamp(e.spawn_time / 0.75, 0, 1)
		r := e.radius * (0.8 + k * 1.8)
		skadi.overlay_ring(
			ov,
			e.pos,
			r,
			r + 3.0,
			skadi.color_rgba(1.3, 0.45, 1.7, 1.0 - k * 0.4),
			24,
		)
	}

	// Expanding HDR rings on kills, dashes, and Nova blasts.
	for r in g.rings {
		if !r.active {
			continue
		}
		t := r.age / r.duration
		rad := r.max_radius * (1.0 - (1.0 - t) * (1.0 - t))
		fade := 1.0 - t
		col := skadi.color_rgba(r.color.r * 1.5, r.color.g * 1.5, r.color.b * 1.5, fade * 0.85)
		skadi.overlay_ring(ov, r.pos, max(rad - 4.0 * fade, 0.5), rad, col, 32)
	}

	// Custom mouse aim reticle when playing with mouse.
	if g.mode == .Playing &&
	   nova.has_mouse &&
	   skadi.gamepad_last_input_source(nova.gamepads) == .Keyboard_Mouse {
		m := nova.mouse_canvas
		skadi.overlay_ring(ov, m, 9.0, 11.5, skadi.color_rgba(1.4, 0.45, 0.9, 0.9), 20)
		skadi.overlay_circle(ov, m, 2.5, skadi.color_rgba(1.5, 1.5, 1.5, 0.95), 10)
	}
}

// Post-composite un-bloomed Overlay: crisp debug hitboxes & Nova gauge bar (F1 toggles hitboxes).
on_render_post_overlay :: proc(app: ^skadi.App, ov: ^skadi.Overlay) {
	_ = app
	g := &nova.game
	skadi.overlay_set_blend_mode(ov, .Alpha)

	// Crisp Nova charge bar along the top-right HUD.
	bar_x := ARENA_W - ARENA_MARGIN - 200.0
	bar_y := ARENA_H - 40.0
	skadi.overlay_rect(ov, {bar_x, bar_y, 200, 6}, skadi.color_hex(0x1E293B, 0.85))
	fill_col :=
		skadi.color_hex(0x38BDF8) if g.player.nova_charge >= 1.0 else skadi.color_hex(0x818CF8)
	skadi.overlay_rect(ov, {bar_x, bar_y, 200.0 * g.player.nova_charge, 6}, fill_col)

	if !nova.show_debug {
		return
	}
	skadi.overlay_ring(
		ov,
		g.player.pos,
		g.player.radius - 1.5,
		g.player.radius,
		skadi.color_hex(0x22C55E, 0.9),
		24,
	)
	for e in g.enemies {
		if !e.active || e.spawn_time > 0 {
			continue
		}
		skadi.overlay_ring(ov, e.pos, e.radius - 1.5, e.radius, skadi.color_hex(0xEF4444, 0.9), 20)
	}
}

on_ready :: proc(app: ^skadi.App) {
	defer free_all(context.temp_allocator)

	scene := skadi.scene_create({ARENA_W, ARENA_H})
	defer skadi.scene_destroy(&scene)
	skadi.scene_set_scale_mode(scene, .ResizeFill)
	skadi.scene_set_background_color(scene, skadi.color_hex(0x050814))

	cam := skadi.camera_create()
	defer skadi.node_destroy(&cam)
	skadi.node_add_child(scene, cam)
	skadi.scene_set_camera(scene, cam)

	art := art_init()

	lcfg := skadi.LIGHTING_2D_DEFAULT_CONFIG
	lcfg.ambient = {0.22, 0.24, 0.34}
	lcfg.key_dir = {-0.25, 0.65, 0.72}
	lcfg.key_color = {0.42, 0.46, 0.58}
	lcfg.normal_uv_offset = {0.5, 0.0}
	lcfg.light_height = 85.0
	lighting, _ := skadi.lighting_2d_create(lcfg)

	star_pool, _ := skadi.sprite_pool_create(STAR_COUNT, art.glow_dot)
	entity_pool, _ := skadi.sprite_pool_create(MAX_ENEMIES + 2)
	fx_pool, _ := skadi.sprite_pool_create(
		MAX_PARTICLES + MAX_BULLETS + MAX_CRYSTALS,
		art.glow_dot,
	)

	skadi.node_set_z_position(skadi.sprite_pool_root(star_pool), -20)
	skadi.node_set_z_position(skadi.sprite_pool_root(entity_pool), 10)
	skadi.node_set_z_position(skadi.sprite_pool_root(fx_pool), 20)
	skadi.node_add_child(scene, skadi.sprite_pool_root(star_pool))
	skadi.node_add_child(scene, skadi.sprite_pool_root(entity_pool))
	skadi.node_add_child(scene, skadi.sprite_pool_root(fx_pool))

	score_text, _ := skadi.bitmap_text_create(art.font, 40)
	wave_text, _ := skadi.bitmap_text_create(art.font, 40)
	banner_text, _ := skadi.bitmap_text_create(art.font, 32)
	sub_text, _ := skadi.bitmap_text_create(art.font, 48)

	skadi.node_set_position(skadi.bitmap_text_root(score_text), {ARENA_MARGIN, ARENA_H - 22})
	skadi.node_set_position(
		skadi.bitmap_text_root(wave_text),
		{ARENA_W - ARENA_MARGIN, ARENA_H - 18},
	)
	skadi.node_set_position(skadi.bitmap_text_root(banner_text), {ARENA_W * 0.5, ARENA_H * 0.56})
	skadi.node_set_position(skadi.bitmap_text_root(sub_text), {ARENA_W * 0.5, ARENA_H * 0.43})
	for bt in ([]^skadi.Bitmap_Text{score_text, wave_text, banner_text, sub_text}) {
		skadi.node_set_z_position(skadi.bitmap_text_root(bt), 50)
		skadi.node_add_child(scene, skadi.bitmap_text_root(bt))
	}

	prompt_label := skadi.label_create("", "AvenirNext-Regular")
	defer skadi.node_destroy(&prompt_label)
	skadi.label_set_font_size(prompt_label, 13)
	skadi.label_set_font_color(prompt_label, skadi.color_hex(0x94A3B8, 0.85))
	skadi.label_set_alignment(prompt_label, .Center, .Bottom)
	skadi.node_set_position(prompt_label, {ARENA_W * 0.5, 16})
	skadi.node_set_z_position(prompt_label, 50)
	skadi.node_add_child(scene, prompt_label)

	nova = Nova_App {
		app          = app,
		art          = art,
		gamepads     = skadi.gamepad_manager_create(),
		lighting     = lighting,
		camera       = cam,
		star_pool    = star_pool,
		fx_pool      = fx_pool,
		entity_pool  = entity_pool,
		score_text   = score_text,
		wave_text    = wave_text,
		banner_text  = banner_text,
		sub_text     = sub_text,
		prompt_label = prompt_label,
		focused      = true,
	}

	audio_init(&nova.audio)
	game_init(
		&nova.game,
		Game_Hooks{on_sfx = hook_sfx, on_rumble = hook_rumble, user_data = &nova},
	)

	skadi.scene_set_callbacks(
		scene,
		skadi.Scene_Callbacks{on_update = on_update, user_data = &nova},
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
			user_data = &nova,
		},
	)

	skadi.app_present_scene(app, scene)
	sync_visuals(&nova)
}

main :: proc() {
	skadi.run(
		skadi.App_Config {
			title = "NOVA — Skadi Mini-Game",
			size = {1120, 630},
			min_size = {640, 360},
			resizable = true,
			fullscreen_behavior = .Primary,
			render_backend = .Metal_Pipeline,
			ignores_sibling_order = true,
			preferred_fps = 120,
			on_ready = on_ready,
			on_focus_changed = on_focus_changed,
			on_resize = on_resize,
			on_render_overlay = on_render_overlay,
			on_render_post_overlay = on_render_post_overlay,
			on_will_terminate = on_will_terminate,
		},
	)
}
