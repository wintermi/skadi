#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Particle_Render_Order :: SK.ParticleRenderOrder

Emitter :: struct {
	using node: Node,
}

emitter_raw :: proc(e: Emitter) -> ^SK.EmitterNode {
	return (^SK.EmitterNode)(e.raw)
}

emitter_create :: proc() -> Emitter {
	return Emitter{node = Node{raw = SK.EmitterNode.alloc()->init()}}
}

emitter_advance_time :: proc(e: Emitter, seconds: f64) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->advanceSimulationTime(NS.TimeInterval(seconds))
}

emitter_reset :: proc(e: Emitter) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->resetSimulation()
}

emitter_set_texture :: proc(e: Emitter, tex: Texture) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setParticleTexture(tex.raw)
}

emitter_set_blend_mode :: proc(e: Emitter, mode: Blend_Mode) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setParticleBlendMode(mode)
}

emitter_set_color :: proc(e: Emitter, color: Color) {
	if e.raw == nil {
		return
	}
	scoped_autoreleasepool()
	emitter_raw(e)->setParticleColor(color_to_ns(color))
}

emitter_set_color_blend_factor :: proc(e: Emitter, factor: f64, range: f64 = 0, speed: f64 = 0) {
	if e.raw == nil {
		return
	}
	r := emitter_raw(e)
	r->setParticleColorBlendFactor(CG.Float(factor))
	r->setParticleColorBlendFactorRange(CG.Float(range))
	r->setParticleColorBlendFactorSpeed(CG.Float(speed))
}

emitter_set_color_sequence :: proc(e: Emitter, seq: Keyframe_Sequence) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setParticleColorSequence(seq.raw)
}

emitter_set_birth_rate :: proc(e: Emitter, per_second: f64) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setParticleBirthRate(CG.Float(per_second))
}

emitter_birth_rate :: proc(e: Emitter) -> f64 {
	if e.raw == nil {
		return 0
	}
	return f64(emitter_raw(e)->particleBirthRate())
}

emitter_set_num_particles :: proc(e: Emitter, count: uint) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setNumParticlesToEmit(NS.UInteger(count))
}

emitter_set_lifetime :: proc(e: Emitter, seconds: f64, range: f64 = 0) {
	if e.raw == nil {
		return
	}
	r := emitter_raw(e)
	r->setParticleLifetime(CG.Float(seconds))
	r->setParticleLifetimeRange(CG.Float(range))
}

emitter_set_speed :: proc(e: Emitter, speed: f64, range: f64 = 0) {
	if e.raw == nil {
		return
	}
	r := emitter_raw(e)
	r->setParticleSpeed(CG.Float(speed))
	r->setParticleSpeedRange(CG.Float(range))
}

emitter_set_emission_angle :: proc(e: Emitter, radians: f64, range: f64 = 0) {
	if e.raw == nil {
		return
	}
	r := emitter_raw(e)
	r->setEmissionAngle(CG.Float(radians))
	r->setEmissionAngleRange(CG.Float(range))
}

emitter_set_position_range :: proc(e: Emitter, range: Vec2) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setParticlePositionRange(vec2_to_cg_vector(range))
}

emitter_set_acceleration :: proc(e: Emitter, accel: Vec2) {
	if e.raw == nil {
		return
	}
	r := emitter_raw(e)
	r->setXAcceleration(CG.Float(accel.x))
	r->setYAcceleration(CG.Float(accel.y))
}

emitter_set_size :: proc(e: Emitter, size: Size) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setParticleSize(size_to_cg(size))
}

emitter_set_scale :: proc(e: Emitter, scale: f64, range: f64 = 0, speed: f64 = 0) {
	if e.raw == nil {
		return
	}
	r := emitter_raw(e)
	r->setParticleScale(CG.Float(scale))
	r->setParticleScaleRange(CG.Float(range))
	r->setParticleScaleSpeed(CG.Float(speed))
}

emitter_set_scale_sequence :: proc(e: Emitter, seq: Keyframe_Sequence) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setParticleScaleSequence(seq.raw)
}

emitter_set_alpha :: proc(e: Emitter, alpha: f64, range: f64 = 0, speed: f64 = 0) {
	if e.raw == nil {
		return
	}
	r := emitter_raw(e)
	r->setParticleAlpha(CG.Float(alpha))
	r->setParticleAlphaRange(CG.Float(range))
	r->setParticleAlphaSpeed(CG.Float(speed))
}

emitter_set_alpha_sequence :: proc(e: Emitter, seq: Keyframe_Sequence) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setParticleAlphaSequence(seq.raw)
}

emitter_set_rotation :: proc(e: Emitter, radians: f64, range: f64 = 0, speed: f64 = 0) {
	if e.raw == nil {
		return
	}
	r := emitter_raw(e)
	r->setParticleRotation(CG.Float(radians))
	r->setParticleRotationRange(CG.Float(range))
	r->setParticleRotationSpeed(CG.Float(speed))
}

emitter_set_target_node :: proc(e: Emitter, target: Node) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setTargetNode(target.raw)
}

emitter_set_field_mask :: proc(e: Emitter, mask: u32) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setFieldBitMask(mask)
}

emitter_set_render_order :: proc(e: Emitter, order: Particle_Render_Order) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setParticleRenderOrder(order)
}

emitter_set_shader :: proc(e: Emitter, sh: Shader) {
	if e.raw == nil {
		return
	}
	emitter_raw(e)->setShader(sh.raw)
}

emitter_set_attribute_value :: proc(e: Emitter, name: string, val: Attribute_Value) {
	if e.raw == nil || len(name) == 0 || val.raw == nil {
		return
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	emitter_raw(e)->setValue(val.raw, ns)
}
