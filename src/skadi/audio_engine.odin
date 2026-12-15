#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import "base:runtime"
import cffi "core:c"
import "core:math"
import "core:sync"
import CF "core:sys/darwin/CoreFoundation"
import AV "vendor:darwin/AVFoundation"
import NS "vendor:darwin/AppKit"
import AT "vendor:darwin/AudioToolbox"

AUDIO_DEFAULT_SAMPLE_RATE :: f64(48000.0)
AUDIO_STREAM_CHUNK_FRAMES :: 512
AUDIO_BUS_MAX_EFFECTS :: 8
AUDIO_VOICE_POOL_MAX :: 64

@(private)
AUDIO_STREAM_STOPPED_BIT :: u32(1)
@(private = "file")
AUDIO_STREAM_ACTIVE_INC :: u32(2)

Audio_Reverb_Preset :: AV.AudioUnitReverbPreset

// ===================================================================
// Audio_Engine
// ===================================================================

Audio_Engine :: struct {
	raw:    ^AV.AudioEngine,
	shared: bool, // True for scene-owned engines; destroy releases the handle without stopping playback.
}

audio_engine_create :: proc() -> (eng: Audio_Engine, ok: bool) {
	raw := AV.AudioEngine.alloc()->init()
	if raw == nil {
		return {}, false
	}
	return Audio_Engine{raw = raw}, true
}

// Retains the AVAudioEngine owned by a SpriteKit scene so custom streams, buses, and voice
// pools can coexist with SKAudioNode spatial audio. Release with audio_engine_destroy (which
// releases only this handle without stopping the scene's shared engine).
audio_engine_from_scene :: proc(s: Scene) -> (eng: Audio_Engine, ok: bool) {
	raw := scene_audio_engine(s)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Audio_Engine{raw = raw, shared = true}, true
}

// Releases an Audio_Engine handle. Standalone engines created with audio_engine_create are
// stopped before release; shared handles from audio_engine_from_scene are only released.
audio_engine_destroy :: proc(eng: ^Audio_Engine) {
	if eng == nil || eng.raw == nil {
		return
	}
	if !eng.shared {
		eng.raw->stop()
	}
	eng.raw->release()
	eng^ = {}
}

audio_engine_start :: proc(eng: Audio_Engine) -> bool {
	if eng.raw == nil {
		return false
	}
	scoped_autoreleasepool()
	eng.raw->prepare()
	ok, err := eng.raw->startAndReturnError()
	return ok && err == nil
}

audio_engine_pause :: proc(eng: Audio_Engine) {
	if eng.raw == nil {
		return
	}
	eng.raw->pause()
}

audio_engine_stop :: proc(eng: Audio_Engine) {
	if eng.raw == nil {
		return
	}
	eng.raw->stop()
}

audio_engine_is_running :: proc(eng: Audio_Engine) -> bool {
	if eng.raw == nil {
		return false
	}
	return eng.raw->isRunning()
}

audio_engine_master_volume :: proc(eng: Audio_Engine) -> f32 {
	if eng.raw == nil {
		return 0
	}
	mixer := eng.raw->mainMixerNode()
	if mixer == nil {
		return 0
	}
	return f32(mixer->outputVolume())
}

audio_engine_set_master_volume :: proc(eng: Audio_Engine, volume: f32) {
	if eng.raw == nil || math.is_nan(volume) || math.is_inf(volume) {
		return
	}
	if mixer := eng.raw->mainMixerNode(); mixer != nil {
		mixer->setOutputVolume(cffi.float(max(volume, 0)))
	}
}

@(private)
audio_frame_count_checked :: proc(n: i64) -> (count: AV.AudioFrameCount, ok: bool) {
	if n <= 0 || n > i64(max(AV.AudioFrameCount)) {
		return 0, false
	}
	return AV.AudioFrameCount(n), true
}

// Switches the engine into offline manual rendering mode (for deterministic rendering or tests).
audio_engine_enable_offline :: proc(
	eng: Audio_Engine,
	sample_rate := AUDIO_DEFAULT_SAMPLE_RATE,
	channels := 2,
	max_frames := 1024,
) -> bool {
	if eng.raw == nil ||
	   !is_positive_finite(sample_rate) ||
	   channels <= 0 ||
	   channels > int(max(AV.AudioChannelCount)) {
		return false
	}
	frame_cap, cap_ok := audio_frame_count_checked(i64(max_frames))
	if !cap_ok {
		return false
	}
	scoped_autoreleasepool()
	format := AV.AudioFormat.alloc()->initStandardFormatWithSampleRate(
		cffi.double(sample_rate),
		AV.AudioChannelCount(channels),
	)
	if format == nil {
		return false
	}
	defer format->release()

	ok, err := eng.raw->enableManualRenderingMode(.Offline, format, frame_cap)
	return ok && err == nil
}

