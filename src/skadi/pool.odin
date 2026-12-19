#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:runtime"
import "core:math"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Sprite_Emit_Params :: struct {
	texture:     Texture,
	position:    Vec2,
	size:        Size, // When <= 0 and texture is set, uses texture_size(texture).
	anchor:      Vec2,
	rotation:    f64,
	scale:       Vec2, // When {0, 0}, defaults to {1, 1}.
	color:       Color,
	color_blend: f64,
	alpha:       f64,
	blend_mode:  Blend_Mode,
	z_position:  f64,
	shader:      Shader,
	// When true, caches and syncs Lighting_2D `a_orientation` (from rotation and scale sign)
	// and `a_tint` (from color and color_blend), resetting stale attributes on slot reuse.
	lighting_2d: bool,
}

SPRITE_EMIT_DEFAULT :: Sprite_Emit_Params {
	anchor      = {0.5, 0.5},
	scale       = {1, 1},
	color       = COLOR_WHITE,
	color_blend = 0.0,
	alpha       = 1.0,
	blend_mode  = .Alpha,
}

@(private = "file")
Pool_Slot :: struct {
	sprite:                Sprite,
	texture:               ^SK.Texture,
	shader:                ^SK.Shader,
	native_color:          ^SK.Color,
	blend_mode:            Blend_Mode,
	anchor:                Vec2,
	color:                 Color,
	color_blend:           f64,
	color_valid:           bool,
	lighting_attrs_active: bool,
}

// Pre-allocates a fixed pool of Sprite nodes under `root` for zero-allocation transient visuals
// (particles, sparks, rain, trails, projectiles, glints). Add `sprite_pool_root(pool)` to your
// scene/layer, then call begin_frame -> emit... -> end_frame each update.
Sprite_Pool :: struct {
	root:              Node,
	slots:             []Pool_Slot,
	active:            int,
	prev_active:       int,
	default_tex:       Texture,
	allocator:         runtime.Allocator,
	color_write_count: int,
}

sprite_pool_create :: proc(
	capacity: int,
	default_texture := Texture{},
	allocator := context.allocator,
) -> (
	pool: ^Sprite_Pool,
	ok: bool,
) {
	if capacity <= 0 {
		return nil, false
	}
	scoped_autoreleasepool()

	root := node_create()
	if root.raw == nil {
		return nil, false
	}

	p := new(Sprite_Pool, allocator)
	p.root = root
	p.slots = make([]Pool_Slot, capacity, allocator)
	p.allocator = allocator
	if default_texture.raw != nil {
		p.default_tex = texture_retain(default_texture)
	}

	for &slot in p.slots {
		sp: Sprite
		if default_texture.raw != nil {
			sp = sprite_create_texture(default_texture)
		} else {
			sp = sprite_create_color(COLOR_WHITE, {1, 1})
		}
		node_set_hidden(sp, true)
		node_add_child(root, sp)
		slot = Pool_Slot {
			sprite      = sp,
			texture     = default_texture.raw,
			blend_mode  = .Alpha,
			anchor      = {0.5, 0.5},
			color       = COLOR_WHITE,
			color_blend = 0.0,
		}
	}

	return p, true
}

sprite_pool_destroy :: proc(pool_ptr: ^^Sprite_Pool) {
	if pool_ptr == nil || pool_ptr^ == nil {
		return
	}
	p := pool_ptr^
	pool_ptr^ = nil

	node_remove_from_parent(p.root)
	for &slot in p.slots {
		if slot.native_color != nil {
			slot.native_color->release()
			slot.native_color = nil
		}
		node_destroy(&slot.sprite)
	}
	delete(p.slots, p.allocator)
	texture_destroy(&p.default_tex)
	node_destroy(&p.root)
	free(p, p.allocator)
}

sprite_pool_root :: proc(pool: ^Sprite_Pool) -> Node {
	if pool == nil {
		return {}
	}
	return pool.root
}

sprite_pool_capacity :: proc(pool: ^Sprite_Pool) -> int {
	if pool == nil {
		return 0
	}
	return len(pool.slots)
}

sprite_pool_active_count :: proc(pool: ^Sprite_Pool) -> int {
	if pool == nil {
		return 0
	}
	return pool.active
}

sprite_pool_begin_frame :: proc(pool: ^Sprite_Pool) {
	if pool == nil {
		return
	}
	pool.active = 0
}

