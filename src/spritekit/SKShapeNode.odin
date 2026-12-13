#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import cffi "core:c"
import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKShapeNode", objc_superclass = Node)
ShapeNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithPath:", objc_name = "shapeNodeWithPath_", objc_is_class_method = true)
	ShapeNode_shapeNodeWithPath_ :: proc(path: CG.PathRef) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithPath:centered:", objc_name = "shapeNodeWithPath_centered", objc_is_class_method = true)
	ShapeNode_shapeNodeWithPath_centered :: proc(path: CG.PathRef, centered: bool) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithRect:", objc_name = "shapeNodeWithRect_", objc_is_class_method = true)
	ShapeNode_shapeNodeWithRect_ :: proc(rect: CG.Rect) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithRectOfSize:", objc_name = "shapeNodeWithRectOfSize_", objc_is_class_method = true)
	ShapeNode_shapeNodeWithRectOfSize_ :: proc(size: CG.Size) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithRect:cornerRadius:", objc_name = "shapeNodeWithRect_cornerRadius", objc_is_class_method = true)
	ShapeNode_shapeNodeWithRect_cornerRadius :: proc(rect: CG.Rect, cornerRadius: CG.Float) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithRectOfSize:cornerRadius:", objc_name = "shapeNodeWithRectOfSize_cornerRadius", objc_is_class_method = true)
	ShapeNode_shapeNodeWithRectOfSize_cornerRadius :: proc(size: CG.Size, cornerRadius: CG.Float) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithCircleOfRadius:", objc_name = "shapeNodeWithCircleOfRadius", objc_is_class_method = true)
	ShapeNode_shapeNodeWithCircleOfRadius :: proc(radius: CG.Float) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithEllipseInRect:", objc_name = "shapeNodeWithEllipseInRect", objc_is_class_method = true)
	ShapeNode_shapeNodeWithEllipseInRect :: proc(rect: CG.Rect) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithEllipseOfSize:", objc_name = "shapeNodeWithEllipseOfSize", objc_is_class_method = true)
	ShapeNode_shapeNodeWithEllipseOfSize :: proc(size: CG.Size) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithPoints:count:", objc_name = "shapeNodeWithPoints", objc_is_class_method = true)
	ShapeNode_shapeNodeWithPoints :: proc(points: [^]CG.Point, numPoints: cffi.size_t) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "shapeNodeWithSplinePoints:count:", objc_name = "shapeNodeWithSplinePoints", objc_is_class_method = true)
	ShapeNode_shapeNodeWithSplinePoints :: proc(points: [^]CG.Point, numPoints: cffi.size_t) -> instancetype ---

	@(objc_type = ShapeNode, objc_selector = "path", objc_name = "path")
	ShapeNode_path :: proc(self: ^ShapeNode) -> CG.PathRef ---

	@(objc_type = ShapeNode, objc_selector = "setPath:", objc_name = "setPath")
	ShapeNode_setPath :: proc(self: ^ShapeNode, path: CG.PathRef) ---

	@(objc_type = ShapeNode, objc_selector = "strokeColor", objc_name = "strokeColor")
	ShapeNode_strokeColor :: proc(self: ^ShapeNode) -> ^Color ---

	@(objc_type = ShapeNode, objc_selector = "setStrokeColor:", objc_name = "setStrokeColor")
	ShapeNode_setStrokeColor :: proc(self: ^ShapeNode, strokeColor: ^Color) ---

	@(objc_type = ShapeNode, objc_selector = "fillColor", objc_name = "fillColor")
	ShapeNode_fillColor :: proc(self: ^ShapeNode) -> ^Color ---

	@(objc_type = ShapeNode, objc_selector = "setFillColor:", objc_name = "setFillColor")
	ShapeNode_setFillColor :: proc(self: ^ShapeNode, fillColor: ^Color) ---

	@(objc_type = ShapeNode, objc_selector = "blendMode", objc_name = "blendMode")
	ShapeNode_blendMode :: proc(self: ^ShapeNode) -> BlendMode ---

	@(objc_type = ShapeNode, objc_selector = "setBlendMode:", objc_name = "setBlendMode")
	ShapeNode_setBlendMode :: proc(self: ^ShapeNode, blendMode: BlendMode) ---

	@(objc_type = ShapeNode, objc_selector = "isAntialiased", objc_name = "isAntialiased")
	ShapeNode_isAntialiased :: proc(self: ^ShapeNode) -> bool ---

	@(objc_type = ShapeNode, objc_selector = "setAntialiased:", objc_name = "setAntialiased")
	ShapeNode_setAntialiased :: proc(self: ^ShapeNode, antialiased: bool) ---

	@(objc_type = ShapeNode, objc_selector = "lineWidth", objc_name = "lineWidth")
	ShapeNode_lineWidth :: proc(self: ^ShapeNode) -> CG.Float ---

	@(objc_type = ShapeNode, objc_selector = "setLineWidth:", objc_name = "setLineWidth")
	ShapeNode_setLineWidth :: proc(self: ^ShapeNode, lineWidth: CG.Float) ---

	@(objc_type = ShapeNode, objc_selector = "glowWidth", objc_name = "glowWidth")
	ShapeNode_glowWidth :: proc(self: ^ShapeNode) -> CG.Float ---

	@(objc_type = ShapeNode, objc_selector = "setGlowWidth:", objc_name = "setGlowWidth")
	ShapeNode_setGlowWidth :: proc(self: ^ShapeNode, glowWidth: CG.Float) ---

	@(objc_type = ShapeNode, objc_selector = "lineCap", objc_name = "lineCap")
	ShapeNode_lineCap :: proc(self: ^ShapeNode) -> CG.LineCap ---

	@(objc_type = ShapeNode, objc_selector = "setLineCap:", objc_name = "setLineCap")
	ShapeNode_setLineCap :: proc(self: ^ShapeNode, lineCap: CG.LineCap) ---

	@(objc_type = ShapeNode, objc_selector = "lineJoin", objc_name = "lineJoin")
	ShapeNode_lineJoin :: proc(self: ^ShapeNode) -> CG.LineJoin ---

	@(objc_type = ShapeNode, objc_selector = "setLineJoin:", objc_name = "setLineJoin")
	ShapeNode_setLineJoin :: proc(self: ^ShapeNode, lineJoin: CG.LineJoin) ---

	@(objc_type = ShapeNode, objc_selector = "miterLimit", objc_name = "miterLimit")
	ShapeNode_miterLimit :: proc(self: ^ShapeNode) -> CG.Float ---

	@(objc_type = ShapeNode, objc_selector = "setMiterLimit:", objc_name = "setMiterLimit")
	ShapeNode_setMiterLimit :: proc(self: ^ShapeNode, miterLimit: CG.Float) ---

	@(objc_type = ShapeNode, objc_selector = "lineLength", objc_name = "lineLength")
	ShapeNode_lineLength :: proc(self: ^ShapeNode) -> CG.Float ---

	@(objc_type = ShapeNode, objc_selector = "fillTexture", objc_name = "fillTexture")
	ShapeNode_fillTexture :: proc(self: ^ShapeNode) -> ^Texture ---

	@(objc_type = ShapeNode, objc_selector = "setFillTexture:", objc_name = "setFillTexture")
	ShapeNode_setFillTexture :: proc(self: ^ShapeNode, fillTexture: ^Texture) ---

	@(objc_type = ShapeNode, objc_selector = "strokeTexture", objc_name = "strokeTexture")
	ShapeNode_strokeTexture :: proc(self: ^ShapeNode) -> ^Texture ---

	@(objc_type = ShapeNode, objc_selector = "setStrokeTexture:", objc_name = "setStrokeTexture")
	ShapeNode_setStrokeTexture :: proc(self: ^ShapeNode, strokeTexture: ^Texture) ---

	@(objc_type = ShapeNode, objc_selector = "fillShader", objc_name = "fillShader")
	ShapeNode_fillShader :: proc(self: ^ShapeNode) -> ^Shader ---

	@(objc_type = ShapeNode, objc_selector = "setFillShader:", objc_name = "setFillShader")
	ShapeNode_setFillShader :: proc(self: ^ShapeNode, fillShader: ^Shader) ---

	@(objc_type = ShapeNode, objc_selector = "strokeShader", objc_name = "strokeShader")
	ShapeNode_strokeShader :: proc(self: ^ShapeNode) -> ^Shader ---

	@(objc_type = ShapeNode, objc_selector = "setStrokeShader:", objc_name = "setStrokeShader")
	ShapeNode_setStrokeShader :: proc(self: ^ShapeNode, strokeShader: ^Shader) ---

	@(objc_type = ShapeNode, objc_selector = "attributeValues", objc_name = "attributeValues")
	ShapeNode_attributeValues :: proc(self: ^ShapeNode) -> ^NS.Dictionary ---

	@(objc_type = ShapeNode, objc_selector = "setAttributeValues:", objc_name = "setAttributeValues")
	ShapeNode_setAttributeValues :: proc(self: ^ShapeNode, attributeValues: ^NS.Dictionary) ---

	@(objc_type = ShapeNode, objc_selector = "valueForAttributeNamed:", objc_name = "valueForAttributeNamed")
	ShapeNode_valueForAttributeNamed :: proc(self: ^ShapeNode, key: ^NS.String) -> ^AttributeValue ---

	@(objc_type = ShapeNode, objc_selector = "setValue:forAttributeNamed:", objc_name = "setValue")
	ShapeNode_setValue :: proc(self: ^ShapeNode, value: ^AttributeValue, key: ^NS.String) ---
}

@(objc_type = ShapeNode, objc_name = "shapeNodeWithPath", objc_is_class_method = true)
ShapeNode_shapeNodeWithPath :: proc {
	ShapeNode_shapeNodeWithPath_,
	ShapeNode_shapeNodeWithPath_centered,
}

@(objc_type = ShapeNode, objc_name = "shapeNodeWithRect", objc_is_class_method = true)
ShapeNode_shapeNodeWithRect :: proc {
	ShapeNode_shapeNodeWithRect_,
	ShapeNode_shapeNodeWithRect_cornerRadius,
}

@(objc_type = ShapeNode, objc_name = "shapeNodeWithRectOfSize", objc_is_class_method = true)
ShapeNode_shapeNodeWithRectOfSize :: proc {
	ShapeNode_shapeNodeWithRectOfSize_,
	ShapeNode_shapeNodeWithRectOfSize_cornerRadius,
}
