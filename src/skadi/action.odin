#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import NS "vendor:darwin/AppKit"

import SK "../spritekit"

// Autoreleased handle to an SKAction.
// Hand directly to node_run_action (which retains it), or retain/destroy explicitly if stored across frames.
Action :: struct {
	raw: ^SK.Action,
}

#assert(size_of(Action) == size_of(NS.id))

action_retain :: proc(a: Action) -> Action {
	if a.raw != nil {
		a.raw->retain()
	}
	return a
}

action_destroy :: proc(a: ^Action) {
	if a != nil && a.raw != nil {
		a.raw->release()
		a.raw = nil
	}
}

action_duration :: proc(a: Action) -> f64 {
	if a.raw == nil {
		return 0
	}
	return f64(a.raw->duration())
}

action_set_duration :: proc(a: Action, seconds: f64) {
	if a.raw == nil {
		return
	}
	a.raw->setDuration(NS.TimeInterval(seconds))
}

action_timing_mode :: proc(a: Action) -> Timing_Mode {
	if a.raw == nil {
		return .Linear
	}
	return a.raw->timingMode()
}

action_set_timing_mode :: proc(a: Action, mode: Timing_Mode) {
	if a.raw == nil {
		return
	}
	a.raw->setTimingMode(mode)
}

action_speed :: proc(a: Action) -> f64 {
	if a.raw == nil {
		return 0
	}
	return f64(a.raw->speed())
}

action_set_speed :: proc(a: Action, speed: f64) {
	if a.raw == nil {
		return
	}
	a.raw->setSpeed(speed)
}

action_reversed :: proc(a: Action) -> Action {
	if a.raw == nil {
		return {}
	}
	return Action{raw = a.raw->reversedAction()}
}

// Motion

action_move_by :: proc(delta: Vec2, duration: f64) -> Action {
	return Action{raw = SK.Action.moveBy(vec2_to_cg_vector(delta), NS.TimeInterval(duration))}
}

action_move_to :: proc(pos: Vec2, duration: f64) -> Action {
	return Action{raw = SK.Action.moveTo(vec2_to_cg_point(pos), NS.TimeInterval(duration))}
}

action_move_to_x :: proc(x: f64, duration: f64) -> Action {
	return Action{raw = SK.Action.moveToX(x, NS.TimeInterval(duration))}
}

action_move_to_y :: proc(y: f64, duration: f64) -> Action {
	return Action{raw = SK.Action.moveToY(y, NS.TimeInterval(duration))}
}

// Rotation & scale

action_rotate_by :: proc(radians: f64, duration: f64) -> Action {
	return Action{raw = SK.Action.rotateByAngle(radians, NS.TimeInterval(duration))}
}

action_rotate_to :: proc(radians: f64, duration: f64, shortest_arc: bool = false) -> Action {
	if shortest_arc {
		return Action{raw = SK.Action.rotateToAngle(radians, NS.TimeInterval(duration), true)}
	}
	return Action{raw = SK.Action.rotateToAngle(radians, NS.TimeInterval(duration))}
}

action_scale_by :: proc(scale: f64, duration: f64) -> Action {
	return Action{raw = SK.Action.scaleBy(scale, NS.TimeInterval(duration))}
}

action_scale_to :: proc(scale: f64, duration: f64) -> Action {
	return Action{raw = SK.Action.scaleTo(scale, NS.TimeInterval(duration))}
}

action_scale_xy_to :: proc(scale: Vec2, duration: f64) -> Action {
	return Action{raw = SK.Action.scaleXTo(scale.x, scale.y, NS.TimeInterval(duration))}
}

action_resize_to :: proc(size: Size, duration: f64) -> Action {
	return Action {
		raw = SK.Action.resizeToWidth(size.width, size.height, NS.TimeInterval(duration)),
	}
}

// Opacity, visibility & color

action_fade_in :: proc(duration: f64) -> Action {
	return Action{raw = SK.Action.fadeInWithDuration(NS.TimeInterval(duration))}
}

action_fade_out :: proc(duration: f64) -> Action {
	return Action{raw = SK.Action.fadeOutWithDuration(NS.TimeInterval(duration))}
}

action_fade_alpha_to :: proc(alpha: f64, duration: f64) -> Action {
	return Action{raw = SK.Action.fadeAlphaTo(alpha, NS.TimeInterval(duration))}
}

action_hide :: proc() -> Action {
	return Action{raw = SK.Action.hide()}
}

action_unhide :: proc() -> Action {
	return Action{raw = SK.Action.unhide()}
}

