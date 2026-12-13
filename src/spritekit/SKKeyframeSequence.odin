#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

InterpolationMode :: enum NS.Integer {
	Linear = 1,
	Spline = 2,
	Step   = 3,
}

RepeatMode :: enum NS.Integer {
	Clamp = 1,
	Loop  = 2,
}

@(objc_class = "SKKeyframeSequence", objc_superclass = NS.Object)
KeyframeSequence :: struct {
	using _: NS.Object,
	using _: NS.SecureCoding,
	using _: NS.Copying,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = KeyframeSequence, objc_selector = "initWithKeyframeValues:times:", objc_name = "initWithKeyframeValues")
	KeyframeSequence_initWithKeyframeValues :: proc(self: ^KeyframeSequence, values: ^NS.Array, times: ^NS.Array) -> instancetype ---

	@(objc_type = KeyframeSequence, objc_selector = "initWithCapacity:", objc_name = "initWithCapacity")
	KeyframeSequence_initWithCapacity :: proc(self: ^KeyframeSequence, numItems: NS.UInteger) -> instancetype ---

	@(objc_type = KeyframeSequence, objc_selector = "count", objc_name = "count")
	KeyframeSequence_count :: proc(self: ^KeyframeSequence) -> NS.UInteger ---

	@(objc_type = KeyframeSequence, objc_selector = "addKeyframeValue:time:", objc_name = "addKeyframeValue")
	KeyframeSequence_addKeyframeValue :: proc(self: ^KeyframeSequence, value: id, time: CG.Float) ---

	@(objc_type = KeyframeSequence, objc_selector = "removeLastKeyframe", objc_name = "removeLastKeyframe")
	KeyframeSequence_removeLastKeyframe :: proc(self: ^KeyframeSequence) ---

	@(objc_type = KeyframeSequence, objc_selector = "removeKeyframeAtIndex:", objc_name = "removeKeyframeAtIndex")
	KeyframeSequence_removeKeyframeAtIndex :: proc(self: ^KeyframeSequence, index: NS.UInteger) ---

	@(objc_type = KeyframeSequence, objc_selector = "setKeyframeValue:forIndex:", objc_name = "setKeyframeValue_forIndex")
	KeyframeSequence_setKeyframeValue_forIndex :: proc(self: ^KeyframeSequence, value: id, index: NS.UInteger) ---

	@(objc_type = KeyframeSequence, objc_selector = "setKeyframeTime:forIndex:", objc_name = "setKeyframeTime")
	KeyframeSequence_setKeyframeTime :: proc(self: ^KeyframeSequence, time: CG.Float, index: NS.UInteger) ---

	@(objc_type = KeyframeSequence, objc_selector = "setKeyframeValue:time:forIndex:", objc_name = "setKeyframeValue_time_forIndex")
	KeyframeSequence_setKeyframeValue_time_forIndex :: proc(self: ^KeyframeSequence, value: id, time: CG.Float, index: NS.UInteger) ---

	@(objc_type = KeyframeSequence, objc_selector = "getKeyframeValueForIndex:", objc_name = "getKeyframeValueForIndex")
	KeyframeSequence_getKeyframeValueForIndex :: proc(self: ^KeyframeSequence, index: NS.UInteger) -> id ---

	@(objc_type = KeyframeSequence, objc_selector = "getKeyframeTimeForIndex:", objc_name = "getKeyframeTimeForIndex")
	KeyframeSequence_getKeyframeTimeForIndex :: proc(self: ^KeyframeSequence, index: NS.UInteger) -> CG.Float ---

	@(objc_type = KeyframeSequence, objc_selector = "sampleAtTime:", objc_name = "sampleAtTime")
	KeyframeSequence_sampleAtTime :: proc(self: ^KeyframeSequence, time: CG.Float) -> id ---

	@(objc_type = KeyframeSequence, objc_selector = "interpolationMode", objc_name = "interpolationMode")
	KeyframeSequence_interpolationMode :: proc(self: ^KeyframeSequence) -> InterpolationMode ---

	@(objc_type = KeyframeSequence, objc_selector = "setInterpolationMode:", objc_name = "setInterpolationMode")
	KeyframeSequence_setInterpolationMode :: proc(self: ^KeyframeSequence, interpolationMode: InterpolationMode) ---

	@(objc_type = KeyframeSequence, objc_selector = "repeatMode", objc_name = "repeatMode")
	KeyframeSequence_repeatMode :: proc(self: ^KeyframeSequence) -> RepeatMode ---

	@(objc_type = KeyframeSequence, objc_selector = "setRepeatMode:", objc_name = "setRepeatMode")
	KeyframeSequence_setRepeatMode :: proc(self: ^KeyframeSequence, repeatMode: RepeatMode) ---
}

@(objc_type = KeyframeSequence, objc_name = "setKeyframeValue")
KeyframeSequence_setKeyframeValue :: proc {
	KeyframeSequence_setKeyframeValue_forIndex,
	KeyframeSequence_setKeyframeValue_time_forIndex,
}
