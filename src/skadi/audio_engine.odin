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
import ObjC "core:sys/darwin/ObjectiveC"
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
	raw:      ^AV.AudioEngine,
	shared:   bool, // True for scene-owned engines; destroy releases the handle without stopping playback.
	owner_id: u64, // Identifies a shared handle that owns a registered config-change callback.
}

// Invoked when macOS notifies AVAudioEngine of an audio route/hardware configuration change.
// `restarted` is true when Skadi automatically restarted a running standalone engine.
Audio_Config_Change_Proc :: proc(eng: Audio_Engine, restarted: bool, user_data: rawptr)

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
	owner_id := sync.atomic_add_explicit(&audio_engine_next_owner_id, 1, .Relaxed) + 1
	return Audio_Engine{raw = raw, shared = true, owner_id = owner_id}, true
}

// Releases an Audio_Engine handle. Standalone engines created with audio_engine_create are
// stopped before release; shared handles from audio_engine_from_scene unregister any callback
// they registered and release only this handle without stopping scene playback.
// When called outside any config-change callback, waits for any in-flight callback for this
// handle to finish before returning so `user_data` can be freed. When called from inside a
// config-change callback (self or cross-engine), teardown defers without waiting to prevent
// deadlocks, so callers must keep `user_data` alive until any committed delivery completes.
audio_engine_destroy :: proc(eng: ^Audio_Engine) {
	if eng == nil || eng.raw == nil {
		return
	}
	raw := eng.raw
	shared := eng.shared
	owner_id := eng.owner_id
	eng^ = {}

	deferred := false
	if !shared {
		deferred = audio_engine_detach_config_observer(raw, destroying = true)
	} else if owner_id != 0 {
		deferred = audio_engine_detach_config_observer_for_owner(raw, owner_id, destroying = true)
	}
	if deferred {
		return
	}
	// If destroying another (idle or unobserved) engine from inside an active config-change
	// callback, transfer the owned stop/release off the notification queue asynchronously.
	if audio_config_active_frame != nil {
		fn := audio_engine_async_stop_and_release if !shared else audio_engine_async_release
		CF.dispatch_async_f(CF.dispatch_get_global_queue(0, 0), raw, fn)
		return
	}

	if !shared {
		raw->stop()
	}
	raw->release()
}

audio_engine_start :: proc(eng: Audio_Engine) -> bool {
	if eng.raw == nil {
		return false
	}
	scoped_autoreleasepool()
	if !eng.shared {
		if obs := audio_engine_ensure_config_observer(eng); obs != nil {
			defer obs->release()
			ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
			sync.mutex_lock(&ivars.state_lock)
			defer sync.mutex_unlock(&ivars.state_lock)
			offline := eng.raw->isInManualRenderingMode()
			if !offline && !audio_engine_can_start_live(eng.raw) {
				return false
			}
			eng.raw->prepare()
			ok, err := eng.raw->startAndReturnError()
			if ok && err == nil {
				ivars.want_active = !offline
				return true
			}
			return false
		}
	}
	if !eng.raw->isInManualRenderingMode() && !audio_engine_can_start_live(eng.raw) {
		return false
	}
	eng.raw->prepare()
	ok, err := eng.raw->startAndReturnError()
	return ok && err == nil
}

audio_engine_pause :: proc(eng: Audio_Engine) {
	if eng.raw == nil {
		return
	}
	if !eng.shared {
		if obs := audio_engine_retain_config_observer(eng.raw); obs != nil {
			defer obs->release()
			ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
			sync.mutex_lock(&ivars.state_lock)
			defer sync.mutex_unlock(&ivars.state_lock)
			ivars.want_active = false
			eng.raw->pause()
			return
		}
	}
	eng.raw->pause()
}

audio_engine_stop :: proc(eng: Audio_Engine) {
	if eng.raw == nil {
		return
	}
	if !eng.shared {
		if obs := audio_engine_retain_config_observer(eng.raw); obs != nil {
			defer obs->release()
			ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
			sync.mutex_lock(&ivars.state_lock)
			defer sync.mutex_unlock(&ivars.state_lock)
			ivars.want_active = false
			eng.raw->stop()
			return
		}
	}
	eng.raw->stop()
}