action_colorize :: proc(color: Color, blend_factor: f64, duration: f64) -> Action {
	return Action {
		raw = SK.Action.colorizeWithColor(
			color_to_ns(color),
			blend_factor,
			NS.TimeInterval(duration),
		),
	}
}

// Timing & lifecycle

action_wait :: proc(duration: f64) -> Action {
	return Action{raw = SK.Action.waitForDuration(NS.TimeInterval(duration))}
}

action_wait_range :: proc(duration: f64, range: f64) -> Action {
	return Action {
		raw = SK.Action.waitForDuration(NS.TimeInterval(duration), NS.TimeInterval(range)),
	}
}

action_remove_from_parent :: proc() -> Action {
	return Action{raw = SK.Action.removeFromParent()}
}

action_play_sound :: proc(filename: string, wait_for_completion: bool = false) -> Action {
	ns := ns_string_from_odin(filename)
	defer ns->release()
	return Action{raw = SK.Action.playSoundFileNamed(ns, wait_for_completion)}
}

// Composition

action_sequence :: proc(actions: ..Action) -> Action {
	arr := actions_to_ns_array(actions)
	if arr == nil {
		return action_wait(0)
	}
	return Action{raw = SK.Action.sequence(arr)}
}

action_group :: proc(actions: ..Action) -> Action {
	arr := actions_to_ns_array(actions)
	if arr == nil {
		return action_wait(0)
	}
	return Action{raw = SK.Action.group(arr)}
}

action_repeat :: proc(action: Action, count: uint) -> Action {
	if action.raw == nil {
		return action_wait(0)
	}
	return Action{raw = SK.Action.repeatAction(action.raw, NS.UInteger(count))}
}

action_repeat_forever :: proc(action: Action) -> Action {
	if action.raw == nil {
		return action_wait(0)
	}
	return Action{raw = SK.Action.repeatActionForever(action.raw)}
}

action_animate_textures :: proc(
	textures: []Texture,
	time_per_frame: f64,
	resize: bool = false,
	restore: bool = false,
) -> Action {
	arr := textures_to_ns_array(textures)
	if arr == nil {
		return action_wait(0)
	}
	return Action {
		raw = SK.Action.animateWithTextures(arr, NS.TimeInterval(time_per_frame), resize, restore),
	}
}

// Physics & field actions

action_apply_force :: proc(force: Vec2, duration: f64) -> Action {
	return Action{raw = SK.Action.applyForce(vec2_to_cg_vector(force), NS.TimeInterval(duration))}
}

action_apply_force_at :: proc(force: Vec2, point: Vec2, duration: f64) -> Action {
	return Action {
		raw = SK.Action.applyForce(
			vec2_to_cg_vector(force),
			vec2_to_cg_point(point),
			NS.TimeInterval(duration),
		),
	}
}

action_apply_torque :: proc(torque: f64, duration: f64) -> Action {
	return Action{raw = SK.Action.applyTorque(torque, NS.TimeInterval(duration))}
}

action_apply_impulse :: proc(impulse: Vec2, duration: f64) -> Action {
	return Action {
		raw = SK.Action.applyImpulse(vec2_to_cg_vector(impulse), NS.TimeInterval(duration)),
	}
}

action_apply_impulse_at :: proc(impulse: Vec2, point: Vec2, duration: f64) -> Action {
	return Action {
		raw = SK.Action.applyImpulse(
			vec2_to_cg_vector(impulse),
			vec2_to_cg_point(point),
			NS.TimeInterval(duration),
		),
	}
}

action_apply_angular_impulse :: proc(impulse: f64, duration: f64) -> Action {
	return Action{raw = SK.Action.applyAngularImpulse(impulse, NS.TimeInterval(duration))}
}

action_change_mass_to :: proc(mass: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeMassTo(mass, NS.TimeInterval(duration))}
}

action_change_mass_by :: proc(delta: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeMassBy(delta, NS.TimeInterval(duration))}
}

action_change_charge_to :: proc(charge: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeChargeTo(charge, NS.TimeInterval(duration))}
}

action_change_charge_by :: proc(delta: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeChargeBy(delta, NS.TimeInterval(duration))}
}

action_field_strength_to :: proc(strength: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.strengthTo(strength, NS.TimeInterval(duration))}
}

action_field_strength_by :: proc(delta: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.strengthBy(delta, NS.TimeInterval(duration))}
}

action_field_falloff_to :: proc(falloff: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.falloffTo(falloff, NS.TimeInterval(duration))}
}

