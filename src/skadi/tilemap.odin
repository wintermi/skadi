#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

import SK "../spritekit"

Tile_Rotation :: SK.TileDefinitionRotation
Tile_Set_Type :: SK.TileSetType
Tile_Adjacency :: SK.TileAdjacencyMask

// ===================================================================
// Tile Definition
// ===================================================================

Tile_Definition :: struct {
	raw: ^SK.TileDefinition,
}

#assert(size_of(Tile_Definition) == size_of(NS.id))

tile_definition_create :: proc(tex: Texture, size: Size = {}) -> (def: Tile_Definition, ok: bool) {
	if tex.raw == nil {
		return {}, false
	}
	raw: ^SK.TileDefinition
	if size.width > 0 && size.height > 0 {
		raw = SK.TileDefinition.alloc()->initWithTexture(tex.raw, size_to_cg(size))
	} else {
		raw = SK.TileDefinition.alloc()->initWithTexture(tex.raw)
	}
	if raw == nil {
		return {}, false
	}
	return Tile_Definition{raw = raw}, true
}

tile_definition_create_animated :: proc(
	textures: []Texture,
	size: Size,
	time_per_frame: f64,
) -> (
	def: Tile_Definition,
	ok: bool,
) {
	if size.width <= 0 || size.height <= 0 || time_per_frame <= 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	arr := textures_to_ns_array(textures)
	if arr == nil {
		return {}, false
	}
	raw := SK.TileDefinition.alloc()->initWithTextures(
		arr,
		size_to_cg(size),
		CG.Float(time_per_frame),
	)
	if raw == nil {
		return {}, false
	}
	return Tile_Definition{raw = raw}, true
}

tile_definition_destroy :: proc(d: ^Tile_Definition) {
	if d != nil && d.raw != nil {
		d.raw->release()
		d.raw = nil
	}
}

tile_definition_name :: proc(d: Tile_Definition, allocator := context.temp_allocator) -> string {
	if d.raw == nil {
		return ""
	}
	return odin_string_from_ns(d.raw->name(), allocator)
}