// Registers (or clears when `cb == nil`) a callback invoked on audio hardware/route changes.
// Running standalone live engines are automatically restarted before `cb` runs.
// Clearing or replacing a callback outside any config-change delivery waits for in-flight
// deliveries on this handle to finish so the previous `user_data` can be freed. Doing so from
// inside any active config-change callback returns without waiting to avoid AB-BA deadlocks;
// callers must keep the previous `user_data` alive until any committed delivery completes.
audio_engine_set_config_change_callback :: proc(
	eng: Audio_Engine,
	cb: Audio_Config_Change_Proc,
	user_data: rawptr = nil,
	cb_context := context,
) {
	if eng.raw == nil {
		return
	}
	if cb == nil {
		if eng.shared {
			if eng.owner_id != 0 {
				audio_engine_detach_config_observer_for_owner(eng.raw, eng.owner_id)
			} else {
				audio_engine_detach_config_observer(eng.raw)
			}
			return
		}
		if obs := audio_engine_retain_config_observer(eng.raw); obs != nil {
			defer obs->release()
			ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
			cur_tid := sync.current_thread_id()
			sync.mutex_lock(&ivars.lock)
			ivars.callback = nil
			ivars.user_data = nil
			ivars.callback_owner = 0
			ivars.callback_gen += 1
			waited := false
			if ivars.delivery_depth > 0 &&
			   ivars.delivery_tid != cur_tid &&
			   audio_config_active_frame == nil {
				// Mark active frames cleared so in-flight callbacks cannot re-register during
				// the drain wait and allow a second notification to overtake this clear.
				for f := ivars.active_frame; f != nil; f = f.obs_prev {
					f.owner_cleared = true
				}
				for ivars.delivery_depth > 0 {
					waited = true
					sync.cond_wait(&ivars.cond, &ivars.lock)
				}
			}
			// Re-clear after draining if anything still holds the slot.
			if waited && ivars.callback != nil {
				ivars.callback = nil
				ivars.user_data = nil
				ivars.callback_owner = 0
				ivars.callback_gen += 1
			}
			sync.mutex_unlock(&ivars.lock)
		}
		return
	}
	if eng.shared && eng.owner_id == 0 {
		return
	}

	scoped_autoreleasepool()
	cur_tid := sync.current_thread_id()
	for {
		sync.mutex_lock(&audio_config_observer_mutex)
		existing := audio_engine_get_config_observer_locked(eng.raw)
		if existing != nil {
			ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(existing))
			sync.mutex_lock(&ivars.lock)
			if ivars.closing ||
			   (eng.shared &&
					   audio_config_observer_owner_is_destroyed_locked(ivars, eng.owner_id)) ||
			   ((ivars.delivery_tid == cur_tid || audio_config_active_frame != nil) &&
					   audio_config_observer_owner_is_cleared_locked(ivars, eng.owner_id)) {
				need_drain :=
					ivars.delivery_tid != cur_tid &&
					audio_config_active_frame == nil &&
					(audio_config_observer_has_active_owner_locked(ivars, eng.owner_id) if ivars.shared else (ivars.delivery_depth > 0))
				if need_drain {
					existing->retain()
					ivars.draining_setters += 1
					sync.mutex_unlock(&audio_config_observer_mutex)
					for (audio_config_observer_has_active_owner_locked(ivars, eng.owner_id) if ivars.shared else (ivars.delivery_depth > 0)) {
						sync.cond_wait(&ivars.cond, &ivars.lock)
					}
					ivars.draining_setters -= 1
					sync.mutex_unlock(&ivars.lock)
					existing->release()
				} else {
					sync.mutex_unlock(&ivars.lock)
					sync.mutex_unlock(&audio_config_observer_mutex)
				}
				return
			}
			// Wait for any other thread's active delivery before publishing unless this thread is
			// itself delivering a config-change callback (which could otherwise AB-BA deadlock).
			if ivars.delivery_depth > 0 &&
			   ivars.delivery_tid != cur_tid &&
			   audio_config_active_frame == nil {
				pending := Audio_Config_Pending_Setter {
					owner_id = eng.owner_id,
					next     = ivars.pending_setters_head,
				}
				if ivars.pending_setters_head != nil {
					ivars.pending_setters_head.prev = &pending
				}
				ivars.pending_setters_head = &pending
				ivars.pending_setters += 1
				// Retain the shared engine while this setter is pending so cancelled cleanup
				// cannot pass a deallocated engine to objc_getAssociatedObject.
				retained_raw: ^AV.AudioEngine
				if ivars.shared {
					retained_raw = eng.raw
					retained_raw->retain()
				}
				defer if retained_raw != nil {
					retained_raw->release()
				}
				existing->retain()
				defer existing->release()
				sync.mutex_unlock(&ivars.lock)
				sync.mutex_unlock(&audio_config_observer_mutex)

				for {
					sync.mutex_lock(&ivars.lock)
					for ivars.delivery_depth > 0 &&
					    ivars.delivery_tid != cur_tid &&
					    !ivars.closing &&
					    !pending.cancelled {
						sync.cond_wait(&ivars.cond, &ivars.lock)
					}
					sync.mutex_unlock(&ivars.lock)

					remove_obs := false
					sync.mutex_lock(&audio_config_observer_mutex)
					sync.mutex_lock(&ivars.lock)
					cancelled :=
						ivars.closing ||
						pending.cancelled ||
						(eng.shared &&
								audio_config_observer_owner_is_destroyed_locked(
									ivars,
									eng.owner_id,
								))
					if !cancelled && ivars.delivery_depth > 0 && ivars.delivery_tid != cur_tid {
						sync.mutex_unlock(&ivars.lock)
						sync.mutex_unlock(&audio_config_observer_mutex)
						continue
					}
					// Keep `pending` linked until both locks are held so teardown can cancel this
					// registration right up until publication or abandonment.
					if pending.prev != nil {
						pending.prev.next = pending.next
					} else {
						ivars.pending_setters_head = pending.next
					}
					if pending.next != nil {
						pending.next.prev = pending.prev
					}
					ivars.pending_setters -= 1

					if cancelled {
						if ivars.shared &&
						   !ivars.closing &&
						   ivars.delivery_depth == 0 &&
						   ivars.pending_setters == 0 &&
						   ivars.callback == nil &&
						   ivars.engine != nil {
							det_raw := ivars.engine
							ivars.engine = nil
							if audio_engine_get_config_observer_locked(det_raw) == existing {
								ObjC.objc_setAssociatedObject(
									det_raw,
									&audio_config_observer_key,
									nil,
									.Assign,
								)
								remove_obs = true
							}
						}
						// Even when registration is cancelled, an external caller still relies on
						// active deliveries for this handle finishing before returning so it can
						// safely free the previous `user_data`. Unrelated idle shared owners do
						// not match `has_active_owner` and return immediately without waiting.
						need_drain :=
							audio_config_observer_has_active_owner_locked(ivars, eng.owner_id) if ivars.shared else (ivars.delivery_depth > 0)
						if need_drain {
							ivars.draining_setters += 1
						}
						sync.mutex_unlock(&audio_config_observer_mutex)
						if need_drain {
							for (audio_config_observer_has_active_owner_locked(ivars, eng.owner_id) if ivars.shared else (ivars.delivery_depth > 0)) {
								sync.cond_wait(&ivars.cond, &ivars.lock)
							}
							ivars.draining_setters -= 1
						}
						sync.mutex_unlock(&ivars.lock)
						if remove_obs {
							NS.NotificationCenter.defaultCenter()->removeObserver(existing)
						}
						return
					}

					if ivars.engine != nil &&
					   audio_engine_get_config_observer_locked(eng.raw) == existing {
						ivars.callback = cb
						ivars.user_data = user_data
						ivars.ctx = callback_context_capture(cb_context)
						ivars.callback_owner = eng.owner_id
						ivars.callback_gen += 1
						sync.mutex_unlock(&ivars.lock)
						sync.mutex_unlock(&audio_config_observer_mutex)
						return
					}
					sync.mutex_unlock(&ivars.lock)
					sync.mutex_unlock(&audio_config_observer_mutex)
					break
				}
				continue
			}
			ivars.callback = cb
			ivars.user_data = user_data
			ivars.ctx = callback_context_capture(cb_context)
			ivars.callback_owner = eng.owner_id
			ivars.callback_gen += 1
			sync.mutex_unlock(&ivars.lock)
			sync.mutex_unlock(&audio_config_observer_mutex)
			return
		}

		obs := audio_engine_ensure_config_observer_locked(eng)
		if obs != nil {
			ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
			sync.mutex_lock(&ivars.lock)
			ivars.callback = cb
			ivars.user_data = user_data
			ivars.ctx = callback_context_capture(cb_context)
			ivars.callback_owner = eng.owner_id
			ivars.callback_gen += 1
			sync.mutex_unlock(&ivars.lock)
			sync.mutex_unlock(&audio_config_observer_mutex)
			obs->release()
			return
		}
		sync.mutex_unlock(&audio_config_observer_mutex)
		return
	}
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

	if !eng.shared {
		if obs := audio_engine_retain_config_observer(eng.raw); obs != nil {
			defer obs->release()
			ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
			sync.mutex_lock(&ivars.state_lock)
			defer sync.mutex_unlock(&ivars.state_lock)
			ok, err := eng.raw->enableManualRenderingMode(.Offline, format, frame_cap)
			if ok && err == nil {
				ivars.want_active = false
				return true
			}
			return false
		}
	}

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

