#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:runtime"
import "core:math"
import "core:sync"
import NS "vendor:darwin/AppKit"

MAX_LIGHTS_2D :: 64
LIGHTING_2D_MAX_HDR_COLOR :: f32(4.0)

@(private)
LIGHTING_2D_UPLOAD_SLOTS :: 4

@(private)
lighting_2d_attribute_create_hook: proc(name: string, type: Attribute_Type) -> (Attribute, bool)

@(private = "file")
lighting_2d_make_attribute :: proc(name: string, type: Attribute_Type) -> (Attribute, bool) {
	if lighting_2d_attribute_create_hook != nil {
		return lighting_2d_attribute_create_hook(name, type)
	}
	return attribute_create(name, type)
}

@(private)
Lighting_2D_Upload_Ring :: struct {
	ref_count: i32,
	busy:      [LIGHTING_2D_UPLOAD_SLOTS]bool,
	bufs:      [LIGHTING_2D_UPLOAD_SLOTS][MAX_LIGHTS_2D * 2 * 4]u8,
	ctxs:      [LIGHTING_2D_UPLOAD_SLOTS]Mutable_Texture_Write_Ctx,
	allocator: runtime.Allocator,
}

Light_2D :: struct {
	position: Vec2, // Framebuffer-pixel coordinates matching gl_FragCoord (origin bottom-left, Y up).
	radius:   f32, // Light reach in framebuffer pixels.
	color:    [3]f32, // Linear RGB, supports HDR intensities up to 4.0.
}

Lighting_2D_Config :: struct {
	ambient:          [3]f32,
	key_dir:          [3]f32, // Unit vector toward key light (x right, y up, z toward viewer).
	key_color:        [3]f32,
	light_height:     f32, // Z height of point lights above the 2D plane in pixels.
	max_radius:       f32, // Upper bound for encoded light radius (default 1024).
	normal_uv_offset: [2]f32, // UV offset from albedo to packed normal map (e.g. {0.5, 0}); {0, 0} uses flat normal.
	invert_normal_y:  bool, // Set true if normal maps store Y-down green channels.
}

LIGHTING_2D_DEFAULT_CONFIG :: Lighting_2D_Config {
	ambient      = {0.25, 0.25, 0.30},
	key_dir      = {0.3, 0.6, 0.74},
	key_color    = {0.85, 0.85, 0.90},
	light_height = 70.0,
	max_radius   = 1024.0,
}

// Scalable 2D normal-mapped lighting for SpriteKit sprites supporting up to 64 point lights
// plus ambient and directional key lighting by packing light parameters into a 64x2 data texture.
Lighting_2D :: struct {
	shader:          Shader,
	data_tex:        Mutable_Texture,
	lights:          [MAX_LIGHTS_2D]Light_2D,
	count:           int,
	config:          Lighting_2D_Config,
	u_light_count:   Uniform,
	u_viewport:      Uniform,
	u_ambient:       Uniform,
	u_key_dir:       Uniform,
	u_key_color:     Uniform,
	u_light_height:  Uniform,
	u_max_radius:    Uniform,
	u_normal_offset: Uniform,
	u_invert_ny:     Uniform,
	u_light_data:    Uniform,
	texel_buf:       [MAX_LIGHTS_2D * 2 * 4]u8,
	upload_ring:     ^Lighting_2D_Upload_Ring,
	allocator:       runtime.Allocator,
}

