#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import NS "vendor:darwin/AppKit"

import SK "../spritekit"

// Base handle for every node in the SpriteKit scene graph.
// Subtypes (Sprite, Shape, Label, Camera, Scene) embed Node via `using`.
Node :: struct {
	raw: ^SK.Node,
}

node_create :: proc() -> Node {
	return Node{raw = SK.Node.alloc()->init()}
}

node_from_raw :: proc(raw: ^SK.Node) -> Node {
	return Node{raw = raw}
}

node_retain :: proc(n: Node) -> Node {
	if n.raw != nil {
		n.raw->retain()
	}
	return n
}

// Releases an owned node handle and clears it. Safe to call on a zeroed handle.
node_destroy :: proc(n: ^Node) {
	if n != nil && n.raw != nil {
		n.raw->release()
		n.raw = nil
	}
}

// Transforms

node_position :: proc(n: Node) -> Vec2 {
	if n.raw == nil {
		return {}
	}
	return cg_point_to_vec2(n.raw->position())
}

node_set_position :: proc(n: Node, pos: Vec2) {
	if n.raw == nil {
		return
	}
	n.raw->setPosition(vec2_to_cg_point(pos))
}

node_z_position :: proc(n: Node) -> f64 {
	if n.raw == nil {
		return 0
	}
	return f64(n.raw->zPosition())
}

node_set_z_position :: proc(n: Node, z: f64) {
	if n.raw == nil {
		return
	}
	n.raw->setZPosition(z)
}

node_rotation :: proc(n: Node) -> f64 {
	if n.raw == nil {
		return 0
	}
	return f64(n.raw->zRotation())
}

node_set_rotation :: proc(n: Node, radians: f64) {
	if n.raw == nil {
		return
	}
	n.raw->setZRotation(radians)
}

node_scale :: proc(n: Node) -> Vec2 {
	if n.raw == nil {
		return {}
	}
	return Vec2{f64(n.raw->xScale()), f64(n.raw->yScale())}
}

node_set_scale :: proc(n: Node, scale: f64) {
	if n.raw == nil {
		return
	}
	n.raw->setScale(scale)
}

node_set_scale_xy :: proc(n: Node, scale: Vec2) {
	if n.raw == nil {
		return
	}
	n.raw->setXScale(scale.x)
	n.raw->setYScale(scale.y)
}

node_frame :: proc(n: Node) -> Rect {
	if n.raw == nil {
		return {}
	}
	return cg_to_rect(n.raw->frame())
}

node_accumulated_frame :: proc(n: Node) -> Rect {
	if n.raw == nil {
		return {}
	}
	return cg_to_rect(n.raw->calculateAccumulatedFrame())
}

// Appearance & playback state

node_alpha :: proc(n: Node) -> f64 {
	if n.raw == nil {
		return 0
	}
	return f64(n.raw->alpha())
}

node_set_alpha :: proc(n: Node, alpha: f64) {
	if n.raw == nil {
		return
	}
	n.raw->setAlpha(alpha)
}

node_hidden :: proc(n: Node) -> bool {
	if n.raw == nil {
		return false
	}
	return n.raw->isHidden()
}

node_set_hidden :: proc(n: Node, hidden: bool) {
	if n.raw == nil {
		return
	}
	n.raw->setHidden(hidden)
}

node_paused :: proc(n: Node) -> bool {
	if n.raw == nil {
		return false
	}
	return n.raw->isPaused()
}

node_set_paused :: proc(n: Node, paused: bool) {
	if n.raw == nil {
		return
	}
	n.raw->setPaused(paused)
}

node_speed :: proc(n: Node) -> f64 {
	if n.raw == nil {
		return 0
	}
	return f64(n.raw->speed())
}

node_set_speed :: proc(n: Node, speed: f64) {
	if n.raw == nil {
		return
	}
	n.raw->setSpeed(speed)
}

node_name :: proc(n: Node, allocator := context.temp_allocator) -> string {
	if n.raw == nil {
		return ""
	}
	return odin_string_from_ns(n.raw->name(), allocator)
}

