#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

TileSetType :: enum NS.UInteger {
	Grid            = 0,
	Isometric       = 1,
	HexagonalFlat   = 2,
	HexagonalPointy = 3,
}

TileAdjacencyFlag :: enum NS.UInteger {
	Up         = 0,
	UpperRight = 1,
	Right      = 2,
	LowerRight = 3,
	Down       = 4,
	LowerLeft  = 5,
	Left       = 6,
	UpperLeft  = 7,
}

TileAdjacencyMask :: bit_set[TileAdjacencyFlag;NS.UInteger]

TileAdjacencyMask_All :: TileAdjacencyMask {
	.Up,
	.UpperRight,
	.Right,
	.LowerRight,
	.Down,
	.LowerLeft,
	.Left,
	.UpperLeft,
}

TileAdjacencyMask_UpEdge :: TileAdjacencyMask{.Right, .LowerRight, .Down, .LowerLeft, .Left}
TileAdjacencyMask_RightEdge :: TileAdjacencyMask{.Down, .LowerLeft, .Left, .UpperLeft, .Up}
TileAdjacencyMask_DownEdge :: TileAdjacencyMask{.Up, .UpperRight, .Right, .Left, .UpperLeft}
TileAdjacencyMask_LeftEdge :: TileAdjacencyMask{.Up, .UpperRight, .Right, .LowerRight, .Down}

@(objc_class = "SKTileSet", objc_superclass = NS.Object)
TileSet :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = TileSet, objc_selector = "tileSetWithTileGroups:", objc_name = "tileSetWithTileGroups_", objc_is_class_method = true)
	TileSet_tileSetWithTileGroups_ :: proc(tileGroups: ^NS.Array) -> instancetype ---

	@(objc_type = TileSet, objc_selector = "tileSetWithTileGroups:tileSetType:", objc_name = "tileSetWithTileGroups_tileSetType", objc_is_class_method = true)
	TileSet_tileSetWithTileGroups_tileSetType :: proc(tileGroups: ^NS.Array, tileSetType: TileSetType) -> instancetype ---

	@(objc_type = TileSet, objc_selector = "initWithTileGroups:", objc_name = "initWithTileGroups_")
	TileSet_initWithTileGroups_ :: proc(self: ^TileSet, tileGroups: ^NS.Array) -> instancetype ---

	@(objc_type = TileSet, objc_selector = "initWithTileGroups:tileSetType:", objc_name = "initWithTileGroups_tileSetType")
	TileSet_initWithTileGroups_tileSetType :: proc(self: ^TileSet, tileGroups: ^NS.Array, tileSetType: TileSetType) -> instancetype ---

	@(objc_type = TileSet, objc_selector = "tileSetNamed:", objc_name = "tileSetNamed", objc_is_class_method = true)
	TileSet_tileSetNamed :: proc(name: ^NS.String) -> instancetype ---

	@(objc_type = TileSet, objc_selector = "tileSetFromURL:", objc_name = "tileSetFromURL", objc_is_class_method = true)
	TileSet_tileSetFromURL :: proc(url: ^NS.URL) -> instancetype ---

	@(objc_type = TileSet, objc_selector = "tileGroups", objc_name = "tileGroups")
	TileSet_tileGroups :: proc(self: ^TileSet) -> ^NS.Array ---

	@(objc_type = TileSet, objc_selector = "setTileGroups:", objc_name = "setTileGroups")
	TileSet_setTileGroups :: proc(self: ^TileSet, tileGroups: ^NS.Array) ---

	@(objc_type = TileSet, objc_selector = "name", objc_name = "name")
	TileSet_name :: proc(self: ^TileSet) -> ^NS.String ---

	@(objc_type = TileSet, objc_selector = "setName:", objc_name = "setName")
	TileSet_setName :: proc(self: ^TileSet, name: ^NS.String) ---

	@(objc_type = TileSet, objc_selector = "type", objc_name = "type")
	TileSet_type :: proc(self: ^TileSet) -> TileSetType ---

	@(objc_type = TileSet, objc_selector = "setType:", objc_name = "setType")
	TileSet_setType :: proc(self: ^TileSet, type: TileSetType) ---

	@(objc_type = TileSet, objc_selector = "defaultTileGroup", objc_name = "defaultTileGroup")
	TileSet_defaultTileGroup :: proc(self: ^TileSet) -> ^TileGroup ---

	@(objc_type = TileSet, objc_selector = "setDefaultTileGroup:", objc_name = "setDefaultTileGroup")
	TileSet_setDefaultTileGroup :: proc(self: ^TileSet, group: ^TileGroup) ---

	@(objc_type = TileSet, objc_selector = "defaultTileSize", objc_name = "defaultTileSize")
	TileSet_defaultTileSize :: proc(self: ^TileSet) -> CG.Size ---

	@(objc_type = TileSet, objc_selector = "setDefaultTileSize:", objc_name = "setDefaultTileSize")
	TileSet_setDefaultTileSize :: proc(self: ^TileSet, size: CG.Size) ---
}