// Pulls offline audio from an engine in manual rendering mode into `out_stereo`, honoring the
// engine's configured manual rendering format and chunking by manualRenderingMaximumFrameCount.
audio_engine_render_offline :: proc(
	eng: Audio_Engine,
	out_stereo: [][2]f32,
	sample_rate := AUDIO_DEFAULT_SAMPLE_RATE,
) -> bool {
	_ = sample_rate
	if eng.raw == nil || len(out_stereo) == 0 {
		return false
	}
	scoped_autoreleasepool()

	format := eng.raw->manualRenderingFormat()
	max_frames := int(eng.raw->manualRenderingMaximumFrameCount())
	if format == nil || max_frames <= 0 {
		return false
	}
	ch_count := int(format->channelCount())
	if ch_count <= 0 {
		return false
	}

	chunk_cap := min(len(out_stereo), max_frames)
	pcm := AV.AudioPCMBuffer.alloc()->initWithPCMFormat(format, AV.AudioFrameCount(chunk_cap))
	if pcm == nil {
		return false
	}
	defer pcm->release()

	for offset := 0; offset < len(out_stereo); offset += chunk_cap {
		want := min(chunk_cap, len(out_stereo) - offset)
		status, err := eng.raw->renderOffline(AV.AudioFrameCount(want), pcm)
		if status != .Success || err != nil {
			return false
		}

		rendered := min(int(pcm->frameLength()), want)
		ch_data := pcm->floatChannelData()
		if ch_data == nil || rendered <= 0 {
			for i in 0 ..< want {
				out_stereo[offset + i] = {}
			}
			continue
		}

		channels := ([^][^]f32)(ch_data)
		left := channels[0]
		right := channels[1] if ch_count >= 2 else channels[0]
		for i in 0 ..< rendered {
			out_stereo[offset + i] = {left[i], right[i]}
		}
		for i in rendered ..< want {
			out_stereo[offset + i] = {}
		}
	}
	return true
}

// ===================================================================
// Audio_Bus (Submix Mixer + Optional DSP Chain)
// ===================================================================

Audio_Bus :: struct {
	raw:          ^AV.AudioMixerNode,
	dest:         ^AV.AudioNode,
	effects:      [AUDIO_BUS_MAX_EFFECTS]^AV.AudioNode,
	effect_count: int,
	volume:       f32,
	muted:        bool,
}

audio_bus_create :: proc(
	eng: Audio_Engine,
	target: ^Audio_Bus = nil,
) -> (
	bus: Audio_Bus,
	ok: bool,
) {
	if eng.raw == nil {
		return {}, false
	}
	mixer := AV.AudioMixerNode.alloc()->init()
	if mixer == nil {
		return {}, false
	}

	dest: ^AV.AudioNode
	if target != nil && target.raw != nil {
		dest = target.raw
	} else {
		dest = eng.raw->mainMixerNode()
	}

	eng.raw->attachNode(mixer)
	eng.raw->connect(mixer, dest, nil)

	return Audio_Bus{raw = mixer, dest = dest, volume = 1.0}, true
}

audio_bus_destroy :: proc(bus: ^Audio_Bus, eng: Audio_Engine) {
	if bus == nil || bus.raw == nil {
		return
	}
	if eng.raw != nil {
		for i in 0 ..< bus.effect_count {
			if fx := bus.effects[i]; fx != nil {
				eng.raw->disconnectNodeInput(fx)
				eng.raw->disconnectNodeOutput(fx)
				eng.raw->detachNode(fx)
			}
		}
		eng.raw->disconnectNodeInput(bus.raw)
		eng.raw->disconnectNodeOutput(bus.raw)
		eng.raw->detachNode(bus.raw)
	}
	for i in 0 ..< bus.effect_count {
		if fx := bus.effects[i]; fx != nil {
			fx->release()
			bus.effects[i] = nil
		}
	}
	bus.raw->release()
	bus^ = {}
}

audio_bus_volume :: proc(bus: ^Audio_Bus) -> f32 {
	if bus == nil {
		return 0
	}
	return bus.volume
}