action_field_falloff_by :: proc(delta: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.falloffBy(delta, NS.TimeInterval(duration))}
}

// Playback, mixer & audio node actions

action_play :: proc() -> Action {
	return Action{raw = SK.Action.play()}
}

action_pause :: proc() -> Action {
	return Action{raw = SK.Action.pause()}
}

action_stop :: proc() -> Action {
	return Action{raw = SK.Action.stop()}
}

action_change_playback_rate_to :: proc(rate: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changePlaybackRateTo(rate, NS.TimeInterval(duration))}
}

action_change_playback_rate_by :: proc(delta: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changePlaybackRateBy(delta, NS.TimeInterval(duration))}
}

action_change_volume_to :: proc(volume: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeVolumeTo(volume, NS.TimeInterval(duration))}
}

action_change_volume_by :: proc(delta: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeVolumeBy(delta, NS.TimeInterval(duration))}
}

action_stereo_pan_to :: proc(pan: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.stereoPanTo(pan, NS.TimeInterval(duration))}
}

action_stereo_pan_by :: proc(delta: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.stereoPanBy(delta, NS.TimeInterval(duration))}
}

action_change_reverb_to :: proc(reverb: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeReverbTo(reverb, NS.TimeInterval(duration))}
}

action_change_reverb_by :: proc(delta: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeReverbBy(delta, NS.TimeInterval(duration))}
}

action_change_obstruction_to :: proc(obstruction: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeObstructionTo(obstruction, NS.TimeInterval(duration))}
}

action_change_obstruction_by :: proc(delta: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeObstructionBy(delta, NS.TimeInterval(duration))}
}

action_change_occlusion_to :: proc(occlusion: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeOcclusionTo(occlusion, NS.TimeInterval(duration))}
}

action_change_occlusion_by :: proc(delta: f32, duration: f64) -> Action {
	return Action{raw = SK.Action.changeOcclusionBy(delta, NS.TimeInterval(duration))}
}

// Warp actions

action_warp_to :: proc(grid: Warp_Grid, duration: f64) -> Action {
	if grid.raw == nil {
		return action_wait(0)
	}
	return Action{raw = SK.Action.warpTo(grid.raw, NS.TimeInterval(duration))}
}

// Inverse kinematics reach actions

action_reach_to :: proc(point: Vec2, root: Node, duration: f64) -> Action {
	if root.raw == nil {
		return action_wait(0)
	}
	return Action {
		raw = SK.Action.reachTo(vec2_to_cg_point(point), root.raw, NS.TimeInterval(duration)),
	}
}

action_reach_to_node :: proc(target: Node, root: Node, duration: f64) -> Action {
	if target.raw == nil || root.raw == nil {
		return action_wait(0)
	}
	return Action{raw = SK.Action.reachToNode(target.raw, root.raw, NS.TimeInterval(duration))}
}

@(private)
actions_to_ns_array :: proc(actions: []Action) -> ^NS.Array {
	if len(actions) == 0 {
		return nil
	}
	// Filter nil handles so NSArray never raises NSInvalidArgumentException.
	has_nil := false
	for a in actions {
		if a.raw == nil {
			has_nil = true
			break
		}
	}
	if !has_nil {
		return NS.Array.arrayWithObjects((^NS.id)(raw_data(actions)), NS.UInteger(len(actions)))
	}
	filtered := make([dynamic]NS.id, 0, len(actions), context.temp_allocator)
	for a in actions {
		if a.raw != nil {
			append(&filtered, (NS.id)(a.raw))
		}
	}
	if len(filtered) == 0 {
		return nil
	}
	return NS.Array.arrayWithObjects(raw_data(filtered), NS.UInteger(len(filtered)))
}

@(private)
textures_to_ns_array :: proc(textures: []Texture) -> ^NS.Array {
	if len(textures) == 0 {
		return nil
	}
	has_nil := false
	for t in textures {
		if t.raw == nil {
			has_nil = true
			break
		}
	}
	if !has_nil {
		return NS.Array.arrayWithObjects((^NS.id)(raw_data(textures)), NS.UInteger(len(textures)))
	}
	filtered := make([dynamic]NS.id, 0, len(textures), context.temp_allocator)
	for t in textures {
		if t.raw != nil {
			append(&filtered, (NS.id)(t.raw))
		}
	}
	if len(filtered) == 0 {
		return nil
	}
	return NS.Array.arrayWithObjects(raw_data(filtered), NS.UInteger(len(filtered)))
}
