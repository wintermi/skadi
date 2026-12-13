#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Label :: struct {
	using node: Node,
}

label_raw :: proc(l: Label) -> ^SK.LabelNode {
	return (^SK.LabelNode)(l.raw)
}

label_create :: proc(text: string = "", font_name: string = "") -> Label {
	raw: ^SK.LabelNode
	if len(font_name) > 0 {
		ns_font := ns_string_from_odin(font_name)
		defer ns_font->release()
		raw = SK.LabelNode.alloc()->initWithFontNamed(ns_font)
	} else {
		raw = SK.LabelNode.alloc()->init()
	}
	l := Label {
		node = Node{raw = raw},
	}
	if len(text) > 0 {
		label_set_text(l, text)
	}
	return l
}

label_text :: proc(l: Label, allocator := context.temp_allocator) -> string {
	if l.raw == nil {
		return ""
	}
	return odin_string_from_ns(label_raw(l)->text(), allocator)
}

label_set_text :: proc(l: Label, text: string) {
	if l.raw == nil {
		return
	}
	ns := ns_string_from_odin(text)
	defer ns->release()
	label_raw(l)->setText(ns)
}

label_font_name :: proc(l: Label, allocator := context.temp_allocator) -> string {
	if l.raw == nil {
		return ""
	}
	return odin_string_from_ns(label_raw(l)->fontName(), allocator)
}

label_set_font_name :: proc(l: Label, font_name: string) {
	if l.raw == nil {
		return
	}
	ns := ns_string_from_odin(font_name)
	defer ns->release()
	label_raw(l)->setFontName(ns)
}

label_font_size :: proc(l: Label) -> f64 {
	if l.raw == nil {
		return 0
	}
	return f64(label_raw(l)->fontSize())
}

label_set_font_size :: proc(l: Label, size: f64) {
	if l.raw == nil {
		return
	}
	label_raw(l)->setFontSize(size)
}

label_font_color :: proc(l: Label) -> Color {
	if l.raw == nil {
		return COLOR_CLEAR
	}
	scoped_autoreleasepool()
	return color_from_ns(label_raw(l)->fontColor())
}

label_set_font_color :: proc(l: Label, color: Color) {
	if l.raw == nil {
		return
	}
	scoped_autoreleasepool()
	label_raw(l)->setFontColor(color_to_ns(color))
}

label_set_alignment :: proc(l: Label, horizontal: Label_HAlign, vertical: Label_VAlign) {
	if l.raw == nil {
		return
	}
	label_raw(l)->setHorizontalAlignmentMode(horizontal)
	label_raw(l)->setVerticalAlignmentMode(vertical)
}

label_set_number_of_lines :: proc(l: Label, lines: int) {
	if l.raw == nil {
		return
	}
	label_raw(l)->setNumberOfLines(NS.Integer(lines))
}

label_set_preferred_max_width :: proc(l: Label, width: f64) {
	if l.raw == nil {
		return
	}
	label_raw(l)->setPreferredMaxLayoutWidth(width)
}