audio_bus_set_volume :: proc(bus: ^Audio_Bus, volume: f32) {
	if bus == nil || bus.raw == nil || math.is_nan(volume) || math.is_inf(volume) {
		return
	}
	bus.volume = max(volume, 0)
	if !bus.muted {
		bus.raw->setOutputVolume(cffi.float(bus.volume))
	}
}

audio_bus_muted :: proc(bus: ^Audio_Bus) -> bool {
	if bus == nil {
		return false
	}
	return bus.muted
}

audio_bus_set_muted :: proc(bus: ^Audio_Bus, muted: bool) {
	if bus == nil || bus.raw == nil {
		return
	}
	bus.muted = muted
	bus.raw->setOutputVolume(cffi.float(0 if muted else bus.volume))
}

audio_bus_set_pan :: proc(bus: ^Audio_Bus, pan: f32) {
	if bus == nil || bus.raw == nil || math.is_nan(pan) {
		return
	}
	bus.raw->setPan(cffi.float(clamp(pan, -1, 1)))
}

// Appends a DSP node to the bus's insert chain (mixer -> effects[0] -> ... -> dest).
// Ownership of `node` (+1) is transferred to the bus on success.
@(private = "file")
audio_bus_attach_effect :: proc(bus: ^Audio_Bus, eng: Audio_Engine, node: ^AV.AudioNode) -> bool {
	if bus == nil || bus.raw == nil || eng.raw == nil || node == nil {
		return false
	}
	if bus.effect_count >= AUDIO_BUS_MAX_EFFECTS {
		return false
	}
	eng.raw->attachNode(node)
	bus.effects[bus.effect_count] = node
	bus.effect_count += 1
	audio_bus_rewire(bus, eng)
	return true
}

@(private = "file")
audio_bus_rewire :: proc(bus: ^Audio_Bus, eng: Audio_Engine) {
	prev: ^AV.AudioNode = bus.raw
	eng.raw->disconnectNodeOutput(prev)
	for i in 0 ..< bus.effect_count {
		fx := bus.effects[i]
		eng.raw->disconnectNodeInput(fx)
		eng.raw->disconnectNodeOutput(fx)
		eng.raw->connect(prev, fx, nil)
		prev = fx
	}
	eng.raw->connect(prev, bus.dest, nil)
}

audio_bus_attach_reverb :: proc(
	bus: ^Audio_Bus,
	eng: Audio_Engine,
	preset: Audio_Reverb_Preset = .MediumRoom,
	wet_dry_mix: f32 = 25.0,
) -> (
	reverb: ^AV.AudioUnitReverb,
	ok: bool,
) {
	if bus == nil || eng.raw == nil || bus.effect_count >= AUDIO_BUS_MAX_EFFECTS {
		return nil, false
	}
	node := AV.AudioUnitReverb.alloc()->init()
	if node == nil {
		return nil, false
	}
	node->loadFactoryPreset(preset)
	node->setWetDryMix(cffi.float(clamp(wet_dry_mix, 0, 100)))
	if !audio_bus_attach_effect(bus, eng, node) {
		node->release()
		return nil, false
	}
	return node, true
}

audio_bus_attach_delay :: proc(
	bus: ^Audio_Bus,
	eng: Audio_Engine,
	delay_time: f64 = 0.25,
	feedback: f32 = 30.0,
	wet_dry_mix: f32 = 25.0,
	low_pass_cutoff: f32 = 15000.0,
) -> (
	delay: ^AV.AudioUnitDelay,
	ok: bool,
) {
	if bus == nil || eng.raw == nil || bus.effect_count >= AUDIO_BUS_MAX_EFFECTS {
		return nil, false
	}
	node := AV.AudioUnitDelay.alloc()->init()
	if node == nil {
		return nil, false
	}
	node->setDelayTime(NS.TimeInterval(clamp(delay_time, 0, 2)))
	node->setFeedback(cffi.float(clamp(feedback, -100, 100)))
	node->setWetDryMix(cffi.float(clamp(wet_dry_mix, 0, 100)))
	node->setLowPassCutoff(cffi.float(clamp(low_pass_cutoff, 10, 22050)))
	if !audio_bus_attach_effect(bus, eng, node) {
		node->release()
		return nil, false
	}
	return node, true
}

audio_bus_attach_eq :: proc(
	bus: ^Audio_Bus,
	eng: Audio_Engine,
	band_count: int = 3,
) -> (
	eq: ^AV.AudioUnitEQ,
	ok: bool,
) {
	if bus == nil ||
	   eng.raw == nil ||
	   band_count <= 0 ||
	   bus.effect_count >= AUDIO_BUS_MAX_EFFECTS {
		return nil, false
	}
	node := AV.AudioUnitEQ.alloc()->initWithNumberOfBands(NS.UInteger(band_count))
	if node == nil {
		return nil, false
	}
	if !audio_bus_attach_effect(bus, eng, node) {
		node->release()
		return nil, false
	}
	return node, true
}

