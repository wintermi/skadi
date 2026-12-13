#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKRange", objc_superclass = NS.Object)
Range :: struct {
	using _: NS.Object,
	using _: NS.SecureCoding,
	using _: NS.Copying,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Range, objc_selector = "initWithLowerLimit:upperLimit:", objc_name = "initWithLowerLimit")
	Range_initWithLowerLimit :: proc(self: ^Range, lower: CG.Float, upper: CG.Float) -> instancetype ---

	@(objc_type = Range, objc_selector = "rangeWithLowerLimit:upperLimit:", objc_name = "rangeWithLowerLimit_upperLimit", objc_is_class_method = true)
	Range_rangeWithLowerLimit_upperLimit :: proc(lower: CG.Float, upper: CG.Float) -> instancetype ---

	@(objc_type = Range, objc_selector = "rangeWithLowerLimit:", objc_name = "rangeWithLowerLimit_", objc_is_class_method = true)
	Range_rangeWithLowerLimit_ :: proc(lower: CG.Float) -> instancetype ---

	@(objc_type = Range, objc_selector = "rangeWithUpperLimit:", objc_name = "rangeWithUpperLimit", objc_is_class_method = true)
	Range_rangeWithUpperLimit :: proc(upper: CG.Float) -> instancetype ---

	@(objc_type = Range, objc_selector = "rangeWithConstantValue:", objc_name = "rangeWithConstantValue", objc_is_class_method = true)
	Range_rangeWithConstantValue :: proc(value: CG.Float) -> instancetype ---

	@(objc_type = Range, objc_selector = "rangeWithValue:variance:", objc_name = "rangeWithValue", objc_is_class_method = true)
	Range_rangeWithValue :: proc(value: CG.Float, variance: CG.Float) -> instancetype ---

	@(objc_type = Range, objc_selector = "rangeWithNoLimits", objc_name = "rangeWithNoLimits", objc_is_class_method = true)
	Range_rangeWithNoLimits :: proc() -> instancetype ---

	@(objc_type = Range, objc_selector = "lowerLimit", objc_name = "lowerLimit")
	Range_lowerLimit :: proc(self: ^Range) -> CG.Float ---

	@(objc_type = Range, objc_selector = "setLowerLimit:", objc_name = "setLowerLimit")
	Range_setLowerLimit :: proc(self: ^Range, lower: CG.Float) ---

	@(objc_type = Range, objc_selector = "upperLimit", objc_name = "upperLimit")
	Range_upperLimit :: proc(self: ^Range) -> CG.Float ---

	@(objc_type = Range, objc_selector = "setUpperLimit:", objc_name = "setUpperLimit")
	Range_setUpperLimit :: proc(self: ^Range, upper: CG.Float) ---
}

@(objc_type = Range, objc_name = "rangeWithLowerLimit", objc_is_class_method = true)
Range_rangeWithLowerLimit :: proc {
	Range_rangeWithLowerLimit_upperLimit,
	Range_rangeWithLowerLimit_,
}

@(objc_class = "SKConstraint", objc_superclass = NS.Object)
Constraint :: struct {
	using _: NS.Object,
	using _: NS.SecureCoding,
	using _: NS.Copying,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Constraint, objc_selector = "enabled", objc_name = "enabled")
	Constraint_enabled :: proc(self: ^Constraint) -> bool ---

	@(objc_type = Constraint, objc_selector = "setEnabled:", objc_name = "setEnabled")
	Constraint_setEnabled :: proc(self: ^Constraint, enabled: bool) ---

	@(objc_type = Constraint, objc_selector = "referenceNode", objc_name = "referenceNode")
	Constraint_referenceNode :: proc(self: ^Constraint) -> ^Node ---

	@(objc_type = Constraint, objc_selector = "setReferenceNode:", objc_name = "setReferenceNode")
	Constraint_setReferenceNode :: proc(self: ^Constraint, node: ^Node) ---

	@(objc_type = Constraint, objc_selector = "positionX:", objc_name = "positionX_", objc_is_class_method = true)
	Constraint_positionX_ :: proc(range: ^Range) -> instancetype ---

	@(objc_type = Constraint, objc_selector = "positionY:", objc_name = "positionY", objc_is_class_method = true)
	Constraint_positionY :: proc(range: ^Range) -> instancetype ---

	@(objc_type = Constraint, objc_selector = "positionX:Y:", objc_name = "positionX_Y", objc_is_class_method = true)
	Constraint_positionX_Y :: proc(xRange: ^Range, yRange: ^Range) -> instancetype ---

	@(objc_type = Constraint, objc_selector = "distance:toNode:", objc_name = "distance_toNode", objc_is_class_method = true)
	Constraint_distance_toNode :: proc(range: ^Range, node: ^Node) -> instancetype ---

	@(objc_type = Constraint, objc_selector = "distance:toPoint:", objc_name = "distance_toPoint", objc_is_class_method = true)
	Constraint_distance_toPoint :: proc(range: ^Range, point: CG.Point) -> instancetype ---

	@(objc_type = Constraint, objc_selector = "distance:toPoint:inNode:", objc_name = "distance_toPoint_inNode", objc_is_class_method = true)
	Constraint_distance_toPoint_inNode :: proc(range: ^Range, point: CG.Point, node: ^Node) -> instancetype ---

	@(objc_type = Constraint, objc_selector = "zRotation:", objc_name = "zRotation", objc_is_class_method = true)
	Constraint_zRotation :: proc(zRange: ^Range) -> instancetype ---

	@(objc_type = Constraint, objc_selector = "orientToNode:offset:", objc_name = "orientToNode", objc_is_class_method = true)
	Constraint_orientToNode :: proc(node: ^Node, radians: ^Range) -> instancetype ---

	@(objc_type = Constraint, objc_selector = "orientToPoint:offset:", objc_name = "orientToPoint_offset", objc_is_class_method = true)
	Constraint_orientToPoint_offset :: proc(point: CG.Point, radians: ^Range) -> instancetype ---

	@(objc_type = Constraint, objc_selector = "orientToPoint:inNode:offset:", objc_name = "orientToPoint_inNode_offset", objc_is_class_method = true)
	Constraint_orientToPoint_inNode_offset :: proc(point: CG.Point, node: ^Node, radians: ^Range) -> instancetype ---
}

@(objc_type = Constraint, objc_name = "positionX", objc_is_class_method = true)
Constraint_positionX :: proc {
	Constraint_positionX_,
	Constraint_positionX_Y,
}

@(objc_type = Constraint, objc_name = "distance", objc_is_class_method = true)
Constraint_distance :: proc {
	Constraint_distance_toNode,
	Constraint_distance_toPoint,
	Constraint_distance_toPoint_inNode,
}

@(objc_type = Constraint, objc_name = "orientToPoint", objc_is_class_method = true)
Constraint_orientToPoint :: proc {
	Constraint_orientToPoint_offset,
	Constraint_orientToPoint_inNode_offset,
}
