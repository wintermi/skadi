#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "core:simd"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Warp_Grid :: struct {
	raw: ^SK.WarpGeometryGrid,
}

#assert(size_of([2]f32) == size_of(SK.vector_float2))

warp_grid_create :: proc(cols, rows: int) -> (grid: Warp_Grid, ok: bool) {
	if cols <= 0 || rows <= 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := SK.WarpGeometryGrid.gridWithColumns(NS.Integer(cols), NS.Integer(rows))
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Warp_Grid{raw = raw}, true
}

// Creates a cols x rows warp grid with explicit source and/or destination vertex positions.
// Each non-empty slice must contain at least (cols + 1) * (rows + 1) positions.
warp_grid_create_positions :: proc(
	cols, rows: int,
	source: [][2]f32,
	dest: [][2]f32,
) -> (
	grid: Warp_Grid,
	ok: bool,
) {
	if cols <= 0 || rows <= 0 || cols == max(int) || rows == max(int) {
		return {}, false
	}
	if cols + 1 > max(int) / (rows + 1) {
		return {}, false
	}
	needed := (cols + 1) * (rows + 1)
	if len(source) > 0 && len(source) < needed {
		return {}, false
	}
	if len(dest) > 0 && len(dest) < needed {
		return {}, false
	}

	src_ptr: [^]SK.vector_float2 =
		([^]SK.vector_float2)(raw_data(source)) if len(source) > 0 else nil
	dst_ptr: [^]SK.vector_float2 = ([^]SK.vector_float2)(raw_data(dest)) if len(dest) > 0 else nil

	raw := SK.WarpGeometryGrid.alloc()->initWithColumns(
		NS.Integer(cols),
		NS.Integer(rows),
		src_ptr,
		dst_ptr,
	)
	if raw == nil {
		return {}, false
	}
	return Warp_Grid{raw = raw}, true
}

warp_grid_replacing_dest :: proc(grid: Warp_Grid, dest: [][2]f32) -> (out: Warp_Grid, ok: bool) {
	if grid.raw == nil {
		return {}, false
	}
	needed := int(grid.raw->vertexCount())
	if len(dest) < needed {
		return {}, false
	}
	scoped_autoreleasepool()
	raw := grid.raw->gridByReplacingDestPositions(([^]SK.vector_float2)(raw_data(dest)))
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Warp_Grid{raw = raw}, true
}

warp_grid_retain :: proc(g: Warp_Grid) -> Warp_Grid {
	if g.raw != nil {
		g.raw->retain()
	}
	return g
}

warp_grid_destroy :: proc(g: ^Warp_Grid) {
	if g != nil && g.raw != nil {
		g.raw->release()
		g.raw = nil
	}
}

warp_grid_columns :: proc(g: Warp_Grid) -> int {
	if g.raw == nil {
		return 0
	}
	return int(g.raw->numberOfColumns())
}

warp_grid_rows :: proc(g: Warp_Grid) -> int {
	if g.raw == nil {
		return 0
	}
	return int(g.raw->numberOfRows())
}

warp_grid_vertex_count :: proc(g: Warp_Grid) -> int {
	if g.raw == nil {
		return 0
	}
	return int(g.raw->vertexCount())
}

warp_grid_source_at :: proc(g: Warp_Grid, index: int) -> (pos: [2]f32, ok: bool) {
	if g.raw == nil || index < 0 || index >= int(g.raw->vertexCount()) {
		return {}, false
	}
	v := g.raw->sourcePositionAtIndex(NS.Integer(index))
	return [2]f32{simd.extract(v, 0), simd.extract(v, 1)}, true
}

warp_grid_dest_at :: proc(g: Warp_Grid, index: int) -> (pos: [2]f32, ok: bool) {
	if g.raw == nil || index < 0 || index >= int(g.raw->vertexCount()) {
		return {}, false
	}
	v := g.raw->destPositionAtIndex(NS.Integer(index))
	return [2]f32{simd.extract(v, 0), simd.extract(v, 1)}, true
}