// ===================================================================
// Audio_Stream (Real-Time PCM Callback via AVAudioSourceNode)
// ===================================================================

// Invoked on CoreAudio's render thread. Write stereo float32 frames into `out`; do not allocate
// heap memory or send Objective-C messages inside this callback.
Audio_Render_Proc :: proc(out: [][2]f32, sample_rate: f64, user_data: rawptr)

Audio_Stream :: struct {
	raw:         ^AV.AudioSourceNode,
	render_proc: Audio_Render_Proc,
	user_data:   rawptr,
	sample_rate: f64,
	volume:      f32,
	muted:       bool,
	rt_state:    u32, // bit 0 = stopped, upper bits = active RT render count
	scratch:     [AUDIO_STREAM_CHUNK_FRAMES][2]f32,
	allocator:   runtime.Allocator,
}

// Creates a real-time stereo PCM stream attached to `target` (or the engine's mainMixerNode).
// Destroy with audio_stream_destroy before destroying the engine.
audio_stream_create :: proc(
	eng: Audio_Engine,
	render_proc: Audio_Render_Proc,
	user_data: rawptr = nil,
	sample_rate := AUDIO_DEFAULT_SAMPLE_RATE,
	target: ^Audio_Bus = nil,
	allocator := context.allocator,
) -> (
	stream: ^Audio_Stream,
	ok: bool,
) {
	if eng.raw == nil || render_proc == nil || !is_positive_finite(sample_rate) {
		return nil, false
	}
	scoped_autoreleasepool()

	format := AV.AudioFormat.alloc()->initStandardFormatWithSampleRate(cffi.double(sample_rate), 2)
	if format == nil {
		return nil, false
	}
	defer format->release()

	st := new(Audio_Stream, allocator)
	st.render_proc = render_proc
	st.user_data = user_data
	st.sample_rate = sample_rate
	st.volume = 1.0
	st.allocator = allocator

	block := intrinsics.objc_block(st, audio_stream_render_block)
	raw := AV.AudioSourceNode.alloc()->initWithFormat(format, block)
	if raw == nil {
		free(st, allocator)
		return nil, false
	}
	st.raw = raw

	dest: ^AV.AudioNode
	if target != nil && target.raw != nil {
		dest = target.raw
	} else {
		dest = eng.raw->mainMixerNode()
	}

	eng.raw->attachNode(raw)
	eng.raw->connect(raw, dest, format)
	return st, true
}

audio_stream_destroy :: proc(stream_ptr: ^^Audio_Stream, eng: Audio_Engine) {
	if stream_ptr == nil || stream_ptr^ == nil {
		return
	}
	st := stream_ptr^
	stream_ptr^ = nil

	// Mark stopped before detaching so any RT callback that enters sees STOPPED_BIT immediately.
	sync.atomic_or_explicit(&st.rt_state, AUDIO_STREAM_STOPPED_BIT, .Acq_Rel)
	if st.raw != nil {
		node_eng := eng.raw
		if node_eng == nil {
			node_eng = st.raw->engine()
		}
		if node_eng != nil {
			node_eng->disconnectNodeOutput(st.raw)
			node_eng->detachNode(st.raw)
		}
		st.raw->release()
		st.raw = nil
	}

	// Drain any in-flight CoreAudio RT render callback before freeing the stream struct.
	for (sync.atomic_load_explicit(&st.rt_state, .Acquire) & ~AUDIO_STREAM_STOPPED_BIT) != 0 {
		sync.cpu_relax()
	}

	free(st, st.allocator)
}

audio_stream_set_volume :: proc(stream: ^Audio_Stream, volume: f32) {
	if stream == nil || stream.raw == nil || math.is_nan(volume) || math.is_inf(volume) {
		return
	}
	stream.volume = max(volume, 0)
	if !stream.muted {
		stream.raw->setVolume(cffi.float(stream.volume))
	}
}

audio_stream_set_muted :: proc(stream: ^Audio_Stream, muted: bool) {
	if stream == nil || stream.raw == nil {
		return
	}
	stream.muted = muted
	stream.raw->setVolume(cffi.float(0 if muted else stream.volume))
}

