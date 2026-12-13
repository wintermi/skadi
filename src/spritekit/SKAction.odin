#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

ActionTimingMode :: enum NS.Integer {
	Linear        = 0,
	EaseIn        = 1,
	EaseOut       = 2,
	EaseInEaseOut = 3,
}

ActionTimingFunction :: ^Objc_Block(proc "c" (time: f32) -> f32)

@(objc_class = "SKAction", objc_superclass = NS.Object)
Action :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Action, objc_selector = "duration", objc_name = "duration")
	Action_duration :: proc(self: ^Action) -> NS.TimeInterval ---

	@(objc_type = Action, objc_selector = "setDuration:", objc_name = "setDuration")
	Action_setDuration :: proc(self: ^Action, duration: NS.TimeInterval) ---

	@(objc_type = Action, objc_selector = "timingMode", objc_name = "timingMode")
	Action_timingMode :: proc(self: ^Action) -> ActionTimingMode ---

	@(objc_type = Action, objc_selector = "setTimingMode:", objc_name = "setTimingMode")
	Action_setTimingMode :: proc(self: ^Action, timingMode: ActionTimingMode) ---

	@(objc_type = Action, objc_selector = "timingFunction", objc_name = "timingFunction")
	Action_timingFunction :: proc(self: ^Action) -> ActionTimingFunction ---

	@(objc_type = Action, objc_selector = "setTimingFunction:", objc_name = "setTimingFunction")
	Action_setTimingFunction :: proc(self: ^Action, timingFunction: ActionTimingFunction) ---

	@(objc_type = Action, objc_selector = "speed", objc_name = "speed")
	Action_speed :: proc(self: ^Action) -> CG.Float ---

	@(objc_type = Action, objc_selector = "setSpeed:", objc_name = "setSpeed")
	Action_setSpeed :: proc(self: ^Action, speed: CG.Float) ---

	@(objc_type = Action, objc_selector = "reversedAction", objc_name = "reversedAction")
	Action_reversedAction :: proc(self: ^Action) -> ^Action ---

	// Motion
	@(objc_type = Action, objc_selector = "moveBy:duration:", objc_name = "moveBy", objc_is_class_method = true)
	Action_moveBy :: proc(delta: CG.Vector, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "moveByX:y:duration:", objc_name = "moveByX", objc_is_class_method = true)
	Action_moveByX :: proc(deltaX: CG.Float, deltaY: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "moveTo:duration:", objc_name = "moveTo", objc_is_class_method = true)
	Action_moveTo :: proc(location: CG.Point, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "moveToX:duration:", objc_name = "moveToX", objc_is_class_method = true)
	Action_moveToX :: proc(x: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "moveToY:duration:", objc_name = "moveToY", objc_is_class_method = true)
	Action_moveToY :: proc(y: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	// Rotation
	@(objc_type = Action, objc_selector = "rotateByAngle:duration:", objc_name = "rotateByAngle", objc_is_class_method = true)
	Action_rotateByAngle :: proc(radians: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "rotateToAngle:duration:", objc_name = "rotateToAngle_duration", objc_is_class_method = true)
	Action_rotateToAngle_duration :: proc(radians: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "rotateToAngle:duration:shortestUnitArc:", objc_name = "rotateToAngle_duration_shortestUnitArc", objc_is_class_method = true)
	Action_rotateToAngle_duration_shortestUnitArc :: proc(radians: CG.Float, duration: NS.TimeInterval, shortestUnitArc: bool) -> ^Action ---

	// Resize
	@(objc_type = Action, objc_selector = "resizeByWidth:height:duration:", objc_name = "resizeByWidth", objc_is_class_method = true)
	Action_resizeByWidth :: proc(width: CG.Float, height: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "resizeToWidth:height:duration:", objc_name = "resizeToWidth_height_duration", objc_is_class_method = true)
	Action_resizeToWidth_height_duration :: proc(width: CG.Float, height: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "resizeToWidth:duration:", objc_name = "resizeToWidth_duration", objc_is_class_method = true)
	Action_resizeToWidth_duration :: proc(width: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "resizeToHeight:duration:", objc_name = "resizeToHeight", objc_is_class_method = true)
	Action_resizeToHeight :: proc(height: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	// Scale
	@(objc_type = Action, objc_selector = "scaleBy:duration:", objc_name = "scaleBy", objc_is_class_method = true)
	Action_scaleBy :: proc(scale: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "scaleXBy:y:duration:", objc_name = "scaleXBy", objc_is_class_method = true)
	Action_scaleXBy :: proc(xScale: CG.Float, yScale: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "scaleTo:duration:", objc_name = "scaleTo", objc_is_class_method = true)
	Action_scaleTo :: proc(scale: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "scaleXTo:y:duration:", objc_name = "scaleXTo_y_duration", objc_is_class_method = true)
	Action_scaleXTo_y_duration :: proc(xScale: CG.Float, yScale: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "scaleXTo:duration:", objc_name = "scaleXTo_duration", objc_is_class_method = true)
	Action_scaleXTo_duration :: proc(scale: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "scaleYTo:duration:", objc_name = "scaleYTo", objc_is_class_method = true)
	Action_scaleYTo :: proc(scale: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "scaleToSize:duration:", objc_name = "scaleToSize", objc_is_class_method = true)
	Action_scaleToSize :: proc(size: CG.Size, duration: NS.TimeInterval) -> ^Action ---

	// Composition
	@(objc_type = Action, objc_selector = "sequence:", objc_name = "sequence", objc_is_class_method = true)
	Action_sequence :: proc(actions: ^NS.Array) -> ^Action ---

	@(objc_type = Action, objc_selector = "group:", objc_name = "group", objc_is_class_method = true)
	Action_group :: proc(actions: ^NS.Array) -> ^Action ---

	@(objc_type = Action, objc_selector = "repeatAction:count:", objc_name = "repeatAction", objc_is_class_method = true)
	Action_repeatAction :: proc(action: ^Action, count: NS.UInteger) -> ^Action ---

	@(objc_type = Action, objc_selector = "repeatActionForever:", objc_name = "repeatActionForever", objc_is_class_method = true)
	Action_repeatActionForever :: proc(action: ^Action) -> ^Action ---

	// Opacity & visibility
	@(objc_type = Action, objc_selector = "fadeInWithDuration:", objc_name = "fadeInWithDuration", objc_is_class_method = true)
	Action_fadeInWithDuration :: proc(duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "fadeOutWithDuration:", objc_name = "fadeOutWithDuration", objc_is_class_method = true)
	Action_fadeOutWithDuration :: proc(duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "fadeAlphaBy:duration:", objc_name = "fadeAlphaBy", objc_is_class_method = true)
	Action_fadeAlphaBy :: proc(factor: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "fadeAlphaTo:duration:", objc_name = "fadeAlphaTo", objc_is_class_method = true)
	Action_fadeAlphaTo :: proc(alpha: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "hide", objc_name = "hide", objc_is_class_method = true)
	Action_hide :: proc() -> ^Action ---

	@(objc_type = Action, objc_selector = "unhide", objc_name = "unhide", objc_is_class_method = true)
	Action_unhide :: proc() -> ^Action ---

	// Textures & color
	@(objc_type = Action, objc_selector = "setTexture:", objc_name = "setTexture_", objc_is_class_method = true)
	Action_setTexture_ :: proc(texture: ^Texture) -> ^Action ---

	@(objc_type = Action, objc_selector = "setTexture:resize:", objc_name = "setTexture_resize", objc_is_class_method = true)
	Action_setTexture_resize :: proc(texture: ^Texture, resize: bool) -> ^Action ---

	@(objc_type = Action, objc_selector = "animateWithTextures:timePerFrame:", objc_name = "animateWithTextures_timePerFrame", objc_is_class_method = true)
	Action_animateWithTextures_timePerFrame :: proc(textures: ^NS.Array, sec: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "animateWithTextures:timePerFrame:resize:restore:", objc_name = "animateWithTextures_timePerFrame_resize_restore", objc_is_class_method = true)
	Action_animateWithTextures_timePerFrame_resize_restore :: proc(textures: ^NS.Array, sec: NS.TimeInterval, resize: bool, restore: bool) -> ^Action ---

	@(objc_type = Action, objc_selector = "playSoundFileNamed:waitForCompletion:", objc_name = "playSoundFileNamed", objc_is_class_method = true)
	Action_playSoundFileNamed :: proc(soundFile: ^NS.String, wait: bool) -> ^Action ---

	@(objc_type = Action, objc_selector = "colorizeWithColor:colorBlendFactor:duration:", objc_name = "colorizeWithColor", objc_is_class_method = true)
	Action_colorizeWithColor :: proc(color: ^Color, colorBlendFactor: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "colorizeWithColorBlendFactor:duration:", objc_name = "colorizeWithColorBlendFactor", objc_is_class_method = true)
	Action_colorizeWithColorBlendFactor :: proc(colorBlendFactor: CG.Float, sec: NS.TimeInterval) -> ^Action ---

	// Path & speed
	@(objc_type = Action, objc_selector = "followPath:duration:", objc_name = "followPath_duration", objc_is_class_method = true)
	Action_followPath_duration :: proc(path: CG.PathRef, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "followPath:asOffset:orientToPath:duration:", objc_name = "followPath_asOffset_orientToPath_duration", objc_is_class_method = true)
	Action_followPath_asOffset_orientToPath_duration :: proc(path: CG.PathRef, offset: bool, orient: bool, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "followPath:speed:", objc_name = "followPath_speed", objc_is_class_method = true)
	Action_followPath_speed :: proc(path: CG.PathRef, speed: CG.Float) -> ^Action ---

	@(objc_type = Action, objc_selector = "followPath:asOffset:orientToPath:speed:", objc_name = "followPath_asOffset_orientToPath_speed", objc_is_class_method = true)
	Action_followPath_asOffset_orientToPath_speed :: proc(path: CG.PathRef, offset: bool, orient: bool, speed: CG.Float) -> ^Action ---

	@(objc_type = Action, objc_selector = "speedBy:duration:", objc_name = "speedBy", objc_is_class_method = true)
	Action_speedBy :: proc(speed: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "speedTo:duration:", objc_name = "speedTo", objc_is_class_method = true)
	Action_speedTo :: proc(speed: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	// Timing, lifecycle & custom
	@(objc_type = Action, objc_selector = "waitForDuration:", objc_name = "waitForDuration_", objc_is_class_method = true)
	Action_waitForDuration_ :: proc(duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "waitForDuration:withRange:", objc_name = "waitForDuration_withRange", objc_is_class_method = true)
	Action_waitForDuration_withRange :: proc(duration: NS.TimeInterval, durationRange: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "removeFromParent", objc_name = "removeFromParent", objc_is_class_method = true)
	Action_removeFromParent :: proc() -> ^Action ---

	@(objc_type = Action, objc_selector = "performSelector:onTarget:", objc_name = "performSelector", objc_is_class_method = true)
	Action_performSelector :: proc(selector: SEL, target: id) -> ^Action ---

	@(objc_type = Action, objc_selector = "runBlock:", objc_name = "runBlock", objc_is_class_method = true)
	Action_runBlock :: proc(block: ^Objc_Block(proc "c" ())) -> ^Action ---

	@(objc_type = Action, objc_selector = "runAction:onChildWithName:", objc_name = "runAction", objc_is_class_method = true)
	Action_runAction :: proc(action: ^Action, name: ^NS.String) -> ^Action ---

	@(objc_type = Action, objc_selector = "customActionWithDuration:actionBlock:", objc_name = "customActionWithDuration", objc_is_class_method = true)
	Action_customActionWithDuration :: proc(duration: NS.TimeInterval, block: ^Objc_Block(proc "c" (node: ^Node, elapsedTime: CG.Float))) -> ^Action ---

	@(objc_type = Action, objc_selector = "actionNamed:", objc_name = "actionNamed_", objc_is_class_method = true)
	Action_actionNamed_ :: proc(name: ^NS.String) -> ^Action ---

	@(objc_type = Action, objc_selector = "actionNamed:duration:", objc_name = "actionNamed_duration", objc_is_class_method = true)
	Action_actionNamed_duration :: proc(name: ^NS.String, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "actionNamed:fromURL:", objc_name = "actionNamed_fromURL", objc_is_class_method = true)
	Action_actionNamed_fromURL :: proc(name: ^NS.String, url: ^NS.URL) -> ^Action ---

	@(objc_type = Action, objc_selector = "actionNamed:fromURL:duration:", objc_name = "actionNamed_fromURL_duration", objc_is_class_method = true)
	Action_actionNamed_fromURL_duration :: proc(name: ^NS.String, url: ^NS.URL, duration: NS.TimeInterval) -> ^Action ---

	// Field actions
	@(objc_type = Action, objc_selector = "falloffTo:duration:", objc_name = "falloffTo", objc_is_class_method = true)
	Action_falloffTo :: proc(falloff: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "falloffBy:duration:", objc_name = "falloffBy", objc_is_class_method = true)
	Action_falloffBy :: proc(falloff: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "strengthTo:duration:", objc_name = "strengthTo", objc_is_class_method = true)
	Action_strengthTo :: proc(strength: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "strengthBy:duration:", objc_name = "strengthBy", objc_is_class_method = true)
	Action_strengthBy :: proc(strength: f32, duration: NS.TimeInterval) -> ^Action ---

	// Physics body actions
	@(objc_type = Action, objc_selector = "changeChargeTo:duration:", objc_name = "changeChargeTo", objc_is_class_method = true)
	Action_changeChargeTo :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeChargeBy:duration:", objc_name = "changeChargeBy", objc_is_class_method = true)
	Action_changeChargeBy :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeMassTo:duration:", objc_name = "changeMassTo", objc_is_class_method = true)
	Action_changeMassTo :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeMassBy:duration:", objc_name = "changeMassBy", objc_is_class_method = true)
	Action_changeMassBy :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "applyForce:duration:", objc_name = "applyForce_duration", objc_is_class_method = true)
	Action_applyForce_duration :: proc(force: CG.Vector, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "applyForce:atPoint:duration:", objc_name = "applyForce_atPoint_duration", objc_is_class_method = true)
	Action_applyForce_atPoint_duration :: proc(force: CG.Vector, point: CG.Point, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "applyTorque:duration:", objc_name = "applyTorque", objc_is_class_method = true)
	Action_applyTorque :: proc(torque: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "applyImpulse:duration:", objc_name = "applyImpulse_duration", objc_is_class_method = true)
	Action_applyImpulse_duration :: proc(impulse: CG.Vector, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "applyImpulse:atPoint:duration:", objc_name = "applyImpulse_atPoint_duration", objc_is_class_method = true)
	Action_applyImpulse_atPoint_duration :: proc(impulse: CG.Vector, point: CG.Point, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "applyAngularImpulse:duration:", objc_name = "applyAngularImpulse", objc_is_class_method = true)
	Action_applyAngularImpulse :: proc(impulse: CG.Float, duration: NS.TimeInterval) -> ^Action ---

	// Playback, mixer & audio node actions
	@(objc_type = Action, objc_selector = "play", objc_name = "play", objc_is_class_method = true)
	Action_play :: proc() -> ^Action ---

	@(objc_type = Action, objc_selector = "pause", objc_name = "pause", objc_is_class_method = true)
	Action_pause :: proc() -> ^Action ---

	@(objc_type = Action, objc_selector = "stop", objc_name = "stop", objc_is_class_method = true)
	Action_stop :: proc() -> ^Action ---

	@(objc_type = Action, objc_selector = "changePlaybackRateTo:duration:", objc_name = "changePlaybackRateTo", objc_is_class_method = true)
	Action_changePlaybackRateTo :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changePlaybackRateBy:duration:", objc_name = "changePlaybackRateBy", objc_is_class_method = true)
	Action_changePlaybackRateBy :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeVolumeTo:duration:", objc_name = "changeVolumeTo", objc_is_class_method = true)
	Action_changeVolumeTo :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeVolumeBy:duration:", objc_name = "changeVolumeBy", objc_is_class_method = true)
	Action_changeVolumeBy :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "stereoPanTo:duration:", objc_name = "stereoPanTo", objc_is_class_method = true)
	Action_stereoPanTo :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "stereoPanBy:duration:", objc_name = "stereoPanBy", objc_is_class_method = true)
	Action_stereoPanBy :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeReverbTo:duration:", objc_name = "changeReverbTo", objc_is_class_method = true)
	Action_changeReverbTo :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeReverbBy:duration:", objc_name = "changeReverbBy", objc_is_class_method = true)
	Action_changeReverbBy :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeObstructionTo:duration:", objc_name = "changeObstructionTo", objc_is_class_method = true)
	Action_changeObstructionTo :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeObstructionBy:duration:", objc_name = "changeObstructionBy", objc_is_class_method = true)
	Action_changeObstructionBy :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeOcclusionTo:duration:", objc_name = "changeOcclusionTo", objc_is_class_method = true)
	Action_changeOcclusionTo :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "changeOcclusionBy:duration:", objc_name = "changeOcclusionBy", objc_is_class_method = true)
	Action_changeOcclusionBy :: proc(v: f32, duration: NS.TimeInterval) -> ^Action ---

	// Warp actions
	@(objc_type = Action, objc_selector = "warpTo:duration:", objc_name = "warpTo", objc_is_class_method = true)
	Action_warpTo :: proc(warp: ^WarpGeometry, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "animateWithWarps:times:", objc_name = "animateWithWarps_times", objc_is_class_method = true)
	Action_animateWithWarps_times :: proc(warps: ^NS.Array, times: ^NS.Array) -> ^Action ---

	@(objc_type = Action, objc_selector = "animateWithWarps:times:restore:", objc_name = "animateWithWarps_times_restore", objc_is_class_method = true)
	Action_animateWithWarps_times_restore :: proc(warps: ^NS.Array, times: ^NS.Array, restore: bool) -> ^Action ---

	// Inverse kinematics reach actions
	@(objc_type = Action, objc_selector = "reachTo:rootNode:duration:", objc_name = "reachTo_rootNode_duration", objc_is_class_method = true)
	Action_reachTo_rootNode_duration :: proc(position: CG.Point, root: ^Node, duration: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "reachTo:rootNode:velocity:", objc_name = "reachTo_rootNode_velocity", objc_is_class_method = true)
	Action_reachTo_rootNode_velocity :: proc(position: CG.Point, root: ^Node, velocity: CG.Float) -> ^Action ---

	@(objc_type = Action, objc_selector = "reachToNode:rootNode:duration:", objc_name = "reachToNode_rootNode_duration", objc_is_class_method = true)
	Action_reachToNode_rootNode_duration :: proc(node: ^Node, root: ^Node, sec: NS.TimeInterval) -> ^Action ---

	@(objc_type = Action, objc_selector = "reachToNode:rootNode:velocity:", objc_name = "reachToNode_rootNode_velocity", objc_is_class_method = true)
	Action_reachToNode_rootNode_velocity :: proc(node: ^Node, root: ^Node, velocity: CG.Float) -> ^Action ---
}