// ===================================================================
// Internal AVAudioEngine Configuration-Change Recovery Observer
// ===================================================================

@(private = "file")
Audio_Config_Pending_Setter :: struct {
	owner_id:  u64,
	cancelled: bool,
	prev:      ^Audio_Config_Pending_Setter,
	next:      ^Audio_Config_Pending_Setter,
}

@(private = "file")
Audio_Config_Observer_Ivars :: struct {
	lock:                 sync.Mutex,
	cond:                 sync.Cond,
	state_lock:           sync.Mutex,
	delivery_tid:         int,
	delivery_depth:       int,
	pending_setters:      int,
	draining_setters:     int,
	pending_setters_head: ^Audio_Config_Pending_Setter,
	active_frame:         ^Audio_Config_Active_Frame,
	engine:               ^AV.AudioEngine,
	shared:               bool,
	closing:              bool,
	want_active:          bool,
	deferred_releases:    int,
	deferred_stop:        bool,
	callback:             Audio_Config_Change_Proc,
	user_data:            rawptr,
	ctx:                  Callback_Context,
	callback_owner:       u64,
	callback_gen:         u64,
}

@(private = "file")
Audio_Config_Active_Frame :: struct {
	engine:          ^AV.AudioEngine,
	owner_id:        u64,
	owner_destroyed: bool,
	owner_cleared:   bool,
	prev:            ^Audio_Config_Active_Frame,
	obs_prev:        ^Audio_Config_Active_Frame,
}

@(private = "file", thread_local)
audio_config_active_frame: ^Audio_Config_Active_Frame

@(private = "file")
audio_config_observer_has_active_owner_locked :: proc(
	ivars: ^Audio_Config_Observer_Ivars,
	owner_id: u64,
) -> bool {
	for f := ivars.active_frame; f != nil; f = f.obs_prev {
		if f.owner_id == owner_id {
			return true
		}
	}
	return false
}

@(private = "file")
audio_config_observer_owner_is_destroyed_locked :: proc(
	ivars: ^Audio_Config_Observer_Ivars,
	owner_id: u64,
) -> bool {
	if owner_id == 0 {
		return false
	}
	for f := ivars.active_frame; f != nil; f = f.obs_prev {
		if f.owner_id == owner_id && f.owner_destroyed {
			return true
		}
	}
	return false
}

@(private = "file")
audio_config_observer_owner_is_cleared_locked :: proc(
	ivars: ^Audio_Config_Observer_Ivars,
	owner_id: u64,
) -> bool {
	if ivars == nil {
		return false
	}
	for f := ivars.active_frame; f != nil; f = f.obs_prev {
		if f.owner_cleared && (!ivars.shared || f.owner_id == owner_id) {
			return true
		}
	}
	return false
}

@(private = "file")
audio_engine_async_release :: proc "c" (ctx: rawptr) {
	context = runtime.default_context()
	scoped_autoreleasepool()
	raw := (^AV.AudioEngine)(ctx)
	if raw != nil {
		raw->release()
	}
}