audio_stream_set_pan :: proc(stream: ^Audio_Stream, pan: f32) {
	if stream == nil || stream.raw == nil || math.is_nan(pan) {
		return
	}
	stream.raw->setPan(cffi.float(clamp(pan, -1, 1)))
}

// Writes stereo interleaved samples `src` starting at frame `frame_offset` into a CoreAudio
// AudioBufferList (supporting planar stereo, interleaved stereo, and mono downmix).
@(private)
audio_write_buffer_list :: proc(src: [][2]f32, frame_offset: int, list: ^AT.BufferList) {
	if list == nil || len(src) == 0 || list.mNumberBuffers == 0 {
		return
	}
	buffers := ([^]AT.Buffer)(&list.mBuffers[0])[:list.mNumberBuffers]

	if len(buffers) >= 2 && buffers[0].mData != nil && buffers[1].mData != nil {
		// Standard AVAudioEngine non-interleaved (planar) stereo.
		left := ([^]f32)(buffers[0].mData)
		right := ([^]f32)(buffers[1].mData)
		for f, i in src {
			left[frame_offset + i] = f[0]
			right[frame_offset + i] = f[1]
		}
		return
	}

	b := buffers[0]
	if b.mData == nil {
		return
	}
	if b.mNumberChannels >= 2 {
		// Interleaved stereo (or multi-channel: fill first two channels).
		stride := int(b.mNumberChannels)
		dst := ([^]f32)(b.mData)
		for f, i in src {
			base := (frame_offset + i) * stride
			dst[base] = f[0]
			dst[base + 1] = f[1]
		}
	} else {
		// Mono downmix.
		dst := ([^]f32)(b.mData)
		for f, i in src {
			dst[frame_offset + i] = 0.5 * (f[0] + f[1])
		}
	}
}

@(private = "file")
audio_zero_buffer_list :: proc "contextless" (list: ^AT.BufferList, frames: int) {
	if list == nil || frames <= 0 || list.mNumberBuffers == 0 {
		return
	}
	buffers := ([^]AT.Buffer)(&list.mBuffers[0])[:list.mNumberBuffers]
	for b in buffers {
		if b.mData == nil {
			continue
		}
		count := frames * max(int(b.mNumberChannels), 1)
		dst := ([^]f32)(b.mData)[:count]
		for &s in dst {
			s = 0
		}
	}
}

@(private)
audio_stream_render_block :: proc "c" (
	is_silence: ^bool,
	timestamp: ^AT.TimeStamp,
	frame_count: AV.AudioFrameCount,
	output_data: ^AT.BufferList,
	st: ^Audio_Stream,
) -> CF.OSStatus {
	_ = timestamp
	frames := int(frame_count)
	if st == nil || frames <= 0 || output_data == nil {
		return 0
	}
	// Atomically claim an active render slot before checking STOPPED_BIT so teardown cannot
	// race between the stopped check and render execution, with zero blocking on the RT thread.
	prev := sync.atomic_add_explicit(&st.rt_state, AUDIO_STREAM_ACTIVE_INC, .Acquire)
	defer sync.atomic_sub_explicit(&st.rt_state, AUDIO_STREAM_ACTIVE_INC, .Release)

	if (prev & AUDIO_STREAM_STOPPED_BIT) != 0 || st.render_proc == nil {
		if is_silence != nil {
			is_silence^ = true
		}
		audio_zero_buffer_list(output_data, frames)
		return 0
	}

	context = runtime.default_context()

	for offset := 0; offset < frames; offset += AUDIO_STREAM_CHUNK_FRAMES {
		n := min(AUDIO_STREAM_CHUNK_FRAMES, frames - offset)
		chunk := st.scratch[:n]
		for &f in chunk {
			f = {}
		}
		st.render_proc(chunk, st.sample_rate, st.user_data)
		audio_write_buffer_list(chunk, offset, output_data)
	}
	return 0
}

// ===================================================================
// Audio_Buffer (In-Memory PCM Buffer)
// ===================================================================

Audio_Buffer :: struct {
	raw: ^AV.AudioPCMBuffer,
}

