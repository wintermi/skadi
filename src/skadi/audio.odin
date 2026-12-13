#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import AV "vendor:darwin/AVFoundation"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Audio :: struct {
	using node: Node,
}

audio_raw :: proc(a: Audio) -> ^SK.AudioNode {
	return (^SK.AudioNode)(a.raw)
}

audio_create_file :: proc(filename: string) -> (a: Audio, ok: bool) {
	if len(filename) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(filename)
	defer ns->release()
	raw := SK.AudioNode.alloc()->initWithFileNamed(ns)
	if raw == nil {
		return {}, false
	}
	return Audio{node = Node{raw = raw}}, true
}

audio_create_file_path :: proc(path: string) -> (a: Audio, ok: bool) {
	if len(path) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	ns := ns_string_from_odin(path)
	defer ns->release()
	url := NS.URL.fileURLWithPath(ns)
	if url == nil {
		return {}, false
	}
	raw := SK.AudioNode.alloc()->initWithURL(url)
	if raw == nil {
		return {}, false
	}
	return Audio{node = Node{raw = raw}}, true
}

audio_create_av_node :: proc(av_node: ^AV.AudioNode) -> Audio {
	raw := SK.AudioNode.alloc()->initWithAVAudioNode(av_node)
	return Audio{node = Node{raw = raw}}
}

audio_av_node :: proc(a: Audio) -> ^AV.AudioNode {
	if a.raw == nil {
		return nil
	}
	return audio_raw(a)->avAudioNode()
}

audio_set_av_node :: proc(a: Audio, av_node: ^AV.AudioNode) {
	if a.raw == nil {
		return
	}
	audio_raw(a)->setAvAudioNode(av_node)
}

audio_autoplay_looped :: proc(a: Audio) -> bool {
	if a.raw == nil {
		return false
	}
	return audio_raw(a)->autoplayLooped()
}

audio_set_autoplay_looped :: proc(a: Audio, looped: bool) {
	if a.raw == nil {
		return
	}
	audio_raw(a)->setAutoplayLooped(looped)
}

audio_is_positional :: proc(a: Audio) -> bool {
	if a.raw == nil {
		return false
	}
	return audio_raw(a)->isPositional()
}

audio_set_positional :: proc(a: Audio, positional: bool) {
	if a.raw == nil {
		return
	}
	audio_raw(a)->setPositional(positional)
}