@(objc_type = Action, objc_name = "rotateToAngle", objc_is_class_method = true)
Action_rotateToAngle :: proc {
	Action_rotateToAngle_duration,
	Action_rotateToAngle_duration_shortestUnitArc,
}

@(objc_type = Action, objc_name = "resizeToWidth", objc_is_class_method = true)
Action_resizeToWidth :: proc {
	Action_resizeToWidth_height_duration,
	Action_resizeToWidth_duration,
}

@(objc_type = Action, objc_name = "scaleXTo", objc_is_class_method = true)
Action_scaleXTo :: proc {
	Action_scaleXTo_y_duration,
	Action_scaleXTo_duration,
}

@(objc_type = Action, objc_name = "setTexture", objc_is_class_method = true)
Action_setTexture :: proc {
	Action_setTexture_,
	Action_setTexture_resize,
}

@(objc_type = Action, objc_name = "animateWithTextures", objc_is_class_method = true)
Action_animateWithTextures :: proc {
	Action_animateWithTextures_timePerFrame,
	Action_animateWithTextures_timePerFrame_resize_restore,
}

@(objc_type = Action, objc_name = "waitForDuration", objc_is_class_method = true)
Action_waitForDuration :: proc {
	Action_waitForDuration_,
	Action_waitForDuration_withRange,
}