@(private = "file")
LIGHTING_2D_SHADER_SOURCE :: `
void main() {
	vec4 albedo = texture2D(u_texture, v_tex_coord);
	if (albedo.a <= 0.003) {
		gl_FragColor = vec4(0.0);
	} else {
		// Un-premultiply SpriteKit texture color before lighting, then re-premultiply at output.
		vec3 base_rgb = albedo.rgb / max(albedo.a, 0.001);

		vec3 tn = vec3(0.0, 0.0, 1.0);
		if (abs(u_normal_offset.x) > 0.0001 || abs(u_normal_offset.y) > 0.0001) {
			tn = texture2D(u_texture, v_tex_coord + u_normal_offset).rgb * 2.0 - 1.0;
			if (u_invert_ny > 0.5) {
				tn.y = -tn.y;
			}
		}

		// Optional per-sprite orientation attribute a_orientation = (xx, xy, yx, yy).
		vec4 orient = a_orientation;
		if (dot(orient, orient) < 0.001) {
			orient = vec4(1.0, 0.0, 0.0, 1.0);
		}
		vec2 n_xy = tn.x * orient.xy + tn.y * orient.zw;
		vec3 n = normalize(vec3(n_xy, max(tn.z, 0.05)));

		// Optional per-sprite tint delta attribute a_tint = tint - (1, 1, 1, 1),
		// so SpriteKit's zero default for unset attributes maps cleanly to white.
		vec4 tint = vec4(1.0) + a_tint;

		vec3 light = u_ambient;
		float key_len = length(u_key_dir);
		if (key_len > 0.0001) {
			light += u_key_color * max(dot(n, u_key_dir / key_len), 0.0);
		}

		// SpriteKit's Metal backend maps gl_FragCoord to top-left Y-down [[position]];
		// flip Y into bottom-left Y-up space to match SpriteKit scene coordinates.
		vec2 here = vec2(gl_FragCoord.x, u_viewport.y - gl_FragCoord.y);
		for (int i = 0; i < 64; i++) {
			if (float(i) >= u_light_count) {
				break;
			}
			float u = (float(i) + 0.5) / 64.0;
			vec4 row0 = texture2D(u_light_data, vec2(u, 0.25));
			vec4 row1 = texture2D(u_light_data, vec2(u, 0.75));

			float nx = (row0.r * 255.0 * 256.0 + row0.g * 255.0) / 65535.0;
			float ny = (row0.b * 255.0 * 256.0 + row0.a * 255.0) / 65535.0;
			vec2 lpos = (vec2(nx, ny) * 2.0 - 0.5) * u_viewport;
			float radius = max(row1.a * u_max_radius, 0.001);
			vec3 lcol = row1.rgb * 4.0;

			vec2 d = lpos - here;
			float dist = length(d);
			if (dist < radius) {
				float k = 1.0 - dist / radius;
				vec3 to_light = normalize(vec3(d.x, d.y, u_light_height));
				light += lcol * (k * k) * max(dot(n, to_light), 0.0);
			}
		}

		vec3 lit = (base_rgb * tint.rgb) * light;
		float out_a = albedo.a * tint.a * v_color_mix.a;
		gl_FragColor = vec4(lit * out_a, out_a);
	}
}
`

