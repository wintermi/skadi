#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import NS "vendor:darwin/AppKit"

@(objc_class = "SKCameraNode", objc_superclass = Node)
CameraNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = CameraNode, objc_selector = "containsNode:", objc_name = "containsNode")
	CameraNode_containsNode :: proc(self: ^CameraNode, node: ^Node) -> bool ---

	@(objc_type = CameraNode, objc_selector = "containedNodeSet", objc_name = "containedNodeSet")
	CameraNode_containedNodeSet :: proc(self: ^CameraNode) -> ^NS.Set ---
}
