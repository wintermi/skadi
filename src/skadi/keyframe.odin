#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Interpolation_Mode :: SK.InterpolationMode
Repeat_Mode :: SK.RepeatMode

Keyframe_Sequence :: struct {
	raw: ^SK.KeyframeSequence,
}

keyframe_sequence_create :: proc(capacity: int = 0) -> Keyframe_Sequence {
	cap := capacity if capacity > 0 else 0
	raw := SK.KeyframeSequence.alloc()->initWithCapacity(NS.UInteger(cap))
	return Keyframe_Sequence{raw = raw}
}

keyframe_sequence_retain :: proc(seq: Keyframe_Sequence) -> Keyframe_Sequence {
	if seq.raw != nil {
		seq.raw->retain()
	}
	return seq
}

keyframe_sequence_destroy :: proc(seq: ^Keyframe_Sequence) {
	if seq != nil && seq.raw != nil {
		seq.raw->release()
		seq.raw = nil
	}
}

keyframe_sequence_count :: proc(seq: Keyframe_Sequence) -> int {
	if seq.raw == nil {
		return 0
	}
	return int(seq.raw->count())
}

// No-op if the sequence already holds non-float keyframes (mixing types crashes SpriteKit).
keyframe_sequence_add_float :: proc(seq: Keyframe_Sequence, value: f64, time: f64) {
	if seq.raw == nil {
		return
	}
	scoped_autoreleasepool()
	if seq.raw->count() > 0 {
		first := seq.raw->getKeyframeValueForIndex(0)
		if first != nil && !(^NS.Object)(first)->isKindOfClass(NS.Number.class()) {
			return
		}
	}
	num := NS.Number.numberWithDouble(value)
	seq.raw->addKeyframeValue((SK.id)(num), CG.Float(time))
}

keyframe_sequence_sample_float :: proc(seq: Keyframe_Sequence, time: f64) -> (val: f64, ok: bool) {
	if seq.raw == nil || seq.raw->count() == 0 {
		return 0, false
	}
	scoped_autoreleasepool()
	raw := seq.raw->sampleAtTime(CG.Float(time))
	if raw == nil || !(^NS.Object)(raw)->isKindOfClass(NS.Number.class()) {
		return 0, false
	}
	return f64((^NS.Number)(raw)->doubleValue()), true
}

// No-op if the sequence already holds non-color keyframes (mixing types crashes SpriteKit).
keyframe_sequence_add_color :: proc(seq: Keyframe_Sequence, color: Color, time: f64) {
	if seq.raw == nil {
		return
	}
	scoped_autoreleasepool()
	if seq.raw->count() > 0 {
		first := seq.raw->getKeyframeValueForIndex(0)
		if first != nil && !(^NS.Object)(first)->isKindOfClass(NS.Color.class()) {
			return
		}
	}
	seq.raw->addKeyframeValue((SK.id)(color_to_ns(color)), CG.Float(time))
}

keyframe_sequence_sample_color :: proc(
	seq: Keyframe_Sequence,
	time: f64,
) -> (
	color: Color,
	ok: bool,
) {
	if seq.raw == nil || seq.raw->count() == 0 {
		return COLOR_CLEAR, false
	}
	scoped_autoreleasepool()
	raw := seq.raw->sampleAtTime(CG.Float(time))
	if raw == nil || !(^NS.Object)(raw)->isKindOfClass(NS.Color.class()) {
		return COLOR_CLEAR, false
	}
	return color_from_ns((^SK.Color)(raw)), true
}

keyframe_sequence_set_interpolation :: proc(seq: Keyframe_Sequence, mode: Interpolation_Mode) {
	if seq.raw == nil {
		return
	}
	seq.raw->setInterpolationMode(mode)
}

keyframe_sequence_set_repeat :: proc(seq: Keyframe_Sequence, mode: Repeat_Mode) {
	if seq.raw == nil {
		return
	}
	seq.raw->setRepeatMode(mode)
}
