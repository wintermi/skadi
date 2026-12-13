#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import AV "vendor:darwin/AVFoundation"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKAudioNode", objc_superclass = Node)
AudioNode :: struct {
	using _: Node,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = AudioNode, objc_selector = "initWithAVAudioNode:", objc_name = "initWithAVAudioNode")
	AudioNode_initWithAVAudioNode :: proc(self: ^AudioNode, node: ^AV.AudioNode) -> instancetype ---

	@(objc_type = AudioNode, objc_selector = "initWithFileNamed:", objc_name = "initWithFileNamed")
	AudioNode_initWithFileNamed :: proc(self: ^AudioNode, name: ^NS.String) -> instancetype ---

	@(objc_type = AudioNode, objc_selector = "initWithURL:", objc_name = "initWithURL")
	AudioNode_initWithURL :: proc(self: ^AudioNode, url: ^NS.URL) -> instancetype ---

	@(objc_type = AudioNode, objc_selector = "avAudioNode", objc_name = "avAudioNode")
	AudioNode_avAudioNode :: proc(self: ^AudioNode) -> ^AV.AudioNode ---

	@(objc_type = AudioNode, objc_selector = "setAvAudioNode:", objc_name = "setAvAudioNode")
	AudioNode_setAvAudioNode :: proc(self: ^AudioNode, avAudioNode: ^AV.AudioNode) ---

	@(objc_type = AudioNode, objc_selector = "autoplayLooped", objc_name = "autoplayLooped")
	AudioNode_autoplayLooped :: proc(self: ^AudioNode) -> bool ---

	@(objc_type = AudioNode, objc_selector = "setAutoplayLooped:", objc_name = "setAutoplayLooped")
	AudioNode_setAutoplayLooped :: proc(self: ^AudioNode, autoplayLooped: bool) ---

	@(objc_type = AudioNode, objc_selector = "isPositional", objc_name = "isPositional")
	AudioNode_isPositional :: proc(self: ^AudioNode) -> bool ---

	@(objc_type = AudioNode, objc_selector = "setPositional:", objc_name = "setPositional")
	AudioNode_setPositional :: proc(self: ^AudioNode, positional: bool) ---
}
