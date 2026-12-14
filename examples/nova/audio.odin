#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:math"
import "core:sync"
import "skadi:skadi"

AUDIO_SAMPLE_RATE :: 48000.0

Sfx_Kind :: enum {
	Shot,
	Hit,
	Kill,
	Pickup,
	Dash,
	Nova,
	Hurt,
}

Music_Synth :: struct {
	step_time:   f64,
	step_index:  int,
	bass_phase:  f64,
	arp_phase:   f64,
	pad_phase:   f64,
	noise_seed:  u32,
	intensity:   f32, // 0 on title/pause, 1 in active waves.
	target_bits: u32, // atomic bit-cast f32 target intensity written from main thread.
	lp_state:    [2]f32,
}

Game_Audio :: struct {
	engine:    skadi.Audio_Engine,
	music_bus: skadi.Audio_Bus,
	sfx_bus:   skadi.Audio_Bus,
	stream:    ^skadi.Audio_Stream,
	voices:    ^skadi.Audio_Voice_Pool,
	sfx:       [Sfx_Kind]skadi.Audio_Buffer,
	music:     Music_Synth,
	muted:     bool,
	focused:   bool,
}

audio_init :: proc(a: ^Game_Audio) {
	a.focused = true
	a.music.noise_seed = 0x12345678

	eng, ok := skadi.audio_engine_create()
	if !ok {
		return
	}
	a.engine = eng
	a.music_bus, _ = skadi.audio_bus_create(eng)
	a.sfx_bus, _ = skadi.audio_bus_create(eng)
	skadi.audio_bus_attach_reverb(&a.sfx_bus, eng, .SmallRoom, 22)
	skadi.audio_bus_set_volume(&a.music_bus, 0.55)
	skadi.audio_bus_set_volume(&a.sfx_bus, 0.85)

	a.voices, _ = skadi.audio_voice_pool_create(eng, 20, AUDIO_SAMPLE_RATE, &a.sfx_bus)
	a.sfx[.Shot] = synth_shot_buf()
	a.sfx[.Hit] = synth_hit_buf()
	a.sfx[.Kill] = synth_kill_buf()
	a.sfx[.Pickup] = synth_pickup_buf()
	a.sfx[.Dash] = synth_dash_buf()
	a.sfx[.Nova] = synth_nova_buf()
	a.sfx[.Hurt] = synth_hurt_buf()

	a.stream, _ = skadi.audio_stream_create(
		eng,
		render_music,
		&a.music,
		AUDIO_SAMPLE_RATE,
		&a.music_bus,
	)

	skadi.audio_engine_set_master_volume(eng, 0.85)
	if !skadi.audio_engine_start(eng) {
		audio_destroy(a)
		return
	}
}

audio_destroy :: proc(a: ^Game_Audio) {
	if a == nil {
		return
	}
	skadi.audio_stream_destroy(&a.stream, a.engine)
	skadi.audio_voice_pool_destroy(&a.voices, a.engine)
	for &b in a.sfx {
		skadi.audio_buffer_destroy(&b)
	}
	skadi.audio_bus_destroy(&a.music_bus, a.engine)
	skadi.audio_bus_destroy(&a.sfx_bus, a.engine)
	skadi.audio_engine_destroy(&a.engine)
}

audio_set_intensity :: proc(a: ^Game_Audio, target: f32) {
	if a == nil {
		return
	}
	clamped := clamp(target, 0, 1)
	sync.atomic_store_explicit(&a.music.target_bits, transmute(u32)clamped, .Relaxed)
}

audio_set_focused :: proc(a: ^Game_Audio, focused: bool) {
	if a == nil {
		return
	}
	a.focused = focused
	audio_sync_master(a)
}

audio_toggle_mute :: proc(a: ^Game_Audio) {
	if a == nil {
		return
	}
	a.muted = !a.muted
	audio_sync_master(a)
}