@(objc_type = Action, objc_name = "actionNamed", objc_is_class_method = true)
Action_actionNamed :: proc {
	Action_actionNamed_,
	Action_actionNamed_duration,
	Action_actionNamed_fromURL,
	Action_actionNamed_fromURL_duration,
}

@(objc_type = Action, objc_name = "applyForce", objc_is_class_method = true)
Action_applyForce :: proc {
	Action_applyForce_duration,
	Action_applyForce_atPoint_duration,
}

@(objc_type = Action, objc_name = "applyImpulse", objc_is_class_method = true)
Action_applyImpulse :: proc {
	Action_applyImpulse_duration,
	Action_applyImpulse_atPoint_duration,
}

@(objc_type = Action, objc_name = "animateWithWarps", objc_is_class_method = true)
Action_animateWithWarps :: proc {
	Action_animateWithWarps_times,
	Action_animateWithWarps_times_restore,
}

@(objc_type = Action, objc_name = "reachTo", objc_is_class_method = true)
Action_reachTo :: proc {
	Action_reachTo_rootNode_duration,
	Action_reachTo_rootNode_velocity,
}

@(objc_type = Action, objc_name = "reachToNode", objc_is_class_method = true)
Action_reachToNode :: proc {
	Action_reachToNode_rootNode_duration,
	Action_reachToNode_rootNode_velocity,
}