lighting_2d_create :: proc(
	config := LIGHTING_2D_DEFAULT_CONFIG,
	allocator := context.allocator,
) -> (
	l: ^Lighting_2D,
	ok: bool,
) {
	scoped_autoreleasepool()

	cfg := config
	if cfg.max_radius <= 0 || math.is_nan(cfg.max_radius) {
		cfg.max_radius = 1024.0
	}
	if cfg.light_height <= 0 || math.is_nan(cfg.light_height) {
		cfg.light_height = 70.0
	}

	data_tex, tex_ok := mutable_texture_create({MAX_LIGHTS_2D, 2})
	if !tex_ok {
		return nil, false
	}
	texture_set_filtering(data_tex, .Nearest)
	texture_set_uses_mipmaps(data_tex, false)

	u_light_count, ok0 := uniform_create_float("u_light_count", 0)
	u_viewport, ok1 := uniform_create_vec2("u_viewport", {1, 1})
	u_ambient, ok2 := uniform_create_vec3("u_ambient", cfg.ambient)
	u_key_dir, ok3 := uniform_create_vec3("u_key_dir", cfg.key_dir)
	u_key_color, ok4 := uniform_create_vec3("u_key_color", cfg.key_color)
	u_light_height, ok5 := uniform_create_float("u_light_height", cfg.light_height)
	u_max_radius, ok6 := uniform_create_float("u_max_radius", cfg.max_radius)
	u_normal_offset, ok7 := uniform_create_vec2("u_normal_offset", cfg.normal_uv_offset)
	u_invert_ny, ok8 := uniform_create_float("u_invert_ny", 1.0 if cfg.invert_normal_y else 0.0)
	u_light_data, ok9 := uniform_create_texture("u_light_data", data_tex)

	uniforms := [10]Uniform {
		u_light_count,
		u_viewport,
		u_ambient,
		u_key_dir,
		u_key_color,
		u_light_height,
		u_max_radius,
		u_normal_offset,
		u_invert_ny,
		u_light_data,
	}

	all_ok := ok0 && ok1 && ok2 && ok3 && ok4 && ok5 && ok6 && ok7 && ok8 && ok9
	sh: Shader
	sh_ok := false
	if all_ok {
		sh, sh_ok = shader_create(LIGHTING_2D_SHADER_SOURCE, uniforms[:])
	}
	if !all_ok || !sh_ok {
		for &u in uniforms {
			uniform_destroy(&u)
		}
		texture_destroy(&data_tex)
		return nil, false
	}

	attr_orient, orient_ok := lighting_2d_make_attribute("a_orientation", .VectorFloat4)
	attr_tint, tint_ok := lighting_2d_make_attribute("a_tint", .VectorFloat4)
	defer attribute_destroy(&attr_orient)
	defer attribute_destroy(&attr_tint)
	if !orient_ok || !tint_ok {
		shader_destroy(&sh)
		for &u in uniforms {
			uniform_destroy(&u)
		}
		texture_destroy(&data_tex)
		return nil, false
	}
	attrs := [2]Attribute{attr_orient, attr_tint}
	shader_set_attributes(sh, attrs[:])

	upload_ring := lighting_2d_upload_ring_create(runtime.heap_allocator())
	res, res_err := new(Lighting_2D, allocator)
	if upload_ring == nil || res_err != nil || res == nil {
		lighting_2d_upload_ring_release(upload_ring)
		if res != nil {
			free(res, allocator)
		}
		shader_destroy(&sh)
		for &u in uniforms {
			uniform_destroy(&u)
		}
		texture_destroy(&data_tex)
		return nil, false
	}
	res.shader = sh
	res.data_tex = data_tex
	res.config = cfg
	res.u_light_count = u_light_count
	res.u_viewport = u_viewport
	res.u_ambient = u_ambient
	res.u_key_dir = u_key_dir
	res.u_key_color = u_key_color
	res.u_light_height = u_light_height
	res.u_max_radius = u_max_radius
	res.u_normal_offset = u_normal_offset
	res.u_invert_ny = u_invert_ny
	res.u_light_data = u_light_data
	res.upload_ring = upload_ring
	res.allocator = allocator
	return res, true
}

lighting_2d_destroy :: proc(l_ptr: ^^Lighting_2D) {
	if l_ptr == nil || l_ptr^ == nil {
		return
	}
	l := l_ptr^
	l_ptr^ = nil

	shader_destroy(&l.shader)
	uniform_destroy(&l.u_light_count)
	uniform_destroy(&l.u_viewport)
	uniform_destroy(&l.u_ambient)
	uniform_destroy(&l.u_key_dir)
	uniform_destroy(&l.u_key_color)
	uniform_destroy(&l.u_light_height)
	uniform_destroy(&l.u_max_radius)
	uniform_destroy(&l.u_normal_offset)
	uniform_destroy(&l.u_invert_ny)
	uniform_destroy(&l.u_light_data)
	texture_destroy(&l.data_tex)
	lighting_2d_upload_ring_release(l.upload_ring)
	free(l, l.allocator)
}

lighting_2d_shader :: proc(l: ^Lighting_2D) -> Shader {
	if l == nil {
		return {}
	}
	return l.shader
}

lighting_2d_clear :: proc(l: ^Lighting_2D) {
	if l == nil {
		return
	}
	l.count = 0
}

lighting_2d_add :: proc(l: ^Lighting_2D, light: Light_2D) -> bool {
	if l == nil || l.count >= MAX_LIGHTS_2D {
		return false
	}
	if !is_finite(light.position.x) || !is_finite(light.position.y) || light.radius <= 0 {
		return false
	}
	l.lights[l.count] = light
	l.count += 1
	return true
}

