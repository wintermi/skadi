#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:fmt"
import "core:math"
import "core:sync"
import "skadi:skadi"
import AV "vendor:darwin/AVFoundation"

SAMPLE_RATE :: 48000.0

Synth_State :: struct {
	lock:      sync.Mutex,
	phase_a:   f64,
	phase_b:   f64,
	lfo_phase: f64,
	base_freq: f64,
}

Audio_Demo :: struct {
	app:           ^skadi.App,
	engine:        skadi.Audio_Engine,
	synth_bus:     skadi.Audio_Bus,
	sfx_bus:       skadi.Audio_Bus,
	sfx_reverb:    ^AV.AudioUnitReverb,
	stream:        ^skadi.Audio_Stream,
	voices:        ^skadi.Audio_Voice_Pool,
	chime:         skadi.Audio_Buffer,
	synth:         Synth_State,
	hud:           skadi.Label,
	reverb_on:     bool,
	master_volume: f32,
}

@(private = "file")
demo: Audio_Demo

// Real-time stereo pad synthesizer rendered on CoreAudio's thread via Audio_Stream.
render_synth :: proc(out: [][2]f32, sample_rate: f64, user_data: rawptr) {
	s := (^Synth_State)(user_data)
	sync.guard(&s.lock)

	dt := 1.0 / sample_rate
	for &frame in out {
		s.lfo_phase += 0.35 * dt
		if s.lfo_phase >= 1.0 {
			s.lfo_phase -= 1.0
		}
		lfo := 0.5 + 0.5 * math.sin(s.lfo_phase * math.TAU)
		freq_a := s.base_freq
		freq_b := s.base_freq * 1.4983 // Perfect fifth.

		s.phase_a += freq_a * dt
		if s.phase_a >= 1.0 {
			s.phase_a -= 1.0
		}
		s.phase_b += freq_b * dt
		if s.phase_b >= 1.0 {
			s.phase_b -= 1.0
		}

		a := f32(math.sin(s.phase_a * math.TAU))
		b := f32(math.sin(s.phase_b * math.TAU))
		amp := f32(0.08 + 0.05 * lfo)
		frame = {(a * 0.7 + b * 0.3) * amp, (a * 0.3 + b * 0.7) * amp}
	}
}

make_chime_buffer :: proc() -> (buf: skadi.Audio_Buffer, ok: bool) {
	frames :: int(SAMPLE_RATE * 0.45)
	samples := make([][2]f32, frames, context.temp_allocator)
	for i in 0 ..< frames {
		t := f64(i) / SAMPLE_RATE
		env := math.exp(-t * 8.0)
		tone := math.sin(t * 523.25 * math.TAU) + 0.45 * math.sin(t * 1046.5 * math.TAU)
		v := f32(tone * env * 0.35)
		samples[i] = {v, v}
	}
	return skadi.audio_buffer_create_stereo_f32(samples, SAMPLE_RATE)
}

spawn_ripple :: proc(scene: skadi.Scene, pos: skadi.Vec2, color: skadi.Color) {
	ring := skadi.shape_create_circle(14)
	defer skadi.node_destroy(&ring)
	skadi.node_set_position(ring, pos)
	skadi.shape_set_fill_color(ring, skadi.COLOR_CLEAR)
	skadi.shape_set_stroke_color(ring, color)
	skadi.shape_set_line_width(ring, 2.5)
	skadi.shape_set_glow_width(ring, 4.0)
	skadi.node_add_child(scene, ring)

	expand := skadi.action_group(skadi.action_scale_to(5.0, 0.5), skadi.action_fade_out(0.5))
	skadi.node_run_action(ring, skadi.action_sequence(expand, skadi.action_remove_from_parent()))
}

trigger_chime :: proc(scene: skadi.Scene, pos: skadi.Vec2) {
	pan := clamp(f32((pos.x / 800.0) * 2.0 - 1.0), -1, 1)
	semitones := clamp(f32((pos.y / 600.0) * 24.0 - 12.0), -12, 12)
	skadi.audio_voice_pool_play(
		demo.voices,
		demo.chime,
		skadi.Audio_Play_Options {
			volume = 0.85,
			pan = pan,
			rate = skadi.audio_semitones_to_rate(semitones),
		},
	)
	spawn_ripple(scene, pos, skadi.color_hex(0x38BDF8))
}

update_hud :: proc() {
	skadi.label_set_text(
		demo.hud,
		fmt.tprintf(
			"Master: %.0f%%  |  Synth: %s  |  SFX Reverb: %s  |  Active Voices: %d",
			demo.master_volume * 100,
			"MUTED" if skadi.audio_bus_muted(&demo.synth_bus) else "ON",
			"ON" if demo.reverb_on else "OFF",
			skadi.audio_voice_pool_active_count(demo.voices),
		),
	)
}

