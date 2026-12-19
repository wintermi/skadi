#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:runtime"
import "core:strings"
import NS "vendor:darwin/AppKit"
import MTL "vendor:darwin/Metal"

POST_MAX_BLOOM_LEVELS :: 8
POST_MAX_SHOCKWAVES :: 8
POST_MAX_CUSTOM_PASSES :: 8
POST_MAX_CUSTOM_UNIFORM_BYTES :: 256

Post_Bloom_Config :: struct {
	enabled:         bool,
	levels:          int, // Number of half-res pyramid steps [1..POST_MAX_BLOOM_LEVELS].
	threshold:       f32,
	knee:            f32,
	intensity:       f32,
	upsample_spread: f32, // Tent-filter offset in lower-mip texels (<= 0 defaults to 0.5; 1.0 gives a wider halo).
}

POST_BLOOM_DEFAULT :: Post_Bloom_Config {
	enabled         = true,
	levels          = 6,
	threshold       = 0.7,
	knee            = 0.2,
	intensity       = 1.2,
	upsample_spread = 0.5,
}

// Screen-space shockwave ripple; uv is in Metal texture coordinates (0,0 top-left, 1,1 bottom-right).
Post_Shockwave :: struct {
	uv:          [2]f32,
	radius_px:   f32,
	strength_px: f32,
}

Post_Grade :: struct {
	lift:     [3]f32,
	gamma:    [3]f32,
	gain:     [3]f32,
	vignette: f32, // 0 = none, ~0.35 = subtle edge darkening.
}

POST_GRADE_NEUTRAL :: Post_Grade {
	lift     = {0, 0, 0},
	gamma    = {1, 1, 1},
	gain     = {1, 1, 1},
	vignette = 0.0,
}

Post_Custom_Pass :: struct {
	pipeline: ^MTL.RenderPipelineState,
}

@(private = "file")
Scheduled_Custom_Pass :: struct {
	pass:         Post_Custom_Pass,
	uniform_data: [POST_MAX_CUSTOM_UNIFORM_BYTES]u8,
	uniform_len:  int,
}

@(private = "file")
Bloom_Bright_Uniforms :: struct {
	params: [4]f32, // x = threshold, y = knee
}

@(private = "file")
Bloom_Texel_Uniforms :: struct {
	texel: [4]f32, // xy = 1 / src_size
}

@(private = "file")
Composite_Uniforms :: struct {
	resolution_intensity: [4]f32, // xy = resolution_px, z = bloom_intensity, w = vignette
	lift:                 [4]f32, // xyz = lift, w = wave_count
	gamma:                [4]f32, // xyz = gamma
	gain:                 [4]f32, // xyz = gain
	waves:                [POST_MAX_SHOCKWAVES][4]f32,
}

// Manages an offscreen RGBA16Float HDR scene target, a multi-level dual-filter Kawase bloom
// pyramid, custom user Metal passes, and a final shockwave + color-grading + vignette composite.
Post_Pipeline :: struct {
	device:        ^MTL.Device,
	output_format: MTL.PixelFormat,
	sampler:       ^MTL.SamplerState,
	pso_bright:    ^MTL.RenderPipelineState,
	pso_down:      ^MTL.RenderPipelineState,
	pso_up:        ^MTL.RenderPipelineState,
	pso_composite: ^MTL.RenderPipelineState,
	scene_tex:     ^MTL.Texture,
	ping_tex:      ^MTL.Texture,
	black_tex:     ^MTL.Texture,
	bloom_tex:     [POST_MAX_BLOOM_LEVELS]^MTL.Texture,
	width:         int,
	height:        int,
	bloom:         Post_Bloom_Config,
	grade:         Post_Grade,
	waves:         [POST_MAX_SHOCKWAVES]Post_Shockwave,
	wave_count:    int,
	custom_passes: [POST_MAX_CUSTOM_PASSES]Scheduled_Custom_Pass,
	custom_count:  int,
	allocator:     runtime.Allocator,
}

