#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKTileMapNode", objc_superclass = Node)
TileMapNode :: struct {
	using _: Node,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = TileMapNode, objc_selector = "tileMapNodeWithTileSet:columns:rows:tileSize:", objc_name = "tileMapNodeWithTileSet_", objc_is_class_method = true)
	TileMapNode_tileMapNodeWithTileSet_ :: proc(tileSet: ^TileSet, columns: NS.UInteger, rows: NS.UInteger, tileSize: CG.Size) -> instancetype ---

	@(objc_type = TileMapNode, objc_selector = "tileMapNodeWithTileSet:columns:rows:tileSize:fillWithTileGroup:", objc_name = "tileMapNodeWithTileSet_fillWithTileGroup", objc_is_class_method = true)
	TileMapNode_tileMapNodeWithTileSet_fillWithTileGroup :: proc(tileSet: ^TileSet, columns: NS.UInteger, rows: NS.UInteger, tileSize: CG.Size, tileGroup: ^TileGroup) -> instancetype ---

	@(objc_type = TileMapNode, objc_selector = "tileMapNodeWithTileSet:columns:rows:tileSize:tileGroupLayout:", objc_name = "tileMapNodeWithTileSet_tileGroupLayout", objc_is_class_method = true)
	TileMapNode_tileMapNodeWithTileSet_tileGroupLayout :: proc(tileSet: ^TileSet, columns: NS.UInteger, rows: NS.UInteger, tileSize: CG.Size, tileGroupLayout: ^NS.Array) -> instancetype ---

	@(objc_type = TileMapNode, objc_selector = "initWithTileSet:columns:rows:tileSize:", objc_name = "initWithTileSet_")
	TileMapNode_initWithTileSet_ :: proc(self: ^TileMapNode, tileSet: ^TileSet, columns: NS.UInteger, rows: NS.UInteger, tileSize: CG.Size) -> instancetype ---

	@(objc_type = TileMapNode, objc_selector = "initWithTileSet:columns:rows:tileSize:fillWithTileGroup:", objc_name = "initWithTileSet_fillWithTileGroup")
	TileMapNode_initWithTileSet_fillWithTileGroup :: proc(self: ^TileMapNode, tileSet: ^TileSet, columns: NS.UInteger, rows: NS.UInteger, tileSize: CG.Size, tileGroup: ^TileGroup) -> instancetype ---

	@(objc_type = TileMapNode, objc_selector = "initWithTileSet:columns:rows:tileSize:tileGroupLayout:", objc_name = "initWithTileSet_tileGroupLayout")
	TileMapNode_initWithTileSet_tileGroupLayout :: proc(self: ^TileMapNode, tileSet: ^TileSet, columns: NS.UInteger, rows: NS.UInteger, tileSize: CG.Size, tileGroupLayout: ^NS.Array) -> instancetype ---

	@(objc_type = TileMapNode, objc_selector = "numberOfColumns", objc_name = "numberOfColumns")
	TileMapNode_numberOfColumns :: proc(self: ^TileMapNode) -> NS.UInteger ---

	@(objc_type = TileMapNode, objc_selector = "setNumberOfColumns:", objc_name = "setNumberOfColumns")
	TileMapNode_setNumberOfColumns :: proc(self: ^TileMapNode, columns: NS.UInteger) ---

	@(objc_type = TileMapNode, objc_selector = "numberOfRows", objc_name = "numberOfRows")
	TileMapNode_numberOfRows :: proc(self: ^TileMapNode) -> NS.UInteger ---

	@(objc_type = TileMapNode, objc_selector = "setNumberOfRows:", objc_name = "setNumberOfRows")
	TileMapNode_setNumberOfRows :: proc(self: ^TileMapNode, rows: NS.UInteger) ---

	@(objc_type = TileMapNode, objc_selector = "tileSize", objc_name = "tileSize")
	TileMapNode_tileSize :: proc(self: ^TileMapNode) -> CG.Size ---

	@(objc_type = TileMapNode, objc_selector = "setTileSize:", objc_name = "setTileSize")
	TileMapNode_setTileSize :: proc(self: ^TileMapNode, size: CG.Size) ---

	@(objc_type = TileMapNode, objc_selector = "mapSize", objc_name = "mapSize")
	TileMapNode_mapSize :: proc(self: ^TileMapNode) -> CG.Size ---

	@(objc_type = TileMapNode, objc_selector = "tileSet", objc_name = "tileSet")
	TileMapNode_tileSet :: proc(self: ^TileMapNode) -> ^TileSet ---

	@(objc_type = TileMapNode, objc_selector = "setTileSet:", objc_name = "setTileSet")
	TileMapNode_setTileSet :: proc(self: ^TileMapNode, tileSet: ^TileSet) ---

	@(objc_type = TileMapNode, objc_selector = "colorBlendFactor", objc_name = "colorBlendFactor")
	TileMapNode_colorBlendFactor :: proc(self: ^TileMapNode) -> CG.Float ---

	@(objc_type = TileMapNode, objc_selector = "setColorBlendFactor:", objc_name = "setColorBlendFactor")
	TileMapNode_setColorBlendFactor :: proc(self: ^TileMapNode, factor: CG.Float) ---

	@(objc_type = TileMapNode, objc_selector = "color", objc_name = "color")
	TileMapNode_color :: proc(self: ^TileMapNode) -> ^Color ---

	@(objc_type = TileMapNode, objc_selector = "setColor:", objc_name = "setColor")
	TileMapNode_setColor :: proc(self: ^TileMapNode, color: ^Color) ---

	@(objc_type = TileMapNode, objc_selector = "blendMode", objc_name = "blendMode")
	TileMapNode_blendMode :: proc(self: ^TileMapNode) -> BlendMode ---

	@(objc_type = TileMapNode, objc_selector = "setBlendMode:", objc_name = "setBlendMode")
	TileMapNode_setBlendMode :: proc(self: ^TileMapNode, mode: BlendMode) ---

	@(objc_type = TileMapNode, objc_selector = "anchorPoint", objc_name = "anchorPoint")
	TileMapNode_anchorPoint :: proc(self: ^TileMapNode) -> CG.Point ---

	@(objc_type = TileMapNode, objc_selector = "setAnchorPoint:", objc_name = "setAnchorPoint")
	TileMapNode_setAnchorPoint :: proc(self: ^TileMapNode, anchorPoint: CG.Point) ---

	@(objc_type = TileMapNode, objc_selector = "shader", objc_name = "shader")
	TileMapNode_shader :: proc(self: ^TileMapNode) -> ^Shader ---

	@(objc_type = TileMapNode, objc_selector = "setShader:", objc_name = "setShader")
	TileMapNode_setShader :: proc(self: ^TileMapNode, shader: ^Shader) ---

	@(objc_type = TileMapNode, objc_selector = "lightingBitMask", objc_name = "lightingBitMask")
	TileMapNode_lightingBitMask :: proc(self: ^TileMapNode) -> u32 ---

	@(objc_type = TileMapNode, objc_selector = "setLightingBitMask:", objc_name = "setLightingBitMask")
	TileMapNode_setLightingBitMask :: proc(self: ^TileMapNode, mask: u32) ---

	@(objc_type = TileMapNode, objc_selector = "enableAutomapping", objc_name = "enableAutomapping")
	TileMapNode_enableAutomapping :: proc(self: ^TileMapNode) -> bool ---

	@(objc_type = TileMapNode, objc_selector = "setEnableAutomapping:", objc_name = "setEnableAutomapping")
	TileMapNode_setEnableAutomapping :: proc(self: ^TileMapNode, enable: bool) ---

	@(objc_type = TileMapNode, objc_selector = "fillWithTileGroup:", objc_name = "fillWithTileGroup")
	TileMapNode_fillWithTileGroup :: proc(self: ^TileMapNode, tileGroup: ^TileGroup) ---

	@(objc_type = TileMapNode, objc_selector = "tileDefinitionAtColumn:row:", objc_name = "tileDefinitionAtColumn")
	TileMapNode_tileDefinitionAtColumn :: proc(self: ^TileMapNode, column: NS.UInteger, row: NS.UInteger) -> ^TileDefinition ---

	@(objc_type = TileMapNode, objc_selector = "tileGroupAtColumn:row:", objc_name = "tileGroupAtColumn")
	TileMapNode_tileGroupAtColumn :: proc(self: ^TileMapNode, column: NS.UInteger, row: NS.UInteger) -> ^TileGroup ---

	@(objc_type = TileMapNode, objc_selector = "setTileGroup:forColumn:row:", objc_name = "setTileGroup_forColumn_row")
	TileMapNode_setTileGroup_forColumn_row :: proc(self: ^TileMapNode, tileGroup: ^TileGroup, column: NS.UInteger, row: NS.UInteger) ---

	@(objc_type = TileMapNode, objc_selector = "setTileGroup:andTileDefinition:forColumn:row:", objc_name = "setTileGroup_andTileDefinition_forColumn_row")
	TileMapNode_setTileGroup_andTileDefinition_forColumn_row :: proc(self: ^TileMapNode, tileGroup: ^TileGroup, tileDefinition: ^TileDefinition, column: NS.UInteger, row: NS.UInteger) ---

	@(objc_type = TileMapNode, objc_selector = "tileColumnIndexFromPosition:", objc_name = "tileColumnIndexFromPosition")
	TileMapNode_tileColumnIndexFromPosition :: proc(self: ^TileMapNode, position: CG.Point) -> NS.UInteger ---

	@(objc_type = TileMapNode, objc_selector = "tileRowIndexFromPosition:", objc_name = "tileRowIndexFromPosition")
	TileMapNode_tileRowIndexFromPosition :: proc(self: ^TileMapNode, position: CG.Point) -> NS.UInteger ---

	@(objc_type = TileMapNode, objc_selector = "centerOfTileAtColumn:row:", objc_name = "centerOfTileAtColumn")
	TileMapNode_centerOfTileAtColumn :: proc(self: ^TileMapNode, column: NS.UInteger, row: NS.UInteger) -> CG.Point ---
}

@(objc_type = TileMapNode, objc_name = "tileMapNodeWithTileSet", objc_is_class_method = true)
TileMapNode_tileMapNodeWithTileSet :: proc {
	TileMapNode_tileMapNodeWithTileSet_,
	TileMapNode_tileMapNodeWithTileSet_fillWithTileGroup,
	TileMapNode_tileMapNodeWithTileSet_tileGroupLayout,
}

@(objc_type = TileMapNode, objc_name = "initWithTileSet")
TileMapNode_initWithTileSet :: proc {
	TileMapNode_initWithTileSet_,
	TileMapNode_initWithTileSet_fillWithTileGroup,
	TileMapNode_initWithTileSet_tileGroupLayout,
}

@(objc_type = TileMapNode, objc_name = "setTileGroup")
TileMapNode_setTileGroup :: proc {
	TileMapNode_setTileGroup_forColumn_row,
	TileMapNode_setTileGroup_andTileDefinition_forColumn_row,
}
