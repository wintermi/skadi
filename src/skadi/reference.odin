#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Reference :: struct {
	using node: Node,
}

reference_raw :: proc(r: Reference) -> ^SK.ReferenceNode {
	return (^SK.ReferenceNode)(r.raw)
}

reference_create_file :: proc(filename: string) -> (r: Reference, ok: bool) {
	if len(filename) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(filename)
	defer ns->release()
	raw := SK.ReferenceNode.alloc()->initWithFileNamed(ns)
	if raw == nil {
		return {}, false
	}
	return Reference{node = Node{raw = raw}}, true
}

reference_create_file_path :: proc(path: string) -> (r: Reference, ok: bool) {
	if len(path) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	ns := ns_string_from_odin(path)
	defer ns->release()
	url := NS.URL.fileURLWithPath(ns)
	if url == nil {
		return {}, false
	}
	raw := SK.ReferenceNode.alloc()->initWithURL(url)
	if raw == nil {
		return {}, false
	}
	return Reference{node = Node{raw = raw}}, true
}

reference_resolve :: proc(r: Reference) {
	if r.raw == nil {
		return
	}
	reference_raw(r)->resolveReferenceNode()
}
