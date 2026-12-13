#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import AV "vendor:darwin/AVFoundation"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Video :: struct {
	using node: Node,
}

video_raw :: proc(v: Video) -> ^SK.VideoNode {
	return (^SK.VideoNode)(v.raw)
}

video_create_file :: proc(filename: string) -> (v: Video, ok: bool) {
	if len(filename) == 0 {
		return {}, false
	}
	ns := ns_string_from_odin(filename)
	defer ns->release()
	raw := SK.VideoNode.alloc()->initWithFileNamed(ns)
	if raw == nil {
		return {}, false
	}
	return Video{node = Node{raw = raw}}, true
}

video_create_file_path :: proc(path: string) -> (v: Video, ok: bool) {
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
	raw := SK.VideoNode.alloc()->initWithURL(url)
	if raw == nil {
		return {}, false
	}
	return Video{node = Node{raw = raw}}, true
}

video_create_player :: proc(player: ^AV.Player) -> (v: Video, ok: bool) {
	if player == nil {
		return {}, false
	}
	raw := SK.VideoNode.alloc()->initWithAVPlayer(player)
	if raw == nil {
		return {}, false
	}
	return Video{node = Node{raw = raw}}, true
}

video_play :: proc(v: Video) {
	if v.raw == nil {
		return
	}
	video_raw(v)->play()
}

video_pause :: proc(v: Video) {
	if v.raw == nil {
		return
	}
	video_raw(v)->pause()
}

video_size :: proc(v: Video) -> Size {
	if v.raw == nil {
		return {}
	}
	return cg_to_size(video_raw(v)->size())
}

video_set_size :: proc(v: Video, size: Size) {
	if v.raw == nil {
		return
	}
	video_raw(v)->setSize(size_to_cg(size))
}

video_anchor_point :: proc(v: Video) -> Vec2 {
	if v.raw == nil {
		return {}
	}
	return cg_point_to_vec2(video_raw(v)->anchorPoint())
}

video_set_anchor_point :: proc(v: Video, anchor: Vec2) {
	if v.raw == nil {
		return
	}
	video_raw(v)->setAnchorPoint(vec2_to_cg_point(anchor))
}
