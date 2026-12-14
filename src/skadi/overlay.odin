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
	bounds: [4]f32, // xy = origin, zw = size (origin bottom-left, Y up)
}

// Batched immediate-mode Metal 2D primitive renderer (triangles, lines, rects, circles, rings,
// ribbons) supporting Alpha and Additive blending over any 2D coordinate rectangle.
Overlay :: struct {
	device:        ^MTL.Device,
	pso_alpha:     ^MTL.RenderPipelineState,
	pso_add:       ^MTL.RenderPipelineState,
	vertex_bufs:   [OVERLAY_RING_BUFFERS]^MTL.Buffer,
	ring_index:    int,
	max_vertices:  int,
	vertices:      []Overlay_Vertex,
	vertex_count:  int,
	runs:          [OVERLAY_MAX_RUNS]Overlay_Run,
	run_count:     int,
	current_blend: Overlay_Blend,
	bounds:        Rect,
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
	float4 bounds; // xy = origin, zw = size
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
	float2 size = max(u.bounds.zw, float2(1.0));
	float2 ndc = ((v.pos - u.bounds.xy) / size) * 2.0 - 1.0;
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
	vbufs: [OVERLAY_RING_BUFFERS]^MTL.Buffer
	for i in 0 ..< OVERLAY_RING_BUFFERS {
		vbufs[i] = device->newBufferWithLength(byte_len, {})
		if vbufs[i] == nil {
			for j in 0 ..< i {
				vbufs[j]->release()
			}
			pso_alpha->release()
			pso_add->release()
			return nil, false
		}
	}

	device->retain()

	res := new(Overlay, allocator)
	res.device = device
	res.pso_alpha = pso_alpha
	res.pso_add = pso_add
	res.vertex_bufs = vbufs
	res.ring_index = OVERLAY_RING_BUFFERS - 1
	res.max_vertices = max_vertices
	res.vertices = ([^]Overlay_Vertex)(vbufs[0]->contents())[:max_vertices]
	res.allocator = allocator
	return res, true
}

overlay_destroy :: proc(ov_ptr: ^^Overlay) {
	if ov_ptr == nil || ov_ptr^ == nil {
		return
	}
	ov := ov_ptr^
	ov_ptr^ = nil

	for i in 0 ..< OVERLAY_RING_BUFFERS {
		if ov.vertex_bufs[i] != nil {
			ov.vertex_bufs[i]->release()
		}
	}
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

overlay_begin :: proc(ov: ^Overlay, viewport_size: Size) {
	overlay_begin_rect(ov, Rect{0, 0, viewport_size.width, viewport_size.height})
}

// Starts a frame using an arbitrary bottom-left Y-up projection rectangle (e.g. Canvas_Fit
// visible_rect or overlay_bounds_from_camera).
overlay_begin_rect :: proc(ov: ^Overlay, bounds: Rect) {
	if ov == nil {
		return
	}
	// Rotate through ring buffers so consecutive frames / passes never overwrite in-flight GPU vertices.
	ov.ring_index = (ov.ring_index + 1) % OVERLAY_RING_BUFFERS
	ov.vertices = ([^]Overlay_Vertex)(ov.vertex_bufs[ov.ring_index]->contents())[:ov.max_vertices]
	ov.vertex_count = 0
	ov.run_count = 0
	ov.current_blend = .Alpha
	ov.bounds = bounds
}

overlay_set_bounds :: proc(ov: ^Overlay, bounds: Rect) {
	if ov == nil {
		return
	}
	ov.bounds = bounds
}

overlay_bounds :: proc(ov: ^Overlay) -> Rect {
	if ov == nil {
		return {}
	}
	return ov.bounds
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

// Computes the exact visible scene-space rectangle seen across `viewport_size` (accounting for
// scaleMode letterboxing/cropping, active Camera position/scale, or scene anchorPoint).
// Pass viewport_size = {} when viewport aspect matches scene size (e.g. .ResizeFill / .Fill).
overlay_bounds_from_camera :: proc(
	cam: Camera,
	scene: Scene,
	viewport_size := Size{},
) -> (
	bounds: Rect,
	ok: bool,
) {
	if scene.raw == nil {
		return {}, false
	}
	sc_size := scene_size(scene)
	if !is_positive_finite(sc_size.width) || !is_positive_finite(sc_size.height) {
		return {}, false
	}
	vis := scene_visible_extent(sc_size, scene_scale_mode(scene), viewport_size)
	if cam.raw != nil {
		pos := node_position(cam)
		scale := node_scale(cam)
		w := vis.width * math.abs(scale.x)
		h := vis.height * math.abs(scale.y)
		if !is_positive_finite(w) || !is_positive_finite(h) {
			return {}, false
		}
		return Rect{x = pos.x - w * 0.5, y = pos.y - h * 0.5, width = w, height = h}, true
	}
	anchor := scene_anchor_point(scene)
	center_x := (0.5 - anchor.x) * sc_size.width
	center_y := (0.5 - anchor.y) * sc_size.height
	return Rect {
			x = center_x - vis.width * 0.5,
			y = center_y - vis.height * 0.5,
			width = vis.width,
			height = vis.height,
		},
		true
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
	if !is_finite(ov.bounds.x) ||
	   !is_finite(ov.bounds.y) ||
	   !is_positive_finite(ov.bounds.width) ||
	   !is_positive_finite(ov.bounds.height) {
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

	u := Overlay_Uniforms {
		bounds = {f32(ov.bounds.x), f32(ov.bounds.y), f32(ov.bounds.width), f32(ov.bounds.height)},
	}
	enc->setVertexBuffer(ov.vertex_bufs[ov.ring_index], 0, 0)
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
