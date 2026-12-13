#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import "base:intrinsics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKWarpable")
Warpable :: struct {
	using _: intrinsics.objc_object,
	using _: NS.ObjectProtocol,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Warpable, objc_selector = "warpGeometry", objc_name = "warpGeometry")
	Warpable_warpGeometry :: proc(self: ^Warpable) -> ^WarpGeometry ---

	@(objc_type = Warpable, objc_selector = "setWarpGeometry:", objc_name = "setWarpGeometry")
	Warpable_setWarpGeometry :: proc(self: ^Warpable, warpGeometry: ^WarpGeometry) ---

	@(objc_type = Warpable, objc_selector = "subdivisionLevels", objc_name = "subdivisionLevels")
	Warpable_subdivisionLevels :: proc(self: ^Warpable) -> NS.Integer ---

	@(objc_type = Warpable, objc_selector = "setSubdivisionLevels:", objc_name = "setSubdivisionLevels")
	Warpable_setSubdivisionLevels :: proc(self: ^Warpable, subdivisionLevels: NS.Integer) ---
}

@(objc_class = "SKWarpGeometry", objc_superclass = NS.Object)
WarpGeometry :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(objc_class = "SKWarpGeometryGrid", objc_superclass = WarpGeometry)
WarpGeometryGrid :: struct {
	using _: WarpGeometry,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = WarpGeometryGrid, objc_selector = "grid", objc_name = "grid", objc_is_class_method = true)
	WarpGeometryGrid_grid :: proc() -> instancetype ---

	@(objc_type = WarpGeometryGrid, objc_selector = "gridWithColumns:rows:", objc_name = "gridWithColumns_rows", objc_is_class_method = true)
	WarpGeometryGrid_gridWithColumns_rows :: proc(cols: NS.Integer, rows: NS.Integer) -> instancetype ---

	@(objc_type = WarpGeometryGrid, objc_selector = "gridWithColumns:rows:sourcePositions:destPositions:", objc_name = "gridWithColumns_rows_sourcePositions_destPositions", objc_is_class_method = true)
	WarpGeometryGrid_gridWithColumns_rows_sourcePositions_destPositions :: proc(cols: NS.Integer, rows: NS.Integer, sourcePositions: [^]vector_float2, destPositions: [^]vector_float2) -> instancetype ---

	@(objc_type = WarpGeometryGrid, objc_selector = "initWithColumns:rows:sourcePositions:destPositions:", objc_name = "initWithColumns")
	WarpGeometryGrid_initWithColumns :: proc(self: ^WarpGeometryGrid, cols: NS.Integer, rows: NS.Integer, sourcePositions: [^]vector_float2, destPositions: [^]vector_float2) -> instancetype ---

	@(objc_type = WarpGeometryGrid, objc_selector = "numberOfColumns", objc_name = "numberOfColumns")
	WarpGeometryGrid_numberOfColumns :: proc(self: ^WarpGeometryGrid) -> NS.Integer ---

	@(objc_type = WarpGeometryGrid, objc_selector = "numberOfRows", objc_name = "numberOfRows")
	WarpGeometryGrid_numberOfRows :: proc(self: ^WarpGeometryGrid) -> NS.Integer ---

	@(objc_type = WarpGeometryGrid, objc_selector = "vertexCount", objc_name = "vertexCount")
	WarpGeometryGrid_vertexCount :: proc(self: ^WarpGeometryGrid) -> NS.Integer ---

	@(objc_type = WarpGeometryGrid, objc_selector = "sourcePositionAtIndex:", objc_name = "sourcePositionAtIndex")
	WarpGeometryGrid_sourcePositionAtIndex :: proc(self: ^WarpGeometryGrid, index: NS.Integer) -> vector_float2 ---

	@(objc_type = WarpGeometryGrid, objc_selector = "destPositionAtIndex:", objc_name = "destPositionAtIndex")
	WarpGeometryGrid_destPositionAtIndex :: proc(self: ^WarpGeometryGrid, index: NS.Integer) -> vector_float2 ---

	@(objc_type = WarpGeometryGrid, objc_selector = "gridByReplacingSourcePositions:", objc_name = "gridByReplacingSourcePositions")
	WarpGeometryGrid_gridByReplacingSourcePositions :: proc(self: ^WarpGeometryGrid, sourcePositions: [^]vector_float2) -> instancetype ---

	@(objc_type = WarpGeometryGrid, objc_selector = "gridByReplacingDestPositions:", objc_name = "gridByReplacingDestPositions")
	WarpGeometryGrid_gridByReplacingDestPositions :: proc(self: ^WarpGeometryGrid, destPositions: [^]vector_float2) -> instancetype ---
}

@(objc_type = WarpGeometryGrid, objc_name = "gridWithColumns", objc_is_class_method = true)
WarpGeometryGrid_gridWithColumns :: proc {
	WarpGeometryGrid_gridWithColumns_rows,
	WarpGeometryGrid_gridWithColumns_rows_sourcePositions_destPositions,
}