lighting_2d_set_environment :: proc(
	l: ^Lighting_2D,
	ambient: [3]f32,
	key_dir: [3]f32,
	key_color: [3]f32,
) {
	if l == nil {
		return
	}
	l.config.ambient = ambient
	l.config.key_dir = key_dir
	l.config.key_color = key_color
	uniform_set_vec3(l.u_ambient, ambient)
	uniform_set_vec3(l.u_key_dir, key_dir)
	uniform_set_vec3(l.u_key_color, key_color)
}

lighting_2d_set_light_height :: proc(l: ^Lighting_2D, height: f32) {
	if l == nil || !is_positive_finite(f64(height)) {
		return
	}
	l.config.light_height = height
	uniform_set_float(l.u_light_height, height)
}

// Updates the encoding scale applied on the next `lighting_2d_upload` so `u_max_radius` stays
// synchronized with the radii already packed in the light data texture.
lighting_2d_set_max_radius :: proc(l: ^Lighting_2D, max_radius: f32) {
	if l == nil || !is_positive_finite(f64(max_radius)) {
		return
	}
	l.config.max_radius = max_radius
}

@(private)
lighting_2d_upload_ring_create :: proc(allocator: runtime.Allocator) -> ^Lighting_2D_Upload_Ring {
	ring, err := new(Lighting_2D_Upload_Ring, allocator)
	if err != nil || ring == nil {
		return nil
	}
	ring.ref_count = 1
	ring.allocator = allocator
	return ring
}

@(private)
lighting_2d_upload_ring_release :: proc "c" (ring: ^Lighting_2D_Upload_Ring) {
	if ring == nil {
		return
	}
	if sync.atomic_sub_explicit(&ring.ref_count, 1, .Acq_Rel) != 1 {
		return
	}
	context = runtime.default_context()
	free(ring, ring.allocator)
}

@(private = "file")
lighting_2d_ring_release_slot :: proc "c" (data: rawptr, slot: int) {
	ring := (^Lighting_2D_Upload_Ring)(data)
	if ring == nil {
		return
	}
	sync.atomic_store_explicit(&ring.busy[slot], false, .Release)
	lighting_2d_upload_ring_release(ring)
}

@(private)
lighting_2d_upload_ring_acquire :: proc(ring: ^Lighting_2D_Upload_Ring) -> (slot: int, ok: bool) {
	if ring == nil {
		return -1, false
	}
	for i in 0 ..< LIGHTING_2D_UPLOAD_SLOTS {
		_, exchanged := sync.atomic_compare_exchange_strong_explicit(
			&ring.busy[i],
			false,
			true,
			.Acquire,
			.Relaxed,
		)
		if exchanged {
			sync.atomic_add_explicit(&ring.ref_count, 1, .Relaxed)
			ring.ctxs[i] = Mutable_Texture_Write_Ctx {
				ref_count    = 1,
				owned_buf    = ring.bufs[i][:],
				release_fn   = lighting_2d_ring_release_slot,
				release_data = ring,
				release_slot = i,
			}
			return i, true
		}
	}
	return -1, false
}

// Encodes all active lights into the 64x2 data texture and updates shader uniforms.
lighting_2d_upload :: proc(l: ^Lighting_2D, viewport_size: Size) -> bool {
	if l == nil ||
	   !is_positive_finite(viewport_size.width) ||
	   !is_positive_finite(viewport_size.height) {
		return false
	}
	uniform_set_float(l.u_light_count, f32(l.count))
	uniform_set_vec2(l.u_viewport, {f32(viewport_size.width), f32(viewport_size.height)})
	uniform_set_float(l.u_light_height, l.config.light_height)
	uniform_set_float(l.u_max_radius, l.config.max_radius)

	if slot, claimed := lighting_2d_upload_ring_acquire(l.upload_ring); claimed {
		lighting_2d_pack_texels(
			l.lights[:l.count],
			viewport_size,
			l.config.max_radius,
			l.upload_ring.bufs[slot][:],
		)
		return mutable_texture_submit_ctx(l.data_tex, &l.upload_ring.ctxs[slot])
	}
	lighting_2d_pack_texels(l.lights[:l.count], viewport_size, l.config.max_radius, l.texel_buf[:])
	return mutable_texture_upload_rgba8(l.data_tex, l.texel_buf[:])
}