// Acquires the next pooled Sprite, applies `params`, and unhides it. Returns ok=false if full.
sprite_pool_emit :: proc(
	pool: ^Sprite_Pool,
	params: Sprite_Emit_Params,
) -> (
	sp: Sprite,
	ok: bool,
) {
	if pool == nil || pool.active >= len(pool.slots) {
		return {}, false
	}

	slot := &pool.slots[pool.active]
	pool.active += 1
	sp = slot.sprite

	tex := params.texture if params.texture.raw != nil else pool.default_tex
	if tex.raw != slot.texture || sprite_raw(sp)->texture() != tex.raw {
		sprite_set_texture(sp, tex)
		slot.texture = tex.raw
	}

	size := params.size
	if (!is_positive_finite(size.width) || !is_positive_finite(size.height)) && tex.raw != nil {
		size = texture_size(tex)
	}
	if is_positive_finite(size.width) && is_positive_finite(size.height) {
		sprite_set_size(sp, size)
	}

	if params.anchor != slot.anchor {
		sprite_set_anchor_point(sp, params.anchor)
		slot.anchor = params.anchor
	}

	scale := params.scale
	if scale.x == 0 && scale.y == 0 {
		scale = {1, 1}
	}

	node_set_position(sp, params.position)
	node_set_rotation(sp, params.rotation)
	node_set_scale_xy(sp, scale)
	node_set_alpha(sp, params.alpha)
	node_set_z_position(sp, params.z_position)

	// Lighting_2D applies tint RGB and alpha via `a_tint` while SpriteKit folds `color.a`
	// (weighted by `color_blend`) into `v_color_mix.a`; keep the sprite color opaque so tint
	// alpha is not applied twice, while `node_set_alpha` still flows through `v_color_mix.a`.
	sprite_color_target := COLOR_WHITE if params.lighting_2d else params.color
	sprite_color_blend := 0.0 if params.lighting_2d else params.color_blend
	if !slot.color_valid || sprite_color_target != slot.color {
		pool_slot_set_color(slot, sprite_color_target)
		pool.color_write_count += 1
	} else {
		scoped_autoreleasepool()
		live_ns := sprite_raw(sp)->color()
		if live_ns != slot.native_color &&
		   (live_ns == nil || slot.native_color == nil || !live_ns->isEqual(slot.native_color)) {
			pool_slot_set_color(slot, sprite_color_target)
			pool.color_write_count += 1
		}
	}
	live_blend := sprite_color_blend_factor(sp)
	if sprite_color_blend != slot.color_blend || math.abs(live_blend - sprite_color_blend) > 1e-5 {
		sprite_set_color_blend_factor(sp, sprite_color_blend)
		slot.color_blend = sprite_color_blend
	}
	if params.blend_mode != slot.blend_mode {
		sprite_set_blend_mode(sp, params.blend_mode)
		slot.blend_mode = params.blend_mode
	}
	if params.shader.raw != slot.shader {
		sprite_set_shader(sp, params.shader)
		slot.shader = params.shader.raw
	}

	if params.lighting_2d {
		orient := lighting_2d_orientation_vec4(params.rotation, scale.x < 0, scale.y < 0)
		b := f32(clamp(params.color_blend, 0.0, 1.0))
		tint_delta := [4]f32 {
			(f32(params.color.r) - 1.0) * b,
			(f32(params.color.g) - 1.0) * b,
			(f32(params.color.b) - 1.0) * b,
			(f32(params.color.a) - 1.0) * b,
		}
		lighting_2d_sync_sprite_vec4_attr(sp, NS.AT("a_orientation"), orient)
		lighting_2d_sync_sprite_vec4_attr(sp, NS.AT("a_tint"), tint_delta)
		slot.lighting_attrs_active = true
	} else if slot.lighting_attrs_active {
		lighting_2d_sync_sprite_vec4_attr(
			sp,
			NS.AT("a_orientation"),
			{1, 0, 0, 1},
			only_if_present = true,
		)
		lighting_2d_sync_sprite_vec4_attr(
			sp,
			NS.AT("a_tint"),
			{0, 0, 0, 0},
			only_if_present = true,
		)
		slot.lighting_attrs_active = false
	}

	node_set_hidden(sp, false)
	return sp, true
}

@(private = "file")
pool_slot_set_color :: proc(slot: ^Pool_Slot, color: Color) {
	scoped_autoreleasepool()
	sp_raw := sprite_raw(slot.sprite)
	sp_raw->setColor(color_to_ns(color))
	live_ns := sp_raw->color()
	if live_ns != slot.native_color {
		if live_ns != nil {
			live_ns->retain()
		}
		if slot.native_color != nil {
			slot.native_color->release()
		}
		slot.native_color = live_ns
	}
	slot.color = color
	slot.color_valid = true
}

// Hides any sprites that were visible on the previous frame but not emitted this frame.
sprite_pool_end_frame :: proc(pool: ^Sprite_Pool) {
	if pool == nil {
		return
	}
	for i in pool.active ..< pool.prev_active {
		node_set_hidden(pool.slots[i].sprite, true)
	}
	pool.prev_active = pool.active
}

// Hides every active sprite immediately and resets counters.
sprite_pool_clear :: proc(pool: ^Sprite_Pool) {
	if pool == nil {
		return
	}
	limit := max(pool.active, pool.prev_active)
	for i in 0 ..< limit {
		node_set_hidden(pool.slots[i].sprite, true)
	}
	pool.active = 0
	pool.prev_active = 0
}

// Detaches textures from every currently unused slot (`active ..< capacity`), resetting them to
// `default_tex` so swapped-out assets are not retained by hidden sprites. Safe to call after
// `sprite_pool_begin_frame` / `sprite_pool_clear` (clears all slots) or after `sprite_pool_end_frame`
// (clears hidden slots only).
sprite_pool_release_unused_textures :: proc(pool: ^Sprite_Pool) {
	if pool == nil {
		return
	}
	for i in pool.active ..< len(pool.slots) {
		slot := &pool.slots[i]
		if slot.texture != pool.default_tex.raw ||
		   sprite_raw(slot.sprite)->texture() != pool.default_tex.raw {
			sprite_set_texture(slot.sprite, pool.default_tex)
			slot.texture = pool.default_tex.raw
		}
	}
}
