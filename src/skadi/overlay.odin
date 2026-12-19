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
	start:       int,
	count:       int,
	blend:       Overlay_Blend,
	has_scissor: bool,
	scissor:     Rect,
}

@(private = "file")
Overlay_Uniforms :: struct {
	// 2D affine scene-to-NDC matrix: ndc = (dot(row0.xy, pos) + row0.z, dot(row1.xy, pos) + row1.z).
	row0: [4]f32,
	row1: [4]f32,
}

@(private = "file")
Overlay_Clip_Uniforms :: struct {
	// Scene-space clip bounds (min_x, min_y, max_x, max_y) used when projection is rotated/skewed.
	clip_rect: [4]f32,
	use_clip:  u32,
	_pad:      [3]u32,
}

@(private = "file")
Overlay_Buffer_Slot :: struct {
	buf:         ^MTL.Buffer,
	primary_cmd: ^MTL.CommandBuffer,
	extra_cmds:  [dynamic]^MTL.CommandBuffer,
}

// Batched immediate-mode Metal 2D primitive renderer (triangles, lines, rects, circles, rings,
// ribbons) supporting Alpha and Additive blending over any 2D coordinate rectangle or camera transform.
Overlay :: struct {
	device:              ^MTL.Device,
	pso_alpha:           ^MTL.RenderPipelineState,
	pso_add:             ^MTL.RenderPipelineState,
	slots:               [dynamic]Overlay_Buffer_Slot,
	active_slot:         int,
	max_vertices:        int,
	vertices:            []Overlay_Vertex,
	vertex_count:        int,
	runs:                [OVERLAY_MAX_RUNS]Overlay_Run,
	run_count:           int,
	current_blend:       Overlay_Blend,
	current_has_scissor: bool,
	current_scissor:     Rect,
	bounds:              Rect,
	proj_row0:           [4]f64,
	proj_row1:           [4]f64,
	proj_valid:          bool,
	allocator:           runtime.Allocator,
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

struct OverlayClipUniforms {
	float4 clip_rect;
	uint   use_clip;
	uint   _pad0;
	uint   _pad1;
	uint   _pad2;
};

struct OverlayOut {
	float4 position [[position]];
	float4 color;
	float2 scene_pos;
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
	out.scene_pos = v.pos;
	return out;
}

fragment float4 overlay_fs(
	OverlayOut in [[stage_in]],
	constant OverlayClipUniforms& clip [[buffer(0)]]
) {
	if (clip.use_clip != 0u) {
		if (in.scene_pos.x < clip.clip_rect.x || in.scene_pos.x > clip.clip_rect.z ||
		    in.scene_pos.y < clip.clip_rect.y || in.scene_pos.y > clip.clip_rect.w) {
			discard_fragment();
		}
	}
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
	slots, slots_err := make([dynamic]Overlay_Buffer_Slot, 0, OVERLAY_RING_BUFFERS, allocator)
	if slots_err != nil {
		pso_alpha->release()
		pso_add->release()
		return nil, false
	}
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
		slot := Overlay_Buffer_Slot {
			buf        = buf,
			extra_cmds = make([dynamic]^MTL.CommandBuffer, 0, 0, allocator),
		}
		n, append_err := append(&slots, slot)
		if append_err != nil || n == 0 {
			buf->release()
			for &s in slots {
				s.buf->release()
			}
			delete(slots)
			pso_alpha->release()
			pso_add->release()
			return nil, false
		}
	}

	res, res_err := new(Overlay, allocator)
	if res_err != nil || res == nil {
		for &s in slots {
			s.buf->release()
		}
		delete(slots)
		pso_alpha->release()
		pso_add->release()
		return nil, false
	}

	device->retain()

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
		if slot.primary_cmd != nil {
			slot.primary_cmd->release()
		}
		for cmd in slot.extra_cmds {
			if cmd != nil {
				cmd->release()
			}
		}
		delete(slot.extra_cmds)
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
overlay_cmd_is_finished :: proc(cmd: ^MTL.CommandBuffer) -> bool {
	st := cmd->status()
	return st == .Completed || st == .Error
}

// Releases every finished command buffer tracked on `slot` and reports whether the slot is idle.
@(private = "file")
overlay_slot_prune_cmds :: proc(slot: ^Overlay_Buffer_Slot) -> bool {
	if slot.primary_cmd != nil && overlay_cmd_is_finished(slot.primary_cmd) {
		slot.primary_cmd->release()
		slot.primary_cmd = nil
	}
	for i := len(slot.extra_cmds) - 1; i >= 0; i -= 1 {
		cmd := slot.extra_cmds[i]
		if cmd == nil || overlay_cmd_is_finished(cmd) {
			if cmd != nil {
				cmd->release()
			}
			unordered_remove(&slot.extra_cmds, i)
		}
	}
	if slot.primary_cmd == nil && len(slot.extra_cmds) > 0 {
		slot.primary_cmd = pop(&slot.extra_cmds)
	}
	return slot.primary_cmd == nil && len(slot.extra_cmds) == 0
}

// Records `cmd_buf` as an active reader of `slot` without allocating in the common single-buffer case.
@(private = "file")
overlay_slot_track_cmd :: proc(slot: ^Overlay_Buffer_Slot, cmd_buf: ^MTL.CommandBuffer) -> bool {
	overlay_slot_prune_cmds(slot)
	if slot.primary_cmd == cmd_buf {
		return true
	}
	for cmd in slot.extra_cmds {
		if cmd == cmd_buf {
			return true
		}
	}
	if slot.primary_cmd == nil {
		cmd_buf->retain()
		slot.primary_cmd = cmd_buf
		return true
	}
	n, err := append(&slot.extra_cmds, cmd_buf)
	if err != nil || n == 0 {
		return false
	}
	cmd_buf->retain()
	return true
}

@(private = "file")
overlay_acquire_slot :: proc(ov: ^Overlay) -> bool {
	// Reclaim every slot whose GPU command buffers have finished so steady-state rendering
	// reuses existing buffers without allocating.
	free_idx := -1
	for &slot, i in ov.slots {
		if overlay_slot_prune_cmds(&slot) && free_idx < 0 {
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
		slot := Overlay_Buffer_Slot {
			buf        = buf,
			extra_cmds = make([dynamic]^MTL.CommandBuffer, 0, 0, ov.allocator),
		}
		n, err := append(&ov.slots, slot)
		if err != nil || n == 0 {
			buf->release()
			ov.active_slot = -1
			ov.vertices = nil
			return false
		}
		free_idx = len(ov.slots) - 1
	}

	ov.active_slot = free_idx
	ov.vertices = ([^]Overlay_Vertex)(ov.slots[free_idx].buf->contents())[:ov.max_vertices]
	return true
}

@(private = "file")
overlay_proj_from_rect :: proc(bounds: Rect) -> (row0, row1: [4]f64, ok: bool) {
	if !is_finite(bounds.x) ||
	   !is_finite(bounds.y) ||
	   !is_positive_finite(bounds.width) ||
	   !is_positive_finite(bounds.height) {
		return {}, {}, false
	}
	inv_w := 2.0 / bounds.width
	inv_h := 2.0 / bounds.height
	row0 = {inv_w, 0, -1.0 - bounds.x * inv_w, 0}
	row1 = {0, inv_h, -1.0 - bounds.y * inv_h, 0}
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
	ov.current_has_scissor = false
	ov.current_scissor = {}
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
	slot_ok := overlay_acquire_slot(ov)
	ov.vertex_count = 0
	ov.run_count = 0
	ov.current_blend = .Alpha
	ov.current_has_scissor = false
	ov.current_scissor = {}

	r0, r1, bounds, ok := overlay_proj_from_camera(cam, scene, viewport_size)
	ov.bounds = bounds
	ov.proj_row0 = r0
	ov.proj_row1 = r1
	ov.proj_valid = ok
	return slot_ok && ok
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
	row0, row1: [4]f64,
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
	row0 = {m00, m01, tx, 0}
	row1 = {m10, m11, ty, 0}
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

@(private = "file")
overlay_scissor_is_valid :: proc(rect: Rect) -> bool {
	return(
		is_finite(rect.x) &&
		is_finite(rect.y) &&
		is_positive_finite(rect.width) &&
		is_positive_finite(rect.height) \
	)
}

// Clips subsequent overlay draws to `rect` in the overlay's active coordinate space
// (scene or viewport units matching the current projection).
overlay_set_scissor :: proc(ov: ^Overlay, rect: Rect) {
	if ov == nil {
		return
	}
	ov.current_has_scissor = true
	ov.current_scissor = rect if overlay_scissor_is_valid(rect) else Rect{}
}

overlay_clear_scissor :: proc(ov: ^Overlay) {
	if ov == nil {
		return
	}
	ov.current_has_scissor = false
	ov.current_scissor = {}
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

// Draws a partial ring arc between `start_angle` and `end_angle` (radians, CCW from +X).
// `segments` specifies the full-circle tessellation density; the arc scales proportionally.
overlay_arc :: proc(
	ov: ^Overlay,
	center: Vec2,
	inner_radius, outer_radius: f64,
	start_angle, end_angle: f64,
	color: Color,
	segments := 28,
) {
	if ov == nil ||
	   !is_positive_finite(outer_radius) ||
	   !is_finite(inner_radius) ||
	   inner_radius < 0 ||
	   inner_radius >= outer_radius ||
	   !is_finite(start_angle) ||
	   !is_finite(end_angle) ||
	   segments < 3 {
		return
	}
	sweep := clamp(end_angle - start_angle, -math.TAU, math.TAU)
	if math.abs(sweep) <= 1e-9 {
		return
	}
	raw_steps := f64(segments) * (math.abs(sweep) / math.TAU)
	nearest := math.round(raw_steps)
	if math.abs(raw_steps - nearest) <= 1e-9 {
		raw_steps = nearest
	}
	steps := clamp(int(math.ceil(raw_steps)), 1, segments)
	step := sweep / f64(steps)
	dir0 := Vec2{math.cos(start_angle), math.sin(start_angle)}
	p_in := center + dir0 * inner_radius
	p_out := center + dir0 * outer_radius
	for i in 1 ..= steps {
		ang := start_angle + f64(i) * step
		dir := Vec2{math.cos(ang), math.sin(ang)}
		c_in := center + dir * inner_radius
		c_out := center + dir * outer_radius
		overlay_triangle(ov, p_in, p_out, c_out, color)
		if inner_radius > 0 {
			overlay_triangle(ov, p_in, c_out, c_in, color)
		}
		p_in, p_out = c_in, c_out
	}
}

overlay_ellipse :: proc(ov: ^Overlay, center: Vec2, rx, ry: f64, color: Color, segments := 28) {
	if ov == nil || !is_positive_finite(rx) || !is_positive_finite(ry) || segments < 3 {
		return
	}
	step := math.TAU / f64(segments)
	prev := center + Vec2{rx, 0}
	for i in 1 ..= segments {
		ang := f64(i) * step
		cur := center + Vec2{math.cos(ang) * rx, math.sin(ang) * ry}
		overlay_triangle(ov, center, prev, cur, color)
		prev = cur
	}
}

overlay_rounded_rect :: proc(
	ov: ^Overlay,
	rect: Rect,
	corner_radius: f64,
	color: Color,
	corner_segments := 6,
) {
	if ov == nil || !is_positive_finite(rect.width) || !is_positive_finite(rect.height) {
		return
	}
	if !is_positive_finite(corner_radius) || corner_segments < 1 {
		overlay_rect(ov, rect, color)
		return
	}
	r := min(corner_radius, min(rect.width, rect.height) * 0.5)
	center := Vec2{rect.x + rect.width * 0.5, rect.y + rect.height * 0.5}
	// Four corner arc centers in CCW order starting from bottom-right.
	corners := [4]struct {
		c:     Vec2,
		start: f64,
	} {
		{{rect.x + rect.width - r, rect.y + r}, -math.PI * 0.5},
		{{rect.x + rect.width - r, rect.y + rect.height - r}, 0.0},
		{{rect.x + r, rect.y + rect.height - r}, math.PI * 0.5},
		{{rect.x + r, rect.y + r}, math.PI},
	}

	eps := min(1e-6, max(rect.width, rect.height) * 1e-6)
	eps2 := eps * eps
	first: Vec2
	prev: Vec2
	has_first := false
	step := (math.PI * 0.5) / f64(corner_segments)
	for corner in corners {
		for s in 0 ..= corner_segments {
			ang := corner.start + f64(s) * step
			pt := corner.c + Vec2{math.cos(ang) * r, math.sin(ang) * r}
			if !has_first {
				first = pt
				prev = pt
				has_first = true
			} else {
				d := pt - prev
				if d.x * d.x + d.y * d.y > eps2 {
					overlay_triangle(ov, center, prev, pt, color)
					prev = pt
				}
			}
		}
	}
	if has_first {
		d := first - prev
		if d.x * d.x + d.y * d.y > eps2 {
			overlay_triangle(ov, center, prev, first, color)
		}
	}
}

// Draws a connected strip of quads along `points` (useful for trails, scarves, laser beams).
overlay_ribbon :: proc(ov: ^Overlay, points: []Vec2, width: f64, color: Color) {
	overlay_ribbon_tapered(ov, points, width, width, color, color, false)
}

// Draws a ribbon along `points` tapering from `start_width`/`start_color` to `end_width`/`end_color`.
overlay_ribbon_tapered :: proc(
	ov: ^Overlay,
	points: []Vec2,
	start_width, end_width: f64,
	start_color, end_color: Color,
	round_caps := false,
) {
	overlay_ribbon_tapered_impl(
		ov,
		points,
		start_width,
		end_width,
		start_color,
		end_color,
		round_caps,
		nil,
	)
}

@(private)
overlay_ribbon_tapered_impl :: proc(
	ov: ^Overlay,
	points: []Vec2,
	start_width, end_width: f64,
	start_color, end_color: Color,
	round_caps := false,
	out_pair_checks: ^int = nil,
	out_clip_visits: ^int = nil,
) {
	if out_pair_checks != nil {
		out_pair_checks^ = 0
	}
	if out_clip_visits != nil {
		out_clip_visits^ = 0
	}
	if ov == nil ||
	   ov.vertex_count + 3 > len(ov.vertices) ||
	   len(points) < 2 ||
	   !is_finite(start_width) ||
	   !is_finite(end_width) ||
	   start_width < 0 ||
	   end_width < 0 ||
	   (start_width == 0 && end_width == 0) {
		return
	}
	lerp_color :: proc(a, b: Color, t: f64) -> Color {
		return Color {
			r = a.r + (b.r - a.r) * t,
			g = a.g + (b.g - a.g) * t,
			b = a.b + (b.b - a.b) * t,
			a = a.a + (b.a - a.a) * t,
		}
	}
	tri_cross :: proc(a, b, c: Vec2) -> f64 {
		return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
	}
	emit_tri_colored :: proc(ov: ^Overlay, a, b, c: Vec2, ca, cb, cc: Color) {
		ab := b - a
		ac := c - a
		bc := c - b
		max_e2 := max(
			ab.x * ab.x + ab.y * ab.y,
			max(ac.x * ac.x + ac.y * ac.y, bc.x * bc.x + bc.y * bc.y),
		)
		if max_e2 <= 0 ||
		   math.abs(tri_cross(a, b, c)) <= 1e-9 * max_e2 ||
		   ov.vertex_count + 3 > len(ov.vertices) {
			return
		}
		run := overlay_ensure_run(ov)
		if run == nil {
			return
		}
		i := ov.vertex_count
		ov.vertices[i + 0] = Overlay_Vertex {
			pos   = {f32(a.x), f32(a.y)},
			color = {f32(ca.r), f32(ca.g), f32(ca.b), f32(ca.a)},
		}
		ov.vertices[i + 1] = Overlay_Vertex {
			pos   = {f32(b.x), f32(b.y)},
			color = {f32(cb.r), f32(cb.g), f32(cb.b), f32(cb.a)},
		}
		ov.vertices[i + 2] = Overlay_Vertex {
			pos   = {f32(c.x), f32(c.y)},
			color = {f32(cc.r), f32(cc.g), f32(cc.b), f32(cc.a)},
		}
		ov.vertex_count += 3
		run.count += 3
	}
	Ribbon_Eps :: struct {
		pos:   f64,
		pos2:  f64,
		obb:   f64,
		plane: f64,
	}
	clip_poly_halfplane :: proc(
		in_p: []Vec2,
		in_c: []Color,
		plane_pt, plane_dir: Vec2,
		out_p: []Vec2,
		out_c: []Color,
		eps: Ribbon_Eps,
	) -> int {
		n := len(in_p)
		if n < 3 {
			return 0
		}
		out_n := 0
		denom_eps := eps.plane * 1e-3
		for i in 0 ..< n {
			a := in_p[i]
			b := in_p[(i + 1) % n]
			ca := in_c[i]
			cb := in_c[(i + 1) % n]
			da := (a.x - plane_pt.x) * plane_dir.x + (a.y - plane_pt.y) * plane_dir.y
			db := (b.x - plane_pt.x) * plane_dir.x + (b.y - plane_pt.y) * plane_dir.y
			a_in := da >= -eps.plane
			b_in := db >= -eps.plane
			if a_in {
				if out_n < len(out_p) &&
				   (out_n == 0 ||
						   math.abs(a.x - out_p[out_n - 1].x) > eps.pos ||
						   math.abs(a.y - out_p[out_n - 1].y) > eps.pos) {
					out_p[out_n] = a
					out_c[out_n] = ca
					out_n += 1
				}
			}
			if a_in != b_in {
				denom_d := da - db
				if math.abs(denom_d) > denom_eps {
					s := clamp(da / denom_d, 0.0, 1.0)
					ip := Vec2{a.x + (b.x - a.x) * s, a.y + (b.y - a.y) * s}
					ic := lerp_color(ca, cb, s)
					if out_n < len(out_p) &&
					   (out_n == 0 ||
							   math.abs(ip.x - out_p[out_n - 1].x) > eps.pos ||
							   math.abs(ip.y - out_p[out_n - 1].y) > eps.pos) {
						out_p[out_n] = ip
						out_c[out_n] = ic
						out_n += 1
					}
				}
			}
		}
		if out_n > 1 &&
		   math.abs(out_p[out_n - 1].x - out_p[0].x) <= eps.pos &&
		   math.abs(out_p[out_n - 1].y - out_p[0].y) <= eps.pos {
			out_n -= 1
		}
		return out_n
	}
	AABB :: struct {
		min_x, max_x, min_y, max_y: f64,
	}
	Emitted_Poly :: struct {
		q:       [4]Vec2,
		n:       int,
		aabb:    AABB,
		retired: bool,
	}
	OBB :: struct {
		center: Vec2,
		dir:    Vec2, // unit u-axis; v-axis is {-dir.y, dir.x}
		half_u: f64,
		half_v: f64,
	}
	OBB_Node :: struct {
		obb:        OBB,
		aabb:       AABB,
		start:      int, // inclusive index in emitted_polys
		end:        int, // exclusive index in emitted_polys
		left:       int, // -1 for leaf
		right:      int,
		parent:     int, // -1 for root
		live_count: int, // non-retired leaves in this subtree
		height:     int,
	}
	OBB_Forest :: struct {
		nodes:  []OBB_Node,
		node_n: int,
		roots:  [32]int,
		root_n: int,
	}
	Convex_Sub :: struct {
		poly:        []Vec2,
		aabb:        AABB,
		suffix_aabb: AABB,
		cw:          bool,
	}
	obb_from_pts :: proc(pts: []Vec2, dir: Vec2) -> OBB {
		dlen := math.sqrt(dir.x * dir.x + dir.y * dir.y)
		u := Vec2{dir.x / dlen, dir.y / dlen} if dlen > 1e-9 else Vec2{1, 0}
		v := Vec2{-u.y, u.x}
		min_u := pts[0].x * u.x + pts[0].y * u.y
		max_u := min_u
		min_v := pts[0].x * v.x + pts[0].y * v.y
		max_v := min_v
		for i in 1 ..< len(pts) {
			pu := pts[i].x * u.x + pts[i].y * u.y
			pv := pts[i].x * v.x + pts[i].y * v.y
			min_u = min(min_u, pu)
			max_u = max(max_u, pu)
			min_v = min(min_v, pv)
			max_v = max(max_v, pv)
		}
		cu := 0.5 * (min_u + max_u)
		cv := 0.5 * (min_v + max_v)
		return OBB {
			center = {cu * u.x + cv * v.x, cu * u.y + cv * v.y},
			dir = u,
			half_u = 0.5 * (max_u - min_u),
			half_v = 0.5 * (max_v - min_v),
		}
	}
	obb_from_range :: proc(emitted: []Emitted_Poly, start, end: int, dir: Vec2) -> OBB {
		dlen := math.sqrt(dir.x * dir.x + dir.y * dir.y)
		u := Vec2{dir.x / dlen, dir.y / dlen} if dlen > 1e-9 else Vec2{1, 0}
		v := Vec2{-u.y, u.x}
		has_pt := false
		min_u, max_u, min_v, max_v: f64
		for idx in start ..< end {
			ep := &emitted[idx]
			if ep.retired {
				continue
			}
			for j in 0 ..< ep.n {
				p := ep.q[j]
				pu := p.x * u.x + p.y * u.y
				pv := p.x * v.x + p.y * v.y
				if !has_pt {
					min_u, max_u = pu, pu
					min_v, max_v = pv, pv
					has_pt = true
				} else {
					min_u = min(min_u, pu)
					max_u = max(max_u, pu)
					min_v = min(min_v, pv)
					max_v = max(max_v, pv)
				}
			}
		}
		if !has_pt {
			return {}
		}
		cu := 0.5 * (min_u + max_u)
		cv := 0.5 * (min_v + max_v)
		return OBB {
			center = {cu * u.x + cv * v.x, cu * u.y + cv * v.y},
			dir = u,
			half_u = 0.5 * (max_u - min_u),
			half_v = 0.5 * (max_v - min_v),
		}
	}
	obb_overlaps :: proc(a, b: OBB, eps: Ribbon_Eps) -> bool {
		dx := b.center.x - a.center.x
		dy := b.center.y - a.center.y
		cos_t := math.abs(a.dir.x * b.dir.x + a.dir.y * b.dir.y)
		sin_t := math.abs(a.dir.x * b.dir.y - a.dir.y * b.dir.x)
		tol := eps.obb
		if math.abs(dx * a.dir.x + dy * a.dir.y) >=
		   a.half_u + b.half_u * cos_t + b.half_v * sin_t - tol {
			return false
		}
		if math.abs(dx * (-a.dir.y) + dy * a.dir.x) >=
		   a.half_v + b.half_u * sin_t + b.half_v * cos_t - tol {
			return false
		}
		if math.abs(dx * b.dir.x + dy * b.dir.y) >=
		   b.half_u + a.half_u * cos_t + a.half_v * sin_t - tol {
			return false
		}
		if math.abs(dx * (-b.dir.y) + dy * b.dir.x) >=
		   b.half_v + a.half_u * sin_t + a.half_v * cos_t - tol {
			return false
		}
		return true
	}
	poly_aabb :: proc(pts: []Vec2) -> AABB {
		b := AABB {
			min_x = pts[0].x,
			max_x = pts[0].x,
			min_y = pts[0].y,
			max_y = pts[0].y,
		}
		for i in 1 ..< len(pts) {
			b.min_x = min(b.min_x, pts[i].x)
			b.max_x = max(b.max_x, pts[i].x)
			b.min_y = min(b.min_y, pts[i].y)
			b.max_y = max(b.max_y, pts[i].y)
		}
		return b
	}
	aabb_union :: proc(a, b: AABB) -> AABB {
		return AABB {
			min_x = min(a.min_x, b.min_x),
			max_x = max(a.max_x, b.max_x),
			min_y = min(a.min_y, b.min_y),
			max_y = max(a.max_y, b.max_y),
		}
	}
	aabb_overlaps :: proc(a, b: AABB, eps: Ribbon_Eps) -> bool {
		return(
			a.max_x > b.min_x + eps.pos &&
			b.max_x > a.min_x + eps.pos &&
			a.max_y > b.min_y + eps.pos &&
			b.max_y > a.min_y + eps.pos \
		)
	}
	Clip_Poly :: struct {
		p:    [32]Vec2,
		c:    [32]Color,
		n:    int,
		aabb: AABB,
	}
	Clip_Work :: struct {
		poly:    Clip_Poly,
		sub_idx: int,
	}
	separated_by_edges :: proc(a: []Vec2, a_cw: bool, b: []Vec2, eps: Ribbon_Eps) -> bool {
		an := len(a)
		for i in 0 ..< an {
			ea := a[i]
			eb := a[(i + 1) % an]
			dx := eb.x - ea.x
			dy := eb.y - ea.y
			scale := math.abs(dx) + math.abs(dy)
			if scale <= eps.pos {
				continue
			}
			ox := -dy if a_cw else dy
			oy := dx if a_cw else -dx
			tol := -eps.obb * scale
			all_out := true
			for v in b {
				if (v.x - ea.x) * ox + (v.y - ea.y) * oy < tol {
					all_out = false
					break
				}
			}
			if all_out {
				return true
			}
		}
		return false
	}
	convex_disjoint :: proc(
		a: []Vec2,
		a_cw: bool,
		b: []Vec2,
		b_cw: bool,
		eps: Ribbon_Eps,
	) -> bool {
		return separated_by_edges(a, a_cw, b, eps) || separated_by_edges(b, b_cw, a, eps)
	}
	convex_contains_cw :: proc(outer, inner: []Vec2, eps: Ribbon_Eps) -> bool {
		on := len(outer)
		if on < 3 || len(inner) == 0 {
			return false
		}
		signed2 := 0.0
		max_scale := 0.0
		non_degen := 0
		for i in 0 ..< on {
			ea := outer[i]
			eb := outer[(i + 1) % on]
			signed2 += ea.x * eb.y - eb.x * ea.y
			dx := eb.x - ea.x
			dy := eb.y - ea.y
			scale := math.abs(dx) + math.abs(dy)
			if scale <= eps.pos {
				continue
			}
			max_scale = max(max_scale, scale)
			non_degen += 1
			ox := -dy
			oy := dx
			tol := eps.obb * scale
			for v in inner {
				if (v.x - ea.x) * ox + (v.y - ea.y) * oy > tol {
					return false
				}
			}
		}
		return non_degen >= 3 && signed2 < -1e-9 * max_scale * max_scale
	}
	// Iteratively subtracts each convex polygon in `subs` from a convex polygon using a
	// depth-first worklist with suffix-AABB pruning (O(1) stack depth and avoids quadratic
	// copying of finished pieces across remaining subtractors).
	emit_poly_subtract_list :: proc(
		ov: ^Overlay,
		init_p: []Vec2,
		init_c: []Color,
		init_cw: bool,
		subs: []Convex_Sub,
		work: ^[dynamic]Clip_Work,
		eps: Ribbon_Eps,
		clip_visits: ^int,
	) {
		if len(init_p) < 3 {
			return
		}
		if len(subs) == 0 {
			for i in 1 ..< len(init_p) - 1 {
				emit_tri_colored(
					ov,
					init_p[0],
					init_p[i],
					init_p[i + 1],
					init_c[0],
					init_c[i],
					init_c[i + 1],
				)
			}
			return
		}
		subs[len(subs) - 1].suffix_aabb = subs[len(subs) - 1].aabb
		for i := len(subs) - 2; i >= 0; i -= 1 {
			subs[i].suffix_aabb = aabb_union(subs[i].aabb, subs[i + 1].suffix_aabb)
		}

		emit_clip_poly :: proc(ov: ^Overlay, poly: ^Clip_Poly) {
			for i in 1 ..< poly.n - 1 {
				emit_tri_colored(
					ov,
					poly.p[0],
					poly.p[i],
					poly.p[i + 1],
					poly.c[0],
					poly.c[i],
					poly.c[i + 1],
				)
			}
		}

		// Keeps every queued polygon at <= 15 vertices by splitting along a convex diagonal
		// before pushing, so subsequent half-plane clips (<= 7 edges per sub) never hit [32].
		push_or_emit_poly :: proc(
			ov: ^Overlay,
			poly: ^Clip_Poly,
			next_idx: int,
			subs: []Convex_Sub,
			work: ^[dynamic]Clip_Work,
			eps: Ribbon_Eps,
		) {
			if poly.n < 3 {
				return
			}
			if next_idx >= len(subs) ||
			   !aabb_overlaps(poly.aabb, subs[next_idx].suffix_aabb, eps) {
				emit_clip_poly(ov, poly)
				return
			}
			if poly.n >= 16 {
				mid := poly.n / 2
				h1: Clip_Poly
				h1.n = mid + 1
				for i in 0 ..= mid {
					h1.p[i] = poly.p[i]
					h1.c[i] = poly.c[i]
				}
				h1.aabb = poly_aabb(h1.p[:h1.n])
				push_or_emit_poly(ov, &h1, next_idx, subs, work, eps)

				h2: Clip_Poly
				h2.p[0] = poly.p[0]
				h2.c[0] = poly.c[0]
				h2.n = 1
				for i in mid ..< poly.n {
					h2.p[h2.n] = poly.p[i]
					h2.c[h2.n] = poly.c[i]
					h2.n += 1
				}
				h2.aabb = poly_aabb(h2.p[:h2.n])
				push_or_emit_poly(ov, &h2, next_idx, subs, work, eps)
				return
			}
			if _, err := append(work, Clip_Work{poly = poly^, sub_idx = next_idx}); err != nil {
				emit_clip_poly(ov, poly)
			}
		}

		clear(work)
		init_poly: Clip_Poly
		init_poly.n = min(len(init_p), len(init_poly.p))
		for i in 0 ..< init_poly.n {
			init_poly.p[i] = init_p[i]
			init_poly.c[i] = init_c[i]
		}
		init_poly.aabb = poly_aabb(init_poly.p[:init_poly.n])
		push_or_emit_poly(ov, &init_poly, 0, subs, work, eps)

		rem: Clip_Poly
		ext: Clip_Poly
		nxt: Clip_Poly

		for len(work^) > 0 {
			if ov.vertex_count + 3 > len(ov.vertices) {
				break
			}
			item := pop(work)
			split := false
			for si := item.sub_idx; si < len(subs); si += 1 {
				sub := &subs[si]
				if clip_visits != nil {
					clip_visits^ += 1
				}
				if !aabb_overlaps(item.poly.aabb, sub.suffix_aabb, eps) {
					break
				}
				if len(sub.poly) < 3 ||
				   !aabb_overlaps(item.poly.aabb, sub.aabb, eps) ||
				   convex_disjoint(item.poly.p[:item.poly.n], init_cw, sub.poly, sub.cw, eps) {
					continue
				}
				rem = item.poly
				sub_n := len(sub.poly)
				for e in 0 ..< sub_n {
					if rem.n < 3 {
						break
					}
					ea := sub.poly[e]
					eb := sub.poly[(e + 1) % sub_n]
					edge := eb - ea
					elen := math.sqrt(edge.x * edge.x + edge.y * edge.y)
					if elen <= eps.pos {
						continue
					}
					out_n :=
						Vec2{-edge.y / elen, edge.x / elen} if sub.cw else Vec2{edge.y / elen, -edge.x / elen}
					ext.n = clip_poly_halfplane(
						rem.p[:rem.n],
						rem.c[:rem.n],
						ea,
						out_n,
						ext.p[:],
						ext.c[:],
						eps,
					)
					if ext.n >= 3 {
						ext.aabb = poly_aabb(ext.p[:ext.n])
						push_or_emit_poly(ov, &ext, si + 1, subs, work, eps)
					}
					nxt.n = clip_poly_halfplane(
						rem.p[:rem.n],
						rem.c[:rem.n],
						ea,
						Vec2{-out_n.x, -out_n.y},
						nxt.p[:],
						nxt.c[:],
						eps,
					)
					rem.n = nxt.n
					for i in 0 ..< rem.n {
						rem.p[i] = nxt.p[i]
						rem.c[i] = nxt.c[i]
					}
				}
				split = true
				break
			}
			if !split {
				emit_clip_poly(ov, &item.poly)
			}
		}
	}
	// Emits a CW convex polygon (3-vert bevel triangle or 4-vert body quad) clipped against
	// every earlier emitted polygon in `0 ..< limit` that intersects it.
	// Uses an incremental power-of-two OBB binary forest so straight, bent, and smoothly curved
	// trails prune disjoint subtrees in O(log N) per query without angle/run heuristics.
	emit_poly :: proc(
		ov: ^Overlay,
		pts: []Vec2,
		cols: []Color,
		emitted: []Emitted_Poly,
		emitted_n: ^int,
		limit: int,
		seg_dir: Vec2,
		forest: ^OBB_Forest,
		subs_buf: []Convex_Sub,
		sub_leaf_ids: []int,
		clip_work: ^[dynamic]Clip_Work,
		pair_checks: ^int,
		clip_visits: ^int,
		eps: Ribbon_Eps,
	) -> bool {
		pb := poly_aabb(pts)
		q_obb := obb_from_pts(pts, seg_dir)
		sub_n := 0
		if limit > 0 {
			dfs_stack: [32]int
			for r := forest.root_n - 1; r >= 0; r -= 1 {
				root_id := forest.roots[r]
				root := &forest.nodes[root_id]
				if root.live_count == 0 || root.start >= limit {
					continue
				}
				sp := 0
				dfs_stack[sp] = root_id
				sp += 1
				for sp > 0 {
					sp -= 1
					nid := dfs_stack[sp]
					node := &forest.nodes[nid]
					if pair_checks != nil {
						pair_checks^ += 1
					}
					if !aabb_overlaps(pb, node.aabb, eps) || !obb_overlaps(node.obb, q_obb, eps) {
						continue
					}
					if node.left < 0 {
						ep := &emitted[node.start]
						if !ep.retired && !convex_disjoint(pts, true, ep.q[:ep.n], true, eps) {
							subs_buf[sub_n] = Convex_Sub {
								poly = ep.q[:ep.n],
								aabb = ep.aabb,
								cw   = true,
							}
							sub_leaf_ids[sub_n] = nid
							sub_n += 1
						}
					} else {
						// Push left then right so newer geometry is visited first.
						if forest.nodes[node.left].live_count > 0 {
							dfs_stack[sp] = node.left
							sp += 1
						}
						if forest.nodes[node.right].live_count > 0 &&
						   forest.nodes[node.right].start < limit {
							dfs_stack[sp] = node.right
							sp += 1
						}
					}
				}
			}
		}
		vtx_before := ov.vertex_count
		if sub_n == 0 {
			for i in 1 ..< len(pts) - 1 {
				emit_tri_colored(ov, pts[0], pts[i], pts[i + 1], cols[0], cols[i], cols[i + 1])
			}
		} else {
			emit_poly_subtract_list(
				ov,
				pts,
				cols,
				true,
				subs_buf[:sub_n],
				clip_work,
				eps,
				clip_visits,
			)
		}
		// Skip indexing polygons that emitted no visible triangles (fully covered or degenerate)
		// so repeated retracing cannot grow the OBB forest without bound.
		if ov.vertex_count == vtx_before {
			return false
		}

		// Retire any earlier overlapping polygon completely contained in this polygon:
		// their union equals the new polygon alone, so keeping them alive only slows later queries.
		if ov.vertex_count + 3 <= len(ov.vertices) {
			for s in 0 ..< sub_n {
				lid := sub_leaf_ids[s]
				eidx := forest.nodes[lid].start
				if !emitted[eidx].retired &&
				   convex_contains_cw(pts, emitted[eidx].q[:emitted[eidx].n], eps) {
					emitted[eidx].retired = true
					for cur := lid; cur >= 0; cur = forest.nodes[cur].parent {
						forest.nodes[cur].live_count -= 1
					}
				}
			}
		}

		emitted_idx := emitted_n^
		ep := Emitted_Poly {
			n    = len(pts),
			aabb = pb,
		}
		for i in 0 ..< len(pts) {
			ep.q[i] = pts[i]
		}
		emitted[emitted_idx] = ep
		emitted_n^ = emitted_idx + 1

		leaf_id := forest.node_n
		forest.nodes[leaf_id] = OBB_Node {
			obb        = q_obb,
			aabb       = pb,
			start      = emitted_idx,
			end        = emitted_idx + 1,
			left       = -1,
			right      = -1,
			parent     = -1,
			live_count = 1,
			height     = 0,
		}
		forest.node_n += 1
		forest.roots[forest.root_n] = leaf_id
		forest.root_n += 1

		for forest.root_n >= 2 {
			r_id := forest.roots[forest.root_n - 1]
			l_id := forest.roots[forest.root_n - 2]
			l_node := forest.nodes[l_id]
			r_node := forest.nodes[r_id]
			if l_node.height != r_node.height {
				break
			}
			p_live := l_node.live_count + r_node.live_count
			p_obb: OBB
			p_aabb: AABB
			if l_node.live_count == 0 {
				p_obb = r_node.obb
				p_aabb = r_node.aabb
			} else if r_node.live_count == 0 {
				p_obb = l_node.obb
				p_aabb = l_node.aabb
			} else {
				avg_dir := l_node.obb.dir + r_node.obb.dir
				if avg_dir.x * avg_dir.x + avg_dir.y * avg_dir.y <= 1e-12 {
					avg_dir = l_node.obb.dir
				}
				p_obb = obb_from_range(emitted, l_node.start, r_node.end, avg_dir)
				p_aabb = aabb_union(l_node.aabb, r_node.aabb)
			}
			p_id := forest.node_n
			forest.nodes[p_id] = OBB_Node {
				obb        = p_obb,
				aabb       = p_aabb,
				start      = l_node.start,
				end        = r_node.end,
				left       = l_id,
				right      = r_id,
				parent     = -1,
				live_count = p_live,
				height     = l_node.height + 1,
			}
			forest.nodes[l_id].parent = p_id
			forest.nodes[r_id].parent = p_id
			forest.node_n += 1
			forest.roots[forest.root_n - 2] = p_id
			forest.root_n -= 1
		}
		return true
	}

	emit_semicircle :: proc(
		ov: ^Overlay,
		center: Vec2,
		radius: f64,
		start_angle: f64,
		p_start, p_end: Vec2,
		col: Color,
		clip_work: ^[dynamic]Clip_Work,
		eps: Ribbon_Eps,
		clip_visits: ^int,
		subs: []Convex_Sub = nil,
		out_poly: []Vec2 = nil,
		segments := 6,
	) -> int {
		if segments < 2 {
			return 0
		}
		step := math.PI / f64(segments)
		prev :=
			center +
			Vec2{math.cos(start_angle + step) * radius, math.sin(start_angle + step) * radius}
		out_n := 0
		if len(out_poly) >= segments + 1 {
			out_poly[0] = p_start
			out_poly[1] = prev
			out_n = 2
		}
		for k in 2 ..= segments {
			cur := p_end
			if k < segments {
				ang := start_angle + f64(k) * step
				cur = center + Vec2{math.cos(ang) * radius, math.sin(ang) * radius}
			}
			if out_n > 0 {
				out_poly[out_n] = cur
				out_n += 1
			}
			if len(subs) > 0 {
				tp := [3]Vec2{p_start, prev, cur}
				tc := [3]Color{col, col, col}
				emit_poly_subtract_list(ov, tp[:], tc[:], false, subs, clip_work, eps, clip_visits)
			} else {
				overlay_triangle(ov, p_start, prev, cur, col)
			}
			prev = cur
		}
		return out_n
	}

	next_distinct :: proc(
		points: []Vec2,
		start_idx: int,
		ref_pt: Vec2,
		pos_eps2: f64,
	) -> (
		pt: Vec2,
		idx: int,
		ok: bool,
	) {
		for j in start_idx ..< len(points) {
			d := points[j] - ref_pt
			if d.x * d.x + d.y * d.y > pos_eps2 {
				return points[j], j, true
			}
		}
		return {}, len(points), false
	}

	// Derive geometric tolerances from the ribbon's own scale so small coordinate spaces retain
	// accurate overlap clipping and deduplication while preserving pixel-scale constants.
	geom_extent := max(start_width, end_width)
	min_px, max_px := points[0].x, points[0].x
	min_py, max_py := points[0].y, points[0].y
	for p in points[1:] {
		min_px = min(min_px, p.x)
		max_px = max(max_px, p.x)
		min_py = min(min_py, p.y)
		max_py = max(max_py, p.y)
	}
	geom_extent = max(geom_extent, max(max_px - min_px, max_py - min_py))
	eps_scale := min(geom_extent, max(start_width, end_width))
	eps := Ribbon_Eps {
		pos   = min(1e-6, eps_scale * 1e-6),
		obb   = min(1e-7, eps_scale * 1e-7),
		plane = min(1e-9, eps_scale * 1e-9),
	}
	eps.pos2 = eps.pos * eps.pos

	// Count consecutive distinct positions so repeated trail samples preserve t=0 and t=1 endpoints.
	distinct_count := 1
	last_distinct := points[0]
	for i := 1; i < len(points); {
		pt, next_i, ok := next_distinct(points, i, last_distinct, eps.pos2)
		if !ok {
			break
		}
		distinct_count += 1
		last_distinct = pt
		i = next_i + 1
	}
	if distinct_count < 2 {
		return
	}

	prev_l, prev_r: Vec2
	prev_dir: Vec2
	prev_col: Color
	first_pt, last_pt: Vec2
	first_l, first_r, last_l, last_r: Vec2
	first_dir, last_dir: Vec2
	first_half, last_half: f64
	first_col, last_col: Color
	has_prev := false
	denom := f64(distinct_count - 1)

	can_clip := true
	// Each indexed polygon emits at least one 3-vertex triangle, so remaining vertex capacity
	// strictly bounds the number of indexed polygons regardless of input point count.
	remaining_tris := (len(ov.vertices) - ov.vertex_count) / 3
	max_polys := max(1, min(2 * distinct_count, remaining_tris))
	stack_polys: [128]Emitted_Poly
	heap_polys: []Emitted_Poly
	emitted_polys := stack_polys[:]
	if max_polys > len(stack_polys) {
		alloc_err: runtime.Allocator_Error
		heap_polys, alloc_err = make([]Emitted_Poly, max_polys)
		if alloc_err != nil || len(heap_polys) < max_polys {
			can_clip = false
		} else {
			emitted_polys = heap_polys
		}
	}
	defer if heap_polys != nil {
		delete(heap_polys)
	}
	emitted_n := 0

	stack_subs: [129]Convex_Sub
	heap_subs: []Convex_Sub
	subs_buf := stack_subs[:]
	if can_clip && max_polys + 1 > len(stack_subs) {
		alloc_err: runtime.Allocator_Error
		heap_subs, alloc_err = make([]Convex_Sub, max_polys + 1)
		if alloc_err != nil || len(heap_subs) < max_polys + 1 {
			can_clip = false
		} else {
			subs_buf = heap_subs
		}
	}
	defer if heap_subs != nil {
		delete(heap_subs)
	}

	stack_sub_leaves: [129]int
	heap_sub_leaves: []int
	sub_leaf_ids := stack_sub_leaves[:]
	if can_clip && max_polys + 1 > len(stack_sub_leaves) {
		alloc_err: runtime.Allocator_Error
		heap_sub_leaves, alloc_err = make([]int, max_polys + 1)
		if alloc_err != nil || len(heap_sub_leaves) < max_polys + 1 {
			can_clip = false
		} else {
			sub_leaf_ids = heap_sub_leaves
		}
	}
	defer if heap_sub_leaves != nil {
		delete(heap_sub_leaves)
	}

	stack_nodes: [256]OBB_Node
	heap_nodes: []OBB_Node
	forest := OBB_Forest {
		nodes = stack_nodes[:],
	}
	max_nodes := 2 * max_polys
	if can_clip && max_nodes > len(stack_nodes) {
		alloc_err: runtime.Allocator_Error
		heap_nodes, alloc_err = make([]OBB_Node, max_nodes)
		if alloc_err != nil || len(heap_nodes) < max_nodes {
			can_clip = false
		} else {
			forest.nodes = heap_nodes
		}
	}
	defer if heap_nodes != nil {
		delete(heap_nodes)
	}

	clip_work: [dynamic]Clip_Work
	defer delete(clip_work)

	just_split := false
	prev_indexed := false

	p_prev: Vec2
	p_cur := points[0]
	p_next, next_i, has_next := next_distinct(points, 1, p_cur, eps.pos2)

	for k in 0 ..< distinct_count {
		if ov.vertex_count + 3 > len(ov.vertices) {
			break
		}
		t := f64(k) / denom
		half := (start_width + (end_width - start_width) * t) * 0.5
		col := lerp_color(start_color, end_color, t)

		dir: Vec2
		join_half := half
		has_dir := false

		if k > 0 && has_next {
			in_d := p_cur - p_prev
			out_d := p_next - p_cur
			in_len := math.sqrt(in_d.x * in_d.x + in_d.y * in_d.y)
			out_len := math.sqrt(out_d.x * out_d.x + out_d.y * out_d.y)
			if in_len > eps.pos && out_len > eps.pos {
				in_dir := Vec2{in_d.x / in_len, in_d.y / in_len}
				out_dir := Vec2{out_d.x / out_len, out_d.y / out_len}
				bis := in_dir + out_dir
				bis_len := math.sqrt(bis.x * bis.x + bis.y * bis.y)
				// Only treat truly collinear 180-degree reversals as foldbacks (measured by
				// perpendicular deviation of either leg rather than an angle threshold that
				// long segments can defeat).
				perp_out := math.abs(out_d.x * (-in_dir.y) + out_d.y * in_dir.x)
				perp_in := math.abs(in_d.x * (-out_dir.y) + in_d.y * out_dir.x)
				is_foldback :=
					in_dir.x * out_dir.x + in_dir.y * out_dir.y < 0 &&
					max(perp_out, perp_in) <= eps.pos
				need_split := is_foldback || bis_len <= 1e-6
				if !need_split {
					cand_dir := Vec2{bis.x / bis_len, bis.y / bis_len}
					// Scale the miter along the bisector normal so its projection onto either
					// segment normal equals `half`; split to a bevel past a 2x miter limit.
					miter_cos := cand_dir.x * in_dir.x + cand_dir.y * in_dir.y
					if miter_cos < 0.5 {
						need_split = true
					} else {
						miter_half := half / miter_cos
						cand_n := Vec2{-cand_dir.y * miter_half, cand_dir.x * miter_half}
						cand_l := p_cur - cand_n
						cand_r := p_cur + cand_n
						next_half :=
							(start_width + (end_width - start_width) * (f64(k + 1) / denom)) * 0.5
						out_next_n := Vec2{-out_dir.y * next_half, out_dir.x * next_half}
						next_l := p_next - out_next_n
						next_r := p_next + out_next_n
						proj := math.abs(cand_n.x * out_dir.x + cand_n.y * out_dir.y)
						in_crossed :=
							has_prev &&
							((prev_l.x - p_cur.x) * cand_dir.x +
											(prev_l.y - p_cur.y) * cand_dir.y >=
										-eps.plane ||
									(prev_r.x - p_cur.x) * cand_dir.x +
											(prev_r.y - p_cur.y) * cand_dir.y >=
										-eps.plane)
						out_crossed :=
							(next_l.x - p_cur.x) * cand_dir.x +
									(next_l.y - p_cur.y) * cand_dir.y <=
								eps.plane ||
							(next_r.x - p_cur.x) * cand_dir.x +
									(next_r.y - p_cur.y) * cand_dir.y <=
								eps.plane
						prev_crossed :=
							has_prev &&
							((cand_l.x - p_prev.x) * prev_dir.x +
											(cand_l.y - p_prev.y) * prev_dir.y <=
										eps.plane ||
									(cand_r.x - p_prev.x) * prev_dir.x +
											(cand_r.y - p_prev.y) * prev_dir.y <=
										eps.plane)
						in_area_eps := 1e-9 * in_len * in_len
						out_area_eps := 1e-9 * out_len * out_len
						if proj >= min(in_len, out_len) ||
						   in_crossed ||
						   out_crossed ||
						   prev_crossed ||
						   (has_prev &&
								   (tri_cross(prev_l, prev_r, cand_r) > in_area_eps ||
										   tri_cross(prev_l, cand_r, cand_l) > in_area_eps)) ||
						   tri_cross(cand_l, cand_r, next_r) > out_area_eps ||
						   tri_cross(cand_l, next_r, next_l) > out_area_eps {
							need_split = true
						} else {
							dir = cand_dir
							join_half = miter_half
							has_dir = true
						}
					}
				}
				// Split fold-backs and overshooting turns so neither quad twists or reverses winding.
				if need_split {
					in_n := Vec2{-in_dir.y * half, in_dir.x * half}
					in_l := p_cur - in_n
					in_r := p_cur + in_n
					if has_prev {
						if !can_clip {
							emit_tri_colored(ov, prev_l, prev_r, in_r, prev_col, prev_col, col)
							emit_tri_colored(ov, prev_l, in_r, in_l, prev_col, col, col)
							prev_indexed = false
						} else {
							limit :=
								emitted_n if (just_split || !prev_indexed) else max(0, emitted_n - 1)
							qp := [4]Vec2{prev_l, prev_r, in_r, in_l}
							qc := [4]Color{prev_col, prev_col, col, col}
							prev_indexed = emit_poly(
								ov,
								qp[:],
								qc[:],
								emitted_polys,
								&emitted_n,
								limit,
								in_dir,
								&forest,
								subs_buf,
								sub_leaf_ids,
								&clip_work,
								out_pair_checks,
								out_clip_visits,
								eps,
							)
						}
						just_split = false
					}
					out_n := Vec2{-out_dir.y * half, out_dir.x * half}
					out_l := p_cur - out_n
					out_r := p_cur + out_n
					// For non-foldback splits, fill the outside corner with a clipped bevel
					// triangle and record it so later segments and caps clip against it too.
					// Exact foldbacks also set `just_split = true` so the return leg clips
					// uniformly against all earlier segments without double-blending.
					if has_prev && !is_foldback && half > 0 {
						turn := in_dir.x * out_dir.y - in_dir.y * out_dir.x
						if turn > 1e-9 || turn < -1e-9 {
							bp :=
								[3]Vec2{in_l, p_cur, out_l} if turn > 1e-9 else [3]Vec2{p_cur, in_r, out_r}
							if !can_clip {
								emit_tri_colored(ov, bp[0], bp[1], bp[2], col, col, col)
							} else {
								bc := [3]Color{col, col, col}
								_ = emit_poly(
									ov,
									bp[:],
									bc[:],
									emitted_polys,
									&emitted_n,
									emitted_n,
									in_dir,
									&forest,
									subs_buf,
									sub_leaf_ids,
									&clip_work,
									out_pair_checks,
									out_clip_visits,
									eps,
								)
							}
						}
						just_split = true
						prev_indexed = false
					} else if is_foldback {
						just_split = true
						prev_indexed = false
					}
					if !has_prev {
						first_pt = p_cur
						first_l = out_l
						first_r = out_r
						first_dir = out_dir
						first_half = half
						first_col = col
					}
					prev_l, prev_r = out_l, out_r
					prev_dir = out_dir
					prev_col = col
					last_pt = p_cur
					last_l = out_l
					last_r = out_r
					last_dir = out_dir
					last_half = half
					last_col = col
					has_prev = true
					p_prev = p_cur
					p_cur = p_next
					p_next, next_i, has_next = next_distinct(points, next_i + 1, p_cur, eps.pos2)
					continue
				}
			}
		} else {
			tangent := (p_next - p_cur) if k == 0 else (p_cur - p_prev)
			len_t := math.sqrt(tangent.x * tangent.x + tangent.y * tangent.y)
			if len_t > eps.pos {
				dir = Vec2{tangent.x / len_t, tangent.y / len_t}
				has_dir = true
			}
		}

		if has_dir {
			n := Vec2{-dir.y * join_half, dir.x * join_half}
			cur_l := p_cur - n
			cur_r := p_cur + n
			if !has_prev {
				first_pt = p_cur
				first_l = cur_l
				first_r = cur_r
				first_dir = dir
				first_half = half
				first_col = col
			} else {
				if !can_clip {
					emit_tri_colored(ov, prev_l, prev_r, cur_r, prev_col, prev_col, col)
					emit_tri_colored(ov, prev_l, cur_r, cur_l, prev_col, col, col)
					prev_indexed = false
				} else {
					limit := emitted_n if (just_split || !prev_indexed) else max(0, emitted_n - 1)
					seg_d := p_cur - p_prev
					seg_len := math.sqrt(seg_d.x * seg_d.x + seg_d.y * seg_d.y)
					seg_dir :=
						Vec2{seg_d.x / seg_len, seg_d.y / seg_len} if seg_len > eps.pos else dir
					qp := [4]Vec2{prev_l, prev_r, cur_r, cur_l}
					qc := [4]Color{prev_col, prev_col, col, col}
					prev_indexed = emit_poly(
						ov,
						qp[:],
						qc[:],
						emitted_polys,
						&emitted_n,
						limit,
						seg_dir,
						&forest,
						subs_buf,
						sub_leaf_ids,
						&clip_work,
						out_pair_checks,
						out_clip_visits,
						eps,
					)
				}
				just_split = false
			}
			prev_l, prev_r = cur_l, cur_r
			prev_dir = dir
			prev_col = col
			last_pt = p_cur
			last_l = cur_l
			last_r = cur_r
			last_dir = dir
			last_half = half
			last_col = col
			has_prev = true
		}

		if !has_next {
			break
		}
		p_prev = p_cur
		p_cur = p_next
		p_next, next_i, has_next = next_distinct(points, next_i + 1, p_cur, eps.pos2)
	}

	if round_caps && has_prev && ov.vertex_count + 3 <= len(ov.vertices) {
		start_cap_poly: [8]Vec2
		start_cap_n := 0
		if first_half > 0 {
			cap_aabb := AABB {
				min_x = first_pt.x - first_half,
				max_x = first_pt.x + first_half,
				min_y = first_pt.y - first_half,
				max_y = first_pt.y + first_half,
			}
			sub_n := 0
			for i in 1 ..< emitted_n {
				if !emitted_polys[i].retired &&
				   aabb_overlaps(cap_aabb, emitted_polys[i].aabb, eps) {
					subs_buf[sub_n] = Convex_Sub {
						poly = emitted_polys[i].q[:emitted_polys[i].n],
						aabb = emitted_polys[i].aabb,
						cw   = true,
					}
					sub_n += 1
				}
			}
			start_cap_n = emit_semicircle(
				ov,
				first_pt,
				first_half,
				math.atan2(first_dir.y, first_dir.x) + math.PI * 0.5,
				first_r,
				first_l,
				first_col,
				&clip_work,
				eps,
				out_clip_visits,
				subs = subs_buf[:sub_n],
				out_poly = start_cap_poly[:],
			)
		}
		if last_half > 0 {
			cap_aabb := AABB {
				min_x = last_pt.x - last_half,
				max_x = last_pt.x + last_half,
				min_y = last_pt.y - last_half,
				max_y = last_pt.y + last_half,
			}
			sub_n := 0
			end_cap_limit := max(0, emitted_n - 1) if prev_indexed else emitted_n
			for i in 0 ..< end_cap_limit {
				if !emitted_polys[i].retired &&
				   aabb_overlaps(cap_aabb, emitted_polys[i].aabb, eps) {
					subs_buf[sub_n] = Convex_Sub {
						poly = emitted_polys[i].q[:emitted_polys[i].n],
						aabb = emitted_polys[i].aabb,
						cw   = true,
					}
					sub_n += 1
				}
			}
			cap_d := last_pt - first_pt
			cap_r := first_half + last_half
			if start_cap_n >= 3 &&
			   sub_n < len(subs_buf) &&
			   cap_d.x * cap_d.x + cap_d.y * cap_d.y < cap_r * cap_r {
				subs_buf[sub_n] = Convex_Sub {
					poly = start_cap_poly[:start_cap_n],
					aabb = poly_aabb(start_cap_poly[:start_cap_n]),
					cw   = false,
				}
				sub_n += 1
			}
			emit_semicircle(
				ov,
				last_pt,
				last_half,
				math.atan2(last_dir.y, last_dir.x) - math.PI * 0.5,
				last_l,
				last_r,
				last_col,
				&clip_work,
				eps,
				out_clip_visits,
				subs = subs_buf[:sub_n],
			)
		}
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
	if ov.active_slot < 0 || ov.active_slot >= len(ov.slots) {
		return false
	}
	if ov.vertex_count == 0 || ov.run_count == 0 {
		return true
	}
	if !ov.proj_valid {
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
	if !overlay_slot_track_cmd(slot, cmd_buf) {
		return false
	}

	tex_w := int(target_tex->width())
	tex_h := int(target_tex->height())
	full_scissor := MTL.ScissorRect {
		x      = 0,
		y      = 0,
		width  = NS.UInteger(tex_w),
		height = NS.UInteger(tex_h),
	}

	u := Overlay_Uniforms {
		row0 = {
			f32(ov.proj_row0[0]),
			f32(ov.proj_row0[1]),
			f32(ov.proj_row0[2]),
			f32(ov.proj_row0[3]),
		},
		row1 = {
			f32(ov.proj_row1[0]),
			f32(ov.proj_row1[1]),
			f32(ov.proj_row1[2]),
			f32(ov.proj_row1[3]),
		},
	}
	enc->setVertexBuffer(slot.buf, 0, 0)
	enc->setVertexBytes(&u, size_of(u), 1)

	axis_aligned := overlay_proj_is_axis_aligned(ov)

	for i in 0 ..< ov.run_count {
		r := ov.runs[i]
		if r.count <= 0 {
			continue
		}
		clip_u: Overlay_Clip_Uniforms
		if r.has_scissor {
			sr, visible := overlay_scissor_to_metal(ov, r.scissor, tex_w, tex_h)
			if !visible {
				continue
			}
			enc->setScissorRect(sr)
			if !axis_aligned {
				clip_u = Overlay_Clip_Uniforms {
					clip_rect = {
						f32(r.scissor.x),
						f32(r.scissor.y),
						f32(r.scissor.x + r.scissor.width),
						f32(r.scissor.y + r.scissor.height),
					},
					use_clip  = 1,
				}
			}
		} else {
			enc->setScissorRect(full_scissor)
		}
		enc->setFragmentBytes(&clip_u, size_of(clip_u), 0)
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
overlay_proj_is_axis_aligned :: proc(ov: ^Overlay) -> bool {
	EPS :: 1e-12
	return(
		(math.abs(ov.proj_row0[1]) <= EPS && math.abs(ov.proj_row1[0]) <= EPS) ||
		(math.abs(ov.proj_row0[0]) <= EPS && math.abs(ov.proj_row1[1]) <= EPS) \
	)
}

@(private)
overlay_scissor_to_metal :: proc(
	ov: ^Overlay,
	rect: Rect,
	tex_w, tex_h: int,
) -> (
	sr: MTL.ScissorRect,
	visible: bool,
) {
	if ov == nil ||
	   tex_w <= 0 ||
	   tex_h <= 0 ||
	   !is_finite(rect.x) ||
	   !is_finite(rect.y) ||
	   !is_positive_finite(rect.width) ||
	   !is_positive_finite(rect.height) {
		return {}, false
	}

	corners := [4]Vec2 {
		{rect.x, rect.y},
		{rect.x + rect.width, rect.y},
		{rect.x + rect.width, rect.y + rect.height},
		{rect.x, rect.y + rect.height},
	}
	min_x := max(f64)
	max_x := -max(f64)
	min_y := max(f64)
	max_y := -max(f64)
	for p in corners {
		ndc_x := ov.proj_row0[0] * p.x + ov.proj_row0[1] * p.y + ov.proj_row0[2]
		ndc_y := ov.proj_row1[0] * p.x + ov.proj_row1[1] * p.y + ov.proj_row1[2]
		fb_x := (ndc_x * 0.5 + 0.5) * f64(tex_w)
		fb_y := (0.5 - ndc_y * 0.5) * f64(tex_h)
		min_x = min(min_x, fb_x)
		max_x = max(max_x, fb_x)
		min_y = min(min_y, fb_y)
		max_y = max(max_y, fb_y)
	}

	// Snap tiny floating-point drift on pixel-aligned edges before rounding outward.
	EPS :: 1e-6
	x0 := clamp(int(math.floor(min_x + EPS)), 0, tex_w)
	y0 := clamp(int(math.floor(min_y + EPS)), 0, tex_h)
	x1 := clamp(int(math.ceil(max_x - EPS)), 0, tex_w)
	y1 := clamp(int(math.ceil(max_y - EPS)), 0, tex_h)
	if x1 <= x0 || y1 <= y0 {
		return {}, false
	}
	return MTL.ScissorRect {
			x = NS.UInteger(x0),
			y = NS.UInteger(y0),
			width = NS.UInteger(x1 - x0),
			height = NS.UInteger(y1 - y0),
		},
		true
}

@(private = "file")
overlay_scissor_intersects_proj :: proc(ov: ^Overlay, rect: Rect) -> bool {
	if !ov.proj_valid {
		return true
	}
	corners := [4]Vec2 {
		{rect.x, rect.y},
		{rect.x + rect.width, rect.y},
		{rect.x + rect.width, rect.y + rect.height},
		{rect.x, rect.y + rect.height},
	}
	ndc: [4]Vec2
	min_x := max(f64)
	max_x := -max(f64)
	min_y := max(f64)
	max_y := -max(f64)
	for p, i in corners {
		nx := ov.proj_row0[0] * p.x + ov.proj_row0[1] * p.y + ov.proj_row0[2]
		ny := ov.proj_row1[0] * p.x + ov.proj_row1[1] * p.y + ov.proj_row1[2]
		ndc[i] = {nx, ny}
		min_x = min(min_x, nx)
		max_x = max(max_x, nx)
		min_y = min(min_y, ny)
		max_y = max(max_y, ny)
	}
	// Reject scissors that only touch [-1, 1]^2 within floating-point projection drift
	// (e.g. x=784 on 784-wide bounds mapping to 0.9999999999999998) so they cannot exhaust runs.
	NDC_EPS :: 1e-9
	if !(max_x > -1.0 + NDC_EPS &&
		   min_x < 1.0 - NDC_EPS &&
		   max_y > -1.0 + NDC_EPS &&
		   min_y < 1.0 - NDC_EPS) {
		return false
	}
	// Complete SAT against NDC [-1, 1]^2 using the projected parallelogram's two edge normals so
	// rotated clips whose AABB touches [-1, 1]^2 while lying outside it cannot exhaust draw runs.
	edges := [2]Vec2{ndc[1] - ndc[0], ndc[3] - ndc[0]}
	for e in edges {
		nx := -e.y
		ny := e.x
		r := math.abs(nx) + math.abs(ny)
		if r <= 0 {
			continue
		}
		p_min := max(f64)
		p_max := -max(f64)
		for q in ndc {
			proj := q.x * nx + q.y * ny
			p_min = min(p_min, proj)
			p_max = max(p_max, proj)
		}
		tol := r * NDC_EPS
		if p_max <= -r + tol || p_min >= r - tol {
			return false
		}
	}
	return true
}

@(private = "file")
overlay_ensure_run :: proc(ov: ^Overlay) -> ^Overlay_Run {
	if ov.current_has_scissor &&
	   (!overlay_scissor_is_valid(ov.current_scissor) ||
			   !overlay_scissor_intersects_proj(ov, ov.current_scissor)) {
		return nil
	}
	if ov.run_count > 0 {
		last := &ov.runs[ov.run_count - 1]
		if last.blend == ov.current_blend &&
		   last.has_scissor == ov.current_has_scissor &&
		   (!ov.current_has_scissor || last.scissor == ov.current_scissor) {
			return last
		}
	}
	if ov.run_count >= OVERLAY_MAX_RUNS {
		return nil
	}
	idx := ov.run_count
	ov.run_count += 1
	ov.runs[idx] = Overlay_Run {
		start       = ov.vertex_count,
		count       = 0,
		blend       = ov.current_blend,
		has_scissor = ov.current_has_scissor,
		scissor     = ov.current_scissor,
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
