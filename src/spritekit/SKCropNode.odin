#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

@(objc_class = "SKCropNode", objc_superclass = Node)
CropNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = CropNode, objc_selector = "maskNode", objc_name = "maskNode")
	CropNode_maskNode :: proc(self: ^CropNode) -> ^Node ---

	@(objc_type = CropNode, objc_selector = "setMaskNode:", objc_name = "setMaskNode")
	CropNode_setMaskNode :: proc(self: ^CropNode, maskNode: ^Node) ---
}