@(private = "file")
POST_VERTEX_HEADER_MSL :: `
#include <metal_stdlib>
using namespace metal;

struct PostVertexOut {
	float4 position [[position]];
	float2 uv;
};

vertex PostVertexOut post_fullscreen_vs(uint vid [[vertex_id]]) {
	float2 pos = float2((vid == 1) ? 3.0 : -1.0, (vid == 2) ? 3.0 : -1.0);
	PostVertexOut out;
	out.position = float4(pos, 0.0, 1.0);
	out.uv = float2(pos.x * 0.5 + 0.5, 0.5 - pos.y * 0.5);
	return out;
}
`

@(private = "file")
POST_BUILTIN_MSL ::
	POST_VERTEX_HEADER_MSL +
	`
struct BrightUniforms {
	float4 params; // x = threshold, y = knee
};

struct TexelUniforms {
	float4 texel; // xy = 1 / source_size
};

struct CompositeUniforms {
	float4 resolution_intensity; // xy = resolution, z = bloom_intensity, w = vignette
	float4 lift;                 // xyz = lift, w = wave_count
	float4 gamma;                // xyz = gamma
	float4 gain;                 // xyz = gain
	float4 waves[8];             // xy = uv, z = radius_px, w = strength_px
};

fragment float4 post_bloom_bright_fs(
	PostVertexOut in [[stage_in]],
	texture2d<float> src [[texture(0)]],
	sampler samp [[sampler(0)]],
	constant BrightUniforms& u [[buffer(0)]]
) {
	float3 c = src.sample(samp, in.uv).rgb;
	float l = max(c.r, max(c.g, c.b));
	float threshold = u.params.x;
	float knee = max(u.params.y, 1e-4);
	float soft = clamp(l - threshold + knee, 0.0, 2.0 * knee);
	soft = (soft * soft) / (4.0 * knee + 1e-4);
	float contrib = max(soft, l - threshold) / max(l, 1e-4);
	return float4(max(c * contrib, float3(0.0)), 1.0);
}

fragment float4 post_bloom_down_fs(
	PostVertexOut in [[stage_in]],
	texture2d<float> src [[texture(0)]],
	sampler samp [[sampler(0)]],
	constant TexelUniforms& u [[buffer(0)]]
) {
	float2 uv = in.uv;
	float2 t = u.texel.xy;
	float3 sum = src.sample(samp, uv).rgb * 4.0;
	sum += src.sample(samp, uv - t).rgb;
	sum += src.sample(samp, uv + t).rgb;
	sum += src.sample(samp, uv + float2(t.x, -t.y)).rgb;
	sum += src.sample(samp, uv - float2(t.x, -t.y)).rgb;
	return float4(sum / 8.0, 1.0);
}

fragment float4 post_bloom_up_fs(
	PostVertexOut in [[stage_in]],
	texture2d<float> src [[texture(0)]],
	sampler samp [[sampler(0)]],
	constant TexelUniforms& u [[buffer(0)]]
) {
	float2 uv = in.uv;
	float2 t = u.texel.xy;
	float3 sum = src.sample(samp, uv + float2(-t.x * 2.0, 0.0)).rgb;
	sum += src.sample(samp, uv + float2(-t.x, t.y)).rgb * 2.0;
	sum += src.sample(samp, uv + float2(0.0, t.y * 2.0)).rgb;
	sum += src.sample(samp, uv + float2(t.x, t.y)).rgb * 2.0;
	sum += src.sample(samp, uv + float2(t.x * 2.0, 0.0)).rgb;
	sum += src.sample(samp, uv + float2(t.x, -t.y)).rgb * 2.0;
	sum += src.sample(samp, uv + float2(0.0, -t.y * 2.0)).rgb;
	sum += src.sample(samp, uv + float2(-t.x, -t.y)).rgb * 2.0;
	return float4(sum / 12.0, 1.0);
}

fragment float4 post_composite_fs(
	PostVertexOut in [[stage_in]],
	texture2d<float> scene_tex [[texture(0)]],
	texture2d<float> bloom_tex [[texture(1)]],
	sampler samp [[sampler(0)]],
	constant CompositeUniforms& u [[buffer(0)]]
) {
	float2 res = max(u.resolution_intensity.xy, float2(1.0));
	float2 px = in.uv * res;
	int count = clamp(int(u.lift.w + 0.5), 0, 8);
	for (int i = 0; i < count; i++) {
		float4 w = u.waves[i];
		if (w.w <= 0.0) {
			continue;
		}
		float2 d = px - w.xy * res;
		float r = length(d);
		float t = (r - w.z) / (w.z * 0.12 + 6.0);
		float band = exp(-(t * t));
		float2 dir = r > 1e-4 ? (d / r) : float2(0.0);
		px += dir * band * w.w;
	}
	float2 uv = clamp(px / res, float2(0.0), float2(1.0));

	float3 scene = scene_tex.sample(samp, uv).rgb;
	float3 glow = bloom_tex.sample(samp, uv).rgb * u.resolution_intensity.z;
	float3 c = max(scene + glow, float3(0.0));

	// Soft-knee HDR rolloff preserving colors below 0.8 and compressing highlights smoothly.
	float3 over = max(c - 0.8, 0.0);
	c = min(c, 0.8) + 0.2 * (1.0 - exp(-over * 5.0));

	float3 safe_gamma = max(u.gamma.xyz, float3(0.05));
	c = pow(max(c * u.gain.xyz + u.lift.xyz * (1.0 - c), float3(0.0)), 1.0 / safe_gamma);

	float vig = clamp(u.resolution_intensity.w, 0.0, 1.0);
	if (vig > 0.0) {
		float2 d = in.uv - 0.5;
		c *= max(1.0 - vig * pow(dot(d, d) * 2.0, 1.5), 0.0);
	}
	return float4(c, 1.0);
}
`