@(private = "file")
audio_sync_master :: proc(a: ^Game_Audio) {
	vol := f32(0.85) if (a.focused && !a.muted) else 0.0
	skadi.audio_engine_set_master_volume(a.engine, vol)
}

audio_play_sfx :: proc(
	a: ^Game_Audio,
	kind: Sfx_Kind,
	world_x: f64,
	volume: f32 = 0.8,
	semitones: f32 = 0.0,
) {
	if a == nil || a.voices == nil || !skadi.audio_engine_is_running(a.engine) {
		return
	}
	pan := clamp(f32((world_x / ARENA_W) * 2.0 - 1.0), -0.85, 0.85)
	skadi.audio_voice_pool_play(
		a.voices,
		a.sfx[kind],
		skadi.Audio_Play_Options {
			volume = volume,
			pan = pan,
			rate = skadi.audio_semitones_to_rate(semitones),
		},
	)
}

// ===================================================================
// Real-Time Synthwave Music Callback (Audio_Stream)
// ===================================================================

// D-minor / F-major / C-major / A-minor 16th-note driving synthwave progression.
@(private = "file")
BASS_NOTES := [4]f64{73.42, 87.31, 65.41, 55.00} // D2, F2, C2, A1

@(private = "file")
ARP_SEMITONES := [8]f64{0, 7, 12, 15, 19, 15, 12, 7}

@(private = "file")
render_music :: proc(out: [][2]f32, sample_rate: f64, user_data: rawptr) {
	m := (^Music_Synth)(user_data)
	target := transmute(f32)sync.atomic_load_explicit(&m.target_bits, .Relaxed)

	dt := 1.0 / sample_rate
	step_dur :: 60.0 / 124.0 / 4.0 // 124 BPM 16th notes.

	for &frame in out {
		m.intensity += (target - m.intensity) * f32(dt * 3.0)
		m.step_time += dt
		if m.step_time >= step_dur {
			m.step_time -= step_dur
			m.step_index = (m.step_index + 1) % 64
		}

		bar := m.step_index / 16
		step_in_bar := m.step_index % 16
		phase_in_step := m.step_time / step_dur

		root := BASS_NOTES[bar]
		// Driving octave bassline.
		bass_freq := root * (2.0 if (step_in_bar % 2 == 1) else 1.0)
		m.bass_phase += bass_freq * dt
		if m.bass_phase >= 1.0 {
			m.bass_phase -= 1.0
		}
		bass_saw := f32(2.0 * m.bass_phase - 1.0)
		bass_env := f32(math.exp(-phase_in_step * 4.5))
		bass := bass_saw * bass_env * (0.14 + 0.14 * m.intensity)

		// Stereo arpeggio shimmer.
		arp_note := ARP_SEMITONES[m.step_index % len(ARP_SEMITONES)]
		arp_freq := root * 4.0 * math.pow(2.0, arp_note / 12.0)
		m.arp_phase += arp_freq * dt
		if m.arp_phase >= 1.0 {
			m.arp_phase -= 1.0
		}
		arp_tri := f32(1.0 - 4.0 * math.abs(m.arp_phase - 0.5))
		arp_env := f32(math.exp(-phase_in_step * 6.0)) * (0.04 + 0.11 * m.intensity)
		arp_pan := f32(0.5 + 0.45 * math.sin(f64(m.step_index) * 0.7))

		// Warm fifth pad underneath.
		m.pad_phase += root * 3.0 * dt
		if m.pad_phase >= 1.0 {
			m.pad_phase -= 1.0
		}
		pad := f32(math.sin(m.pad_phase * math.TAU)) * 0.06

		// Soft kick on beats 0, 4, 8, 12 and subtle hi-hat on off-beats when intensity > 0.
		kick := f32(0)
		if step_in_bar % 4 == 0 && m.intensity > 0.05 {
			kt := phase_in_step * step_dur
			kick =
				f32(
					math.sin(kt * (135.0 - 95.0 * phase_in_step) * math.TAU) *
					math.exp(-kt * 24.0),
				) *
				0.28 *
				m.intensity
		}
		hat := f32(0)
		if step_in_bar % 2 == 1 && m.intensity > 0.2 {
			m.noise_seed = m.noise_seed * 1664525 + 1013904223
			n := (f32(m.noise_seed >> 16) / 32768.0) - 1.0
			hat = n * f32(math.exp(-phase_in_step * 18.0)) * 0.045 * m.intensity
		}

		raw_l := bass + pad + kick + hat + arp_tri * arp_env * (1.0 - arp_pan * 0.5)
		raw_r := bass + pad + kick + hat + arp_tri * arp_env * (0.5 + arp_pan * 0.5)

		// Gentle one-pole low-pass filter that opens up with intensity.
		cutoff := f32(0.14 + 0.48 * m.intensity)
		m.lp_state[0] += (raw_l - m.lp_state[0]) * cutoff
		m.lp_state[1] += (raw_r - m.lp_state[1]) * cutoff
		frame = {clamp(m.lp_state[0], -0.9, 0.9), clamp(m.lp_state[1], -0.9, 0.9)}
	}
}