node_set_name :: proc(n: Node, name: string) {
	if n.raw == nil {
		return
	}
	if len(name) == 0 {
		n.raw->setName(nil)
		return
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	n.raw->setName(ns)
}

// Hierarchy

// False for nil handles or when parenting child under parent would form a cycle,
// which SpriteKit rejects by throwing.
@(private = "file")
node_can_adopt :: proc(parent: Node, child: Node) -> bool {
	if parent.raw == nil || child.raw == nil || parent.raw == child.raw {
		return false
	}
	return !parent.raw->inParentHierarchy(child.raw)
}

// No-op if child already has a parent (SpriteKit throws), or is parent or one of its ancestors.
node_add_child :: proc(parent: Node, child: Node) {
	if !node_can_adopt(parent, child) || child.raw->parent() != nil {
		return
	}
	parent.raw->addChild(child.raw)
}

// No-op if index is outside 0..=node_child_count(parent), or under node_add_child's conditions.
node_insert_child :: proc(parent: Node, child: Node, index: int) {
	if !node_can_adopt(parent, child) || child.raw->parent() != nil {
		return
	}
	if index < 0 || index > node_child_count(parent) {
		return
	}
	parent.raw->insertChild(child.raw, NS.Integer(index))
}

node_remove_from_parent :: proc(n: Node) {
	if n.raw == nil {
		return
	}
	n.raw->removeFromParent()
}

node_remove_all_children :: proc(n: Node) {
	if n.raw == nil {
		return
	}
	n.raw->removeAllChildren()
}

// No-op if new_parent is n or one of its descendants.
node_move_to_parent :: proc(n: Node, new_parent: Node) {
	if !node_can_adopt(new_parent, n) {
		return
	}
	n.raw->moveToParent(new_parent.raw)
}

node_parent :: proc(n: Node) -> (parent: Node, ok: bool) {
	if n.raw == nil {
		return {}, false
	}
	raw := n.raw->parent()
	if raw == nil {
		return {}, false
	}
	return Node{raw = raw}, true
}

node_child_count :: proc(n: Node) -> int {
	if n.raw == nil {
		return 0
	}
	children := n.raw->children()
	if children == nil {
		return 0
	}
	return int(children->count())
}

node_child_at :: proc(n: Node, index: int) -> (child: Node, ok: bool) {
	if n.raw == nil || index < 0 {
		return {}, false
	}
	children := n.raw->children()
	if children == nil || uint(index) >= uint(children->count()) {
		return {}, false
	}
	raw := (^SK.Node)(children->objectAtIndex(NS.UInteger(index)))
	if raw == nil {
		return {}, false
	}
	return Node{raw = raw}, true
}

node_child_by_name :: proc(n: Node, name: string) -> (child: Node, ok: bool) {
	if n.raw == nil || len(name) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := n.raw->childNodeWithName(ns)
	if raw == nil {
		return {}, false
	}
	return Node{raw = raw}, true
}

node_in_parent_hierarchy :: proc(n: Node, ancestor: Node) -> bool {
	if n.raw == nil || ancestor.raw == nil {
		return false
	}
	return n.raw->inParentHierarchy(ancestor.raw)
}

// Coordinate conversion & geometry queries

node_convert_point_from :: proc(n: Node, point: Vec2, from_node: Node) -> Vec2 {
	if n.raw == nil || from_node.raw == nil {
		return point
	}
	return cg_point_to_vec2(n.raw->convertPoint_fromNode(vec2_to_cg_point(point), from_node.raw))
}

node_convert_point_to :: proc(n: Node, point: Vec2, to_node: Node) -> Vec2 {
	if n.raw == nil || to_node.raw == nil {
		return point
	}
	return cg_point_to_vec2(n.raw->convertPoint_toNode(vec2_to_cg_point(point), to_node.raw))
}

node_contains_point :: proc(n: Node, point: Vec2) -> bool {
	if n.raw == nil {
		return false
	}
	return n.raw->containsPoint(vec2_to_cg_point(point))
}

node_intersects :: proc(a, b: Node) -> bool {
	if a.raw == nil || b.raw == nil {
		return false
	}
	return a.raw->intersectsNode(b.raw)
}

// Physics

node_physics_body :: proc(n: Node) -> (body: Physics_Body, ok: bool) {
	if n.raw == nil {
		return {}, false
	}
	raw := n.raw->physicsBody()
	if raw == nil {
		return {}, false
	}
	return Physics_Body{raw = raw}, true
}

// No-op if body is already attached to a different node (SpriteKit throws when both enter a scene).
node_set_physics_body :: proc(n: Node, body: Physics_Body) {
	if n.raw == nil {
		return
	}
	if body.raw != nil {
		if owner := body.raw->node(); owner != nil && owner != n.raw {
			return
		}
	}
	n.raw->setPhysicsBody(body.raw)
}

// Constraints

node_set_constraints :: proc(n: Node, constraints: []Constraint) {
	if n.raw == nil {
		return
	}
	scoped_autoreleasepool()
	arr := handles_to_ns_array(constraints)
	n.raw->setConstraints(arr)
}

node_set_reach_constraints :: proc(n: Node, rc: Reach_Constraints) {
	if n.raw == nil {
		return
	}
	n.raw->setReachConstraints(rc.raw)
}

// Actions

node_run_action :: proc(n: Node, action: Action) {
	if n.raw == nil || action.raw == nil {
		return
	}
	n.raw->runAction(action.raw)
}

node_run_action_keyed :: proc(n: Node, action: Action, key: string) {
	if n.raw == nil || action.raw == nil || len(key) == 0 {
		return
	}
	ns := ns_string_from_odin(key)
	defer ns->release()
	n.raw->runAction(action.raw, ns)
}

node_has_actions :: proc(n: Node) -> bool {
	if n.raw == nil {
		return false
	}
	return n.raw->hasActions()
}

node_action_for_key :: proc(n: Node, key: string) -> (action: Action, ok: bool) {
	if n.raw == nil || len(key) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(key)
	defer ns->release()
	raw := n.raw->actionForKey(ns)
	if raw == nil {
		return {}, false
	}
	return Action{raw = raw}, true
}

node_remove_action :: proc(n: Node, key: string) {
	if n.raw == nil || len(key) == 0 {
		return
	}
	ns := ns_string_from_odin(key)
	defer ns->release()
	n.raw->removeActionForKey(ns)
}

node_remove_all_actions :: proc(n: Node) {
	if n.raw == nil {
		return
	}
	n.raw->removeAllActions()
}