post_pipeline_create :: proc(
	device: ^MTL.Device,
	output_format := MTL.PixelFormat.BGRA8Unorm,
	allocator := context.allocator,
) -> (
	pp: ^Post_Pipeline,
	ok: bool,
) {
	if device == nil {
		return nil, false
	}
	scoped_autoreleasepool()

	src := ns_string_from_odin(POST_BUILTIN_MSL)
	defer src->release()

	lib, _ := device->newLibraryWithSource(src, nil)
	if lib == nil {
		return nil, false
	}
	defer lib->release()

	pso_bright, ok0 := build_fullscreen_pso(
		device,
		lib,
		"post_bloom_bright_fs",
		.RGBA16Float,
		false,
	)
	pso_down, ok1 := build_fullscreen_pso(device, lib, "post_bloom_down_fs", .RGBA16Float, false)
	pso_up, ok2 := build_fullscreen_pso(device, lib, "post_bloom_up_fs", .RGBA16Float, true)
	pso_comp, ok3 := build_fullscreen_pso(device, lib, "post_composite_fs", output_format, false)
	if !ok0 || !ok1 || !ok2 || !ok3 {
		release_pso(&pso_bright)
		release_pso(&pso_down)
		release_pso(&pso_up)
		release_pso(&pso_comp)
		return nil, false
	}

	sdesc := MTL.SamplerDescriptor.alloc()->init()
	defer sdesc->release()
	sdesc->setMinFilter(.Linear)
	sdesc->setMagFilter(.Linear)
	sdesc->setSAddressMode(.ClampToEdge)
	sdesc->setTAddressMode(.ClampToEdge)
	sampler := device->newSamplerStateWithDescriptor(sdesc)
	if sampler == nil {
		release_pso(&pso_bright)
		release_pso(&pso_down)
		release_pso(&pso_up)
		release_pso(&pso_comp)
		return nil, false
	}

	// 1x1 black fallback texture for when bloom is disabled.
	bdesc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(.RGBA8Unorm, 1, 1, false)
	bdesc->setUsage({.ShaderRead})
	bdesc->setStorageMode(.Shared)
	black_tex := device->newTextureWithDescriptor(bdesc)
	if black_tex == nil {
		sampler->release()
		release_pso(&pso_bright)
		release_pso(&pso_down)
		release_pso(&pso_up)
		release_pso(&pso_comp)
		return nil, false
	}
	zero_px: [4]u8
	black_tex->replaceRegion(MTL.Region{{0, 0, 0}, {1, 1, 1}}, 0, &zero_px[0], 4)

	device->retain()

	res := new(Post_Pipeline, allocator)
	res.device = device
	res.output_format = output_format
	res.sampler = sampler
	res.pso_bright = pso_bright
	res.pso_down = pso_down
	res.pso_up = pso_up
	res.pso_composite = pso_comp
	res.black_tex = black_tex
	res.bloom = POST_BLOOM_DEFAULT
	res.grade = POST_GRADE_NEUTRAL
	res.allocator = allocator
	return res, true
}

