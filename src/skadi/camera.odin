#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import SK "../spritekit"

Camera :: struct {
	using node: Node,
}

camera_raw :: proc(c: Camera) -> ^SK.CameraNode {
	return (^SK.CameraNode)(c.raw)
}

camera_create :: proc() -> Camera {
	return Camera{node = Node{raw = SK.CameraNode.alloc()->init()}}
}

camera_contains_node :: proc(c: Camera, n: Node) -> bool {
	if c.raw == nil || n.raw == nil {
		return false
	}
	return camera_raw(c)->containsNode(n.raw)
}
