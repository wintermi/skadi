#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:runtime"
import "core:math"
import NS "vendor:darwin/AppKit"
import MTL "vendor:darwin/Metal"

OVERLAY_MAX_RUNS :: 128
OVERLAY_RING_BUFFERS :: 4

Overlay_Blend :: enum {
	Alpha,
	Add,
}

Overlay_Vertex :: struct {
	pos:   [2]f32,
	_pad:  [2]f32,
	color: [4]f32,
}

@(private = "file")
Overlay_Run :: struct {
	start: int,
	count: int,
	blend: Overlay_Blend,
}

@(private = "file")
Overlay_Uniforms :: struct {
	// 2D affine scene-to-NDC matrix: ndc = (dot(row0.xy, pos) + row0.z, dot(row1.xy, pos) + row1.z).
	row0: [4]f32,
	row1: [4]f32,
}

@(private = "file")
Overlay_Buffer_Slot :: struct {
	buf:      ^MTL.Buffer,
	last_cmd: ^MTL.CommandBuffer,
}

// Batched immediate-mode Metal 2D primitive renderer (triangles, lines, rects, circles, rings,
// ribbons) supporting Alpha and Additive blending over any 2D coordinate rectangle or camera transform.
Overlay :: struct {
	device:        ^MTL.Device,
	pso_alpha:     ^MTL.RenderPipelineState,
	pso_add:       ^MTL.RenderPipelineState,
	slots:         [dynamic]Overlay_Buffer_Slot,
	active_slot:   int,
	max_vertices:  int,
	vertices:      []Overlay_Vertex,
	vertex_count:  int,
	runs:          [OVERLAY_MAX_RUNS]Overlay_Run,
	run_count:     int,
	current_blend: Overlay_Blend,
	bounds:        Rect,
	proj_row0:     [4]f32,
	proj_row1:     [4]f32,
	proj_valid:    bool,
	allocator:     runtime.Allocator,
}

@(private = "file")
OVERLAY_MSL :: `
#include <metal_stdlib>
using namespace metal;

struct OverlayVertex {
	float2 pos;
	float2 _pad;
	float4 color;
};

struct OverlayUniforms {
	float4 row0;
	float4 row1;
};

struct OverlayOut {
	float4 position [[position]];
	float4 color;
};

vertex OverlayOut overlay_vs(
	uint vid [[vertex_id]],
	constant OverlayVertex* verts [[buffer(0)]],
	constant OverlayUniforms& u [[buffer(1)]]
) {
	OverlayVertex v = verts[vid];
	float2 ndc = float2(
		dot(u.row0.xy, v.pos) + u.row0.z,
		dot(u.row1.xy, v.pos) + u.row1.z
	);
	OverlayOut out;
	out.position = float4(ndc, 0.0, 1.0);
	out.color = v.color;
	return out;
}

fragment float4 overlay_fs(OverlayOut in [[stage_in]]) {
	return in.color;
}
`

overlay_create :: proc(
	device: ^MTL.Device,
	pixel_format := MTL.PixelFormat.RGBA16Float,
	max_vertices := 16384,
	allocator := context.allocator,
) -> (
	ov: ^Overlay,
	ok: bool,
) {
	if device == nil || max_vertices < 3 {
		return nil, false
	}
	scoped_autoreleasepool()

	src := ns_string_from_odin(OVERLAY_MSL)
	defer src->release()

	lib, _ := device->newLibraryWithSource(src, nil)
	if lib == nil {
		return nil, false
	}
	defer lib->release()

	pso_alpha, ok0 := build_overlay_pso(device, lib, pixel_format, .Alpha)
	pso_add, ok1 := build_overlay_pso(device, lib, pixel_format, .Add)
	if !ok0 || !ok1 {
		if pso_alpha != nil {
			pso_alpha->release()
		}
		if pso_add != nil {
			pso_add->release()
		}
		return nil, false
	}

	byte_len := NS.UInteger(max_vertices * size_of(Overlay_Vertex))
	slots := make([dynamic]Overlay_Buffer_Slot, 0, OVERLAY_RING_BUFFERS, allocator)
	for _ in 0 ..< OVERLAY_RING_BUFFERS {
		buf := device->newBufferWithLength(byte_len, {})
		if buf == nil {
			for &s in slots {
				s.buf->release()
			}
			delete(slots)
			pso_alpha->release()
			pso_add->release()
			return nil, false
		}
		append(&slots, Overlay_Buffer_Slot{buf = buf})
	}

	device->retain()

	res := new(Overlay, allocator)
	res.device = device
	res.pso_alpha = pso_alpha
	res.pso_add = pso_add
	res.slots = slots
	res.active_slot = 0
	res.max_vertices = max_vertices
	res.vertices = ([^]Overlay_Vertex)(slots[0].buf->contents())[:max_vertices]
	res.allocator = allocator
	return res, true
}

