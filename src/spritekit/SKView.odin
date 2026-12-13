#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import "base:intrinsics"
import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKViewDelegate")
ViewDelegate :: struct {
	using _: intrinsics.objc_object,
	using _: NS.ObjectProtocol,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = ViewDelegate, objc_selector = "view:shouldRenderAtTime:", objc_name = "view")
	ViewDelegate_view :: proc(self: ^ViewDelegate, view: ^View, time: NS.TimeInterval) -> bool ---
}

@(objc_class = "SKView", objc_superclass = NS.View)
View :: struct {
	using _: NS.View,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = View, objc_selector = "isPaused", objc_name = "isPaused")
	View_isPaused :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setPaused:", objc_name = "setPaused")
	View_setPaused :: proc(self: ^View, paused: bool) ---

	@(objc_type = View, objc_selector = "showsFPS", objc_name = "showsFPS")
	View_showsFPS :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setShowsFPS:", objc_name = "setShowsFPS")
	View_setShowsFPS :: proc(self: ^View, showsFPS: bool) ---

	@(objc_type = View, objc_selector = "showsDrawCount", objc_name = "showsDrawCount")
	View_showsDrawCount :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setShowsDrawCount:", objc_name = "setShowsDrawCount")
	View_setShowsDrawCount :: proc(self: ^View, showsDrawCount: bool) ---

	@(objc_type = View, objc_selector = "showsNodeCount", objc_name = "showsNodeCount")
	View_showsNodeCount :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setShowsNodeCount:", objc_name = "setShowsNodeCount")
	View_setShowsNodeCount :: proc(self: ^View, showsNodeCount: bool) ---

	@(objc_type = View, objc_selector = "showsQuadCount", objc_name = "showsQuadCount")
	View_showsQuadCount :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setShowsQuadCount:", objc_name = "setShowsQuadCount")
	View_setShowsQuadCount :: proc(self: ^View, showsQuadCount: bool) ---

	@(objc_type = View, objc_selector = "showsPhysics", objc_name = "showsPhysics")
	View_showsPhysics :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setShowsPhysics:", objc_name = "setShowsPhysics")
	View_setShowsPhysics :: proc(self: ^View, showsPhysics: bool) ---

	@(objc_type = View, objc_selector = "showsFields", objc_name = "showsFields")
	View_showsFields :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setShowsFields:", objc_name = "setShowsFields")
	View_setShowsFields :: proc(self: ^View, showsFields: bool) ---

	@(objc_type = View, objc_selector = "isAsynchronous", objc_name = "isAsynchronous")
	View_isAsynchronous :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setAsynchronous:", objc_name = "setAsynchronous")
	View_setAsynchronous :: proc(self: ^View, asynchronous: bool) ---

	@(objc_type = View, objc_selector = "allowsTransparency", objc_name = "allowsTransparency")
	View_allowsTransparency :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setAllowsTransparency:", objc_name = "setAllowsTransparency")
	View_setAllowsTransparency :: proc(self: ^View, allowsTransparency: bool) ---

	@(objc_type = View, objc_selector = "ignoresSiblingOrder", objc_name = "ignoresSiblingOrder")
	View_ignoresSiblingOrder :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setIgnoresSiblingOrder:", objc_name = "setIgnoresSiblingOrder")
	View_setIgnoresSiblingOrder :: proc(self: ^View, ignoresSiblingOrder: bool) ---

	@(objc_type = View, objc_selector = "shouldCullNonVisibleNodes", objc_name = "shouldCullNonVisibleNodes")
	View_shouldCullNonVisibleNodes :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setShouldCullNonVisibleNodes:", objc_name = "setShouldCullNonVisibleNodes")
	View_setShouldCullNonVisibleNodes :: proc(self: ^View, shouldCullNonVisibleNodes: bool) ---

	@(objc_type = View, objc_selector = "preferredFramesPerSecond", objc_name = "preferredFramesPerSecond")
	View_preferredFramesPerSecond :: proc(self: ^View) -> NS.Integer ---

	@(objc_type = View, objc_selector = "setPreferredFramesPerSecond:", objc_name = "setPreferredFramesPerSecond")
	View_setPreferredFramesPerSecond :: proc(self: ^View, preferredFramesPerSecond: NS.Integer) ---

	@(objc_type = View, objc_selector = "disableDepthStencilBuffer", objc_name = "disableDepthStencilBuffer")
	View_disableDepthStencilBuffer :: proc(self: ^View) -> bool ---

	@(objc_type = View, objc_selector = "setDisableDepthStencilBuffer:", objc_name = "setDisableDepthStencilBuffer")
	View_setDisableDepthStencilBuffer :: proc(self: ^View, disableDepthStencilBuffer: bool) ---

	@(objc_type = View, objc_selector = "delegate", objc_name = "delegate")
	View_delegate :: proc(self: ^View) -> ^ViewDelegate ---

	@(objc_type = View, objc_selector = "setDelegate:", objc_name = "setDelegate")
	View_setDelegate :: proc(self: ^View, delegate: ^ViewDelegate) ---

	@(objc_type = View, objc_selector = "presentScene:", objc_name = "presentScene_")
	View_presentScene_ :: proc(self: ^View, scene: ^Scene) ---

	@(objc_type = View, objc_selector = "presentScene:transition:", objc_name = "presentScene_transition")
	View_presentScene_transition :: proc(self: ^View, scene: ^Scene, transition: ^Transition) ---

	@(objc_type = View, objc_selector = "scene", objc_name = "scene")
	View_scene :: proc(self: ^View) -> ^Scene ---

	@(objc_type = View, objc_selector = "textureFromNode:", objc_name = "textureFromNode_")
	View_textureFromNode_ :: proc(self: ^View, node: ^Node) -> ^Texture ---

	@(objc_type = View, objc_selector = "textureFromNode:crop:", objc_name = "textureFromNode_crop")
	View_textureFromNode_crop :: proc(self: ^View, node: ^Node, crop: CG.Rect) -> ^Texture ---

	@(objc_type = View, objc_selector = "convertPoint:toScene:", objc_name = "convertPoint_toScene")
	View_convertPoint_toScene :: proc(self: ^View, point: CG.Point, scene: ^Scene) -> CG.Point ---

	@(objc_type = View, objc_selector = "convertPoint:fromScene:", objc_name = "convertPoint_fromScene")
	View_convertPoint_fromScene :: proc(self: ^View, point: CG.Point, scene: ^Scene) -> CG.Point ---
}

@(objc_type = View, objc_name = "presentScene")
View_presentScene :: proc {
	View_presentScene_,
	View_presentScene_transition,
}

@(objc_type = View, objc_name = "textureFromNode")
View_textureFromNode :: proc {
	View_textureFromNode_,
	View_textureFromNode_crop,
}
