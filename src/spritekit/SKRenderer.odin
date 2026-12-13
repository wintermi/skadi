#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"
import MTL "vendor:darwin/Metal"

@(objc_class = "SKRenderer", objc_superclass = NS.Object)
Renderer :: struct {
	using _: NS.Object,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Renderer, objc_selector = "rendererWithDevice:", objc_name = "rendererWithDevice", objc_is_class_method = true)
	Renderer_rendererWithDevice :: proc(device: ^MTL.Device) -> ^Renderer ---

	@(objc_type = Renderer, objc_selector = "renderWithViewport:commandBuffer:renderPassDescriptor:", objc_name = "renderWithViewport_commandBuffer_renderPassDescriptor")
	Renderer_renderWithViewport_commandBuffer_renderPassDescriptor :: proc(self: ^Renderer, viewport: CG.Rect, commandBuffer: ^MTL.CommandBuffer, renderPassDescriptor: ^MTL.RenderPassDescriptor) ---

	@(objc_type = Renderer, objc_selector = "renderWithViewport:renderCommandEncoder:renderPassDescriptor:commandQueue:", objc_name = "renderWithViewport_renderCommandEncoder_renderPassDescriptor_commandQueue")
	Renderer_renderWithViewport_renderCommandEncoder_renderPassDescriptor_commandQueue :: proc(self: ^Renderer, viewport: CG.Rect, renderCommandEncoder: ^MTL.RenderCommandEncoder, renderPassDescriptor: ^MTL.RenderPassDescriptor, commandQueue: ^MTL.CommandQueue) ---

	@(objc_type = Renderer, objc_selector = "updateAtTime:", objc_name = "updateAtTime")
	Renderer_updateAtTime :: proc(self: ^Renderer, currentTime: NS.TimeInterval) ---

	@(objc_type = Renderer, objc_selector = "scene", objc_name = "scene")
	Renderer_scene :: proc(self: ^Renderer) -> ^Scene ---

	@(objc_type = Renderer, objc_selector = "setScene:", objc_name = "setScene")
	Renderer_setScene :: proc(self: ^Renderer, scene: ^Scene) ---

	@(objc_type = Renderer, objc_selector = "ignoresSiblingOrder", objc_name = "ignoresSiblingOrder")
	Renderer_ignoresSiblingOrder :: proc(self: ^Renderer) -> bool ---

	@(objc_type = Renderer, objc_selector = "setIgnoresSiblingOrder:", objc_name = "setIgnoresSiblingOrder")
	Renderer_setIgnoresSiblingOrder :: proc(self: ^Renderer, ignoresSiblingOrder: bool) ---

	@(objc_type = Renderer, objc_selector = "shouldCullNonVisibleNodes", objc_name = "shouldCullNonVisibleNodes")
	Renderer_shouldCullNonVisibleNodes :: proc(self: ^Renderer) -> bool ---

	@(objc_type = Renderer, objc_selector = "setShouldCullNonVisibleNodes:", objc_name = "setShouldCullNonVisibleNodes")
	Renderer_setShouldCullNonVisibleNodes :: proc(self: ^Renderer, shouldCullNonVisibleNodes: bool) ---

	@(objc_type = Renderer, objc_selector = "showsDrawCount", objc_name = "showsDrawCount")
	Renderer_showsDrawCount :: proc(self: ^Renderer) -> bool ---

	@(objc_type = Renderer, objc_selector = "setShowsDrawCount:", objc_name = "setShowsDrawCount")
	Renderer_setShowsDrawCount :: proc(self: ^Renderer, showsDrawCount: bool) ---

	@(objc_type = Renderer, objc_selector = "showsNodeCount", objc_name = "showsNodeCount")
	Renderer_showsNodeCount :: proc(self: ^Renderer) -> bool ---

	@(objc_type = Renderer, objc_selector = "setShowsNodeCount:", objc_name = "setShowsNodeCount")
	Renderer_setShowsNodeCount :: proc(self: ^Renderer, showsNodeCount: bool) ---

	@(objc_type = Renderer, objc_selector = "showsQuadCount", objc_name = "showsQuadCount")
	Renderer_showsQuadCount :: proc(self: ^Renderer) -> bool ---

	@(objc_type = Renderer, objc_selector = "setShowsQuadCount:", objc_name = "setShowsQuadCount")
	Renderer_setShowsQuadCount :: proc(self: ^Renderer, showsQuadCount: bool) ---

	@(objc_type = Renderer, objc_selector = "showsPhysics", objc_name = "showsPhysics")
	Renderer_showsPhysics :: proc(self: ^Renderer) -> bool ---

	@(objc_type = Renderer, objc_selector = "setShowsPhysics:", objc_name = "setShowsPhysics")
	Renderer_setShowsPhysics :: proc(self: ^Renderer, showsPhysics: bool) ---

	@(objc_type = Renderer, objc_selector = "showsFields", objc_name = "showsFields")
	Renderer_showsFields :: proc(self: ^Renderer) -> bool ---

	@(objc_type = Renderer, objc_selector = "setShowsFields:", objc_name = "setShowsFields")
	Renderer_setShowsFields :: proc(self: ^Renderer, showsFields: bool) ---
}

@(objc_type = Renderer, objc_name = "renderWithViewport")
Renderer_renderWithViewport :: proc {
	Renderer_renderWithViewport_commandBuffer_renderPassDescriptor,
	Renderer_renderWithViewport_renderCommandEncoder_renderPassDescriptor_commandQueue,
}