overlay_destroy :: proc(ov_ptr: ^^Overlay) {
	if ov_ptr == nil || ov_ptr^ == nil {
		return
	}
	ov := ov_ptr^
	ov_ptr^ = nil

	for &slot in ov.slots {
		if slot.last_cmd != nil {
			slot.last_cmd->release()
		}
		if slot.buf != nil {
			slot.buf->release()
		}
	}
	delete(ov.slots)
	if ov.pso_alpha != nil {
		ov.pso_alpha->release()
	}
	if ov.pso_add != nil {
		ov.pso_add->release()
	}
	if ov.device != nil {
		ov.device->release()
	}
	free(ov, ov.allocator)
}

@(private = "file")
overlay_acquire_slot :: proc(ov: ^Overlay) -> bool {
	// Reclaim every slot whose GPU command buffer has finished so steady-state rendering
	// reuses existing buffers without allocating.
	free_idx := -1
	for &slot, i in ov.slots {
		if slot.last_cmd != nil {
			st := slot.last_cmd->status()
			if st == .Completed || st == .Error {
				slot.last_cmd->release()
				slot.last_cmd = nil
			}
		}
		if free_idx < 0 && slot.last_cmd == nil {
			free_idx = i
		}
	}

	if free_idx < 0 {
		byte_len := NS.UInteger(ov.max_vertices * size_of(Overlay_Vertex))
		buf := ov.device->newBufferWithLength(byte_len, {})
		if buf == nil {
			ov.active_slot = -1
			ov.vertices = nil
			return false
		}
		append(&ov.slots, Overlay_Buffer_Slot{buf = buf})
		free_idx = len(ov.slots) - 1
	}

	ov.active_slot = free_idx
	ov.vertices = ([^]Overlay_Vertex)(ov.slots[free_idx].buf->contents())[:ov.max_vertices]
	return true
}

@(private = "file")
overlay_proj_from_rect :: proc(bounds: Rect) -> (row0, row1: [4]f32, ok: bool) {
	if !is_finite(bounds.x) ||
	   !is_finite(bounds.y) ||
	   !is_positive_finite(bounds.width) ||
	   !is_positive_finite(bounds.height) {
		return {}, {}, false
	}
	inv_w := 2.0 / bounds.width
	inv_h := 2.0 / bounds.height
	row0 = {f32(inv_w), 0, f32(-1.0 - bounds.x * inv_w), 0}
	row1 = {0, f32(inv_h), f32(-1.0 - bounds.y * inv_h), 0}
	return row0, row1, true
}

overlay_begin :: proc(ov: ^Overlay, viewport_size: Size) {
	overlay_begin_rect(ov, Rect{0, 0, viewport_size.width, viewport_size.height})
}

// Starts a frame using an arbitrary bottom-left Y-up projection rectangle (e.g. Canvas_Fit
// visible_rect or overlay_bounds_from_camera).
overlay_begin_rect :: proc(ov: ^Overlay, bounds: Rect) {
	if ov == nil {
		return
	}
	overlay_acquire_slot(ov)
	ov.vertex_count = 0
	ov.run_count = 0
	ov.current_blend = .Alpha
	overlay_set_bounds(ov, bounds)
}