@(private = "file")
audio_engine_async_stop_and_release :: proc "c" (ctx: rawptr) {
	context = runtime.default_context()
	scoped_autoreleasepool()
	raw := (^AV.AudioEngine)(ctx)
	if raw != nil {
		raw->stop()
		raw->release()
	}
}

@(private = "file")
audio_config_observer_key: u8

@(private = "file")
audio_config_class_mutex: sync.Mutex

@(private = "file")
audio_config_observer_mutex: sync.Mutex

@(private = "file")
audio_engine_next_owner_id: u64

@(private)
audio_config_observer_before_release_hook: proc(raw: ^AV.AudioEngine)

@(private)
audio_config_observer_after_owner_drain_hook: proc(raw: ^AV.AudioEngine)

@(private)
audio_engine_output_hardware_available_hook: proc(raw: ^AV.AudioEngine) -> bool

@(private)
audio_engine_input_route_valid_hook: proc(raw: ^AV.AudioEngine) -> bool

@(private)
audio_output_format_is_available :: proc(sample_rate: f64, channels: u32) -> bool {
	return is_positive_finite(sample_rate) && channels > 0
}

@(private)
Audio_Engine_Graph_IO :: struct {
	has_input:             bool,
	has_output:            bool,
	has_output_connection: bool,
	input_node:            ^AV.AudioNode,
}

@(private)
audio_engine_graph_io_hook: proc(raw: ^AV.AudioEngine) -> Audio_Engine_Graph_IO

@(private)
audio_engine_inspect_graph_io :: proc(raw: ^AV.AudioEngine) -> (io: Audio_Engine_Graph_IO) {
	if audio_engine_graph_io_hook != nil {
		return audio_engine_graph_io_hook(raw)
	}
	if raw == nil {
		return {}
	}
	scoped_autoreleasepool()
	attached := raw->attachedNodes()
	if attached == nil {
		return {}
	}
	in_cls := ObjC.objc_lookUpClass("AVAudioInputNode")
	out_cls := ObjC.objc_lookUpClass("AVAudioOutputNode")
	nodes := attached->allObjects()
	if nodes == nil {
		return {}
	}
	count := int(nodes->count())
	for i in 0 ..< count {
		node := (^AV.AudioNode)(nodes->objectAtIndex(NS.UInteger(i)))
		if node == nil {
			continue
		}
		if in_cls != nil && node->isKindOfClass(in_cls) {
			io.has_input = true
			io.input_node = node
		}
		if out_cls != nil && node->isKindOfClass(out_cls) {
			io.has_output = true
			inputs := int(node->numberOfInputs())
			for bus in 0 ..< inputs {
				if raw->inputConnectionPointForNode(node, AV.AudioNodeBus(bus)) != nil {
					io.has_output_connection = true
					break
				}
			}
		}
	}
	return io
}

// Validates that an attached input node's output scope and outgoing input-chain connections
// (up to any AVAudioMixerNode or AVAudioOutputNode, which handle conversion) are compatible
// with the live hardware input format `(hw_sr, hw_ch)`.
@(private)
audio_engine_validate_input_node_chain :: proc(
	raw: ^AV.AudioEngine,
	in_node: ^AV.AudioNode,
	hw_sr: f64,
	hw_ch: u32,
) -> bool {
	if raw == nil || in_node == nil || !audio_output_format_is_available(hw_sr, hw_ch) {
		return false
	}
	scoped_autoreleasepool()

	// Live AVAudioInputNode does not perform format conversion; its output scope must match
	// the hardware input format.
	if out_fmt := in_node->outputFormatForBus(0); out_fmt != nil {
		out_sr := f64(out_fmt->sampleRate())
		out_ch := u32(out_fmt->channelCount())
		if !audio_output_format_is_available(out_sr, out_ch) ||
		   math.abs(out_sr - hw_sr) > 1e-3 ||
		   out_ch != hw_ch {
			return false
		}
	}

	mixer_cls := ObjC.objc_lookUpClass("AVAudioMixerNode")
	out_cls := ObjC.objc_lookUpClass("AVAudioOutputNode")

	MAX_CHAIN_NODES :: 64
	queue: [MAX_CHAIN_NODES]^AV.AudioNode
	visited: [MAX_CHAIN_NODES]^AV.AudioNode
	q_head, q_tail, visited_n: int
	queue[q_tail] = in_node
	q_tail += 1
	visited[visited_n] = in_node
	visited_n += 1

	for q_head < q_tail {
		src := queue[q_head]
		q_head += 1
		is_input_root := src == in_node
		n_outputs := int(src->numberOfOutputs())
		for bus in 0 ..< n_outputs {
			pts := raw->outputConnectionPointsForNode(src, AV.AudioNodeBus(bus))
			if pts == nil {
				continue
			}
			pt_count := int(pts->count())
			if pt_count == 0 {
				continue
			}
			src_fmt := src->outputFormatForBus(AV.AudioNodeBus(bus))
			if src_fmt == nil {
				return false
			}
			src_sr := f64(src_fmt->sampleRate())
			src_ch := u32(src_fmt->channelCount())
			if !audio_output_format_is_available(src_sr, src_ch) ||
			   math.abs(src_sr - hw_sr) > 1e-3 {
				return false
			}
			if is_input_root && src_ch != hw_ch {
				return false
			}

			for i in 0 ..< pt_count {
				pt := (^AV.AudioConnectionPoint)(pts->objectAtIndex(NS.UInteger(i)))
				if pt == nil {
					continue
				}
				dst := pt->node()
				if dst == nil {
					continue
				}
				dst_fmt := dst->inputFormatForBus(pt->bus())
				if dst_fmt == nil {
					return false
				}
				dst_sr := f64(dst_fmt->sampleRate())
				dst_ch := u32(dst_fmt->channelCount())
				if !audio_output_format_is_available(dst_sr, dst_ch) ||
				   math.abs(dst_sr - hw_sr) > 1e-3 ||
				   dst_ch != src_ch {
					return false
				}

				if (mixer_cls != nil && dst->isKindOfClass(mixer_cls)) ||
				   (out_cls != nil && dst->isKindOfClass(out_cls)) {
					continue
				}

				seen := false
				for v in 0 ..< visited_n {
					if visited[v] == dst {
						seen = true
						break
					}
				}
				if !seen {
					if visited_n >= MAX_CHAIN_NODES || q_tail >= MAX_CHAIN_NODES {
						return false
					}
					visited[visited_n] = dst
					visited_n += 1
					queue[q_tail] = dst
					q_tail += 1
				}
			}
		}
	}
	return true
}

