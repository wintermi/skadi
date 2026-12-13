#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import SK "../spritekit"
import CG "core:sys/darwin/CoreGraphics"

Shape :: struct {
	using node: Node,
}

shape_raw :: proc(s: Shape) -> ^SK.ShapeNode {
	return (^SK.ShapeNode)(s.raw)
}

shape_create_circle :: proc(radius: f64) -> Shape {
	scoped_autoreleasepool()
	raw := SK.ShapeNode.shapeNodeWithCircleOfRadius(CG.Float(radius))
	if raw != nil {
		raw->retain()
	}
	return Shape{node = Node{raw = raw}}
}

shape_create_rect :: proc(size: Size, corner_radius: f64 = 0) -> Shape {
	scoped_autoreleasepool()
	raw: ^SK.ShapeNode
	if corner_radius > 0 {
		raw = SK.ShapeNode.shapeNodeWithRectOfSize(size_to_cg(size), CG.Float(corner_radius))
	} else {
		raw = SK.ShapeNode.shapeNodeWithRectOfSize(size_to_cg(size))
	}
	if raw != nil {
		raw->retain()
	}
	return Shape{node = Node{raw = raw}}
}

shape_create_rect_at :: proc(rect: Rect, corner_radius: f64 = 0) -> Shape {
	scoped_autoreleasepool()
	raw: ^SK.ShapeNode
	if corner_radius > 0 {
		raw = SK.ShapeNode.shapeNodeWithRect(rect_to_cg(rect), CG.Float(corner_radius))
	} else {
		raw = SK.ShapeNode.shapeNodeWithRect(rect_to_cg(rect))
	}
	if raw != nil {
		raw->retain()
	}
	return Shape{node = Node{raw = raw}}
}

shape_create_ellipse :: proc(size: Size) -> Shape {
	scoped_autoreleasepool()
	raw := SK.ShapeNode.shapeNodeWithEllipseOfSize(size_to_cg(size))
	if raw != nil {
		raw->retain()
	}
	return Shape{node = Node{raw = raw}}
}

shape_create_points :: proc(points: []Vec2) -> Shape {
	if len(points) == 0 {
		return Shape{node = Node{raw = SK.ShapeNode.alloc()->init()}}
	}
	scoped_autoreleasepool()
	raw := SK.ShapeNode.shapeNodeWithPoints(([^]CG.Point)(raw_data(points)), len(points))
	if raw != nil {
		raw->retain()
	}
	return Shape{node = Node{raw = raw}}
}

shape_fill_color :: proc(s: Shape) -> Color {
	if s.raw == nil {
		return COLOR_CLEAR
	}
	scoped_autoreleasepool()
	return color_from_ns(shape_raw(s)->fillColor())
}

shape_set_fill_color :: proc(s: Shape, color: Color) {
	if s.raw == nil {
		return
	}
	scoped_autoreleasepool()
	shape_raw(s)->setFillColor(color_to_ns(color))
}

shape_stroke_color :: proc(s: Shape) -> Color {
	if s.raw == nil {
		return COLOR_CLEAR
	}
	scoped_autoreleasepool()
	return color_from_ns(shape_raw(s)->strokeColor())
}

shape_set_stroke_color :: proc(s: Shape, color: Color) {
	if s.raw == nil {
		return
	}
	scoped_autoreleasepool()
	shape_raw(s)->setStrokeColor(color_to_ns(color))
}

shape_line_width :: proc(s: Shape) -> f64 {
	if s.raw == nil {
		return 0
	}
	return f64(shape_raw(s)->lineWidth())
}

shape_set_line_width :: proc(s: Shape, width: f64) {
	if s.raw == nil {
		return
	}
	shape_raw(s)->setLineWidth(width)
}

shape_glow_width :: proc(s: Shape) -> f64 {
	if s.raw == nil {
		return 0
	}
	return f64(shape_raw(s)->glowWidth())
}

shape_set_glow_width :: proc(s: Shape, width: f64) {
	if s.raw == nil {
		return
	}
	shape_raw(s)->setGlowWidth(width)
}

shape_set_antialiased :: proc(s: Shape, antialiased: bool) {
	if s.raw == nil {
		return
	}
	shape_raw(s)->setAntialiased(antialiased)
}

shape_set_blend_mode :: proc(s: Shape, mode: Blend_Mode) {
	if s.raw == nil {
		return
	}
	shape_raw(s)->setBlendMode(mode)
}

shape_set_fill_shader :: proc(s: Shape, sh: Shader) {
	if s.raw == nil {
		return
	}
	shape_raw(s)->setFillShader(sh.raw)
}

shape_set_stroke_shader :: proc(s: Shape, sh: Shader) {
	if s.raw == nil {
		return
	}
	shape_raw(s)->setStrokeShader(sh.raw)
}

shape_set_attribute_value :: proc(s: Shape, name: string, val: Attribute_Value) {
	if s.raw == nil || len(name) == 0 || val.raw == nil {
		return
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	shape_raw(s)->setValue(val.raw, ns)
}
