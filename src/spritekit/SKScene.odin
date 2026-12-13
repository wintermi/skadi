#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import "base:intrinsics"
import CG "core:sys/darwin/CoreGraphics"
import AV "vendor:darwin/AVFoundation"
import NS "vendor:darwin/AppKit"

SceneScaleMode :: enum NS.Integer {
	Fill       = 0,
	AspectFill = 1,
	AspectFit  = 2,
	ResizeFill = 3,
}

@(objc_class = "SKSceneDelegate")
SceneDelegate :: struct {
	using _: intrinsics.objc_object,
	using _: NS.ObjectProtocol,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = SceneDelegate, objc_selector = "update:forScene:", objc_name = "update")
	SceneDelegate_update :: proc(self: ^SceneDelegate, currentTime: NS.TimeInterval, scene: ^Scene) ---

	@(objc_type = SceneDelegate, objc_selector = "didEvaluateActionsForScene:", objc_name = "didEvaluateActionsForScene")
	SceneDelegate_didEvaluateActionsForScene :: proc(self: ^SceneDelegate, scene: ^Scene) ---

	@(objc_type = SceneDelegate, objc_selector = "didSimulatePhysicsForScene:", objc_name = "didSimulatePhysicsForScene")
	SceneDelegate_didSimulatePhysicsForScene :: proc(self: ^SceneDelegate, scene: ^Scene) ---

	@(objc_type = SceneDelegate, objc_selector = "didApplyConstraintsForScene:", objc_name = "didApplyConstraintsForScene")
	SceneDelegate_didApplyConstraintsForScene :: proc(self: ^SceneDelegate, scene: ^Scene) ---

	@(objc_type = SceneDelegate, objc_selector = "didFinishUpdateForScene:", objc_name = "didFinishUpdateForScene")
	SceneDelegate_didFinishUpdateForScene :: proc(self: ^SceneDelegate, scene: ^Scene) ---
}

@(objc_class = "SKScene", objc_superclass = EffectNode)
Scene :: struct {
	using _: EffectNode,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Scene, objc_selector = "initWithSize:", objc_name = "initWithSize")
	Scene_initWithSize :: proc(self: ^Scene, size: CG.Size) -> instancetype ---

	@(objc_type = Scene, objc_selector = "sceneWithSize:", objc_name = "sceneWithSize", objc_is_class_method = true)
	Scene_sceneWithSize :: proc(size: CG.Size) -> instancetype ---

	@(objc_type = Scene, objc_selector = "sceneDidLoad", objc_name = "sceneDidLoad")
	Scene_sceneDidLoad :: proc(self: ^Scene) ---

	@(objc_type = Scene, objc_selector = "size", objc_name = "size")
	Scene_size :: proc(self: ^Scene) -> CG.Size ---

	@(objc_type = Scene, objc_selector = "setSize:", objc_name = "setSize")
	Scene_setSize :: proc(self: ^Scene, size: CG.Size) ---

	@(objc_type = Scene, objc_selector = "scaleMode", objc_name = "scaleMode")
	Scene_scaleMode :: proc(self: ^Scene) -> SceneScaleMode ---

	@(objc_type = Scene, objc_selector = "setScaleMode:", objc_name = "setScaleMode")
	Scene_setScaleMode :: proc(self: ^Scene, scaleMode: SceneScaleMode) ---

	@(objc_type = Scene, objc_selector = "camera", objc_name = "camera")
	Scene_camera :: proc(self: ^Scene) -> ^CameraNode ---

	@(objc_type = Scene, objc_selector = "setCamera:", objc_name = "setCamera")
	Scene_setCamera :: proc(self: ^Scene, camera: ^CameraNode) ---

	@(objc_type = Scene, objc_selector = "listener", objc_name = "listener")
	Scene_listener :: proc(self: ^Scene) -> ^Node ---

	@(objc_type = Scene, objc_selector = "setListener:", objc_name = "setListener")
	Scene_setListener :: proc(self: ^Scene, listener: ^Node) ---

	@(objc_type = Scene, objc_selector = "audioEngine", objc_name = "audioEngine")
	Scene_audioEngine :: proc(self: ^Scene) -> ^AV.AudioEngine ---

	@(objc_type = Scene, objc_selector = "backgroundColor", objc_name = "backgroundColor")
	Scene_backgroundColor :: proc(self: ^Scene) -> ^Color ---

	@(objc_type = Scene, objc_selector = "setBackgroundColor:", objc_name = "setBackgroundColor")
	Scene_setBackgroundColor :: proc(self: ^Scene, backgroundColor: ^Color) ---

	@(objc_type = Scene, objc_selector = "delegate", objc_name = "delegate")
	Scene_delegate :: proc(self: ^Scene) -> ^SceneDelegate ---

	@(objc_type = Scene, objc_selector = "setDelegate:", objc_name = "setDelegate")
	Scene_setDelegate :: proc(self: ^Scene, delegate: ^SceneDelegate) ---

	@(objc_type = Scene, objc_selector = "anchorPoint", objc_name = "anchorPoint")
	Scene_anchorPoint :: proc(self: ^Scene) -> CG.Point ---

	@(objc_type = Scene, objc_selector = "setAnchorPoint:", objc_name = "setAnchorPoint")
	Scene_setAnchorPoint :: proc(self: ^Scene, anchorPoint: CG.Point) ---

	@(objc_type = Scene, objc_selector = "physicsWorld", objc_name = "physicsWorld")
	Scene_physicsWorld :: proc(self: ^Scene) -> ^PhysicsWorld ---

	@(objc_type = Scene, objc_selector = "view", objc_name = "view")
	Scene_view :: proc(self: ^Scene) -> ^View ---

	@(objc_type = Scene, objc_selector = "convertPointFromView:", objc_name = "convertPointFromView")
	Scene_convertPointFromView :: proc(self: ^Scene, point: CG.Point) -> CG.Point ---

	@(objc_type = Scene, objc_selector = "convertPointToView:", objc_name = "convertPointToView")
	Scene_convertPointToView :: proc(self: ^Scene, point: CG.Point) -> CG.Point ---

	@(objc_type = Scene, objc_selector = "update:", objc_name = "update")
	Scene_update :: proc(self: ^Scene, currentTime: NS.TimeInterval) ---

	@(objc_type = Scene, objc_selector = "didEvaluateActions", objc_name = "didEvaluateActions")
	Scene_didEvaluateActions :: proc(self: ^Scene) ---

	@(objc_type = Scene, objc_selector = "didSimulatePhysics", objc_name = "didSimulatePhysics")
	Scene_didSimulatePhysics :: proc(self: ^Scene) ---

	@(objc_type = Scene, objc_selector = "didApplyConstraints", objc_name = "didApplyConstraints")
	Scene_didApplyConstraints :: proc(self: ^Scene) ---

	@(objc_type = Scene, objc_selector = "didFinishUpdate", objc_name = "didFinishUpdate")
	Scene_didFinishUpdate :: proc(self: ^Scene) ---

	@(objc_type = Scene, objc_selector = "didMoveToView:", objc_name = "didMoveToView")
	Scene_didMoveToView :: proc(self: ^Scene, view: ^View) ---

	@(objc_type = Scene, objc_selector = "willMoveFromView:", objc_name = "willMoveFromView")
	Scene_willMoveFromView :: proc(self: ^Scene, view: ^View) ---

	@(objc_type = Scene, objc_selector = "didChangeSize:", objc_name = "didChangeSize")
	Scene_didChangeSize :: proc(self: ^Scene, oldSize: CG.Size) ---
}