// ===================================================================
// Procedural One-Shot SFX Buffers
// ===================================================================

@(private = "file")
sfx_noise :: proc(seed: ^u32) -> f64 {
	seed^ = seed^ * 1664525 + 1013904223
	return f64(seed^ >> 16) / 32768.0 - 1.0
}

@(private = "file")
synth_shot_buf :: proc() -> skadi.Audio_Buffer {
	frames :: int(AUDIO_SAMPLE_RATE * 0.09)
	samples := make([]f32, frames, context.temp_allocator)
	defer delete(samples, context.temp_allocator)
	phase := 0.0
	for i in 0 ..< frames {
		t := f64(i) / AUDIO_SAMPLE_RATE
		freq := 1150.0 * math.exp(-t * 22.0) + 220.0
		phase += freq / AUDIO_SAMPLE_RATE
		env := math.exp(-t * 36.0)
		samples[i] = f32(
			(math.sin(phase * math.TAU) + 0.35 * math.sin(phase * 2.0 * math.TAU)) * env * 0.32,
		)
	}
	buf, _ := skadi.audio_buffer_create_mono_f32(samples, AUDIO_SAMPLE_RATE)
	return buf
}

@(private = "file")
synth_hit_buf :: proc() -> skadi.Audio_Buffer {
	frames :: int(AUDIO_SAMPLE_RATE * 0.07)
	samples := make([]f32, frames, context.temp_allocator)
	defer delete(samples, context.temp_allocator)
	seed := u32(0xCAFE0001)
	for i in 0 ..< frames {
		t := f64(i) / AUDIO_SAMPLE_RATE
		env := math.exp(-t * 48.0)
		tone := math.sin(t * 310.0 * math.TAU)
		samples[i] = f32((tone * 0.6 + sfx_noise(&seed) * 0.4) * env * 0.35)
	}
	buf, _ := skadi.audio_buffer_create_mono_f32(samples, AUDIO_SAMPLE_RATE)
	return buf
}

@(private = "file")
synth_kill_buf :: proc() -> skadi.Audio_Buffer {
	frames :: int(AUDIO_SAMPLE_RATE * 0.24)
	samples := make([]f32, frames, context.temp_allocator)
	defer delete(samples, context.temp_allocator)
	seed := u32(0xBEEF2026)
	phase := 0.0
	lp := 0.0
	for i in 0 ..< frames {
		t := f64(i) / AUDIO_SAMPLE_RATE
		freq := 260.0 * math.exp(-t * 10.0) + 55.0
		phase += freq / AUDIO_SAMPLE_RATE
		lp += (sfx_noise(&seed) - lp) * 0.22
		env := math.exp(-t * 14.0)
		samples[i] = f32((math.sin(phase * math.TAU) * 0.55 + lp * 0.75) * env * 0.45)
	}
	buf, _ := skadi.audio_buffer_create_mono_f32(samples, AUDIO_SAMPLE_RATE)
	return buf
}