@(private)
lighting_2d_orientation_vec4 :: proc(rotation: f64, flip_x, flip_y: bool) -> [4]f32 {
	c := f32(math.cos(rotation))
	s := f32(math.sin(rotation))
	sx := f32(-1.0 if flip_x else 1.0)
	sy := f32(-1.0 if flip_y else 1.0)
	// Basis vectors: ux = sx*(cos, sin), uy = sy*(-sin, cos).
	return {c * sx, s * sx, -s * sy, c * sy}
}

@(private)
lighting_2d_set_sprite_vec4_attr :: proc(sp: Sprite, name: string, v: [4]f32) {
	if sp.raw == nil {
		return
	}
	val := attribute_value_create_vec4(v)
	defer attribute_value_destroy(&val)
	sprite_set_attribute_value(sp, name, val)
}

// Updates a vec4 sprite attribute only when missing or different from the sprite's current value,
// keeping steady-state pool emits allocation-free while catching direct overrides.
@(private)
lighting_2d_sync_sprite_vec4_attr :: proc(
	sp: Sprite,
	key: ^NS.String,
	v: [4]f32,
	only_if_present := false,
) {
	raw := sprite_raw(sp)
	if raw == nil {
		return
	}
	if cur := raw->valueForAttributeNamed(key); cur == nil {
		if only_if_present {
			return
		}
	} else if transmute([4]f32)cur->vectorFloat4Value() == v {
		return
	}
	val := attribute_value_create_vec4(v)
	defer attribute_value_destroy(&val)
	raw->setValue(val.raw, key)
}

// Sets a sprite's 2x2 tangent-space orientation attribute so normal maps stay accurate when
// sprites are rotated or mirrored.
lighting_2d_set_sprite_orientation :: proc(
	sp: Sprite,
	rotation: f64,
	flip_x := false,
	flip_y := false,
) {
	if sp.raw == nil {
		return
	}
	lighting_2d_set_sprite_vec4_attr(
		sp,
		"a_orientation",
		lighting_2d_orientation_vec4(rotation, flip_x, flip_y),
	)
}

@(private)
lighting_2d_tint_delta_vec4 :: proc(tint: Color) -> [4]f32 {
	return {f32(tint.r) - 1.0, f32(tint.g) - 1.0, f32(tint.b) - 1.0, f32(tint.a) - 1.0}
}

// Sets a sprite's multiplicative RGBA tint attribute (`a_tint`) for Lighting_2D.
lighting_2d_set_sprite_tint :: proc(sp: Sprite, tint: Color) {
	if sp.raw == nil {
		return
	}
	lighting_2d_set_sprite_vec4_attr(sp, "a_tint", lighting_2d_tint_delta_vec4(tint))
}

// Default options for packed albedo+normal sheets: disables mipmaps so lower mip levels never
// average the albedo and normal halves together across the center seam.
LIGHTING_2D_PACKED_TEXTURE_OPTIONS :: Texture_Options {
	filter      = .Linear,
	mipmaps     = false,
	flipped     = true,
	premultiply = true,
}