// Creates a stereo float32 AVAudioPCMBuffer from interleaved [L, R] samples.
audio_buffer_create_stereo_f32 :: proc(
	samples: [][2]f32,
	sample_rate := AUDIO_DEFAULT_SAMPLE_RATE,
) -> (
	buf: Audio_Buffer,
	ok: bool,
) {
	frame_count, count_ok := audio_frame_count_checked(i64(len(samples)))
	if !count_ok || !is_positive_finite(sample_rate) {
		return {}, false
	}
	scoped_autoreleasepool()

	format := AV.AudioFormat.alloc()->initStandardFormatWithSampleRate(cffi.double(sample_rate), 2)
	if format == nil {
		return {}, false
	}
	defer format->release()

	pcm := AV.AudioPCMBuffer.alloc()->initWithPCMFormat(format, frame_count)
	if pcm == nil {
		return {}, false
	}
	pcm->setFrameLength(frame_count)

	ch_data := pcm->floatChannelData()
	if ch_data == nil {
		pcm->release()
		return {}, false
	}
	channels := ([^][^]f32)(ch_data)
	left := channels[0]
	right := channels[1]
	for i in 0 ..< int(frame_count) {
		left[i] = samples[i][0]
		right[i] = samples[i][1]
	}
	return Audio_Buffer{raw = pcm}, true
}

// Creates a stereo float32 AVAudioPCMBuffer by duplicating mono samples to both channels,
// ensuring universal compatibility with stereo voice pools.
audio_buffer_create_mono_f32 :: proc(
	samples: []f32,
	sample_rate := AUDIO_DEFAULT_SAMPLE_RATE,
) -> (
	buf: Audio_Buffer,
	ok: bool,
) {
	frame_count, count_ok := audio_frame_count_checked(i64(len(samples)))
	if !count_ok || !is_positive_finite(sample_rate) {
		return {}, false
	}
	scoped_autoreleasepool()

	format := AV.AudioFormat.alloc()->initStandardFormatWithSampleRate(cffi.double(sample_rate), 2)
	if format == nil {
		return {}, false
	}
	defer format->release()

	pcm := AV.AudioPCMBuffer.alloc()->initWithPCMFormat(format, frame_count)
	if pcm == nil {
		return {}, false
	}
	pcm->setFrameLength(frame_count)

	ch_data := pcm->floatChannelData()
	if ch_data == nil {
		pcm->release()
		return {}, false
	}
	channels := ([^][^]f32)(ch_data)
	left := channels[0]
	right := channels[1]
	for i in 0 ..< int(frame_count) {
		left[i] = samples[i]
		right[i] = samples[i]
	}
	return Audio_Buffer{raw = pcm}, true
}

// Decodes an audio file (WAV, CAF, AIFF, MP3, M4A, FLAC) into an in-memory PCM buffer.
audio_buffer_create_file :: proc(path: string) -> (buf: Audio_Buffer, ok: bool) {
	if len(path) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()

	ns_path := ns_string_from_odin(path)
	defer ns_path->release()
	url := NS.URL.fileURLWithPath(ns_path)
	if url == nil {
		return {}, false
	}

	file, err := AV.AudioFile.alloc()->initForReading(url)
	if file == nil || err != nil {
		if file != nil {
			file->release()
		}
		return {}, false
	}
	defer file->release()

	frame_count, count_ok := audio_frame_count_checked(i64(file->length()))
	format := file->processingFormat()
	if !count_ok || format == nil {
		return {}, false
	}

	pcm := AV.AudioPCMBuffer.alloc()->initWithPCMFormat(format, frame_count)
	if pcm == nil {
		return {}, false
	}
	read_ok, read_err := file->readIntoBuffer(pcm)
	if !read_ok || read_err != nil {
		pcm->release()
		return {}, false
	}
	return Audio_Buffer{raw = pcm}, true
}

audio_buffer_destroy :: proc(buf: ^Audio_Buffer) {
	if buf == nil || buf.raw == nil {
		return
	}
	buf.raw->release()
	buf.raw = nil
}

audio_buffer_frame_count :: proc(buf: Audio_Buffer) -> int {
	if buf.raw == nil {
		return 0
	}
	return int(buf.raw->frameLength())
}

audio_buffer_sample_rate :: proc(buf: Audio_Buffer) -> f64 {
	if buf.raw == nil {
		return 0
	}
	if fmt := buf.raw->format(); fmt != nil {
		return f64(fmt->sampleRate())
	}
	return 0
}

audio_buffer_channels :: proc(buf: Audio_Buffer) -> int {
	if buf.raw == nil {
		return 0
	}
	if fmt := buf.raw->format(); fmt != nil {
		return int(fmt->channelCount())
	}
	return 0
}

audio_buffer_duration :: proc(buf: Audio_Buffer) -> f64 {
	sr := audio_buffer_sample_rate(buf)
	if sr <= 0 {
		return 0
	}
	return f64(audio_buffer_frame_count(buf)) / sr
}

// ===================================================================
// Audio_Voice_Pool (Low-Latency Polyphonic SFX with Gain, Pan & Pitch)
// ===================================================================

