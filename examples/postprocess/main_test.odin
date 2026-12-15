#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:math"
import "core:testing"
import "skadi:skadi"

@(test)
test_postprocess_update_lighting_handles_nil_and_valid_lighting :: proc(t: ^testing.T) {
	skadi.scoped_autoreleasepool()

	drawable := skadi.Size{1920, 1080}
	fit, fit_ok := skadi.canvas_fit({SCENE_W, SCENE_H}, drawable)
	testing.expect(t, fit_ok)

	// Failed lighting initialization leaves demo.lighting == nil; update must safely no-op.
	nil_demo := Post_Demo {
		time = 1.0,
	}
	update_lighting(&nil_demo, drawable, fit)

	// Valid lighting updates light_height and populates all orbiting lights cleanly.
	lcfg := skadi.LIGHTING_2D_DEFAULT_CONFIG
	lighting, ok := skadi.lighting_2d_create(lcfg)
	testing.expect(t, ok)
	defer skadi.lighting_2d_destroy(&lighting)

	valid_demo := Post_Demo {
		lighting = lighting,
		time     = 1.5,
	}
	update_lighting(&valid_demo, drawable, fit)
	testing.expect(t, math.abs(lighting.config.light_height - f32(90.0 * fit.scale)) < 1e-3)
	testing.expect_value(t, lighting.count, LIGHT_COUNT)
}