// Starts a frame projecting scene-space vertices through `cam` (preserving full parent
// transforms, rotation, reflection, and scaleMode) across `viewport_size`.
overlay_begin_camera :: proc(
	ov: ^Overlay,
	cam: Camera,
	scene: Scene,
	viewport_size := Size{},
) -> bool {
	if ov == nil {
		return false
	}
	overlay_acquire_slot(ov)
	ov.vertex_count = 0
	ov.run_count = 0
	ov.current_blend = .Alpha

	r0, r1, bounds, ok := overlay_proj_from_camera(cam, scene, viewport_size)
	ov.bounds = bounds
	ov.proj_row0 = r0
	ov.proj_row1 = r1
	ov.proj_valid = ok
	return ok
}

overlay_set_bounds :: proc(ov: ^Overlay, bounds: Rect) {
	if ov == nil {
		return
	}
	ov.bounds = bounds
	ov.proj_row0, ov.proj_row1, ov.proj_valid = overlay_proj_from_rect(bounds)
}

overlay_bounds :: proc(ov: ^Overlay) -> Rect {
	if ov == nil {
		return {}
	}
	return ov.bounds
}

// Converts a camera-local point into scene coordinates, honoring ancestor transforms whenever
// the camera is attached to the scene's node hierarchy.
@(private)
camera_local_to_scene :: proc(cam: Camera, scene: Scene, local: Vec2) -> Vec2 {
	if node_in_parent_hierarchy(cam, scene) {
		return node_convert_point_from(scene, local, cam)
	}
	pos := node_position(cam)
	scale := node_scale(cam)
	rot := node_rotation(cam)
	lx := local.x * scale.x
	ly := local.y * scale.y
	c := math.cos(rot)
	s := math.sin(rot)
	return Vec2{pos.x + lx * c - ly * s, pos.y + lx * s + ly * c}
}

@(private = "file")
overlay_proj_from_camera :: proc(
	cam: Camera,
	scene: Scene,
	viewport_size := Size{},
) -> (
	row0, row1: [4]f32,
	bounds: Rect,
	ok: bool,
) {
	if scene.raw == nil {
		return {}, {}, {}, false
	}
	sc_size := scene_size(scene)
	if !is_positive_finite(sc_size.width) || !is_positive_finite(sc_size.height) {
		return {}, {}, {}, false
	}
	vis := scene_visible_extent(sc_size, scene_scale_mode(scene), viewport_size)
	if cam.raw == nil {
		anchor := scene_anchor_point(scene)
		center_x := (0.5 - anchor.x) * sc_size.width
		center_y := (0.5 - anchor.y) * sc_size.height
		bounds = Rect {
			x      = center_x - vis.width * 0.5,
			y      = center_y - vis.height * 0.5,
			width  = vis.width,
			height = vis.height,
		}
		row0, row1, ok = overlay_proj_from_rect(bounds)
		return row0, row1, bounds, ok
	}

	o := camera_local_to_scene(cam, scene, {0, 0})
	ex := camera_local_to_scene(cam, scene, {vis.width * 0.5, 0}) - o
	ey := camera_local_to_scene(cam, scene, {0, vis.height * 0.5}) - o
	det := ex.x * ey.y - ex.y * ey.x
	if !is_finite(det) || math.abs(det) <= 1e-12 {
		return {}, {}, {}, false
	}

	inv_det := 1.0 / det
	m00 := ey.y * inv_det
	m01 := -ey.x * inv_det
	m10 := -ex.y * inv_det
	m11 := ex.x * inv_det
	tx := -(m00 * o.x + m01 * o.y)
	ty := -(m10 * o.x + m11 * o.y)
	if !is_finite(m00) ||
	   !is_finite(m01) ||
	   !is_finite(m10) ||
	   !is_finite(m11) ||
	   !is_finite(tx) ||
	   !is_finite(ty) {
		return {}, {}, {}, false
	}

	half_w := math.abs(ex.x) + math.abs(ey.x)
	half_h := math.abs(ex.y) + math.abs(ey.y)
	bounds = Rect {
		x      = o.x - half_w,
		y      = o.y - half_h,
		width  = half_w * 2.0,
		height = half_h * 2.0,
	}
	row0 = {f32(m00), f32(m01), f32(tx), 0}
	row1 = {f32(m10), f32(m11), f32(ty), 0}
	return row0, row1, bounds, true
}