tile_definition_set_name :: proc(d: Tile_Definition, name: string) {
	if d.raw == nil {
		return
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	d.raw->setName(ns)
}

tile_definition_set_rotation :: proc(d: Tile_Definition, rot: Tile_Rotation) {
	if d.raw == nil {
		return
	}
	d.raw->setRotation(rot)
}

tile_definition_set_flip :: proc(d: Tile_Definition, horizontal, vertical: bool) {
	if d.raw == nil {
		return
	}
	d.raw->setFlipHorizontally(horizontal)
	d.raw->setFlipVertically(vertical)
}

tile_definition_set_weight :: proc(d: Tile_Definition, weight: uint) {
	if d.raw == nil {
		return
	}
	d.raw->setPlacementWeight(NS.UInteger(weight))
}

// ===================================================================
// Tile Rule, Group & Set
// ===================================================================

Tile_Rule :: struct {
	raw: ^SK.TileGroupRule,
}

#assert(size_of(Tile_Rule) == size_of(NS.id))

tile_rule_create :: proc(
	adjacency: Tile_Adjacency,
	defs: []Tile_Definition,
) -> (
	rule: Tile_Rule,
	ok: bool,
) {
	scoped_autoreleasepool()
	arr := tile_defs_to_ns_array(defs)
	if arr == nil {
		return {}, false
	}
	raw := SK.TileGroupRule.alloc()->initWithAdjacency(adjacency, arr)
	if raw == nil {
		return {}, false
	}
	return Tile_Rule{raw = raw}, true
}

tile_rule_destroy :: proc(r: ^Tile_Rule) {
	if r != nil && r.raw != nil {
		r.raw->release()
		r.raw = nil
	}
}

Tile_Group :: struct {
	raw: ^SK.TileGroup,
}

#assert(size_of(Tile_Group) == size_of(NS.id))

tile_group_create :: proc(def: Tile_Definition) -> (group: Tile_Group, ok: bool) {
	if def.raw == nil {
		return {}, false
	}
	raw := SK.TileGroup.alloc()->initWithTileDefinition(def.raw)
	if raw == nil {
		return {}, false
	}
	return Tile_Group{raw = raw}, true
}

tile_group_create_rules :: proc(rules: []Tile_Rule) -> (group: Tile_Group, ok: bool) {
	scoped_autoreleasepool()
	arr := tile_rules_to_ns_array(rules)
	if arr == nil {
		return {}, false
	}
	raw := SK.TileGroup.alloc()->initWithRules(arr)
	if raw == nil {
		return {}, false
	}
	return Tile_Group{raw = raw}, true
}

tile_group_create_empty :: proc() -> Tile_Group {
	scoped_autoreleasepool()
	raw := SK.TileGroup.emptyTileGroup()
	if raw != nil {
		raw->retain()
	}
	return Tile_Group{raw = raw}
}

tile_group_destroy :: proc(g: ^Tile_Group) {
	if g != nil && g.raw != nil {
		g.raw->release()
		g.raw = nil
	}
}

tile_group_name :: proc(g: Tile_Group, allocator := context.temp_allocator) -> string {
	if g.raw == nil {
		return ""
	}
	return odin_string_from_ns(g.raw->name(), allocator)
}

tile_group_set_name :: proc(g: Tile_Group, name: string) {
	if g.raw == nil {
		return
	}
	ns := ns_string_from_odin(name)
	defer ns->release()
	g.raw->setName(ns)
}

Tile_Set :: struct {
	raw: ^SK.TileSet,
}

tile_set_create :: proc(
	groups: []Tile_Group,
	kind: Tile_Set_Type = .Grid,
) -> (
	set: Tile_Set,
	ok: bool,
) {
	scoped_autoreleasepool()
	arr := tile_groups_to_ns_array(groups)
	if arr == nil {
		return {}, false
	}
	raw := SK.TileSet.alloc()->initWithTileGroups(arr, kind)
	if raw == nil {
		return {}, false
	}
	return Tile_Set{raw = raw}, true
}

tile_set_create_named :: proc(name: string) -> (set: Tile_Set, ok: bool) {
	if len(name) == 0 {
		return {}, false
	}
	scoped_autoreleasepool()
	ns := ns_string_from_odin(name)
	defer ns->release()
	raw := SK.TileSet.tileSetNamed(ns)
	if raw == nil {
		return {}, false
	}
	raw->retain()
	return Tile_Set{raw = raw}, true
}

tile_set_destroy :: proc(s: ^Tile_Set) {
	if s != nil && s.raw != nil {
		s.raw->release()
		s.raw = nil
	}
}

// ===================================================================
// Tile Map Node
// ===================================================================

Tile_Map :: struct {
	using node: Node,
}

tile_map_raw :: proc(m: Tile_Map) -> ^SK.TileMapNode {
	return (^SK.TileMapNode)(m.raw)
}

tile_map_create :: proc(
	set: Tile_Set,
	columns, rows: int,
	tile_size: Size,
) -> (
	m: Tile_Map,
	ok: bool,
) {
	if set.raw == nil ||
	   columns <= 0 ||
	   rows <= 0 ||
	   tile_size.width <= 0 ||
	   tile_size.height <= 0 {
		return {}, false
	}
	raw := SK.TileMapNode.alloc()->initWithTileSet(
		set.raw,
		NS.UInteger(columns),
		NS.UInteger(rows),
		size_to_cg(tile_size),
	)
	if raw == nil {
		return {}, false
	}
	return Tile_Map{node = Node{raw = raw}}, true
}

tile_map_columns :: proc(m: Tile_Map) -> int {
	if m.raw == nil {
		return 0
	}
	return int(tile_map_raw(m)->numberOfColumns())
}

tile_map_rows :: proc(m: Tile_Map) -> int {
	if m.raw == nil {
		return 0
	}
	return int(tile_map_raw(m)->numberOfRows())
}

tile_map_tile_size :: proc(m: Tile_Map) -> Size {
	if m.raw == nil {
		return {}
	}
	return cg_to_size(tile_map_raw(m)->tileSize())
}

tile_map_size :: proc(m: Tile_Map) -> Size {
	if m.raw == nil {
		return {}
	}
	return cg_to_size(tile_map_raw(m)->mapSize())
}

tile_map_fill :: proc(m: Tile_Map, group: Tile_Group) {
	if m.raw == nil {
		return
	}
	tile_map_raw(m)->fillWithTileGroup(group.raw)
}

tile_map_set_tile :: proc(m: Tile_Map, col, row: int, group: Tile_Group) {
	if m.raw == nil || col < 0 || row < 0 {
		return
	}
	r := tile_map_raw(m)
	if NS.UInteger(col) >= r->numberOfColumns() || NS.UInteger(row) >= r->numberOfRows() {
		return
	}
	r->setTileGroup(group.raw, NS.UInteger(col), NS.UInteger(row))
}

tile_map_tile_group_at :: proc(m: Tile_Map, col, row: int) -> (group: Tile_Group, ok: bool) {
	if m.raw == nil || col < 0 || row < 0 {
		return {}, false
	}
	r := tile_map_raw(m)
	if NS.UInteger(col) >= r->numberOfColumns() || NS.UInteger(row) >= r->numberOfRows() {
		return {}, false
	}
	raw := r->tileGroupAtColumn(NS.UInteger(col), NS.UInteger(row))
	if raw == nil {
		return {}, false
	}
	return Tile_Group{raw = raw}, true
}

tile_map_tile_def_at :: proc(m: Tile_Map, col, row: int) -> (def: Tile_Definition, ok: bool) {
	if m.raw == nil || col < 0 || row < 0 {
		return {}, false
	}
	r := tile_map_raw(m)
	if NS.UInteger(col) >= r->numberOfColumns() || NS.UInteger(row) >= r->numberOfRows() {
		return {}, false
	}
	raw := r->tileDefinitionAtColumn(NS.UInteger(col), NS.UInteger(row))
	if raw == nil {
		return {}, false
	}
	return Tile_Definition{raw = raw}, true
}

// Converts a position in the tile map's local coordinate space to (col, row).
// Returns ok = false if the position lies outside the tile map bounds.
tile_map_cell_at_position :: proc(m: Tile_Map, pos: Vec2) -> (col, row: int, ok: bool) {
	if m.raw == nil {
		return 0, 0, false
	}
	r := tile_map_raw(m)
	p := vec2_to_cg_point(pos)
	c := r->tileColumnIndexFromPosition(p)
	rw := r->tileRowIndexFromPosition(p)
	if c == NS.UIntegerMax || rw == NS.UIntegerMax {
		return 0, 0, false
	}
	if c >= r->numberOfColumns() || rw >= r->numberOfRows() {
		return 0, 0, false
	}
	return int(c), int(rw), true
}

tile_map_center_of_tile :: proc(m: Tile_Map, col, row: int) -> (pos: Vec2, ok: bool) {
	if m.raw == nil || col < 0 || row < 0 {
		return {}, false
	}
	r := tile_map_raw(m)
	if NS.UInteger(col) >= r->numberOfColumns() || NS.UInteger(row) >= r->numberOfRows() {
		return {}, false
	}
	return cg_point_to_vec2(r->centerOfTileAtColumn(NS.UInteger(col), NS.UInteger(row))), true
}

tile_map_set_automapping :: proc(m: Tile_Map, enabled: bool) {
	if m.raw == nil {
		return
	}
	tile_map_raw(m)->setEnableAutomapping(enabled)
}

tile_map_set_anchor_point :: proc(m: Tile_Map, anchor: Vec2) {
	if m.raw == nil {
		return
	}
	tile_map_raw(m)->setAnchorPoint(vec2_to_cg_point(anchor))
}

tile_map_set_lighting_mask :: proc(m: Tile_Map, mask: u32) {
	if m.raw == nil {
		return
	}
	tile_map_raw(m)->setLightingBitMask(mask)
}

tile_map_set_shader :: proc(m: Tile_Map, sh: Shader) {
	if m.raw == nil {
		return
	}
	tile_map_raw(m)->setShader(sh.raw)
}

@(private = "file")
tile_defs_to_ns_array :: proc(defs: []Tile_Definition) -> ^NS.Array {
	if len(defs) == 0 {
		return nil
	}
	has_nil := false
	for d in defs {
		if d.raw == nil {
			has_nil = true
			break
		}
	}
	if !has_nil {
		return NS.Array.arrayWithObjects((^NS.id)(raw_data(defs)), NS.UInteger(len(defs)))
	}
	filtered := make([dynamic]NS.id, 0, len(defs), context.temp_allocator)
	for d in defs {
		if d.raw != nil {
			append(&filtered, (NS.id)(d.raw))
		}
	}
	if len(filtered) == 0 {
		return nil
	}
	return NS.Array.arrayWithObjects(raw_data(filtered), NS.UInteger(len(filtered)))
}

@(private = "file")
tile_rules_to_ns_array :: proc(rules: []Tile_Rule) -> ^NS.Array {
	if len(rules) == 0 {
		return nil
	}
	has_nil := false
	for r in rules {
		if r.raw == nil {
			has_nil = true
			break
		}
	}
	if !has_nil {
		return NS.Array.arrayWithObjects((^NS.id)(raw_data(rules)), NS.UInteger(len(rules)))
	}
	filtered := make([dynamic]NS.id, 0, len(rules), context.temp_allocator)
	for r in rules {
		if r.raw != nil {
			append(&filtered, (NS.id)(r.raw))
		}
	}
	if len(filtered) == 0 {
		return nil
	}
	return NS.Array.arrayWithObjects(raw_data(filtered), NS.UInteger(len(filtered)))
}

@(private = "file")
tile_groups_to_ns_array :: proc(groups: []Tile_Group) -> ^NS.Array {
	if len(groups) == 0 {
		return nil
	}
	has_nil := false
	for g in groups {
		if g.raw == nil {
			has_nil = true
			break
		}
	}
	if !has_nil {
		return NS.Array.arrayWithObjects((^NS.id)(raw_data(groups)), NS.UInteger(len(groups)))
	}
	filtered := make([dynamic]NS.id, 0, len(groups), context.temp_allocator)
	for g in groups {
		if g.raw != nil {
			append(&filtered, (NS.id)(g.raw))
		}
	}
	if len(filtered) == 0 {
		return nil
	}
	return NS.Array.arrayWithObjects(raw_data(filtered), NS.UInteger(len(filtered)))
}
