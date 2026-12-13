#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

ParticleRenderOrder :: enum NS.UInteger {
	OldestLast  = 0,
	OldestFirst = 1,
	DontCare    = 2,
}

@(objc_class = "SKEmitterNode", objc_superclass = Node)
EmitterNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = EmitterNode, objc_selector = "advanceSimulationTime:", objc_name = "advanceSimulationTime")
	EmitterNode_advanceSimulationTime :: proc(self: ^EmitterNode, sec: NS.TimeInterval) ---

	@(objc_type = EmitterNode, objc_selector = "resetSimulation", objc_name = "resetSimulation")
	EmitterNode_resetSimulation :: proc(self: ^EmitterNode) ---

	@(objc_type = EmitterNode, objc_selector = "particleTexture", objc_name = "particleTexture")
	EmitterNode_particleTexture :: proc(self: ^EmitterNode) -> ^Texture ---

	@(objc_type = EmitterNode, objc_selector = "setParticleTexture:", objc_name = "setParticleTexture")
	EmitterNode_setParticleTexture :: proc(self: ^EmitterNode, particleTexture: ^Texture) ---

	@(objc_type = EmitterNode, objc_selector = "particleBlendMode", objc_name = "particleBlendMode")
	EmitterNode_particleBlendMode :: proc(self: ^EmitterNode) -> BlendMode ---

	@(objc_type = EmitterNode, objc_selector = "setParticleBlendMode:", objc_name = "setParticleBlendMode")
	EmitterNode_setParticleBlendMode :: proc(self: ^EmitterNode, particleBlendMode: BlendMode) ---

	@(objc_type = EmitterNode, objc_selector = "particleColor", objc_name = "particleColor")
	EmitterNode_particleColor :: proc(self: ^EmitterNode) -> ^Color ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColor:", objc_name = "setParticleColor")
	EmitterNode_setParticleColor :: proc(self: ^EmitterNode, particleColor: ^Color) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorRedRange", objc_name = "particleColorRedRange")
	EmitterNode_particleColorRedRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorRedRange:", objc_name = "setParticleColorRedRange")
	EmitterNode_setParticleColorRedRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorGreenRange", objc_name = "particleColorGreenRange")
	EmitterNode_particleColorGreenRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorGreenRange:", objc_name = "setParticleColorGreenRange")
	EmitterNode_setParticleColorGreenRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorBlueRange", objc_name = "particleColorBlueRange")
	EmitterNode_particleColorBlueRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorBlueRange:", objc_name = "setParticleColorBlueRange")
	EmitterNode_setParticleColorBlueRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorAlphaRange", objc_name = "particleColorAlphaRange")
	EmitterNode_particleColorAlphaRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorAlphaRange:", objc_name = "setParticleColorAlphaRange")
	EmitterNode_setParticleColorAlphaRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorRedSpeed", objc_name = "particleColorRedSpeed")
	EmitterNode_particleColorRedSpeed :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorRedSpeed:", objc_name = "setParticleColorRedSpeed")
	EmitterNode_setParticleColorRedSpeed :: proc(self: ^EmitterNode, speed: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorGreenSpeed", objc_name = "particleColorGreenSpeed")
	EmitterNode_particleColorGreenSpeed :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorGreenSpeed:", objc_name = "setParticleColorGreenSpeed")
	EmitterNode_setParticleColorGreenSpeed :: proc(self: ^EmitterNode, speed: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorBlueSpeed", objc_name = "particleColorBlueSpeed")
	EmitterNode_particleColorBlueSpeed :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorBlueSpeed:", objc_name = "setParticleColorBlueSpeed")
	EmitterNode_setParticleColorBlueSpeed :: proc(self: ^EmitterNode, speed: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorAlphaSpeed", objc_name = "particleColorAlphaSpeed")
	EmitterNode_particleColorAlphaSpeed :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorAlphaSpeed:", objc_name = "setParticleColorAlphaSpeed")
	EmitterNode_setParticleColorAlphaSpeed :: proc(self: ^EmitterNode, speed: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorSequence", objc_name = "particleColorSequence")
	EmitterNode_particleColorSequence :: proc(self: ^EmitterNode) -> ^KeyframeSequence ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorSequence:", objc_name = "setParticleColorSequence")
	EmitterNode_setParticleColorSequence :: proc(self: ^EmitterNode, sequence: ^KeyframeSequence) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorBlendFactor", objc_name = "particleColorBlendFactor")
	EmitterNode_particleColorBlendFactor :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorBlendFactor:", objc_name = "setParticleColorBlendFactor")
	EmitterNode_setParticleColorBlendFactor :: proc(self: ^EmitterNode, factor: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorBlendFactorRange", objc_name = "particleColorBlendFactorRange")
	EmitterNode_particleColorBlendFactorRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorBlendFactorRange:", objc_name = "setParticleColorBlendFactorRange")
	EmitterNode_setParticleColorBlendFactorRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorBlendFactorSpeed", objc_name = "particleColorBlendFactorSpeed")
	EmitterNode_particleColorBlendFactorSpeed :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorBlendFactorSpeed:", objc_name = "setParticleColorBlendFactorSpeed")
	EmitterNode_setParticleColorBlendFactorSpeed :: proc(self: ^EmitterNode, speed: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleColorBlendFactorSequence", objc_name = "particleColorBlendFactorSequence")
	EmitterNode_particleColorBlendFactorSequence :: proc(self: ^EmitterNode) -> ^KeyframeSequence ---

	@(objc_type = EmitterNode, objc_selector = "setParticleColorBlendFactorSequence:", objc_name = "setParticleColorBlendFactorSequence")
	EmitterNode_setParticleColorBlendFactorSequence :: proc(self: ^EmitterNode, sequence: ^KeyframeSequence) ---

	@(objc_type = EmitterNode, objc_selector = "particlePosition", objc_name = "particlePosition")
	EmitterNode_particlePosition :: proc(self: ^EmitterNode) -> CG.Point ---

	@(objc_type = EmitterNode, objc_selector = "setParticlePosition:", objc_name = "setParticlePosition")
	EmitterNode_setParticlePosition :: proc(self: ^EmitterNode, pos: CG.Point) ---

	@(objc_type = EmitterNode, objc_selector = "particlePositionRange", objc_name = "particlePositionRange")
	EmitterNode_particlePositionRange :: proc(self: ^EmitterNode) -> CG.Vector ---

	@(objc_type = EmitterNode, objc_selector = "setParticlePositionRange:", objc_name = "setParticlePositionRange")
	EmitterNode_setParticlePositionRange :: proc(self: ^EmitterNode, range: CG.Vector) ---

	@(objc_type = EmitterNode, objc_selector = "particleSpeed", objc_name = "particleSpeed")
	EmitterNode_particleSpeed :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleSpeed:", objc_name = "setParticleSpeed")
	EmitterNode_setParticleSpeed :: proc(self: ^EmitterNode, speed: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleSpeedRange", objc_name = "particleSpeedRange")
	EmitterNode_particleSpeedRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleSpeedRange:", objc_name = "setParticleSpeedRange")
	EmitterNode_setParticleSpeedRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "emissionAngle", objc_name = "emissionAngle")
	EmitterNode_emissionAngle :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setEmissionAngle:", objc_name = "setEmissionAngle")
	EmitterNode_setEmissionAngle :: proc(self: ^EmitterNode, angle: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "emissionAngleRange", objc_name = "emissionAngleRange")
	EmitterNode_emissionAngleRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setEmissionAngleRange:", objc_name = "setEmissionAngleRange")
	EmitterNode_setEmissionAngleRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "xAcceleration", objc_name = "xAcceleration")
	EmitterNode_xAcceleration :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setXAcceleration:", objc_name = "setXAcceleration")
	EmitterNode_setXAcceleration :: proc(self: ^EmitterNode, accel: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "yAcceleration", objc_name = "yAcceleration")
	EmitterNode_yAcceleration :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setYAcceleration:", objc_name = "setYAcceleration")
	EmitterNode_setYAcceleration :: proc(self: ^EmitterNode, accel: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleBirthRate", objc_name = "particleBirthRate")
	EmitterNode_particleBirthRate :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleBirthRate:", objc_name = "setParticleBirthRate")
	EmitterNode_setParticleBirthRate :: proc(self: ^EmitterNode, rate: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "numParticlesToEmit", objc_name = "numParticlesToEmit")
	EmitterNode_numParticlesToEmit :: proc(self: ^EmitterNode) -> NS.UInteger ---

	@(objc_type = EmitterNode, objc_selector = "setNumParticlesToEmit:", objc_name = "setNumParticlesToEmit")
	EmitterNode_setNumParticlesToEmit :: proc(self: ^EmitterNode, count: NS.UInteger) ---

	@(objc_type = EmitterNode, objc_selector = "particleLifetime", objc_name = "particleLifetime")
	EmitterNode_particleLifetime :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleLifetime:", objc_name = "setParticleLifetime")
	EmitterNode_setParticleLifetime :: proc(self: ^EmitterNode, lifetime: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleLifetimeRange", objc_name = "particleLifetimeRange")
	EmitterNode_particleLifetimeRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleLifetimeRange:", objc_name = "setParticleLifetimeRange")
	EmitterNode_setParticleLifetimeRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleRotation", objc_name = "particleRotation")
	EmitterNode_particleRotation :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleRotation:", objc_name = "setParticleRotation")
	EmitterNode_setParticleRotation :: proc(self: ^EmitterNode, rotation: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleRotationRange", objc_name = "particleRotationRange")
	EmitterNode_particleRotationRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleRotationRange:", objc_name = "setParticleRotationRange")
	EmitterNode_setParticleRotationRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleRotationSpeed", objc_name = "particleRotationSpeed")
	EmitterNode_particleRotationSpeed :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleRotationSpeed:", objc_name = "setParticleRotationSpeed")
	EmitterNode_setParticleRotationSpeed :: proc(self: ^EmitterNode, speed: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleSize", objc_name = "particleSize")
	EmitterNode_particleSize :: proc(self: ^EmitterNode) -> CG.Size ---

	@(objc_type = EmitterNode, objc_selector = "setParticleSize:", objc_name = "setParticleSize")
	EmitterNode_setParticleSize :: proc(self: ^EmitterNode, size: CG.Size) ---

	@(objc_type = EmitterNode, objc_selector = "particleScale", objc_name = "particleScale")
	EmitterNode_particleScale :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleScale:", objc_name = "setParticleScale")
	EmitterNode_setParticleScale :: proc(self: ^EmitterNode, scale: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleScaleRange", objc_name = "particleScaleRange")
	EmitterNode_particleScaleRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleScaleRange:", objc_name = "setParticleScaleRange")
	EmitterNode_setParticleScaleRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleScaleSpeed", objc_name = "particleScaleSpeed")
	EmitterNode_particleScaleSpeed :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleScaleSpeed:", objc_name = "setParticleScaleSpeed")
	EmitterNode_setParticleScaleSpeed :: proc(self: ^EmitterNode, speed: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleScaleSequence", objc_name = "particleScaleSequence")
	EmitterNode_particleScaleSequence :: proc(self: ^EmitterNode) -> ^KeyframeSequence ---

	@(objc_type = EmitterNode, objc_selector = "setParticleScaleSequence:", objc_name = "setParticleScaleSequence")
	EmitterNode_setParticleScaleSequence :: proc(self: ^EmitterNode, sequence: ^KeyframeSequence) ---

	@(objc_type = EmitterNode, objc_selector = "particleAlpha", objc_name = "particleAlpha")
	EmitterNode_particleAlpha :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleAlpha:", objc_name = "setParticleAlpha")
	EmitterNode_setParticleAlpha :: proc(self: ^EmitterNode, alpha: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleAlphaRange", objc_name = "particleAlphaRange")
	EmitterNode_particleAlphaRange :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleAlphaRange:", objc_name = "setParticleAlphaRange")
	EmitterNode_setParticleAlphaRange :: proc(self: ^EmitterNode, range: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleAlphaSpeed", objc_name = "particleAlphaSpeed")
	EmitterNode_particleAlphaSpeed :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleAlphaSpeed:", objc_name = "setParticleAlphaSpeed")
	EmitterNode_setParticleAlphaSpeed :: proc(self: ^EmitterNode, speed: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleAlphaSequence", objc_name = "particleAlphaSequence")
	EmitterNode_particleAlphaSequence :: proc(self: ^EmitterNode) -> ^KeyframeSequence ---

	@(objc_type = EmitterNode, objc_selector = "setParticleAlphaSequence:", objc_name = "setParticleAlphaSequence")
	EmitterNode_setParticleAlphaSequence :: proc(self: ^EmitterNode, sequence: ^KeyframeSequence) ---

	@(objc_type = EmitterNode, objc_selector = "particleAction", objc_name = "particleAction")
	EmitterNode_particleAction :: proc(self: ^EmitterNode) -> ^Action ---

	@(objc_type = EmitterNode, objc_selector = "setParticleAction:", objc_name = "setParticleAction")
	EmitterNode_setParticleAction :: proc(self: ^EmitterNode, action: ^Action) ---

	@(objc_type = EmitterNode, objc_selector = "fieldBitMask", objc_name = "fieldBitMask")
	EmitterNode_fieldBitMask :: proc(self: ^EmitterNode) -> u32 ---

	@(objc_type = EmitterNode, objc_selector = "setFieldBitMask:", objc_name = "setFieldBitMask")
	EmitterNode_setFieldBitMask :: proc(self: ^EmitterNode, fieldBitMask: u32) ---

	@(objc_type = EmitterNode, objc_selector = "targetNode", objc_name = "targetNode")
	EmitterNode_targetNode :: proc(self: ^EmitterNode) -> ^Node ---

	@(objc_type = EmitterNode, objc_selector = "setTargetNode:", objc_name = "setTargetNode")
	EmitterNode_setTargetNode :: proc(self: ^EmitterNode, targetNode: ^Node) ---

	@(objc_type = EmitterNode, objc_selector = "shader", objc_name = "shader")
	EmitterNode_shader :: proc(self: ^EmitterNode) -> ^Shader ---

	@(objc_type = EmitterNode, objc_selector = "setShader:", objc_name = "setShader")
	EmitterNode_setShader :: proc(self: ^EmitterNode, shader: ^Shader) ---

	@(objc_type = EmitterNode, objc_selector = "attributeValues", objc_name = "attributeValues")
	EmitterNode_attributeValues :: proc(self: ^EmitterNode) -> ^NS.Dictionary ---

	@(objc_type = EmitterNode, objc_selector = "setAttributeValues:", objc_name = "setAttributeValues")
	EmitterNode_setAttributeValues :: proc(self: ^EmitterNode, attributeValues: ^NS.Dictionary) ---

	@(objc_type = EmitterNode, objc_selector = "valueForAttributeNamed:", objc_name = "valueForAttributeNamed")
	EmitterNode_valueForAttributeNamed :: proc(self: ^EmitterNode, key: ^NS.String) -> ^AttributeValue ---

	@(objc_type = EmitterNode, objc_selector = "setValue:forAttributeNamed:", objc_name = "setValue")
	EmitterNode_setValue :: proc(self: ^EmitterNode, value: ^AttributeValue, key: ^NS.String) ---

	@(objc_type = EmitterNode, objc_selector = "particleZPosition", objc_name = "particleZPosition")
	EmitterNode_particleZPosition :: proc(self: ^EmitterNode) -> CG.Float ---

	@(objc_type = EmitterNode, objc_selector = "setParticleZPosition:", objc_name = "setParticleZPosition")
	EmitterNode_setParticleZPosition :: proc(self: ^EmitterNode, z: CG.Float) ---

	@(objc_type = EmitterNode, objc_selector = "particleRenderOrder", objc_name = "particleRenderOrder")
	EmitterNode_particleRenderOrder :: proc(self: ^EmitterNode) -> ParticleRenderOrder ---

	@(objc_type = EmitterNode, objc_selector = "setParticleRenderOrder:", objc_name = "setParticleRenderOrder")
	EmitterNode_setParticleRenderOrder :: proc(self: ^EmitterNode, order: ParticleRenderOrder) ---
}