// Computes the visible scene-space size covered by `viewport_size` under `scale_mode`.
@(private)
scene_visible_extent :: proc(sc_size: Size, scale_mode: Scale_Mode, viewport_size: Size) -> Size {
	if !is_positive_finite(viewport_size.width) || !is_positive_finite(viewport_size.height) {
		return sc_size
	}
	#partial switch scale_mode {
	case .AspectFit:
		s := min(viewport_size.width / sc_size.width, viewport_size.height / sc_size.height)
		if is_positive_finite(s) {
			return Size{viewport_size.width / s, viewport_size.height / s}
		}
	case .AspectFill:
		s := max(viewport_size.width / sc_size.width, viewport_size.height / sc_size.height)
		if is_positive_finite(s) {
			return Size{viewport_size.width / s, viewport_size.height / s}
		}
	}
	return sc_size
}

// Computes the visible axis-aligned scene-space bounding rectangle seen across `viewport_size`
// (accounting for scaleMode, active Camera world transform, or scene anchorPoint).
// For rotated or reflected cameras, use overlay_begin_camera to preserve the full affine transform.
overlay_bounds_from_camera :: proc(
	cam: Camera,
	scene: Scene,
	viewport_size := Size{},
) -> (
	bounds: Rect,
	ok: bool,
) {
	_, _, bounds, ok = overlay_proj_from_camera(cam, scene, viewport_size)
	return bounds, ok
}

overlay_set_blend_mode :: proc(ov: ^Overlay, mode: Overlay_Blend) {
	if ov == nil {
		return
	}
	ov.current_blend = mode
}

overlay_vertex_count :: proc(ov: ^Overlay) -> int {
	if ov == nil {
		return 0
	}
	return ov.vertex_count
}

overlay_triangle :: proc(ov: ^Overlay, a, b, c: Vec2, color: Color) {
	if ov == nil || ov.vertex_count + 3 > len(ov.vertices) {
		return
	}
	run := overlay_ensure_run(ov)
	if run == nil {
		return
	}
	col := [4]f32{f32(color.r), f32(color.g), f32(color.b), f32(color.a)}
	i := ov.vertex_count
	ov.vertices[i + 0] = Overlay_Vertex {
		pos   = {f32(a.x), f32(a.y)},
		color = col,
	}
	ov.vertices[i + 1] = Overlay_Vertex {
		pos   = {f32(b.x), f32(b.y)},
		color = col,
	}
	ov.vertices[i + 2] = Overlay_Vertex {
		pos   = {f32(c.x), f32(c.y)},
		color = col,
	}
	ov.vertex_count += 3
	run.count += 3
}

overlay_rect :: proc(ov: ^Overlay, rect: Rect, color: Color) {
	if ov == nil || !is_positive_finite(rect.width) || !is_positive_finite(rect.height) {
		return
	}
	p0 := Vec2{rect.x, rect.y}
	p1 := Vec2{rect.x + rect.width, rect.y}
	p2 := Vec2{rect.x + rect.width, rect.y + rect.height}
	p3 := Vec2{rect.x, rect.y + rect.height}
	overlay_triangle(ov, p0, p1, p2, color)
	overlay_triangle(ov, p0, p2, p3, color)
}

