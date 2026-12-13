#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import NS "vendor:darwin/AppKit"

@(objc_class = "SKReferenceNode", objc_superclass = Node)
ReferenceNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = ReferenceNode, objc_selector = "initWithURL:", objc_name = "initWithURL")
	ReferenceNode_initWithURL :: proc(self: ^ReferenceNode, url: ^NS.URL) -> instancetype ---

	@(objc_type = ReferenceNode, objc_selector = "initWithFileNamed:", objc_name = "initWithFileNamed")
	ReferenceNode_initWithFileNamed :: proc(self: ^ReferenceNode, fileName: ^NS.String) -> instancetype ---

	@(objc_type = ReferenceNode, objc_selector = "referenceNodeWithFileNamed:", objc_name = "referenceNodeWithFileNamed", objc_is_class_method = true)
	ReferenceNode_referenceNodeWithFileNamed :: proc(fileName: ^NS.String) -> instancetype ---

	@(objc_type = ReferenceNode, objc_selector = "referenceNodeWithURL:", objc_name = "referenceNodeWithURL", objc_is_class_method = true)
	ReferenceNode_referenceNodeWithURL :: proc(referenceURL: ^NS.URL) -> instancetype ---

	@(objc_type = ReferenceNode, objc_selector = "didLoadReferenceNode:", objc_name = "didLoadReferenceNode")
	ReferenceNode_didLoadReferenceNode :: proc(self: ^ReferenceNode, node: ^Node) ---

	@(objc_type = ReferenceNode, objc_selector = "resolveReferenceNode", objc_name = "resolveReferenceNode")
	ReferenceNode_resolveReferenceNode :: proc(self: ^ReferenceNode) ---
}
