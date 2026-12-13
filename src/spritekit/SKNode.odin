#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import "base:intrinsics"
import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

BlendMode :: enum NS.Integer {
	Alpha         = 0,
	Add           = 1,
	Subtract      = 2,
	Multiply      = 3,
	MultiplyX2    = 4,
	Screen        = 5,
	Replace       = 6,
	MultiplyAlpha = 7,
}

@(objc_class = "SKNode", objc_superclass = NS.Responder)
Node :: struct {
	using _: NS.Responder,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Node, objc_selector = "init", objc_name = "init")
	Node_init :: proc(self: ^Node) -> instancetype ---

	@(objc_type = Node, objc_selector = "initWithCoder:", objc_name = "initWithCoder")
	Node_initWithCoder :: proc(self: ^Node, aDecoder: ^NS.Coder) -> instancetype ---

	@(objc_type = Node, objc_selector = "node", objc_name = "node", objc_is_class_method = true)
	Node_node :: proc() -> instancetype ---

	@(objc_type = Node, objc_selector = "nodeWithFileNamed:", objc_name = "nodeWithFileNamed_", objc_is_class_method = true)
	Node_nodeWithFileNamed_ :: proc(filename: ^NS.String) -> instancetype ---

	@(objc_type = Node, objc_selector = "nodeWithFileNamed:securelyWithClasses:andError:", objc_name = "nodeWithFileNamed_securelyWithClasses_andError", objc_is_class_method = true)
	Node_nodeWithFileNamed_securelyWithClasses_andError :: proc(filename: ^NS.String, classes: ^NS.Set, error: ^^NS.Error) -> instancetype ---

	@(objc_type = Node, objc_selector = "frame", objc_name = "frame")
	Node_frame :: proc(self: ^Node) -> CG.Rect ---

	@(objc_type = Node, objc_selector = "calculateAccumulatedFrame", objc_name = "calculateAccumulatedFrame")
	Node_calculateAccumulatedFrame :: proc(self: ^Node) -> CG.Rect ---

	@(objc_type = Node, objc_selector = "position", objc_name = "position")
	Node_position :: proc(self: ^Node) -> CG.Point ---

	@(objc_type = Node, objc_selector = "setPosition:", objc_name = "setPosition")
	Node_setPosition :: proc(self: ^Node, position: CG.Point) ---

	@(objc_type = Node, objc_selector = "zPosition", objc_name = "zPosition")
	Node_zPosition :: proc(self: ^Node) -> CG.Float ---

	@(objc_type = Node, objc_selector = "setZPosition:", objc_name = "setZPosition")
	Node_setZPosition :: proc(self: ^Node, zPosition: CG.Float) ---

	@(objc_type = Node, objc_selector = "zRotation", objc_name = "zRotation")
	Node_zRotation :: proc(self: ^Node) -> CG.Float ---

	@(objc_type = Node, objc_selector = "setZRotation:", objc_name = "setZRotation")
	Node_setZRotation :: proc(self: ^Node, zRotation: CG.Float) ---

	@(objc_type = Node, objc_selector = "xScale", objc_name = "xScale")
	Node_xScale :: proc(self: ^Node) -> CG.Float ---

	@(objc_type = Node, objc_selector = "setXScale:", objc_name = "setXScale")
	Node_setXScale :: proc(self: ^Node, xScale: CG.Float) ---

	@(objc_type = Node, objc_selector = "yScale", objc_name = "yScale")
	Node_yScale :: proc(self: ^Node) -> CG.Float ---

	@(objc_type = Node, objc_selector = "setYScale:", objc_name = "setYScale")
	Node_setYScale :: proc(self: ^Node, yScale: CG.Float) ---

	@(objc_type = Node, objc_selector = "speed", objc_name = "speed")
	Node_speed :: proc(self: ^Node) -> CG.Float ---

	@(objc_type = Node, objc_selector = "setSpeed:", objc_name = "setSpeed")
	Node_setSpeed :: proc(self: ^Node, speed: CG.Float) ---

	@(objc_type = Node, objc_selector = "alpha", objc_name = "alpha")
	Node_alpha :: proc(self: ^Node) -> CG.Float ---

	@(objc_type = Node, objc_selector = "setAlpha:", objc_name = "setAlpha")
	Node_setAlpha :: proc(self: ^Node, alpha: CG.Float) ---

	@(objc_type = Node, objc_selector = "isPaused", objc_name = "isPaused")
	Node_isPaused :: proc(self: ^Node) -> bool ---

	@(objc_type = Node, objc_selector = "setPaused:", objc_name = "setPaused")
	Node_setPaused :: proc(self: ^Node, paused: bool) ---

	@(objc_type = Node, objc_selector = "isHidden", objc_name = "isHidden")
	Node_isHidden :: proc(self: ^Node) -> bool ---

	@(objc_type = Node, objc_selector = "setHidden:", objc_name = "setHidden")
	Node_setHidden :: proc(self: ^Node, hidden: bool) ---

	@(objc_type = Node, objc_selector = "isUserInteractionEnabled", objc_name = "isUserInteractionEnabled")
	Node_isUserInteractionEnabled :: proc(self: ^Node) -> bool ---

	@(objc_type = Node, objc_selector = "setUserInteractionEnabled:", objc_name = "setUserInteractionEnabled")
	Node_setUserInteractionEnabled :: proc(self: ^Node, userInteractionEnabled: bool) ---

	@(objc_type = Node, objc_selector = "parent", objc_name = "parent")
	Node_parent :: proc(self: ^Node) -> ^Node ---

	@(objc_type = Node, objc_selector = "children", objc_name = "children")
	Node_children :: proc(self: ^Node) -> ^NS.Array ---

	@(objc_type = Node, objc_selector = "name", objc_name = "name")
	Node_name :: proc(self: ^Node) -> ^NS.String ---

	@(objc_type = Node, objc_selector = "setName:", objc_name = "setName")
	Node_setName :: proc(self: ^Node, name: ^NS.String) ---

	@(objc_type = Node, objc_selector = "scene", objc_name = "scene")
	Node_scene :: proc(self: ^Node) -> ^Scene ---

	@(objc_type = Node, objc_selector = "physicsBody", objc_name = "physicsBody")
	Node_physicsBody :: proc(self: ^Node) -> ^PhysicsBody ---

	@(objc_type = Node, objc_selector = "setPhysicsBody:", objc_name = "setPhysicsBody")
	Node_setPhysicsBody :: proc(self: ^Node, physicsBody: ^PhysicsBody) ---

	@(objc_type = Node, objc_selector = "userData", objc_name = "userData")
	Node_userData :: proc(self: ^Node) -> ^NS.MutableDictionary ---

	@(objc_type = Node, objc_selector = "setUserData:", objc_name = "setUserData")
	Node_setUserData :: proc(self: ^Node, userData: ^NS.MutableDictionary) ---

	@(objc_type = Node, objc_selector = "reachConstraints", objc_name = "reachConstraints")
	Node_reachConstraints :: proc(self: ^Node) -> ^ReachConstraints ---

	@(objc_type = Node, objc_selector = "setReachConstraints:", objc_name = "setReachConstraints")
	Node_setReachConstraints :: proc(self: ^Node, reachConstraints: ^ReachConstraints) ---

	@(objc_type = Node, objc_selector = "constraints", objc_name = "constraints")
	Node_constraints :: proc(self: ^Node) -> ^NS.Array ---

	@(objc_type = Node, objc_selector = "setConstraints:", objc_name = "setConstraints")
	Node_setConstraints :: proc(self: ^Node, constraints: ^NS.Array) ---

	@(objc_type = Node, objc_selector = "setScale:", objc_name = "setScale")
	Node_setScale :: proc(self: ^Node, scale: CG.Float) ---

	@(objc_type = Node, objc_selector = "addChild:", objc_name = "addChild")
	Node_addChild :: proc(self: ^Node, node: ^Node) ---

	@(objc_type = Node, objc_selector = "insertChild:atIndex:", objc_name = "insertChild")
	Node_insertChild :: proc(self: ^Node, node: ^Node, index: NS.Integer) ---

	@(objc_type = Node, objc_selector = "removeChildrenInArray:", objc_name = "removeChildrenInArray")
	Node_removeChildrenInArray :: proc(self: ^Node, nodes: ^NS.Array) ---

	@(objc_type = Node, objc_selector = "removeAllChildren", objc_name = "removeAllChildren")
	Node_removeAllChildren :: proc(self: ^Node) ---

	@(objc_type = Node, objc_selector = "removeFromParent", objc_name = "removeFromParent")
	Node_removeFromParent :: proc(self: ^Node) ---

	@(objc_type = Node, objc_selector = "moveToParent:", objc_name = "moveToParent")
	Node_moveToParent :: proc(self: ^Node, parent: ^Node) ---

	@(objc_type = Node, objc_selector = "childNodeWithName:", objc_name = "childNodeWithName")
	Node_childNodeWithName :: proc(self: ^Node, name: ^NS.String) -> ^Node ---

	@(objc_type = Node, objc_selector = "enumerateChildNodesWithName:usingBlock:", objc_name = "enumerateChildNodesWithName")
	Node_enumerateChildNodesWithName :: proc(self: ^Node, name: ^NS.String, block: ^Objc_Block(proc "c" (node: ^Node, stop: ^bool))) ---

	@(objc_type = Node, objc_selector = "objectForKeyedSubscript:", objc_name = "objectForKeyedSubscript")
	Node_objectForKeyedSubscript :: proc(self: ^Node, name: ^NS.String) -> ^NS.Array ---

	@(objc_type = Node, objc_selector = "inParentHierarchy:", objc_name = "inParentHierarchy")
	Node_inParentHierarchy :: proc(self: ^Node, parent: ^Node) -> bool ---

	@(objc_type = Node, objc_selector = "runAction:", objc_name = "runAction_")
	Node_runAction_ :: proc(self: ^Node, action: ^Action) ---

	@(objc_type = Node, objc_selector = "runAction:completion:", objc_name = "runAction_completion")
	Node_runAction_completion :: proc(self: ^Node, action: ^Action, block: ^Objc_Block(proc "c" ())) ---

	@(objc_type = Node, objc_selector = "runAction:withKey:", objc_name = "runAction_withKey")
	Node_runAction_withKey :: proc(self: ^Node, action: ^Action, key: ^NS.String) ---

	@(objc_type = Node, objc_selector = "hasActions", objc_name = "hasActions")
	Node_hasActions :: proc(self: ^Node) -> bool ---

	@(objc_type = Node, objc_selector = "actionForKey:", objc_name = "actionForKey")
	Node_actionForKey :: proc(self: ^Node, key: ^NS.String) -> ^Action ---

	@(objc_type = Node, objc_selector = "removeActionForKey:", objc_name = "removeActionForKey")
	Node_removeActionForKey :: proc(self: ^Node, key: ^NS.String) ---

	@(objc_type = Node, objc_selector = "removeAllActions", objc_name = "removeAllActions")
	Node_removeAllActions :: proc(self: ^Node) ---

	@(objc_type = Node, objc_selector = "containsPoint:", objc_name = "containsPoint")
	Node_containsPoint :: proc(self: ^Node, p: CG.Point) -> bool ---

	@(objc_type = Node, objc_selector = "nodeAtPoint:", objc_name = "nodeAtPoint")
	Node_nodeAtPoint :: proc(self: ^Node, p: CG.Point) -> ^Node ---

	@(objc_type = Node, objc_selector = "nodesAtPoint:", objc_name = "nodesAtPoint")
	Node_nodesAtPoint :: proc(self: ^Node, p: CG.Point) -> ^NS.Array ---

	@(objc_type = Node, objc_selector = "convertPoint:fromNode:", objc_name = "convertPoint_fromNode")
	Node_convertPoint_fromNode :: proc(self: ^Node, point: CG.Point, node: ^Node) -> CG.Point ---

	@(objc_type = Node, objc_selector = "convertPoint:toNode:", objc_name = "convertPoint_toNode")
	Node_convertPoint_toNode :: proc(self: ^Node, point: CG.Point, node: ^Node) -> CG.Point ---

	@(objc_type = Node, objc_selector = "intersectsNode:", objc_name = "intersectsNode")
	Node_intersectsNode :: proc(self: ^Node, node: ^Node) -> bool ---

	@(objc_type = Node, objc_selector = "isEqualToNode:", objc_name = "isEqualToNode")
	Node_isEqualToNode :: proc(self: ^Node, node: ^Node) -> bool ---
}

@(objc_type = Node, objc_name = "nodeWithFileNamed_securelyWithClasses", objc_is_class_method = true)
Node_nodeWithFileNamed_securelyWithClasses :: proc "c" (
	filename: ^NS.String,
	classes: ^NS.Set,
) -> (
	res: ^Node,
	err: ^NS.Error,
) {
	res = Node_nodeWithFileNamed_securelyWithClasses_andError(filename, classes, &err)
	return
}

@(objc_type = Node, objc_name = "nodeWithFileNamed", objc_is_class_method = true)
Node_nodeWithFileNamed :: proc {
	Node_nodeWithFileNamed_,
	Node_nodeWithFileNamed_securelyWithClasses,
}

@(objc_type = Node, objc_name = "runAction")
Node_runAction :: proc {
	Node_runAction_,
	Node_runAction_completion,
	Node_runAction_withKey,
}

// NSEvent (SKNodeEvent) category helper.
Event_locationInNode :: proc "c" (event: ^NS.Event, node: ^Node) -> CG.Point {
	return intrinsics.objc_send(CG.Point, event, "locationInNode:", node)
}