overlay_rect_outline :: proc(ov: ^Overlay, rect: Rect, thickness: f64, color: Color) {
	if ov == nil ||
	   !is_positive_finite(rect.width) ||
	   !is_positive_finite(rect.height) ||
	   !is_positive_finite(thickness) {
		return
	}
	t := min(thickness, min(rect.width, rect.height) * 0.5)
	// Bottom, top, left, right strips.
	overlay_rect(ov, {rect.x, rect.y, rect.width, t}, color)
	overlay_rect(ov, {rect.x, rect.y + rect.height - t, rect.width, t}, color)
	overlay_rect(ov, {rect.x, rect.y + t, t, rect.height - 2 * t}, color)
	overlay_rect(ov, {rect.x + rect.width - t, rect.y + t, t, rect.height - 2 * t}, color)
}

overlay_line :: proc(ov: ^Overlay, a, b: Vec2, thickness: f64, color: Color) {
	if ov == nil || !is_positive_finite(thickness) {
		return
	}
	d := b - a
	length := math.sqrt(d.x * d.x + d.y * d.y)
	if length <= 1e-6 {
		return
	}
	half := thickness * 0.5
	n := Vec2{-d.y / length * half, d.x / length * half}
	overlay_triangle(ov, a - n, b - n, b + n, color)
	overlay_triangle(ov, a - n, b + n, a + n, color)
}

overlay_circle :: proc(ov: ^Overlay, center: Vec2, radius: f64, color: Color, segments := 24) {
	if ov == nil || !is_positive_finite(radius) || segments < 3 {
		return
	}
	step := math.TAU / f64(segments)
	prev := center + Vec2{radius, 0}
	for i in 1 ..= segments {
		ang := f64(i) * step
		cur := center + Vec2{math.cos(ang) * radius, math.sin(ang) * radius}
		overlay_triangle(ov, center, prev, cur, color)
		prev = cur
	}
}

overlay_ring :: proc(
	ov: ^Overlay,
	center: Vec2,
	inner_radius, outer_radius: f64,
	color: Color,
	segments := 28,
) {
	if ov == nil ||
	   !is_positive_finite(outer_radius) ||
	   inner_radius < 0 ||
	   inner_radius >= outer_radius ||
	   segments < 3 {
		return
	}
	step := math.TAU / f64(segments)
	p_in := center + Vec2{inner_radius, 0}
	p_out := center + Vec2{outer_radius, 0}
	for i in 1 ..= segments {
		ang := f64(i) * step
		dir := Vec2{math.cos(ang), math.sin(ang)}
		c_in := center + dir * inner_radius
		c_out := center + dir * outer_radius
		overlay_triangle(ov, p_in, p_out, c_out, color)
		overlay_triangle(ov, p_in, c_out, c_in, color)
		p_in, p_out = c_in, c_out
	}
}

// Draws a connected strip of quads along `points` (useful for trails, scarves, laser beams).
overlay_ribbon :: proc(ov: ^Overlay, points: []Vec2, width: f64, color: Color) {
	if ov == nil || len(points) < 2 || !is_positive_finite(width) {
		return
	}
	half := width * 0.5
	prev_l, prev_r: Vec2
	has_prev := false

	for i in 0 ..< len(points) {
		tangent: Vec2
		if i == 0 {
			tangent = points[1] - points[0]
		} else if i == len(points) - 1 {
			tangent = points[i] - points[i - 1]
		} else {
			tangent = points[i + 1] - points[i - 1]
		}
		len_t := math.sqrt(tangent.x * tangent.x + tangent.y * tangent.y)
		if len_t <= 1e-6 {
			continue
		}
		n := Vec2{-tangent.y / len_t * half, tangent.x / len_t * half}
		cur_l := points[i] - n
		cur_r := points[i] + n
		if has_prev {
			overlay_triangle(ov, prev_l, prev_r, cur_r, color)
			overlay_triangle(ov, prev_l, cur_r, cur_l, color)
		}
		prev_l, prev_r = cur_l, cur_r
		has_prev = true
	}
}

