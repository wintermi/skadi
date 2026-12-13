#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import SK "../spritekit"

Crop :: struct {
	using node: Node,
}

crop_raw :: proc(c: Crop) -> ^SK.CropNode {
	return (^SK.CropNode)(c.raw)
}

crop_create :: proc() -> Crop {
	return Crop{node = Node{raw = SK.CropNode.alloc()->init()}}
}

crop_mask :: proc(c: Crop) -> (mask: Node, ok: bool) {
	if c.raw == nil {
		return {}, false
	}
	raw := crop_raw(c)->maskNode()
	if raw == nil {
		return {}, false
	}
	return Node{raw = raw}, true
}

crop_set_mask :: proc(c: Crop, mask: Node) {
	if c.raw == nil {
		return
	}
	crop_raw(c)->setMaskNode(mask.raw)
}