post_pipeline_destroy :: proc(pp_ptr: ^^Post_Pipeline) {
	if pp_ptr == nil || pp_ptr^ == nil {
		return
	}
	pp := pp_ptr^
	pp_ptr^ = nil

	post_pipeline_clear_custom_passes(pp)
	release_post_targets(pp)
	if pp.black_tex != nil {
		pp.black_tex->release()
	}
	if pp.sampler != nil {
		pp.sampler->release()
	}
	release_pso(&pp.pso_bright)
	release_pso(&pp.pso_down)
	release_pso(&pp.pso_up)
	release_pso(&pp.pso_composite)
	if pp.device != nil {
		pp.device->release()
	}
	free(pp, pp.allocator)
}

// Compiles a custom user MSL fragment shader for use with Post_Pipeline. The shader receives
// `PostVertexOut in [[stage_in]]`, `texture2d<float> scene [[texture(0)]]`, `sampler samp [[sampler(0)]]`,
// and optional uniform bytes at `[[buffer(0)]]`.
post_pass_create :: proc(
	pp: ^Post_Pipeline,
	fragment_msl: string,
	fragment_fn: string,
) -> (
	pass: Post_Custom_Pass,
	ok: bool,
) {
	if pp == nil || pp.device == nil || len(fragment_msl) == 0 || len(fragment_fn) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()

	combined := strings.concatenate(
		{POST_VERTEX_HEADER_MSL, "\n", fragment_msl},
		context.temp_allocator,
	)
	defer delete(combined, context.temp_allocator)

	src := ns_string_from_odin(combined)
	defer src->release()

	lib, _ := pp.device->newLibraryWithSource(src, nil)
	if lib == nil {
		return {}, false
	}
	defer lib->release()

	pso, pso_ok := build_fullscreen_pso(pp.device, lib, fragment_fn, .RGBA16Float, false)
	if !pso_ok {
		return {}, false
	}
	return Post_Custom_Pass{pipeline = pso}, true
}

post_pass_destroy :: proc(pass: ^Post_Custom_Pass) {
	if pass == nil {
		return
	}
	release_pso(&pass.pipeline)
}

post_pipeline_set_bloom :: proc(pp: ^Post_Pipeline, cfg: Post_Bloom_Config) {
	if pp == nil {
		return
	}
	pp.bloom = cfg
}

post_pipeline_set_grade :: proc(pp: ^Post_Pipeline, grade: Post_Grade) {
	if pp == nil {
		return
	}
	pp.grade = grade
}

post_pipeline_clear_shockwaves :: proc(pp: ^Post_Pipeline) {
	if pp == nil {
		return
	}
	pp.wave_count = 0
}

post_pipeline_add_shockwave :: proc(pp: ^Post_Pipeline, wave: Post_Shockwave) -> bool {
	if pp == nil || pp.wave_count >= POST_MAX_SHOCKWAVES {
		return false
	}
	if !is_finite(f64(wave.uv.x)) ||
	   !is_finite(f64(wave.uv.y)) ||
	   !is_finite(f64(wave.radius_px)) ||
	   !is_finite(f64(wave.strength_px)) ||
	   wave.radius_px < 0 ||
	   wave.strength_px <= 0 {
		return false
	}
	pp.waves[pp.wave_count] = wave
	pp.wave_count += 1
	return true
}

post_pipeline_clear_custom_passes :: proc(pp: ^Post_Pipeline) {
	if pp == nil {
		return
	}
	for i in 0 ..< pp.custom_count {
		release_pso(&pp.custom_passes[i].pass.pipeline)
		pp.custom_passes[i].uniform_len = 0
	}
	pp.custom_count = 0
}