@(private)
audio_engine_has_valid_input_route :: proc(raw: ^AV.AudioEngine, in_node: ^AV.AudioNode) -> bool {
	if audio_engine_input_route_valid_hook != nil {
		return audio_engine_input_route_valid_hook(raw)
	}
	if raw == nil || in_node == nil {
		return false
	}
	scoped_autoreleasepool()
	hw_fmt := in_node->inputFormatForBus(0)
	if hw_fmt == nil {
		return false
	}
	return audio_engine_validate_input_node_chain(
		raw,
		in_node,
		f64(hw_fmt->sampleRate()),
		u32(hw_fmt->channelCount()),
	)
}

@(private = "file")
audio_engine_can_start_live :: proc(raw: ^AV.AudioEngine) -> bool {
	io := audio_engine_inspect_graph_io(raw)
	if !io.has_input && !io.has_output {
		return false
	}
	if io.has_input && !audio_engine_has_valid_input_route(raw, io.input_node) {
		return false
	}
	requires_output := io.has_output_connection || (io.has_output && !io.has_input)
	if requires_output && !audio_engine_has_output_hardware(raw) {
		return false
	}
	return true
}

@(private)
audio_engine_has_output_hardware :: proc(raw: ^AV.AudioEngine) -> bool {
	if audio_engine_output_hardware_available_hook != nil {
		return audio_engine_output_hardware_available_hook(raw)
	}
	if raw == nil {
		return false
	}
	out_node := raw->outputNode()
	if out_node == nil {
		return false
	}
	fmt := out_node->outputFormatForBus(0)
	if fmt == nil {
		return false
	}
	return audio_output_format_is_available(f64(fmt->sampleRate()), u32(fmt->channelCount()))
}

@(private = "file")
audio_engine_get_config_observer_locked :: proc(raw: ^AV.AudioEngine) -> ^NS.Object {
	if raw == nil {
		return nil
	}
	obj := ObjC.objc_getAssociatedObject(raw, &audio_config_observer_key)
	if obj == nil || ObjC.object_getClass(obj) != audio_config_observer_class() {
		return nil
	}
	return (^NS.Object)(obj)
}

@(private = "file")
audio_engine_retain_config_observer :: proc(raw: ^AV.AudioEngine) -> ^NS.Object {
	if raw == nil {
		return nil
	}
	scoped_autoreleasepool()
	sync.mutex_lock(&audio_config_observer_mutex)
	defer sync.mutex_unlock(&audio_config_observer_mutex)
	obs := audio_engine_get_config_observer_locked(raw)
	if obs != nil {
		obs->retain()
	}
	return obs
}

@(private = "file")
audio_engine_ensure_config_observer_locked :: proc(eng: Audio_Engine) -> ^NS.Object {
	if existing := audio_engine_get_config_observer_locked(eng.raw); existing != nil {
		existing->retain()
		return existing
	}

	obs := (^NS.Object)(
		ObjC.class_createInstance(
			audio_config_observer_class(),
			size_of(Audio_Config_Observer_Ivars),
		),
	)
	if obs == nil {
		return nil
	}
	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
	ivars.engine = eng.raw
	ivars.shared = eng.shared

	ObjC.objc_setAssociatedObject(eng.raw, &audio_config_observer_key, obs, .Retain)

	NS.NotificationCenter.defaultCenter()->addObserver(
		obs,
		intrinsics.objc_find_selector("engineConfigurationDidChange:"),
		AV.AudioEngineConfigurationChangeNotification,
		eng.raw,
	)
	return obs
}

@(private = "file")
audio_engine_ensure_config_observer :: proc(eng: Audio_Engine) -> ^NS.Object {
	if eng.raw == nil {
		return nil
	}
	scoped_autoreleasepool()
	sync.mutex_lock(&audio_config_observer_mutex)
	defer sync.mutex_unlock(&audio_config_observer_mutex)
	return audio_engine_ensure_config_observer_locked(eng)
}

