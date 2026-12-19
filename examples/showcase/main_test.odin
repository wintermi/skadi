#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:testing"
import "skadi:skadi"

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