// Packs straight RGBA8 `albedo_rgba` (left half, always premultiplied for SpriteKit and
// Lighting_2D regardless of `opts.premultiply`) and straight RGBA8 `normal_rgba` (right half,
// un-premultiplied with opaque alpha so edge normals never darken) into one 2*width x height
// sheet for Lighting_2D (`normal_uv_offset = {0.5, 0}`).
// Returns the owning sheet and the albedo sub-texture (horizontally inset by `inset_px`, defaulting
// to 0.5 px so linear filtering cannot sample across the albedo/normal seam).
lighting_2d_create_packed_texture :: proc(
	albedo_rgba: []u8,
	normal_rgba: []u8,
	width, height: int,
	opts := LIGHTING_2D_PACKED_TEXTURE_OPTIONS,
	inset_px: f64 = 0.5,
) -> (
	sheet: Texture,
	albedo_sub: Texture,
	ok: bool,
) {
	if width <= 0 ||
	   height <= 0 ||
	   width > len(albedo_rgba) / 4 / height ||
	   width > len(normal_rgba) / 4 / height ||
	   !is_finite(inset_px) ||
	   inset_px < 0 ||
	   inset_px * 2 >= f64(width) {
		return {}, {}, false
	}

	row_bytes := width * 4
	total_bytes := 2 * row_bytes * height
	packed, alloc_err := make([]u8, total_bytes, context.temp_allocator)
	if alloc_err != nil || len(packed) != total_bytes {
		return {}, {}, false
	}
	defer delete(packed, context.temp_allocator)

	for y in 0 ..< height {
		src_off := y * row_bytes
		dst_left := y * 2 * row_bytes
		dst_right := dst_left + row_bytes

		left_slice := packed[dst_left:][:row_bytes]
		copy(left_slice, albedo_rgba[src_off:][:row_bytes])
		rgba8_premultiply(left_slice)

		right_slice := packed[dst_right:][:row_bytes]
		copy(right_slice, normal_rgba[src_off:][:row_bytes])
		for x in 0 ..< width {
			right_slice[x * 4 + 3] = 255
		}
	}

	sheet, ok = texture_create_rgba8(packed, 2 * width, height, opts.flipped)
	if !ok {
		return {}, {}, false
	}
	texture_set_filtering(sheet, opts.filter)
	texture_set_uses_mipmaps(sheet, opts.mipmaps)

	u_inset := inset_px / f64(2 * width)
	u_width := (f64(width) - 2.0 * inset_px) / f64(2 * width)
	albedo_sub, ok = texture_create_subrect(sheet, Rect{u_inset, 0, u_width, 1.0})
	if !ok {
		texture_destroy(&sheet)
		return {}, {}, false
	}
	texture_set_filtering(albedo_sub, opts.filter)
	texture_set_uses_mipmaps(albedo_sub, opts.mipmaps)
	return sheet, albedo_sub, true
}

// Packs up to MAX_LIGHTS_2D lights into a 64x2 RGBA8 buffer (512 bytes).
@(private)
lighting_2d_pack_texels :: proc(
	lights: []Light_2D,
	viewport_size: Size,
	max_radius: f32,
	dst: []u8,
) {
	if len(dst) < MAX_LIGHTS_2D * 2 * 4 {
		return
	}
	for &b in dst[:MAX_LIGHTS_2D * 2 * 4] {
		b = 0
	}
	inv_w := 1.0 / viewport_size.width
	inv_h := 1.0 / viewport_size.height
	inv_rad := 1.0 / max(max_radius, 0.001)

	n := min(len(lights), MAX_LIGHTS_2D)
	row1_offset := MAX_LIGHTS_2D * 4
	for i in 0 ..< n {
		lt := lights[i]
		nx := clamp((lt.position.x * inv_w + 0.5) * 0.5, 0.0, 1.0)
		ny := clamp((lt.position.y * inv_h + 0.5) * 0.5, 0.0, 1.0)
		ix := u32(math.round(nx * 65535.0))
		iy := u32(math.round(ny * 65535.0))

		b0 := i * 4
		dst[b0 + 0] = u8((ix >> 8) & 0xFF)
		dst[b0 + 1] = u8(ix & 0xFF)
		dst[b0 + 2] = u8((iy >> 8) & 0xFF)
		dst[b0 + 3] = u8(iy & 0xFF)

		b1 := row1_offset + i * 4
		dst[b1 + 0] = u8(clamp(lt.color[0] / LIGHTING_2D_MAX_HDR_COLOR, 0, 1) * 255.0 + 0.5)
		dst[b1 + 1] = u8(clamp(lt.color[1] / LIGHTING_2D_MAX_HDR_COLOR, 0, 1) * 255.0 + 0.5)
		dst[b1 + 2] = u8(clamp(lt.color[2] / LIGHTING_2D_MAX_HDR_COLOR, 0, 1) * 255.0 + 0.5)
		dst[b1 + 3] = u8(clamp(lt.radius * inv_rad, 0, 1) * 255.0 + 0.5)
	}
}