Audio_Play_Options :: struct {
	volume: f32, // Linear gain (>= 0); 0 uses 1.0 when calling default-initialized? No, pass volume explicitly or use AUDIO_PLAY_DEFAULT.
	pan:    f32, // [-1, 1]
	rate:   f32, // Playback rate / pitch multiplier [0.25, 4.0]; <= 0 defaults to 1.0.
	loop:   bool,
}

AUDIO_PLAY_DEFAULT :: Audio_Play_Options {
	volume = 1.0,
	pan    = 0.0,
	rate   = 1.0,
	loop   = false,
}

@(private)
Audio_Voice :: struct {
	player:    ^AV.AudioPlayerNode,
	varispeed: ^AV.AudioUnitVarispeed,
	pool:      ^Audio_Voice_Pool,
	pending:   i32, // atomic count of scheduled one-shot buffers not yet finished
	looping:   bool,
}

Audio_Voice_Pool :: struct {
	voices:            [AUDIO_VOICE_POOL_MAX]Audio_Voice,
	voice_count:       int,
	next_steal:        int,
	sample_rate:       f64,
	channels:          int,
	pending_callbacks: i32, // atomic count of scheduled one-shot completion blocks in flight
	allocator:         runtime.Allocator,
}

// Creates a pool of `voice_count` polyphonic voices connected to `target` (or mainMixerNode).
audio_voice_pool_create :: proc(
	eng: Audio_Engine,
	voice_count := 16,
	sample_rate := AUDIO_DEFAULT_SAMPLE_RATE,
	target: ^Audio_Bus = nil,
	allocator := context.allocator,
) -> (
	pool: ^Audio_Voice_Pool,
	ok: bool,
) {
	if eng.raw == nil ||
	   voice_count <= 0 ||
	   voice_count > AUDIO_VOICE_POOL_MAX ||
	   !is_positive_finite(sample_rate) {
		return nil, false
	}
	scoped_autoreleasepool()

	format := AV.AudioFormat.alloc()->initStandardFormatWithSampleRate(cffi.double(sample_rate), 2)
	if format == nil {
		return nil, false
	}
	defer format->release()

	dest: ^AV.AudioNode
	if target != nil && target.raw != nil {
		dest = target.raw
	} else {
		dest = eng.raw->mainMixerNode()
	}

	p := new(Audio_Voice_Pool, allocator)
	p.voice_count = voice_count
	p.sample_rate = sample_rate
	p.channels = 2
	p.allocator = allocator

	for i in 0 ..< voice_count {
		player := AV.AudioPlayerNode.alloc()->init()
		varispeed := AV.AudioUnitVarispeed.alloc()->init()
		if player == nil || varispeed == nil {
			if player != nil {
				player->release()
			}
			if varispeed != nil {
				varispeed->release()
			}
			p.voice_count = i
			audio_voice_pool_destroy(&p, eng)
			return nil, false
		}
		eng.raw->attachNode(player)
		eng.raw->attachNode(varispeed)
		eng.raw->connect(player, varispeed, format)
		eng.raw->connect(varispeed, dest, format)
		p.voices[i] = Audio_Voice {
			player    = player,
			varispeed = varispeed,
			pool      = p,
		}
	}

	return p, true
}

audio_voice_pool_destroy :: proc(pool_ptr: ^^Audio_Voice_Pool, eng: Audio_Engine) {
	if pool_ptr == nil || pool_ptr^ == nil {
		return
	}
	p := pool_ptr^
	pool_ptr^ = nil

	for i in 0 ..< p.voice_count {
		v := &p.voices[i]
		v.looping = false
		if v.player != nil {
			v.player->stop()
			if eng.raw != nil {
				eng.raw->disconnectNodeOutput(v.player)
				eng.raw->detachNode(v.player)
			}
			v.player->release()
			v.player = nil
		}
		if v.varispeed != nil {
			if eng.raw != nil {
				eng.raw->disconnectNodeInput(v.varispeed)
				eng.raw->disconnectNodeOutput(v.varispeed)
				eng.raw->detachNode(v.varispeed)
			}
			v.varispeed->release()
			v.varispeed = nil
		}
	}

	// Drain any completion blocks dispatched on AVFoundation's callback queue before freeing p.
	for sync.atomic_load_explicit(&p.pending_callbacks, .Acquire) > 0 {
		sync.cpu_relax()
	}

	free(p, p.allocator)
}

