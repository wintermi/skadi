#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

LabelVerticalAlignmentMode :: enum NS.Integer {
	Baseline = 0,
	Center   = 1,
	Top      = 2,
	Bottom   = 3,
}

LabelHorizontalAlignmentMode :: enum NS.Integer {
	Center = 0,
	Left   = 1,
	Right  = 2,
}

@(objc_class = "SKLabelNode", objc_superclass = Node)
LabelNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = LabelNode, objc_selector = "labelNodeWithText:", objc_name = "labelNodeWithText", objc_is_class_method = true)
	LabelNode_labelNodeWithText :: proc(text: ^NS.String) -> instancetype ---

	@(objc_type = LabelNode, objc_selector = "labelNodeWithAttributedText:", objc_name = "labelNodeWithAttributedText", objc_is_class_method = true)
	LabelNode_labelNodeWithAttributedText :: proc(attributedText: ^NS.AttributedString) -> instancetype ---

	@(objc_type = LabelNode, objc_selector = "labelNodeWithFontNamed:", objc_name = "labelNodeWithFontNamed", objc_is_class_method = true)
	LabelNode_labelNodeWithFontNamed :: proc(fontName: ^NS.String) -> instancetype ---

	@(objc_type = LabelNode, objc_selector = "initWithFontNamed:", objc_name = "initWithFontNamed")
	LabelNode_initWithFontNamed :: proc(self: ^LabelNode, fontName: ^NS.String) -> instancetype ---

	@(objc_type = LabelNode, objc_selector = "verticalAlignmentMode", objc_name = "verticalAlignmentMode")
	LabelNode_verticalAlignmentMode :: proc(self: ^LabelNode) -> LabelVerticalAlignmentMode ---

	@(objc_type = LabelNode, objc_selector = "setVerticalAlignmentMode:", objc_name = "setVerticalAlignmentMode")
	LabelNode_setVerticalAlignmentMode :: proc(self: ^LabelNode, verticalAlignmentMode: LabelVerticalAlignmentMode) ---

	@(objc_type = LabelNode, objc_selector = "horizontalAlignmentMode", objc_name = "horizontalAlignmentMode")
	LabelNode_horizontalAlignmentMode :: proc(self: ^LabelNode) -> LabelHorizontalAlignmentMode ---

	@(objc_type = LabelNode, objc_selector = "setHorizontalAlignmentMode:", objc_name = "setHorizontalAlignmentMode")
	LabelNode_setHorizontalAlignmentMode :: proc(self: ^LabelNode, horizontalAlignmentMode: LabelHorizontalAlignmentMode) ---

	@(objc_type = LabelNode, objc_selector = "numberOfLines", objc_name = "numberOfLines")
	LabelNode_numberOfLines :: proc(self: ^LabelNode) -> NS.Integer ---

	@(objc_type = LabelNode, objc_selector = "setNumberOfLines:", objc_name = "setNumberOfLines")
	LabelNode_setNumberOfLines :: proc(self: ^LabelNode, numberOfLines: NS.Integer) ---

	@(objc_type = LabelNode, objc_selector = "lineBreakMode", objc_name = "lineBreakMode")
	LabelNode_lineBreakMode :: proc(self: ^LabelNode) -> NS.LineBreakMode ---

	@(objc_type = LabelNode, objc_selector = "setLineBreakMode:", objc_name = "setLineBreakMode")
	LabelNode_setLineBreakMode :: proc(self: ^LabelNode, lineBreakMode: NS.LineBreakMode) ---

	@(objc_type = LabelNode, objc_selector = "preferredMaxLayoutWidth", objc_name = "preferredMaxLayoutWidth")
	LabelNode_preferredMaxLayoutWidth :: proc(self: ^LabelNode) -> CG.Float ---

	@(objc_type = LabelNode, objc_selector = "setPreferredMaxLayoutWidth:", objc_name = "setPreferredMaxLayoutWidth")
	LabelNode_setPreferredMaxLayoutWidth :: proc(self: ^LabelNode, preferredMaxLayoutWidth: CG.Float) ---

	@(objc_type = LabelNode, objc_selector = "fontName", objc_name = "fontName")
	LabelNode_fontName :: proc(self: ^LabelNode) -> ^NS.String ---

	@(objc_type = LabelNode, objc_selector = "setFontName:", objc_name = "setFontName")
	LabelNode_setFontName :: proc(self: ^LabelNode, fontName: ^NS.String) ---

	@(objc_type = LabelNode, objc_selector = "text", objc_name = "text")
	LabelNode_text :: proc(self: ^LabelNode) -> ^NS.String ---

	@(objc_type = LabelNode, objc_selector = "setText:", objc_name = "setText")
	LabelNode_setText :: proc(self: ^LabelNode, text: ^NS.String) ---

	@(objc_type = LabelNode, objc_selector = "attributedText", objc_name = "attributedText")
	LabelNode_attributedText :: proc(self: ^LabelNode) -> ^NS.AttributedString ---

	@(objc_type = LabelNode, objc_selector = "setAttributedText:", objc_name = "setAttributedText")
	LabelNode_setAttributedText :: proc(self: ^LabelNode, attributedText: ^NS.AttributedString) ---

	@(objc_type = LabelNode, objc_selector = "fontSize", objc_name = "fontSize")
	LabelNode_fontSize :: proc(self: ^LabelNode) -> CG.Float ---

	@(objc_type = LabelNode, objc_selector = "setFontSize:", objc_name = "setFontSize")
	LabelNode_setFontSize :: proc(self: ^LabelNode, fontSize: CG.Float) ---

	@(objc_type = LabelNode, objc_selector = "fontColor", objc_name = "fontColor")
	LabelNode_fontColor :: proc(self: ^LabelNode) -> ^Color ---

	@(objc_type = LabelNode, objc_selector = "setFontColor:", objc_name = "setFontColor")
	LabelNode_setFontColor :: proc(self: ^LabelNode, fontColor: ^Color) ---

	@(objc_type = LabelNode, objc_selector = "colorBlendFactor", objc_name = "colorBlendFactor")
	LabelNode_colorBlendFactor :: proc(self: ^LabelNode) -> CG.Float ---

	@(objc_type = LabelNode, objc_selector = "setColorBlendFactor:", objc_name = "setColorBlendFactor")
	LabelNode_setColorBlendFactor :: proc(self: ^LabelNode, colorBlendFactor: CG.Float) ---

	@(objc_type = LabelNode, objc_selector = "color", objc_name = "color")
	LabelNode_color :: proc(self: ^LabelNode) -> ^Color ---

	@(objc_type = LabelNode, objc_selector = "setColor:", objc_name = "setColor")
	LabelNode_setColor :: proc(self: ^LabelNode, color: ^Color) ---

	@(objc_type = LabelNode, objc_selector = "blendMode", objc_name = "blendMode")
	LabelNode_blendMode :: proc(self: ^LabelNode) -> BlendMode ---

	@(objc_type = LabelNode, objc_selector = "setBlendMode:", objc_name = "setBlendMode")
	LabelNode_setBlendMode :: proc(self: ^LabelNode, blendMode: BlendMode) ---
}
