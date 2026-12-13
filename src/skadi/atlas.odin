#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Texture_Atlas :: struct {
	raw: ^SK.TextureAtlas,
}

texture_atlas_create_named :: proc(name: string) -> (atlas: Texture_Atlas, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.TextureAtlas.atlasNamed(ns)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Texture_Atlas{raw = raw}, true
}

texture_atlas_texture_named :: proc(
	atlas: Texture_Atlas,
	name: string,
) -> (
	tex: Texture,
	ok: bool,
) {
	if atlas.raw == nil || len(name) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := atlas.raw->textureNamed(ns)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Texture{raw = raw}, true
}

texture_atlas_names :: proc(
	atlas: Texture_Atlas,
	allocator := context.temp_allocator,
) -> []string {
	if atlas.raw == nil {
		return nil
	}
	scoped_autoreleasepool()
	arr := atlas.raw->textureNames()
	if arr == nil {
		return nil
	}
	count := int(arr->count())
	if count == 0 {
		return nil
	}
	out := make([]string, count, allocator)
	for i in 0 ..< count {
		ns := (^NS.String)(arr->objectAtIndex(NS.UInteger(i)))
		out[i] = odin_string_from_ns(ns, allocator)
	}
	return out
}

texture_atlas_retain :: proc(atlas: Texture_Atlas) -> Texture_Atlas {
	if atlas.raw != nil {
		atlas.raw->retain()
	}
	return atlas
}

texture_atlas_destroy :: proc(atlas: ^Texture_Atlas) {
	if atlas != nil && atlas.raw != nil {
		atlas.raw->release()
		atlas.raw = nil
	}
}