@(private = "file")
audio_engine_detach_config_observer_for_owner :: proc(
	raw: ^AV.AudioEngine,
	owner_id: u64,
	destroying := false,
) -> (
	deferred: bool,
) {
	if raw == nil || owner_id == 0 {
		return false
	}
	cur_tid := sync.current_thread_id()
	obs: ^NS.Object
	detach_now := false
	{
		scoped_autoreleasepool()
		sync.mutex_lock(&audio_config_observer_mutex)
		existing := audio_engine_get_config_observer_locked(raw)
		if existing != nil {
			ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(existing))
			sync.mutex_lock(&ivars.lock)
			owns := ivars.callback_owner == owner_id
			active_for_owner := audio_config_observer_has_active_owner_locked(ivars, owner_id)
			if destroying {
				for f := ivars.active_frame; f != nil; f = f.obs_prev {
					if f.owner_id == owner_id {
						f.owner_destroyed = true
					}
				}
				cancelled_any := false
				for p := ivars.pending_setters_head; p != nil; p = p.next {
					if p.owner_id == owner_id {
						p.cancelled = true
						cancelled_any = true
					}
				}
				if cancelled_any {
					sync.cond_broadcast(&ivars.cond)
				}
				// Defer release onto the target observer when destroying from inside any active
				// config-change delivery to avoid self-deallocation or cross-engine deadlocks.
				if ivars.delivery_depth > 0 &&
				   (ivars.delivery_tid == cur_tid || audio_config_active_frame != nil) {
					ivars.deferred_releases += 1
					deferred = true
				}
			} else if active_for_owner &&
			   ivars.delivery_tid != cur_tid &&
			   audio_config_active_frame == nil {
				// Suppress same-owner re-registration while this external clear drains so a
				// second notification cannot overtake the clear on delivery exit.
				for f := ivars.active_frame; f != nil; f = f.obs_prev {
					if f.owner_id == owner_id {
						f.owner_cleared = true
					}
				}
			}
			if owns {
				ivars.callback = nil
				ivars.user_data = nil
				ivars.callback_owner = 0
				ivars.callback_gen += 1
				// Keep the observer associated while a delivery or pending setter is active so
				// teardown can still discover, cancel, and drain it before detachment.
				if ivars.delivery_depth == 0 && ivars.pending_setters == 0 {
					ivars.engine = nil
					detach_now = true
				}
			}
			sync.mutex_unlock(&ivars.lock)
			if detach_now {
				existing->retain()
				ObjC.objc_setAssociatedObject(raw, &audio_config_observer_key, nil, .Assign)
				obs = existing
			} else if !deferred && active_for_owner {
				existing->retain()
				obs = existing
			}
		}
		sync.mutex_unlock(&audio_config_observer_mutex)
	}
	if obs == nil {
		return deferred
	}
	defer obs->release()

	if detach_now {
		NS.NotificationCenter.defaultCenter()->removeObserver(obs)
		return deferred
	}

	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
	if destroying || audio_config_active_frame == nil {
		// Clear `owner_id` atomically while holding `ivars.lock` right after draining, so no new
		// delivery for `owner_id` can start between exiting the wait and clearing the registration.
		// Any handoff to a different owner is preserved.
		cleared_owner := false
		sync.mutex_lock(&ivars.lock)
		for ivars.delivery_tid != cur_tid &&
		    audio_config_observer_has_active_owner_locked(ivars, owner_id) {
			sync.cond_wait(&ivars.cond, &ivars.lock)
		}
		if ivars.callback_owner == owner_id {
			ivars.callback = nil
			ivars.user_data = nil
			ivars.callback_owner = 0
			ivars.callback_gen += 1
			cleared_owner = true
		}
		sync.mutex_unlock(&ivars.lock)

		if audio_config_observer_after_owner_drain_hook != nil {
			audio_config_observer_after_owner_drain_hook(raw)
		}

		if cleared_owner {
			remove_obs := false
			sync.mutex_lock(&audio_config_observer_mutex)
			sync.mutex_lock(&ivars.lock)
			if ivars.callback == nil &&
			   ivars.delivery_depth == 0 &&
			   ivars.pending_setters == 0 &&
			   ivars.engine != nil {
				ivars.engine = nil
				if audio_engine_get_config_observer_locked(raw) == obs {
					ObjC.objc_setAssociatedObject(raw, &audio_config_observer_key, nil, .Assign)
					remove_obs = true
				}
			}
			sync.mutex_unlock(&ivars.lock)
			sync.mutex_unlock(&audio_config_observer_mutex)
			if remove_obs {
				NS.NotificationCenter.defaultCenter()->removeObserver(obs)
			}
		}
	}
	return false
}

@(private)
audio_engine_config_observer_owner_is_destroying :: proc(
	raw: ^AV.AudioEngine,
	owner_id: u64,
) -> bool {
	if raw == nil || owner_id == 0 {
		return false
	}
	scoped_autoreleasepool()
	sync.mutex_lock(&audio_config_observer_mutex)
	defer sync.mutex_unlock(&audio_config_observer_mutex)
	existing := audio_engine_get_config_observer_locked(raw)
	if existing == nil {
		return false
	}
	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(existing))
	sync.mutex_lock(&ivars.lock)
	defer sync.mutex_unlock(&ivars.lock)
	return audio_config_observer_owner_is_destroyed_locked(ivars, owner_id)
}

@(private)
audio_engine_config_observer_pending_setters :: proc(raw: ^AV.AudioEngine) -> int {
	if raw == nil {
		return 0
	}
	scoped_autoreleasepool()
	sync.mutex_lock(&audio_config_observer_mutex)
	defer sync.mutex_unlock(&audio_config_observer_mutex)
	existing := audio_engine_get_config_observer_locked(raw)
	if existing == nil {
		return 0
	}
	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(existing))
	sync.mutex_lock(&ivars.lock)
	defer sync.mutex_unlock(&ivars.lock)
	return ivars.pending_setters
}

