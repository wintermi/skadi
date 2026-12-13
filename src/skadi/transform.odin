#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "core:simd"
import CG "core:sys/darwin/CoreGraphics"

import SK "../spritekit"

// ===================================================================
// 3D Transform Node
// ===================================================================

Transform_Node :: struct {
	using node: Node,
}

transform_node_raw :: proc(t: Transform_Node) -> ^SK.TransformNode {
	return (^SK.TransformNode)(t.raw)
}

transform_node_create :: proc() -> Transform_Node {
	return Transform_Node{node = Node{raw = SK.TransformNode.alloc()->init()}}
}

transform_node_x_rotation :: proc(t: Transform_Node) -> f64 {
	if t.raw == nil {
		return 0
	}
	return f64(transform_node_raw(t)->xRotation())
}

transform_node_set_x_rotation :: proc(t: Transform_Node, radians: f64) {
	if t.raw == nil {
		return
	}
	transform_node_raw(t)->setXRotation(CG.Float(radians))
}

transform_node_y_rotation :: proc(t: Transform_Node) -> f64 {
	if t.raw == nil {
		return 0
	}
	return f64(transform_node_raw(t)->yRotation())
}

transform_node_set_y_rotation :: proc(t: Transform_Node, radians: f64) {
	if t.raw == nil {
		return
	}
	transform_node_raw(t)->setYRotation(CG.Float(radians))
}

transform_node_euler_angles :: proc(t: Transform_Node) -> [3]f32 {
	if t.raw == nil {
		return {}
	}
	e := transform_node_raw(t)->eulerAngles()
	return [3]f32{simd.extract(e, 0), simd.extract(e, 1), simd.extract(e, 2)}
}

transform_node_set_euler_angles :: proc(t: Transform_Node, euler: [3]f32) {
	if t.raw == nil {
		return
	}
	transform_node_raw(t)->setEulerAngles(SK.vector_float3{euler.x, euler.y, euler.z, 0})
}

transform_node_quaternion :: proc(t: Transform_Node) -> [4]f32 {
	if t.raw == nil {
		return {}
	}
	q := transform_node_raw(t)->quaternion()
	return [4]f32 {
		simd.extract(q.vector, 0),
		simd.extract(q.vector, 1),
		simd.extract(q.vector, 2),
		simd.extract(q.vector, 3),
	}
}

transform_node_set_quaternion :: proc(t: Transform_Node, xyzw: [4]f32) {
	if t.raw == nil {
		return
	}
	transform_node_raw(t)->setQuaternion(
	SK.simd_quatf{vector = SK.vector_float4{xyzw.x, xyzw.y, xyzw.z, xyzw.w}},
	)
}

// ===================================================================
// 3D Node (SceneKit viewport host)
// ===================================================================

Node_3D :: struct {
	using node: Node,
}

node_3d_raw :: proc(n: Node_3D) -> ^SK.Node3D {
	return (^SK.Node3D)(n.raw)
}

node_3d_create :: proc(viewport_size: Size) -> (n: Node_3D, ok: bool) {
	if !is_positive_finite(viewport_size.width) || !is_positive_finite(viewport_size.height) {
		return {}, false
	}
	raw := SK.Node3D.alloc()->initWithViewportSize(size_to_cg(viewport_size))
	if raw == nil {
		return {}, false
	}
	return Node_3D{node = Node{raw = raw}}, true
}

node_3d_viewport_size :: proc(n: Node_3D) -> Size {
	if n.raw == nil {
		return {}
	}
	return cg_to_size(node_3d_raw(n)->viewportSize())
}

node_3d_set_viewport_size :: proc(n: Node_3D, size: Size) {
	if n.raw == nil {
		return
	}
	node_3d_raw(n)->setViewportSize(size_to_cg(size))
}

node_3d_set_playing :: proc(n: Node_3D, playing: bool) {
	if n.raw == nil {
		return
	}
	node_3d_raw(n)->setPlaying(playing)
}

node_3d_set_loops :: proc(n: Node_3D, loops: bool) {
	if n.raw == nil {
		return
	}
	node_3d_raw(n)->setLoops(loops)
}

node_3d_set_default_lighting :: proc(n: Node_3D, enabled: bool) {
	if n.raw == nil {
		return
	}
	node_3d_raw(n)->setAutoenablesDefaultLighting(enabled)
}

node_3d_project :: proc(n: Node_3D, point: [3]f32) -> [3]f32 {
	if n.raw == nil {
		return {}
	}
	p := node_3d_raw(n)->projectPoint(SK.vector_float3{point.x, point.y, point.z, 0})
	return [3]f32{simd.extract(p, 0), simd.extract(p, 1), simd.extract(p, 2)}
}

node_3d_unproject :: proc(n: Node_3D, point: [3]f32) -> [3]f32 {
	if n.raw == nil {
		return {}
	}
	p := node_3d_raw(n)->unprojectPoint(SK.vector_float3{point.x, point.y, point.z, 0})
	return [3]f32{simd.extract(p, 0), simd.extract(p, 1), simd.extract(p, 2)}
}