// Encodes all batched draw runs onto `target_tex` with LoadAction.Load so existing scene content
// is preserved.
overlay_encode :: proc(
	ov: ^Overlay,
	cmd_buf: ^MTL.CommandBuffer,
	target_tex: ^MTL.Texture,
) -> bool {
	if ov == nil || cmd_buf == nil || target_tex == nil {
		return false
	}
	if ov.vertex_count == 0 || ov.run_count == 0 {
		return true
	}
	if !ov.proj_valid || ov.active_slot < 0 || ov.active_slot >= len(ov.slots) {
		return false
	}
	scoped_autoreleasepool()

	rpd := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := rpd->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(target_tex)
	att->setLoadAction(.Load)
	att->setStoreAction(.Store)

	enc := cmd_buf->renderCommandEncoderWithDescriptor(rpd)
	if enc == nil {
		return false
	}
	defer enc->endEncoding()

	slot := &ov.slots[ov.active_slot]
	u := Overlay_Uniforms {
		row0 = ov.proj_row0,
		row1 = ov.proj_row1,
	}
	enc->setVertexBuffer(slot.buf, 0, 0)
	enc->setVertexBytes(&u, size_of(u), 1)

	for i in 0 ..< ov.run_count {
		r := ov.runs[i]
		if r.count <= 0 {
			continue
		}
		switch r.blend {
		case .Alpha:
			enc->setRenderPipelineState(ov.pso_alpha)
		case .Add:
			enc->setRenderPipelineState(ov.pso_add)
		}
		enc->drawPrimitives(.Triangle, NS.UInteger(r.start), NS.UInteger(r.count))
	}

	if slot.last_cmd != cmd_buf {
		cmd_buf->retain()
		if slot.last_cmd != nil {
			slot.last_cmd->release()
		}
		slot.last_cmd = cmd_buf
	}
	return true
}

@(private = "file")
overlay_ensure_run :: proc(ov: ^Overlay) -> ^Overlay_Run {
	if ov.run_count > 0 && ov.runs[ov.run_count - 1].blend == ov.current_blend {
		return &ov.runs[ov.run_count - 1]
	}
	if ov.run_count >= OVERLAY_MAX_RUNS {
		return nil
	}
	idx := ov.run_count
	ov.run_count += 1
	ov.runs[idx] = Overlay_Run {
		start = ov.vertex_count,
		count = 0,
		blend = ov.current_blend,
	}
	return &ov.runs[idx]
}

@(private = "file")
build_overlay_pso :: proc(
	device: ^MTL.Device,
	lib: ^MTL.Library,
	pixel_format: MTL.PixelFormat,
	blend: Overlay_Blend,
) -> (
	pso: ^MTL.RenderPipelineState,
	ok: bool,
) {
	vs_name := ns_string_from_odin("overlay_vs")
	defer vs_name->release()
	fs_name := ns_string_from_odin("overlay_fs")
	defer fs_name->release()

	vs := lib->newFunctionWithName(vs_name)
	if vs == nil {
		return nil, false
	}
	defer vs->release()

	fs := lib->newFunctionWithName(fs_name)
	if fs == nil {
		return nil, false
	}
	defer fs->release()

	desc := MTL.RenderPipelineDescriptor.alloc()->init()
	defer desc->release()
	desc->setVertexFunction(vs)
	desc->setFragmentFunction(fs)

	att := desc->colorAttachments()->objectAtIndexedSubscript(0)
	att->setPixelFormat(pixel_format)
	att->setBlendingEnabled(true)
	att->setSourceRGBBlendFactor(.SourceAlpha)
	att->setSourceAlphaBlendFactor(.One)
	switch blend {
	case .Alpha:
		att->setDestinationRGBBlendFactor(.OneMinusSourceAlpha)
		att->setDestinationAlphaBlendFactor(.OneMinusSourceAlpha)
	case .Add:
		att->setDestinationRGBBlendFactor(.One)
		att->setDestinationAlphaBlendFactor(.One)
	}

	raw, _ := device->newRenderPipelineStateWithDescriptor(desc)
	if raw == nil {
		return nil, false
	}
	return raw, true
}