// Schedules a custom HDR pass to run before bloom & final composite.
// Retains the underlying Metal pipeline for the lifetime of the schedule.
post_pipeline_add_custom_pass :: proc(
	pp: ^Post_Pipeline,
	pass: Post_Custom_Pass,
	uniform_bytes: []u8 = nil,
) -> bool {
	if pp == nil || pass.pipeline == nil || pp.custom_count >= POST_MAX_CUSTOM_PASSES {
		return false
	}
	if len(uniform_bytes) > POST_MAX_CUSTOM_UNIFORM_BYTES {
		return false
	}
	pass.pipeline->retain()
	slot := &pp.custom_passes[pp.custom_count]
	slot.pass = pass
	slot.uniform_len = len(uniform_bytes)
	if len(uniform_bytes) > 0 {
		copy(slot.uniform_data[:len(uniform_bytes)], uniform_bytes)
	}
	pp.custom_count += 1
	return true
}

// Ensures offscreen HDR scene, ping-pong, and bloom pyramid targets match `width x height`.
post_pipeline_resize :: proc(pp: ^Post_Pipeline, width, height: int) -> bool {
	if pp == nil || pp.device == nil || width <= 0 || height <= 0 {
		return false
	}
	if pp.width == width && pp.height == height && pp.scene_tex != nil {
		return true
	}
	scoped_autoreleasepool()
	release_post_targets(pp)

	scene_tex := make_hdr_target(pp.device, width, height)
	ping_tex := make_hdr_target(pp.device, width, height)
	if scene_tex == nil || ping_tex == nil {
		if scene_tex != nil {
			scene_tex->release()
		}
		if ping_tex != nil {
			ping_tex->release()
		}
		return false
	}

	bw, bh := width, height
	for i in 0 ..< POST_MAX_BLOOM_LEVELS {
		bw = max(bw / 2, 1)
		bh = max(bh / 2, 1)
		t := make_hdr_target(pp.device, bw, bh)
		if t == nil {
			scene_tex->release()
			ping_tex->release()
			for j in 0 ..< i {
				pp.bloom_tex[j]->release()
				pp.bloom_tex[j] = nil
			}
			return false
		}
		pp.bloom_tex[i] = t
	}

	pp.scene_tex = scene_tex
	pp.ping_tex = ping_tex
	pp.width = width
	pp.height = height
	return true
}

post_pipeline_scene_texture :: proc(pp: ^Post_Pipeline) -> ^MTL.Texture {
	if pp == nil {
		return nil
	}
	return pp.scene_tex
}

// Returns an autoreleased render pass targeting the offscreen RGBA16Float HDR scene texture.
post_pipeline_scene_render_pass :: proc(
	pp: ^Post_Pipeline,
	clear_color := COLOR_BLACK,
) -> ^MTL.RenderPassDescriptor {
	if pp == nil || pp.scene_tex == nil {
		return nil
	}
	rpd := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := rpd->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(pp.scene_tex)
	att->setLoadAction(.Clear)
	att->setStoreAction(.Store)
	att->setClearColor(MTL.ClearColor{clear_color.r, clear_color.g, clear_color.b, clear_color.a})
	return rpd
}

