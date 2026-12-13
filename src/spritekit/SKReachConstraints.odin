#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKReachConstraints", objc_superclass = NS.Object)
ReachConstraints :: struct {
	using _: NS.Object,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = ReachConstraints, objc_selector = "initWithLowerAngleLimit:upperAngleLimit:", objc_name = "initWithLowerAngleLimit")
	ReachConstraints_initWithLowerAngleLimit :: proc(self: ^ReachConstraints, lowerAngleLimit: CG.Float, upperAngleLimit: CG.Float) -> instancetype ---

	@(objc_type = ReachConstraints, objc_selector = "lowerAngleLimit", objc_name = "lowerAngleLimit")
	ReachConstraints_lowerAngleLimit :: proc(self: ^ReachConstraints) -> CG.Float ---

	@(objc_type = ReachConstraints, objc_selector = "setLowerAngleLimit:", objc_name = "setLowerAngleLimit")
	ReachConstraints_setLowerAngleLimit :: proc(self: ^ReachConstraints, lower: CG.Float) ---

	@(objc_type = ReachConstraints, objc_selector = "upperAngleLimit", objc_name = "upperAngleLimit")
	ReachConstraints_upperAngleLimit :: proc(self: ^ReachConstraints) -> CG.Float ---

	@(objc_type = ReachConstraints, objc_selector = "setUpperAngleLimit:", objc_name = "setUpperAngleLimit")
	ReachConstraints_setUpperAngleLimit :: proc(self: ^ReachConstraints, upper: CG.Float) ---
}
