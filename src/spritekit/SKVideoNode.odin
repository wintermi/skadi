#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import AV "vendor:darwin/AVFoundation"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKVideoNode", objc_superclass = Node)
VideoNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = VideoNode, objc_selector = "videoNodeWithAVPlayer:", objc_name = "videoNodeWithAVPlayer", objc_is_class_method = true)
	VideoNode_videoNodeWithAVPlayer :: proc(player: ^AV.Player) -> ^VideoNode ---

	@(objc_type = VideoNode, objc_selector = "videoNodeWithFileNamed:", objc_name = "videoNodeWithFileNamed", objc_is_class_method = true)
	VideoNode_videoNodeWithFileNamed :: proc(videoFile: ^NS.String) -> ^VideoNode ---

	@(objc_type = VideoNode, objc_selector = "videoNodeWithURL:", objc_name = "videoNodeWithURL", objc_is_class_method = true)
	VideoNode_videoNodeWithURL :: proc(videoURL: ^NS.URL) -> ^VideoNode ---

	@(objc_type = VideoNode, objc_selector = "initWithAVPlayer:", objc_name = "initWithAVPlayer")
	VideoNode_initWithAVPlayer :: proc(self: ^VideoNode, player: ^AV.Player) -> instancetype ---

	@(objc_type = VideoNode, objc_selector = "initWithFileNamed:", objc_name = "initWithFileNamed")
	VideoNode_initWithFileNamed :: proc(self: ^VideoNode, videoFile: ^NS.String) -> instancetype ---

	@(objc_type = VideoNode, objc_selector = "initWithURL:", objc_name = "initWithURL")
	VideoNode_initWithURL :: proc(self: ^VideoNode, url: ^NS.URL) -> instancetype ---

	@(objc_type = VideoNode, objc_selector = "play", objc_name = "play")
	VideoNode_play :: proc(self: ^VideoNode) ---

	@(objc_type = VideoNode, objc_selector = "pause", objc_name = "pause")
	VideoNode_pause :: proc(self: ^VideoNode) ---

	@(objc_type = VideoNode, objc_selector = "size", objc_name = "size")
	VideoNode_size :: proc(self: ^VideoNode) -> CG.Size ---

	@(objc_type = VideoNode, objc_selector = "setSize:", objc_name = "setSize")
	VideoNode_setSize :: proc(self: ^VideoNode, size: CG.Size) ---

	@(objc_type = VideoNode, objc_selector = "anchorPoint", objc_name = "anchorPoint")
	VideoNode_anchorPoint :: proc(self: ^VideoNode) -> CG.Point ---

	@(objc_type = VideoNode, objc_selector = "setAnchorPoint:", objc_name = "setAnchorPoint")
	VideoNode_setAnchorPoint :: proc(self: ^VideoNode, anchorPoint: CG.Point) ---
}
