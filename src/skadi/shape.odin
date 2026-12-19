#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import SK "../spritekit"
import cffi "core:c"
import CG "core:sys/darwin/CoreGraphics"

Line_Cap :: CG.LineCap
Line_Join :: CG.LineJoin

// Owned mutable CoreGraphics vector path for building or updating Shape nodes in place.
Shape_Path :: struct {
	raw: CG.MutablePathRef,
}

shape_path_create :: proc() -> Shape_Path {
	return Shape_Path{raw = CG.PathCreateMutable()}
}

shape_path_destroy :: proc(p: ^Shape_Path) {
	if p != nil && p.raw != nil {
		CG.PathRelease(CG.PathRef(p.raw))
		p.raw = nil
	}
}

shape_path_move_to :: proc(p: Shape_Path, pt: Vec2) {
	if p.raw == nil || !is_finite(pt.x) || !is_finite(pt.y) {
		return
	}
	CG.PathMoveToPoint(p.raw, nil, CG.Float(pt.x), CG.Float(pt.y))
}

shape_path_line_to :: proc(p: Shape_Path, pt: Vec2) {
	if p.raw == nil || !is_finite(pt.x) || !is_finite(pt.y) {
		return
	}
	CG.PathAddLineToPoint(p.raw, nil, CG.Float(pt.x), CG.Float(pt.y))
}

shape_path_arc :: proc(
	p: Shape_Path,
	center: Vec2,
	radius, start_angle, end_angle: f64,
	clockwise := false,
) {
	if p.raw == nil ||
	   !is_finite(center.x) ||
	   !is_finite(center.y) ||
	   !is_positive_finite(radius) ||
	   !is_finite(start_angle) ||
	   !is_finite(end_angle) {
		return
	}
	CG.PathAddArc(
		p.raw,
		nil,
		CG.Float(center.x),
		CG.Float(center.y),
		CG.Float(radius),
		CG.Float(start_angle),
		CG.Float(end_angle),
		cffi.bool(clockwise),
	)
}

shape_path_close :: proc(p: Shape_Path) {
	if p.raw == nil {
		return
	}
	CG.PathCloseSubpath(p.raw)
}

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

shape_create_path :: proc(path: Shape_Path, centered := false) -> Shape {
	if path.raw == nil {
		return Shape{node = Node{raw = SK.ShapeNode.alloc()->init()}}
	}
	scoped_autoreleasepool()
	raw := SK.ShapeNode.shapeNodeWithPath(CG.PathRef(path.raw), centered)
	if raw != nil {
		raw->retain()
	}
	return Shape{node = Node{raw = raw}}
}

shape_create_arc :: proc(radius, start_angle, end_angle: f64, clockwise := false) -> Shape {
	path := shape_path_create()
	defer shape_path_destroy(&path)
	shape_path_arc(path, {0, 0}, radius, start_angle, end_angle, clockwise)
	return shape_create_path(path, false)
}

shape_create_polygon :: proc(points: []Vec2) -> Shape {
	path := shape_path_create()
	defer shape_path_destroy(&path)
	if len(points) > 0 {
		shape_path_move_to(path, points[0])
		for pt in points[1:] {
			shape_path_line_to(path, pt)
		}
		shape_path_close(path)
	}
	return shape_create_path(path, false)
}

// Replaces an existing Shape node's geometry in place without recreating the node.
shape_set_path :: proc(s: Shape, path: Shape_Path) {
	if s.raw == nil {
		return
	}
	shape_raw(s)->setPath(CG.PathRef(path.raw))
}

shape_set_arc :: proc(s: Shape, radius, start_angle, end_angle: f64, clockwise := false) {
	if s.raw == nil {
		return
	}
	path := shape_path_create()
	defer shape_path_destroy(&path)
	shape_path_arc(path, {0, 0}, radius, start_angle, end_angle, clockwise)
	shape_raw(s)->setPath(CG.PathRef(path.raw))
}

shape_set_points :: proc(s: Shape, points: []Vec2, closed := false) {
	if s.raw == nil {
		return
	}
	path := shape_path_create()
	defer shape_path_destroy(&path)
	if len(points) > 0 {
		shape_path_move_to(path, points[0])
		for pt in points[1:] {
			shape_path_line_to(path, pt)
		}
		if closed {
			shape_path_close(path)
		}
	}
	shape_raw(s)->setPath(CG.PathRef(path.raw))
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

shape_line_cap :: proc(s: Shape) -> Line_Cap {
	if s.raw == nil {
		return .Butt
	}
	return shape_raw(s)->lineCap()
}

shape_set_line_cap :: proc(s: Shape, cap: Line_Cap) {
	if s.raw == nil {
		return
	}
	shape_raw(s)->setLineCap(cap)
}

shape_line_join :: proc(s: Shape) -> Line_Join {
	if s.raw == nil {
		return .Miter
	}
	return shape_raw(s)->lineJoin()
}

shape_set_line_join :: proc(s: Shape, join: Line_Join) {
	if s.raw == nil {
		return
	}
	shape_raw(s)->setLineJoin(join)
}

shape_set_miter_limit :: proc(s: Shape, limit: f64) {
	if s.raw == nil || !is_positive_finite(limit) {
		return
	}
	shape_raw(s)->setMiterLimit(CG.Float(limit))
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
