#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import NS "vendor:darwin/AppKit"
import MTL "vendor:darwin/Metal"

import SK "../spritekit"

// Renders a SpriteKit scene into a custom Metal command buffer or render pass.
Renderer :: struct {
	raw: ^SK.Renderer,
}

renderer_create :: proc(device: ^MTL.Device) -> (r: Renderer, ok: bool) {
	if device == nil {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.Renderer.rendererWithDevice(device)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Renderer{raw = raw}, true
}

renderer_create_default :: proc() -> (r: Renderer, ok: bool) {
	device := MTL.CreateSystemDefaultDevice()
	if device == nil {
		return {}, false
	}
	defer device->release()
	return renderer_create(device)
}

renderer_destroy :: proc(r: ^Renderer) {
	if r != nil && r.raw != nil {
		r.raw->release()
		r.raw = nil
	}
}

renderer_scene :: proc(r: Renderer) -> (s: Scene, ok: bool) {
	if r.raw == nil {
		return {}, false
	}
	raw := r.raw->scene()
	if raw == nil {
		return {}, false
	}
	return Scene{node = Node{raw = raw}}, true
}

renderer_set_scene :: proc(r: Renderer, s: Scene) {
	if r.raw == nil {
		return
	}
	r.raw->setScene(scene_raw(s))
}

renderer_update :: proc(r: Renderer, current_time: f64) {
	if r.raw == nil {
		return
	}
	r.raw->updateAtTime(NS.TimeInterval(current_time))
}

renderer_render :: proc(
	r: Renderer,
	viewport: Rect,
	command_buffer: ^MTL.CommandBuffer,
	render_pass: ^MTL.RenderPassDescriptor,
) {
	if r.raw == nil || command_buffer == nil || render_pass == nil {
		return
	}
	r.raw->renderWithViewport(rect_to_cg(viewport), command_buffer, render_pass)
}

renderer_render_with_encoder :: proc(
	r: Renderer,
	viewport: Rect,
	encoder: ^MTL.RenderCommandEncoder,
	render_pass: ^MTL.RenderPassDescriptor,
	command_queue: ^MTL.CommandQueue,
) {
	if r.raw == nil || encoder == nil || render_pass == nil || command_queue == nil {
		return
	}
	r.raw->renderWithViewport(rect_to_cg(viewport), encoder, render_pass, command_queue)
}

renderer_set_ignores_sibling_order :: proc(r: Renderer, ignore: bool) {
	if r.raw == nil {
		return
	}
	r.raw->setIgnoresSiblingOrder(ignore)
}

renderer_set_shows_physics :: proc(r: Renderer, show: bool) {
	if r.raw == nil {
		return
	}
	r.raw->setShowsPhysics(show)
}