@(objc_type = TileSet, objc_name = "tileSetWithTileGroups", objc_is_class_method = true)
TileSet_tileSetWithTileGroups :: proc {
	TileSet_tileSetWithTileGroups_,
	TileSet_tileSetWithTileGroups_tileSetType,
}

@(objc_type = TileSet, objc_name = "initWithTileGroups")
TileSet_initWithTileGroups :: proc {
	TileSet_initWithTileGroups_,
	TileSet_initWithTileGroups_tileSetType,
}

@(objc_class = "SKTileGroup", objc_superclass = NS.Object)
TileGroup :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = TileGroup, objc_selector = "tileGroupWithTileDefinition:", objc_name = "tileGroupWithTileDefinition", objc_is_class_method = true)
	TileGroup_tileGroupWithTileDefinition :: proc(tileDefinition: ^TileDefinition) -> instancetype ---

	@(objc_type = TileGroup, objc_selector = "tileGroupWithRules:", objc_name = "tileGroupWithRules", objc_is_class_method = true)
	TileGroup_tileGroupWithRules :: proc(rules: ^NS.Array) -> instancetype ---

	@(objc_type = TileGroup, objc_selector = "emptyTileGroup", objc_name = "emptyTileGroup", objc_is_class_method = true)
	TileGroup_emptyTileGroup :: proc() -> instancetype ---

	@(objc_type = TileGroup, objc_selector = "initWithTileDefinition:", objc_name = "initWithTileDefinition")
	TileGroup_initWithTileDefinition :: proc(self: ^TileGroup, tileDefinition: ^TileDefinition) -> instancetype ---

	@(objc_type = TileGroup, objc_selector = "initWithRules:", objc_name = "initWithRules")
	TileGroup_initWithRules :: proc(self: ^TileGroup, rules: ^NS.Array) -> instancetype ---

	@(objc_type = TileGroup, objc_selector = "rules", objc_name = "rules")
	TileGroup_rules :: proc(self: ^TileGroup) -> ^NS.Array ---

	@(objc_type = TileGroup, objc_selector = "setRules:", objc_name = "setRules")
	TileGroup_setRules :: proc(self: ^TileGroup, rules: ^NS.Array) ---

	@(objc_type = TileGroup, objc_selector = "name", objc_name = "name")
	TileGroup_name :: proc(self: ^TileGroup) -> ^NS.String ---

	@(objc_type = TileGroup, objc_selector = "setName:", objc_name = "setName")
	TileGroup_setName :: proc(self: ^TileGroup, name: ^NS.String) ---
}

@(objc_class = "SKTileGroupRule", objc_superclass = NS.Object)
TileGroupRule :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = TileGroupRule, objc_selector = "tileGroupRuleWithAdjacency:tileDefinitions:", objc_name = "tileGroupRuleWithAdjacency", objc_is_class_method = true)
	TileGroupRule_tileGroupRuleWithAdjacency :: proc(adjacency: TileAdjacencyMask, tileDefinitions: ^NS.Array) -> instancetype ---

	@(objc_type = TileGroupRule, objc_selector = "initWithAdjacency:tileDefinitions:", objc_name = "initWithAdjacency")
	TileGroupRule_initWithAdjacency :: proc(self: ^TileGroupRule, adjacency: TileAdjacencyMask, tileDefinitions: ^NS.Array) -> instancetype ---

	@(objc_type = TileGroupRule, objc_selector = "adjacency", objc_name = "adjacency")
	TileGroupRule_adjacency :: proc(self: ^TileGroupRule) -> TileAdjacencyMask ---

	@(objc_type = TileGroupRule, objc_selector = "setAdjacency:", objc_name = "setAdjacency")
	TileGroupRule_setAdjacency :: proc(self: ^TileGroupRule, adjacency: TileAdjacencyMask) ---

	@(objc_type = TileGroupRule, objc_selector = "tileDefinitions", objc_name = "tileDefinitions")
	TileGroupRule_tileDefinitions :: proc(self: ^TileGroupRule) -> ^NS.Array ---

	@(objc_type = TileGroupRule, objc_selector = "setTileDefinitions:", objc_name = "setTileDefinitions")
	TileGroupRule_setTileDefinitions :: proc(self: ^TileGroupRule, tileDefinitions: ^NS.Array) ---

	@(objc_type = TileGroupRule, objc_selector = "name", objc_name = "name")
	TileGroupRule_name :: proc(self: ^TileGroupRule) -> ^NS.String ---

	@(objc_type = TileGroupRule, objc_selector = "setName:", objc_name = "setName")
	TileGroupRule_setName :: proc(self: ^TileGroupRule, name: ^NS.String) ---
}