@(private = "file")
synth_pickup_buf :: proc() -> skadi.Audio_Buffer {
	frames :: int(AUDIO_SAMPLE_RATE * 0.16)
	samples := make([]f32, frames, context.temp_allocator)
	defer delete(samples, context.temp_allocator)
	for i in 0 ..< frames {
		t := f64(i) / AUDIO_SAMPLE_RATE
		f := 880.0 if t < 0.055 else 1318.5
		env := math.exp(-t * 22.0)
		samples[i] = f32(math.sin(t * f * math.TAU) * env * 0.3)
	}
	buf, _ := skadi.audio_buffer_create_mono_f32(samples, AUDIO_SAMPLE_RATE)
	return buf
}

@(private = "file")
synth_dash_buf :: proc() -> skadi.Audio_Buffer {
	frames :: int(AUDIO_SAMPLE_RATE * 0.18)
	samples := make([]f32, frames, context.temp_allocator)
	defer delete(samples, context.temp_allocator)
	seed := u32(0xD4540001)
	lp := 0.0
	for i in 0 ..< frames {
		t := f64(i) / AUDIO_SAMPLE_RATE
		n := sfx_noise(&seed)
		lp += (n - lp) * (0.08 + 0.3 * math.exp(-t * 12.0))
		env := math.sin(min(t / 0.03, 1.0) * math.PI * 0.5) * math.exp(-t * 15.0)
		samples[i] = f32((lp * 0.8 + math.sin(t * 520.0 * math.TAU) * 0.25) * env * 0.4)
	}
	buf, _ := skadi.audio_buffer_create_mono_f32(samples, AUDIO_SAMPLE_RATE)
	return buf
}

@(private = "file")
synth_nova_buf :: proc() -> skadi.Audio_Buffer {
	frames :: int(AUDIO_SAMPLE_RATE * 0.55)
	samples := make([]f32, frames, context.temp_allocator)
	defer delete(samples, context.temp_allocator)
	seed := u32(0x907A907A)
	phase := 0.0
	lp := 0.0
	for i in 0 ..< frames {
		t := f64(i) / AUDIO_SAMPLE_RATE
		freq := 190.0 * math.exp(-t * 5.0) + 38.0
		phase += freq / AUDIO_SAMPLE_RATE
		lp += (sfx_noise(&seed) - lp) * 0.12
		env := math.exp(-t * 5.5)
		samples[i] = f32((math.sin(phase * math.TAU) * 0.65 + lp * 0.6) * env * 0.65)
	}
	buf, _ := skadi.audio_buffer_create_mono_f32(samples, AUDIO_SAMPLE_RATE)
	return buf
}

@(private = "file")
synth_hurt_buf :: proc() -> skadi.Audio_Buffer {
	frames :: int(AUDIO_SAMPLE_RATE * 0.32)
	samples := make([]f32, frames, context.temp_allocator)
	defer delete(samples, context.temp_allocator)
	seed := u32(0xBAD00001)
	phase := 0.0
	for i in 0 ..< frames {
		t := f64(i) / AUDIO_SAMPLE_RATE
		freq := 160.0 * math.exp(-t * 6.0) + 45.0
		phase += freq / AUDIO_SAMPLE_RATE
		sq := 1.0 if math.sin(phase * math.TAU) >= 0 else -1.0
		env := math.exp(-t * 10.0)
		samples[i] = f32((sq * 0.4 + sfx_noise(&seed) * 0.35) * env * 0.5)
	}
	buf, _ := skadi.audio_buffer_create_mono_f32(samples, AUDIO_SAMPLE_RATE)
	return buf
}