// Runs custom HDR passes, dual-filter Kawase bloom, and final composite into `output_pass`.
post_pipeline_execute :: proc(
	pp: ^Post_Pipeline,
	cmd_buf: ^MTL.CommandBuffer,
	output_pass: ^MTL.RenderPassDescriptor,
) -> bool {
	if pp == nil || cmd_buf == nil || output_pass == nil || pp.scene_tex == nil {
		return false
	}
	scoped_autoreleasepool()

	// 1. Run scheduled custom HDR passes via scene_tex <-> ping_tex ping-pong.
	cur_src := pp.scene_tex
	cur_dst := pp.ping_tex
	for i in 0 ..< pp.custom_count {
		cp := &pp.custom_passes[i]
		rpd := make_target_pass(cur_dst, .DontCare)
		enc := cmd_buf->renderCommandEncoderWithDescriptor(rpd)
		if enc == nil {
			return false
		}
		enc->setRenderPipelineState(cp.pass.pipeline)
		enc->setFragmentTexture(cur_src, 0)
		enc->setFragmentSamplerState(pp.sampler, 0)
		if cp.uniform_len > 0 {
			enc->setFragmentBytes(&cp.uniform_data[0], NS.UInteger(cp.uniform_len), 0)
		}
		enc->drawPrimitives(.Triangle, 0, 3)
		enc->endEncoding()
		cur_src, cur_dst = cur_dst, cur_src
	}

	// 2. Dual-filter Kawase bloom pyramid.
	bloom_levels := clamp(pp.bloom.levels, 0, POST_MAX_BLOOM_LEVELS)
	use_bloom := pp.bloom.enabled && bloom_levels > 0 && pp.bloom.intensity > 0
	bloom_src := pp.black_tex

	if use_bloom {
		// Bright extraction into bloom_tex[0].
		bright_u := Bloom_Bright_Uniforms {
			params = {pp.bloom.threshold, pp.bloom.knee, 0, 0},
		}
		if !encode_post_pass(
			cmd_buf,
			pp.bloom_tex[0],
			.DontCare,
			pp.pso_bright,
			pp.sampler,
			cur_src,
			&bright_u,
			size_of(bright_u),
		) {
			return false
		}

		// Downsample chain.
		for i in 1 ..< bloom_levels {
			prev := pp.bloom_tex[i - 1]
			tu := Bloom_Texel_Uniforms {
				texel = {1.0 / f32(prev->width()), 1.0 / f32(prev->height()), 0, 0},
			}
			if !encode_post_pass(
				cmd_buf,
				pp.bloom_tex[i],
				.DontCare,
				pp.pso_down,
				pp.sampler,
				prev,
				&tu,
				size_of(tu),
			) {
				return false
			}
		}

		// Additive upsample chain (dual-filter Kawase tent blur).
		spread :=
			pp.bloom.upsample_spread if is_positive_finite(f64(pp.bloom.upsample_spread)) else f32(0.5)
		for i := bloom_levels - 2; i >= 0; i -= 1 {
			lower := pp.bloom_tex[i + 1]
			tu := Bloom_Texel_Uniforms {
				texel = {spread / f32(lower->width()), spread / f32(lower->height()), 0, 0},
			}
			if !encode_post_pass(
				cmd_buf,
				pp.bloom_tex[i],
				.Load,
				pp.pso_up,
				pp.sampler,
				lower,
				&tu,
				size_of(tu),
			) {
				return false
			}
		}
		bloom_src = pp.bloom_tex[0]
	}

	// 3. Final composite (shockwaves + bloom + HDR rolloff + lift/gamma/gain + vignette).
	comp_u := Composite_Uniforms {
		resolution_intensity = {
			f32(pp.width),
			f32(pp.height),
			pp.bloom.intensity if use_bloom else 0.0,
			pp.grade.vignette,
		},
		lift                 = {
			pp.grade.lift[0],
			pp.grade.lift[1],
			pp.grade.lift[2],
			f32(pp.wave_count),
		},
		gamma                = {pp.grade.gamma[0], pp.grade.gamma[1], pp.grade.gamma[2], 1.0},
		gain                 = {pp.grade.gain[0], pp.grade.gain[1], pp.grade.gain[2], 1.0},
	}
	for i in 0 ..< pp.wave_count {
		w := pp.waves[i]
		comp_u.waves[i] = {w.uv[0], w.uv[1], w.radius_px, w.strength_px}
	}

	enc := cmd_buf->renderCommandEncoderWithDescriptor(output_pass)
	if enc == nil {
		return false
	}
	enc->setRenderPipelineState(pp.pso_composite)
	enc->setFragmentTexture(cur_src, 0)
	enc->setFragmentTexture(bloom_src, 1)
	enc->setFragmentSamplerState(pp.sampler, 0)
	enc->setFragmentBytes(&comp_u, size_of(comp_u), 0)
	enc->drawPrimitives(.Triangle, 0, 3)
	enc->endEncoding()
	return true
}

// ===================================================================
// Internal Metal Helpers
// ===================================================================