// Plays `buf` on a free voice (stealing the oldest voice round-robin when all are busy).
// Buffer channel count and sample rate must match the pool's format.
audio_voice_pool_play :: proc(
	pool: ^Audio_Voice_Pool,
	buf: Audio_Buffer,
	opts := AUDIO_PLAY_DEFAULT,
) -> (
	voice_id: int,
	ok: bool,
) {
	if pool == nil || buf.raw == nil || pool.voice_count <= 0 {
		return -1, false
	}
	if audio_buffer_channels(buf) != pool.channels ||
	   math.abs(audio_buffer_sample_rate(buf) - pool.sample_rate) > 1.0 {
		return -1, false
	}
	// Calling AVAudioPlayerNode.play() while its engine is stopped throws NSInternalInconsistencyException.
	if eng := pool.voices[0].player->engine(); eng == nil || !eng->isRunning() {
		return -1, false
	}

	// Prefer the first idle voice; otherwise steal round-robin.
	chosen := -1
	for i in 0 ..< pool.voice_count {
		if !audio_voice_is_active(&pool.voices[i]) {
			chosen = i
			break
		}
	}
	if chosen < 0 {
		chosen = pool.next_steal % pool.voice_count
		pool.next_steal = (chosen + 1) % pool.voice_count
	}

	v := &pool.voices[chosen]
	vol := max(opts.volume, 0) if !math.is_nan(opts.volume) else 1.0
	pan := clamp(opts.pan, -1, 1) if !math.is_nan(opts.pan) else 0.0
	rate := opts.rate
	if math.is_nan(rate) || rate <= 0 {
		rate = 1.0
	}
	rate = clamp(rate, 0.25, 4.0)

	v.player->setVolume(cffi.float(vol))
	v.player->setPan(cffi.float(pan))
	v.varispeed->setRate(cffi.float(rate))

	flags := AV.AudioPlayerNodeBufferOptions{.Interrupts}
	if opts.loop {
		v.looping = true
		flags += {.Loops}
		v.player->scheduleBuffer(buf.raw, nil, flags, nil)
	} else {
		// AVAudioPlayerNode.isPlaying stays YES after a one-shot ends; track completion via
		// .DataRendered so finished voices become idle in both live and offline rendering.
		v.looping = false
		sync.atomic_add_explicit(&v.pending, 1, .Acq_Rel)
		sync.atomic_add_explicit(&pool.pending_callbacks, 1, .Acq_Rel)
		block := intrinsics.objc_block(v, audio_voice_complete_block)
		v.player->scheduleBuffer(buf.raw, nil, flags, .DataRendered, block)
	}
	v.player->play()
	return chosen, true
}

audio_voice_pool_stop_voice :: proc(pool: ^Audio_Voice_Pool, voice_id: int) {
	if pool == nil || voice_id < 0 || voice_id >= pool.voice_count {
		return
	}
	pool.voices[voice_id].looping = false
	pool.voices[voice_id].player->stop()
}

audio_voice_pool_stop_all :: proc(pool: ^Audio_Voice_Pool) {
	if pool == nil {
		return
	}
	for i in 0 ..< pool.voice_count {
		pool.voices[i].looping = false
		pool.voices[i].player->stop()
	}
}

audio_voice_pool_active_count :: proc(pool: ^Audio_Voice_Pool) -> int {
	if pool == nil {
		return 0
	}
	n := 0
	for i in 0 ..< pool.voice_count {
		if audio_voice_is_active(&pool.voices[i]) {
			n += 1
		}
	}
	return n
}

@(private = "file")
audio_voice_is_active :: proc(v: ^Audio_Voice) -> bool {
	if v == nil || v.player == nil || !v.player->isPlaying() {
		return false
	}
	return v.looping || sync.atomic_load_explicit(&v.pending, .Acquire) > 0
}

@(private = "file")
audio_voice_complete_block :: proc "c" (
	callback_type: AV.AudioPlayerNodeCompletionCallbackType,
	v: ^Audio_Voice,
) {
	_ = callback_type
	if v == nil {
		return
	}
	sync.atomic_sub_explicit(&v.pending, 1, .Release)
	if v.pool != nil {
		sync.atomic_sub_explicit(&v.pool.pending_callbacks, 1, .Release)
	}
}

// Helper converting semitone detune (e.g. -12..+12) to a playback rate multiplier.
audio_semitones_to_rate :: proc(semitones: f32) -> f32 {
	if math.is_nan(semitones) || math.is_inf(semitones) {
		return 1.0
	}
	return clamp(math.pow(f32(2.0), semitones / 12.0), 0.25, 4.0)
}
