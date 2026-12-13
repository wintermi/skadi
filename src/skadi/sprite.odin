#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import SK "../spritekit"

Sprite :: struct {
	using node: Node,
}

sprite_raw :: proc(s: Sprite) -> ^SK.SpriteNode {
	return (^SK.SpriteNode)(s.raw)
}

sprite_create_color :: proc(color: Color, size: Size) -> Sprite {
	scoped_autoreleasepool()
	raw := SK.SpriteNode.alloc()->initWithColor(color_to_ns(color), size_to_cg(size))
	return Sprite{node = Node{raw = raw}}
}

sprite_create_texture :: proc(tex: Texture) -> Sprite {
	raw := SK.SpriteNode.alloc()->initWithTexture(tex.raw)
	return Sprite{node = Node{raw = raw}}
}

sprite_create_texture_sized :: proc(tex: Texture, color: Color, size: Size) -> Sprite {
	scoped_autoreleasepool()
	raw := SK.SpriteNode.alloc()->initWithTexture(tex.raw, color_to_ns(color), size_to_cg(size))
	return Sprite{node = Node{raw = raw}}
}

sprite_create_image :: proc(name: string) -> Sprite {
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.SpriteNode.alloc()->initWithImageNamed(ns)
	return Sprite{node = Node{raw = raw}}
}

sprite_size :: proc(s: Sprite) -> Size {
	if s.raw == nil {
		return {}
	}
	return cg_to_size(sprite_raw(s)->size())
}

sprite_set_size :: proc(s: Sprite, size: Size) {
	if s.raw == nil {
		return
	}
	sprite_raw(s)->setSize(size_to_cg(size))
}

sprite_anchor_point :: proc(s: Sprite) -> Vec2 {
	if s.raw == nil {
		return {}
	}
	return cg_point_to_vec2(sprite_raw(s)->anchorPoint())
}

sprite_set_anchor_point :: proc(s: Sprite, anchor: Vec2) {
	if s.raw == nil {
		return
	}
	sprite_raw(s)->setAnchorPoint(vec2_to_cg_point(anchor))
}

sprite_color :: proc(s: Sprite) -> Color {
	if s.raw == nil {
		return COLOR_CLEAR
	}
	scoped_autoreleasepool()
	return color_from_ns(sprite_raw(s)->color())
}

sprite_set_color :: proc(s: Sprite, color: Color) {
	if s.raw == nil {
		return
	}
	scoped_autoreleasepool()
	sprite_raw(s)->setColor(color_to_ns(color))
}

sprite_color_blend_factor :: proc(s: Sprite) -> f64 {
	if s.raw == nil {
		return 0
	}
	return f64(sprite_raw(s)->colorBlendFactor())
}

sprite_set_color_blend_factor :: proc(s: Sprite, factor: f64) {
	if s.raw == nil {
		return
	}
	sprite_raw(s)->setColorBlendFactor(factor)
}

sprite_blend_mode :: proc(s: Sprite) -> Blend_Mode {
	if s.raw == nil {
		return .Alpha
	}
	return sprite_raw(s)->blendMode()
}

sprite_set_blend_mode :: proc(s: Sprite, mode: Blend_Mode) {
	if s.raw == nil {
		return
	}
	sprite_raw(s)->setBlendMode(mode)
}

sprite_texture :: proc(s: Sprite) -> (tex: Texture, ok: bool) {
	if s.raw == nil {
		return {}, false
	}
	raw := sprite_raw(s)->texture()
	if raw == nil {
		return {}, false
	}
	return Texture{raw = raw}, true
}

sprite_set_texture :: proc(s: Sprite, tex: Texture) {
	if s.raw == nil {
		return
	}
	sprite_raw(s)->setTexture(tex.raw)
}

sprite_center_rect :: proc(s: Sprite) -> Rect {
	if s.raw == nil {
		return {}
	}
	return cg_to_rect(sprite_raw(s)->centerRect())
}

sprite_set_center_rect :: proc(s: Sprite, rect: Rect) {
	if s.raw == nil {
		return
	}
	sprite_raw(s)->setCenterRect(rect_to_cg(rect))
}