@(private = "file")
build_fullscreen_pso :: proc(
	device: ^MTL.Device,
	lib: ^MTL.Library,
	frag_name: string,
	pixel_format: MTL.PixelFormat,
	additive: bool,
) -> (
	pso: ^MTL.RenderPipelineState,
	ok: bool,
) {
	vs_name := ns_string_from_odin("post_fullscreen_vs")
	defer vs_name->release()
	fs_name := ns_string_from_odin(frag_name)
	defer fs_name->release()

	vs := lib->newFunctionWithName(vs_name)
	if vs == nil {
		return nil, false
	}
	defer vs->release()

	fs := lib->newFunctionWithName(fs_name)
	if fs == nil {
		return nil, false
	}
	defer fs->release()

	desc := MTL.RenderPipelineDescriptor.alloc()->init()
	defer desc->release()
	desc->setVertexFunction(vs)
	desc->setFragmentFunction(fs)

	att := desc->colorAttachments()->objectAtIndexedSubscript(0)
	att->setPixelFormat(pixel_format)
	if additive {
		att->setBlendingEnabled(true)
		att->setSourceRGBBlendFactor(.One)
		att->setDestinationRGBBlendFactor(.One)
		att->setSourceAlphaBlendFactor(.One)
		att->setDestinationAlphaBlendFactor(.One)
	}

	raw, _ := device->newRenderPipelineStateWithDescriptor(desc)
	if raw == nil {
		return nil, false
	}
	return raw, true
}

@(private = "file")
make_hdr_target :: proc(device: ^MTL.Device, width, height: int) -> ^MTL.Texture {
	desc := MTL.TextureDescriptor.texture2DDescriptorWithPixelFormat(
		.RGBA16Float,
		NS.UInteger(width),
		NS.UInteger(height),
		false,
	)
	desc->setUsage({.RenderTarget, .ShaderRead})
	desc->setStorageMode(.Private)
	return device->newTextureWithDescriptor(desc)
}

@(private = "file")
make_target_pass :: proc(tex: ^MTL.Texture, load: MTL.LoadAction) -> ^MTL.RenderPassDescriptor {
	rpd := MTL.RenderPassDescriptor.renderPassDescriptor()
	att := rpd->colorAttachments()->objectAtIndexedSubscript(0)
	att->setTexture(tex)
	att->setLoadAction(load)
	att->setStoreAction(.Store)
	return rpd
}

@(private = "file")
encode_post_pass :: proc(
	cmd_buf: ^MTL.CommandBuffer,
	dst: ^MTL.Texture,
	load: MTL.LoadAction,
	pso: ^MTL.RenderPipelineState,
	sampler: ^MTL.SamplerState,
	src: ^MTL.Texture,
	uniforms: rawptr,
	uniform_size: int,
) -> bool {
	rpd := make_target_pass(dst, load)
	enc := cmd_buf->renderCommandEncoderWithDescriptor(rpd)
	if enc == nil {
		return false
	}
	enc->setRenderPipelineState(pso)
	enc->setFragmentTexture(src, 0)
	enc->setFragmentSamplerState(sampler, 0)
	if uniforms != nil && uniform_size > 0 {
		enc->setFragmentBytes(uniforms, NS.UInteger(uniform_size), 0)
	}
	enc->drawPrimitives(.Triangle, 0, 3)
	enc->endEncoding()
	return true
}

@(private = "file")
release_pso :: proc(pso: ^^MTL.RenderPipelineState) {
	if pso != nil && pso^ != nil {
		pso^->release()
		pso^ = nil
	}
}

@(private = "file")
release_post_targets :: proc(pp: ^Post_Pipeline) {
	if pp.scene_tex != nil {
		pp.scene_tex->release()
		pp.scene_tex = nil
	}
	if pp.ping_tex != nil {
		pp.ping_tex->release()
		pp.ping_tex = nil
	}
	for i in 0 ..< POST_MAX_BLOOM_LEVELS {
		if pp.bloom_tex[i] != nil {
			pp.bloom_tex[i]->release()
			pp.bloom_tex[i] = nil
		}
	}
	pp.width = 0
	pp.height = 0
}
