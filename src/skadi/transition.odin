#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import NS "vendor:darwin/AppKit"

import SK "../spritekit"

// Autoreleased handle to an SKTransition.
Transition :: struct {
	raw: ^SK.Transition,
}

transition_retain :: proc(t: Transition) -> Transition {
	if t.raw != nil {
		t.raw->retain()
	}
	return t
}

transition_destroy :: proc(t: ^Transition) {
	if t != nil && t.raw != nil {
		t.raw->release()
		t.raw = nil
	}
}

transition_cross_fade :: proc(duration: f64) -> Transition {
	return Transition{raw = SK.Transition.crossFadeWithDuration(NS.TimeInterval(duration))}
}

transition_fade :: proc(duration: f64) -> Transition {
	return Transition{raw = SK.Transition.fadeWithDuration(NS.TimeInterval(duration))}
}

transition_fade_color :: proc(color: Color, duration: f64) -> Transition {
	return Transition {
		raw = SK.Transition.fadeWithColor(color_to_ns(color), NS.TimeInterval(duration)),
	}
}

transition_flip_horizontal :: proc(duration: f64) -> Transition {
	return Transition{raw = SK.Transition.flipHorizontalWithDuration(NS.TimeInterval(duration))}
}

transition_flip_vertical :: proc(duration: f64) -> Transition {
	return Transition{raw = SK.Transition.flipVerticalWithDuration(NS.TimeInterval(duration))}
}

transition_reveal :: proc(direction: Transition_Direction, duration: f64) -> Transition {
	return Transition {
		raw = SK.Transition.revealWithDirection(direction, NS.TimeInterval(duration)),
	}
}

transition_move_in :: proc(direction: Transition_Direction, duration: f64) -> Transition {
	return Transition {
		raw = SK.Transition.moveInWithDirection(direction, NS.TimeInterval(duration)),
	}
}

transition_push :: proc(direction: Transition_Direction, duration: f64) -> Transition {
	return Transition{raw = SK.Transition.pushWithDirection(direction, NS.TimeInterval(duration))}
}

transition_doors_open_horizontal :: proc(duration: f64) -> Transition {
	return Transition {
		raw = SK.Transition.doorsOpenHorizontalWithDuration(NS.TimeInterval(duration)),
	}
}

transition_doors_open_vertical :: proc(duration: f64) -> Transition {
	return Transition{raw = SK.Transition.doorsOpenVerticalWithDuration(NS.TimeInterval(duration))}
}

transition_doorway :: proc(duration: f64) -> Transition {
	return Transition{raw = SK.Transition.doorwayWithDuration(NS.TimeInterval(duration))}
}

transition_set_pauses_incoming :: proc(t: Transition, pauses: bool) {
	if t.raw == nil {
		return
	}
	t.raw->setPausesIncomingScene(pauses)
}

transition_set_pauses_outgoing :: proc(t: Transition, pauses: bool) {
	if t.raw == nil {
		return
	}
	t.raw->setPausesOutgoingScene(pauses)
}