@(private)
audio_engine_config_observer_draining_setters :: proc(raw: ^AV.AudioEngine) -> int {
	if raw == nil {
		return 0
	}
	scoped_autoreleasepool()
	sync.mutex_lock(&audio_config_observer_mutex)
	defer sync.mutex_unlock(&audio_config_observer_mutex)
	existing := audio_engine_get_config_observer_locked(raw)
	if existing == nil {
		return 0
	}
	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(existing))
	sync.mutex_lock(&ivars.lock)
	defer sync.mutex_unlock(&ivars.lock)
	return ivars.draining_setters
}

@(private)
audio_engine_config_observer_is_closing :: proc(raw: ^AV.AudioEngine) -> bool {
	if raw == nil {
		return false
	}
	scoped_autoreleasepool()
	sync.mutex_lock(&audio_config_observer_mutex)
	defer sync.mutex_unlock(&audio_config_observer_mutex)
	existing := audio_engine_get_config_observer_locked(raw)
	if existing == nil {
		return false
	}
	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(existing))
	sync.mutex_lock(&ivars.lock)
	defer sync.mutex_unlock(&ivars.lock)
	return ivars.closing
}

@(private)
audio_engine_config_observer_delivery_depth :: proc(raw: ^AV.AudioEngine) -> int {
	if raw == nil {
		return 0
	}
	scoped_autoreleasepool()
	sync.mutex_lock(&audio_config_observer_mutex)
	defer sync.mutex_unlock(&audio_config_observer_mutex)
	existing := audio_engine_get_config_observer_locked(raw)
	if existing == nil {
		return 0
	}
	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(existing))
	sync.mutex_lock(&ivars.lock)
	defer sync.mutex_unlock(&ivars.lock)
	return ivars.delivery_depth
}

@(private)
audio_engine_config_observer_has_callback :: proc(raw: ^AV.AudioEngine) -> bool {
	if raw == nil {
		return false
	}
	scoped_autoreleasepool()
	sync.mutex_lock(&audio_config_observer_mutex)
	defer sync.mutex_unlock(&audio_config_observer_mutex)
	existing := audio_engine_get_config_observer_locked(raw)
	if existing == nil {
		return false
	}
	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(existing))
	sync.mutex_lock(&ivars.lock)
	defer sync.mutex_unlock(&ivars.lock)
	return ivars.callback != nil
}

@(private)
audio_engine_config_observer_lock_state :: proc(raw: ^AV.AudioEngine) -> ^NS.Object {
	obs := audio_engine_retain_config_observer(raw)
	if obs == nil {
		return nil
	}
	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
	sync.mutex_lock(&ivars.state_lock)
	return obs
}

@(private)
audio_engine_config_observer_unlock_state :: proc(obs: ^NS.Object) {
	if obs == nil {
		return
	}
	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
	sync.mutex_unlock(&ivars.state_lock)
	obs->release()
}

// Invokes the observer selector directly without an autoreleased NSNotification retaining `raw`
// on the caller thread, so deallocation-thread tests do not race with caller pool draining.
@(private)
audio_engine_config_observer_deliver_for_test :: proc(raw: ^AV.AudioEngine) {
	obs := audio_engine_retain_config_observer(raw)
	if obs == nil {
		return
	}
	defer obs->release()
	intrinsics.objc_send(nil, obs, "engineConfigurationDidChange:", (^NS.Notification)(nil))
}

@(private = "file")
audio_engine_detach_config_observer :: proc(
	raw: ^AV.AudioEngine,
	destroying := false,
) -> (
	deferred: bool,
) {
	if raw == nil {
		return false
	}
	cur_tid := sync.current_thread_id()
	obs: ^NS.Object
	detach_now := false
	{
		scoped_autoreleasepool()
		sync.mutex_lock(&audio_config_observer_mutex)
		obs = audio_engine_get_config_observer_locked(raw)
		if obs != nil {
			ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
			sync.mutex_lock(&ivars.lock)
			ivars.closing = true
			ivars.engine = nil
			ivars.callback = nil
			ivars.user_data = nil
			ivars.callback_owner = 0
			ivars.callback_gen += 1
			if ivars.pending_setters > 0 {
				sync.cond_broadcast(&ivars.cond)
			}
			// Keep the observer associated while a delivery is active so same-thread
			// callback re-registration sees `closing` and cannot attach a fresh observer.
			detach_now = ivars.delivery_depth == 0
			// Defer stop/release onto the target observer when destroying from inside any active
			// config-change delivery to avoid self-deallocation or cross-engine deadlocks.
			if destroying &&
			   ivars.delivery_depth > 0 &&
			   (ivars.delivery_tid == cur_tid || audio_config_active_frame != nil) {
				ivars.deferred_releases += 1
				ivars.deferred_stop = true
				deferred = true
			}
			sync.mutex_unlock(&ivars.lock)
			obs->retain()
			if detach_now {
				ObjC.objc_setAssociatedObject(raw, &audio_config_observer_key, nil, .Assign)
			}
		}
		sync.mutex_unlock(&audio_config_observer_mutex)
	}
	if obs == nil {
		return false
	}
	defer obs->release()

	NS.NotificationCenter.defaultCenter()->removeObserver(obs)

	ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(obs))
	sync.mutex_lock(&ivars.state_lock)
	ivars.want_active = false
	sync.mutex_unlock(&ivars.state_lock)

	if detach_now || deferred {
		return deferred
	}

	sync.mutex_lock(&ivars.lock)
	for ivars.delivery_depth > 0 && ivars.delivery_tid != cur_tid {
		sync.cond_wait(&ivars.cond, &ivars.lock)
	}
	sync.mutex_unlock(&ivars.lock)
	return false
}

