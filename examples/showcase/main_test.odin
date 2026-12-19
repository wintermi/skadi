#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:testing"
import "skadi:skadi"
import AV "vendor:darwin/AVFoundation"
import NS "vendor:darwin/AppKit"

@(test)
test_showcase_audio_config_change_retries_after_failed_startup :: proc(t: ^testing.T) {
	skadi.scoped_autoreleasepool()

	eng, eng_ok := skadi.audio_engine_create()
	testing.expect(t, eng_ok)
	defer skadi.audio_engine_destroy(&eng)
	testing.expect(t, skadi.audio_engine_enable_offline(eng, 48000, 2, 512))

	d := Showcase {
		audio_eng   = eng,
		audio_muted = true,
	}

	// Without a stream, a route notification must not start the engine or mark audio ready.
	on_audio_config_change(eng, false, &d)
	testing.expect_value(t, d.route_changes, 1)
	testing.expect(t, !d.audio_ready)
	testing.expect(t, !skadi.audio_engine_is_running(eng))

	// With a stream attached but startup having previously failed (engine stopped, audio_ready
	// false), a route notification must retry audio_engine_start and mark audio ready.
	stream, sok := skadi.audio_stream_create(eng, render_audio, &d, 48000.0)
	testing.expect(t, sok)
	defer skadi.audio_stream_destroy(&stream, eng)
	d.audio_stream = stream

	on_audio_config_change(eng, false, &d)
	testing.expect_value(t, d.route_changes, 2)
	testing.expect(t, d.audio_ready)
	testing.expect(t, skadi.audio_engine_is_running(eng))
}

@(test)
test_showcase_start_audio_registers_callback_before_start_and_preserves_newer_route_state :: proc(
	t: ^testing.T,
) {
	skadi.scoped_autoreleasepool()

	eng, eng_ok := skadi.audio_engine_create()
	testing.expect(t, eng_ok)
	defer skadi.audio_engine_destroy(&eng)
	testing.expect(t, skadi.audio_engine_enable_offline(eng, 48000, 2, 512))

	d := Showcase {
		audio_eng   = eng,
		audio_muted = true,
	}
	stream, sok := skadi.audio_stream_create(eng, render_audio, &d, 48000.0)
	testing.expect(t, sok)
	defer skadi.audio_stream_destroy(&stream, eng)
	d.audio_stream = stream

	// If initial start fails and a route notification arrives before showcase_start_audio
	// finishes, the callback must already be registered to retry startup, and the stale false
	// return from initial start must not overwrite the newer ready=true callback state.
	showcase_start_audio(&d, eng, proc(e: skadi.Audio_Engine) -> bool {
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			e.raw,
		)
		return false
	})
	testing.expect_value(t, d.route_changes, 1)
	testing.expect(t, d.audio_ready)
	testing.expect(t, skadi.audio_engine_is_running(eng))

	// Conversely, if a route callback marks audio unavailable before a stale true startup return
	// acquires route_lock, the stale true must not overwrite ready=false.
	skadi.audio_engine_stop(eng)
	d.route_changes = 0
	d.audio_ready = false
	d.audio_stream = nil // Forces callback to compute ready=false.
	showcase_start_audio(&d, eng, proc(e: skadi.Audio_Engine) -> bool {
		NS.NotificationCenter.defaultCenter()->postNotificationName(
			AV.AudioEngineConfigurationChangeNotification,
			e.raw,
		)
		return true
	})
	testing.expect_value(t, d.route_changes, 1)
	testing.expect(t, !d.audio_ready)
}
