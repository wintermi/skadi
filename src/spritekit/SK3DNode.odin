#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SK3DNode", objc_superclass = Node)
Node3D :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Node3D, objc_selector = "initWithViewportSize:", objc_name = "initWithViewportSize")
	Node3D_initWithViewportSize :: proc(self: ^Node3D, viewportSize: CG.Size) -> instancetype ---

	@(objc_type = Node3D, objc_selector = "nodeWithViewportSize:", objc_name = "nodeWithViewportSize", objc_is_class_method = true)
	Node3D_nodeWithViewportSize :: proc(viewportSize: CG.Size) -> instancetype ---

	@(objc_type = Node3D, objc_selector = "viewportSize", objc_name = "viewportSize")
	Node3D_viewportSize :: proc(self: ^Node3D) -> CG.Size ---

	@(objc_type = Node3D, objc_selector = "setViewportSize:", objc_name = "setViewportSize")
	Node3D_setViewportSize :: proc(self: ^Node3D, viewportSize: CG.Size) ---

	@(objc_type = Node3D, objc_selector = "scnScene", objc_name = "scnScene")
	Node3D_scnScene :: proc(self: ^Node3D) -> id ---

	@(objc_type = Node3D, objc_selector = "setScnScene:", objc_name = "setScnScene")
	Node3D_setScnScene :: proc(self: ^Node3D, scnScene: id) ---

	@(objc_type = Node3D, objc_selector = "sceneTime", objc_name = "sceneTime")
	Node3D_sceneTime :: proc(self: ^Node3D) -> NS.TimeInterval ---

	@(objc_type = Node3D, objc_selector = "setSceneTime:", objc_name = "setSceneTime")
	Node3D_setSceneTime :: proc(self: ^Node3D, sceneTime: NS.TimeInterval) ---

	@(objc_type = Node3D, objc_selector = "hitTest:options:", objc_name = "hitTest")
	Node3D_hitTest :: proc(self: ^Node3D, point: CG.Point, options: ^NS.Dictionary) -> ^NS.Array ---

	@(objc_type = Node3D, objc_selector = "projectPoint:", objc_name = "projectPoint")
	Node3D_projectPoint :: proc(self: ^Node3D, point: vector_float3) -> vector_float3 ---

	@(objc_type = Node3D, objc_selector = "unprojectPoint:", objc_name = "unprojectPoint")
	Node3D_unprojectPoint :: proc(self: ^Node3D, point: vector_float3) -> vector_float3 ---

	@(objc_type = Node3D, objc_selector = "isPlaying", objc_name = "isPlaying")
	Node3D_isPlaying :: proc(self: ^Node3D) -> bool ---

	@(objc_type = Node3D, objc_selector = "setPlaying:", objc_name = "setPlaying")
	Node3D_setPlaying :: proc(self: ^Node3D, playing: bool) ---

	@(objc_type = Node3D, objc_selector = "loops", objc_name = "loops")
	Node3D_loops :: proc(self: ^Node3D) -> bool ---

	@(objc_type = Node3D, objc_selector = "setLoops:", objc_name = "setLoops")
	Node3D_setLoops :: proc(self: ^Node3D, loops: bool) ---

	@(objc_type = Node3D, objc_selector = "pointOfView", objc_name = "pointOfView")
	Node3D_pointOfView :: proc(self: ^Node3D) -> id ---

	@(objc_type = Node3D, objc_selector = "setPointOfView:", objc_name = "setPointOfView")
	Node3D_setPointOfView :: proc(self: ^Node3D, pointOfView: id) ---

	@(objc_type = Node3D, objc_selector = "autoenablesDefaultLighting", objc_name = "autoenablesDefaultLighting")
	Node3D_autoenablesDefaultLighting :: proc(self: ^Node3D) -> bool ---

	@(objc_type = Node3D, objc_selector = "setAutoenablesDefaultLighting:", objc_name = "setAutoenablesDefaultLighting")
	Node3D_setAutoenablesDefaultLighting :: proc(self: ^Node3D, autoenablesDefaultLighting: bool) ---
}
