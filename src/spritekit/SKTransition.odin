#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import NS "vendor:darwin/AppKit"

TransitionDirection :: enum NS.Integer {
	Up    = 0,
	Down  = 1,
	Right = 2,
	Left  = 3,
}

@(objc_class = "SKTransition", objc_superclass = NS.Object)
Transition :: struct {
	using _: NS.Object,
	using _: NS.Copying,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Transition, objc_selector = "crossFadeWithDuration:", objc_name = "crossFadeWithDuration", objc_is_class_method = true)
	Transition_crossFadeWithDuration :: proc(sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "fadeWithDuration:", objc_name = "fadeWithDuration", objc_is_class_method = true)
	Transition_fadeWithDuration :: proc(sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "fadeWithColor:duration:", objc_name = "fadeWithColor", objc_is_class_method = true)
	Transition_fadeWithColor :: proc(color: ^Color, sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "flipHorizontalWithDuration:", objc_name = "flipHorizontalWithDuration", objc_is_class_method = true)
	Transition_flipHorizontalWithDuration :: proc(sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "flipVerticalWithDuration:", objc_name = "flipVerticalWithDuration", objc_is_class_method = true)
	Transition_flipVerticalWithDuration :: proc(sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "revealWithDirection:duration:", objc_name = "revealWithDirection", objc_is_class_method = true)
	Transition_revealWithDirection :: proc(direction: TransitionDirection, sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "moveInWithDirection:duration:", objc_name = "moveInWithDirection", objc_is_class_method = true)
	Transition_moveInWithDirection :: proc(direction: TransitionDirection, sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "pushWithDirection:duration:", objc_name = "pushWithDirection", objc_is_class_method = true)
	Transition_pushWithDirection :: proc(direction: TransitionDirection, sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "doorsOpenHorizontalWithDuration:", objc_name = "doorsOpenHorizontalWithDuration", objc_is_class_method = true)
	Transition_doorsOpenHorizontalWithDuration :: proc(sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "doorsOpenVerticalWithDuration:", objc_name = "doorsOpenVerticalWithDuration", objc_is_class_method = true)
	Transition_doorsOpenVerticalWithDuration :: proc(sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "doorsCloseHorizontalWithDuration:", objc_name = "doorsCloseHorizontalWithDuration", objc_is_class_method = true)
	Transition_doorsCloseHorizontalWithDuration :: proc(sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "doorsCloseVerticalWithDuration:", objc_name = "doorsCloseVerticalWithDuration", objc_is_class_method = true)
	Transition_doorsCloseVerticalWithDuration :: proc(sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "doorwayWithDuration:", objc_name = "doorwayWithDuration", objc_is_class_method = true)
	Transition_doorwayWithDuration :: proc(sec: NS.TimeInterval) -> ^Transition ---

	@(objc_type = Transition, objc_selector = "pausesIncomingScene", objc_name = "pausesIncomingScene")
	Transition_pausesIncomingScene :: proc(self: ^Transition) -> bool ---

	@(objc_type = Transition, objc_selector = "setPausesIncomingScene:", objc_name = "setPausesIncomingScene")
	Transition_setPausesIncomingScene :: proc(self: ^Transition, pausesIncomingScene: bool) ---

	@(objc_type = Transition, objc_selector = "pausesOutgoingScene", objc_name = "pausesOutgoingScene")
	Transition_pausesOutgoingScene :: proc(self: ^Transition) -> bool ---

	@(objc_type = Transition, objc_selector = "setPausesOutgoingScene:", objc_name = "setPausesOutgoingScene")
	Transition_setPausesOutgoingScene :: proc(self: ^Transition, pausesOutgoingScene: bool) ---
}