on_key_down :: proc(scene: skadi.Scene, ev: skadi.Key_Event, user_data: rawptr) {
	_ = user_data
	defer free_all(context.temp_allocator)
	if ev.is_repeat {
		return
	}
	#partial switch ev.key {
	case .Escape:
		skadi.app_quit(demo.app)
	case .Space:
		trigger_chime(scene, {400, 300})
	case .M:
		skadi.audio_bus_set_muted(&demo.synth_bus, !skadi.audio_bus_muted(&demo.synth_bus))
	case .R:
		demo.reverb_on = !demo.reverb_on
		if demo.sfx_reverb != nil {
			demo.sfx_reverb->setWetDryMix(35 if demo.reverb_on else 0)
		}
	case .Up:
		demo.master_volume = clamp(demo.master_volume + 0.1, 0, 1)
		skadi.audio_engine_set_master_volume(demo.engine, demo.master_volume)
	case .Down:
		demo.master_volume = clamp(demo.master_volume - 0.1, 0, 1)
		skadi.audio_engine_set_master_volume(demo.engine, demo.master_volume)
	}
	update_hud()
}

on_mouse_down :: proc(scene: skadi.Scene, ev: skadi.Mouse_Event, user_data: rawptr) {
	_ = user_data
	defer free_all(context.temp_allocator)
	trigger_chime(scene, ev.position)
	update_hud()
}

on_focus_changed :: proc(app: ^skadi.App, focused: bool) {
	_ = app
	skadi.audio_engine_set_master_volume(demo.engine, demo.master_volume if focused else 0)
}

on_will_terminate :: proc(app: ^skadi.App) {
	_ = app
	skadi.audio_stream_destroy(&demo.stream, demo.engine)
	skadi.audio_voice_pool_destroy(&demo.voices, demo.engine)
	skadi.audio_buffer_destroy(&demo.chime)
	skadi.audio_bus_destroy(&demo.synth_bus, demo.engine)
	skadi.audio_bus_destroy(&demo.sfx_bus, demo.engine)
	skadi.audio_engine_destroy(&demo.engine)
}

on_ready :: proc(app: ^skadi.App) {
	defer free_all(context.temp_allocator)

	size := skadi.Size{800, 600}
	scene := skadi.scene_create(size)
	defer skadi.scene_destroy(&scene)

	skadi.scene_set_scale_mode(scene, .AspectFit)
	skadi.scene_set_background_color(scene, skadi.color_hex(0x0B1020))

	hud := skadi.label_create("", "AvenirNext-DemiBold")
	defer skadi.node_destroy(&hud)
	skadi.label_set_font_size(hud, 18)
	skadi.label_set_font_color(hud, skadi.color_hex(0xE2E8F0))
	skadi.label_set_alignment(hud, .Center, .Center)
	skadi.node_set_position(hud, {400, 320})
	skadi.node_add_child(scene, hud)

	help := skadi.label_create(
		"Click / Space: Play Pitched+Panned Chime  |  M: Mute Synth  |  R: Toggle Reverb  |  Up/Down: Volume  |  Esc: Quit",
		"AvenirNext-Regular",
	)
	defer skadi.node_destroy(&help)
	skadi.label_set_font_size(help, 13)
	skadi.label_set_font_color(help, skadi.color_hex(0x94A3B8))
	skadi.label_set_alignment(help, .Center, .Bottom)
	skadi.node_set_position(help, {400, 28})
	skadi.node_add_child(scene, help)

	eng, _ := skadi.audio_engine_create()
	synth_bus, _ := skadi.audio_bus_create(eng)
	sfx_bus, _ := skadi.audio_bus_create(eng)
	reverb, _ := skadi.audio_bus_attach_reverb(&sfx_bus, eng, .MediumHall, 35)
	chime, _ := make_chime_buffer()
	voices, _ := skadi.audio_voice_pool_create(eng, 12, SAMPLE_RATE, &sfx_bus)

	demo = Audio_Demo {
		app = app,
		engine = eng,
		synth_bus = synth_bus,
		sfx_bus = sfx_bus,
		sfx_reverb = reverb,
		voices = voices,
		chime = chime,
		synth = Synth_State{base_freq = 146.83},
		hud = hud,
		reverb_on = true,
		master_volume = 0.8,
	}
	demo.stream, _ = skadi.audio_stream_create(
		demo.engine,
		render_synth,
		&demo.synth,
		SAMPLE_RATE,
		&demo.synth_bus,
	)

	skadi.audio_engine_set_master_volume(demo.engine, demo.master_volume)
	skadi.audio_engine_start(demo.engine)

	skadi.scene_set_input_callbacks(
		scene,
		skadi.Input_Callbacks{on_key_down = on_key_down, on_mouse_down = on_mouse_down},
	)

	skadi.app_present_scene(app, scene)
	update_hud()
}

main :: proc() {
	skadi.run(
		skadi.App_Config {
			title = "Skadi — Audio Engine, PCM Stream & Voice Pool",
			size = {800, 600},
			resizable = true,
			shows_fps = true,
			ignores_sibling_order = true,
			on_ready = on_ready,
			on_focus_changed = on_focus_changed,
			on_will_terminate = on_will_terminate,
		},
	)
}