@(private = "file")
audio_config_observer_class :: proc "c" () -> ObjC.Class {
	on_config_change :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, notification: ^NS.Notification) {
		_ = cmd
		_ = notification
		context = runtime.default_context()
		scoped_autoreleasepool()

		obs_obj := (^NS.Object)(self)
		obs_obj->retain()
		defer obs_obj->release()

		frame: Audio_Config_Active_Frame
		ivars := (^Audio_Config_Observer_Ivars)(ObjC.object_getIndexedIvars(self))
		cur_tid := sync.current_thread_id()
		sync.mutex_lock(&ivars.lock)
		// Serialize delivery per observer across threads while permitting same-thread reentrancy.
		for ivars.delivery_depth > 0 && ivars.delivery_tid != cur_tid {
			sync.cond_wait(&ivars.cond, &ivars.lock)
		}
		eng_raw := ivars.engine
		if eng_raw == nil {
			sync.mutex_unlock(&ivars.lock)
			return
		}
		shared := ivars.shared
		owner_id := ivars.callback_owner
		cb_gen := ivars.callback_gen
		cb := ivars.callback
		ud := ivars.user_data
		cb_ctx := ivars.ctx
		frame = Audio_Config_Active_Frame {
			engine   = eng_raw,
			owner_id = owner_id,
			prev     = audio_config_active_frame,
			obs_prev = ivars.active_frame,
		}
		ivars.delivery_tid = cur_tid
		ivars.delivery_depth += 1
		ivars.active_frame = &frame
		eng_raw->retain()
		sync.mutex_unlock(&ivars.lock)

		audio_config_active_frame = &frame
		defer {
			audio_config_active_frame = frame.prev
			remove_obs := false
			def_releases := 0
			def_stop := false
			outermost := false
			// Detach and drain deferred teardowns atomically with decrementing delivery_depth
			// so no cross-engine destroy can enqueue a deferred release after drain.
			sync.mutex_lock(&audio_config_observer_mutex)
			sync.mutex_lock(&ivars.lock)
			if ivars.delivery_depth == 1 {
				outermost = true
				if ivars.closing ||
				   (shared && ivars.callback == nil && ivars.pending_setters == 0) {
					ivars.engine = nil
					if audio_engine_get_config_observer_locked(eng_raw) == obs_obj {
						ObjC.objc_setAssociatedObject(
							eng_raw,
							&audio_config_observer_key,
							nil,
							.Assign,
						)
						remove_obs = true
					}
				}
				def_releases = ivars.deferred_releases
				def_stop = ivars.deferred_stop
				ivars.deferred_releases = 0
				ivars.deferred_stop = false
			}
			ivars.active_frame = frame.obs_prev
			ivars.delivery_depth -= 1
			if ivars.delivery_depth == 0 {
				ivars.delivery_tid = 0
			}
			sync.mutex_unlock(&ivars.lock)
			sync.mutex_unlock(&audio_config_observer_mutex)

			if audio_config_observer_before_release_hook != nil {
				audio_config_observer_before_release_hook(eng_raw)
			}

			if def_releases > 0 {
				for _ in 0 ..< def_releases {
					eng_raw->release()
				}
				work :=
					audio_engine_async_stop_and_release if def_stop else audio_engine_async_release
				CF.dispatch_async_f(CF.dispatch_get_global_queue(0, 0), eng_raw, work)
			} else if outermost {
				// Always release the outermost delivery retain off the notification queue so a
				// concurrent audio_engine_destroy cannot leave this handler to run dealloc.
				CF.dispatch_async_f(
					CF.dispatch_get_global_queue(0, 0),
					eng_raw,
					audio_engine_async_release,
				)
			} else {
				eng_raw->release()
			}

			sync.mutex_lock(&ivars.lock)
			sync.cond_broadcast(&ivars.cond)
			sync.mutex_unlock(&ivars.lock)
			if remove_obs {
				NS.NotificationCenter.defaultCenter()->removeObserver(obs_obj)
			}
		}

		restarted := false
		if !shared {
			sync.mutex_lock(&ivars.state_lock)
			if ivars.want_active &&
			   !eng_raw->isInManualRenderingMode() &&
			   !eng_raw->isRunning() &&
			   audio_engine_can_start_live(eng_raw) {
				eng_raw->prepare()
				ok, err := eng_raw->startAndReturnError()
				restarted = ok && err == nil
			}
			sync.mutex_unlock(&ivars.state_lock)
		}

		if cb != nil {
			// Delivery commits when revalidation succeeds under `ivars.lock`. Normal callers
			// block on `delivery_depth` until `cb` returns; cross-callback teardown does not wait
			// to avoid AB-BA deadlocks (see audio_engine_destroy).
			sync.mutex_lock(&ivars.lock)
			valid :=
				!ivars.closing &&
				!frame.owner_destroyed &&
				!frame.owner_cleared &&
				ivars.callback_gen == cb_gen
			sync.mutex_unlock(&ivars.lock)
			if valid {
				context = callback_context_resolve(cb_ctx)
				cb(
					Audio_Engine{raw = eng_raw, shared = shared, owner_id = owner_id},
					restarted,
					ud,
				)
			}
		}
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&audio_config_class_mutex)
	defer sync.mutex_unlock(&audio_config_class_mutex)

	cls := ObjC.objc_lookUpClass("SkadiAudioConfigObserver")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiAudioConfigObserver",
			0,
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("engineConfigurationDidChange:"),
			auto_cast on_config_change,
			"v@:@",
		)
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}
