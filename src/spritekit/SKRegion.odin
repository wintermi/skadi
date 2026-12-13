#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

@(objc_class = "SKRegion", objc_superclass = NS.Object)
Region :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = Region, objc_selector = "path", objc_name = "path")
	Region_path :: proc(self: ^Region) -> CG.PathRef ---

	@(objc_type = Region, objc_selector = "infiniteRegion", objc_name = "infiniteRegion", objc_is_class_method = true)
	Region_infiniteRegion :: proc() -> instancetype ---

	@(objc_type = Region, objc_selector = "initWithRadius:", objc_name = "initWithRadius")
	Region_initWithRadius :: proc(self: ^Region, radius: f32) -> instancetype ---

	@(objc_type = Region, objc_selector = "initWithSize:", objc_name = "initWithSize")
	Region_initWithSize :: proc(self: ^Region, size: CG.Size) -> instancetype ---

	@(objc_type = Region, objc_selector = "initWithPath:", objc_name = "initWithPath")
	Region_initWithPath :: proc(self: ^Region, path: CG.PathRef) -> instancetype ---

	@(objc_type = Region, objc_selector = "inverseRegion", objc_name = "inverseRegion")
	Region_inverseRegion :: proc(self: ^Region) -> instancetype ---

	@(objc_type = Region, objc_selector = "regionByUnionWithRegion:", objc_name = "regionByUnionWithRegion")
	Region_regionByUnionWithRegion :: proc(self: ^Region, region: ^Region) -> instancetype ---

	@(objc_type = Region, objc_selector = "regionByDifferenceFromRegion:", objc_name = "regionByDifferenceFromRegion")
	Region_regionByDifferenceFromRegion :: proc(self: ^Region, region: ^Region) -> instancetype ---

	@(objc_type = Region, objc_selector = "regionByIntersectionWithRegion:", objc_name = "regionByIntersectionWithRegion")
	Region_regionByIntersectionWithRegion :: proc(self: ^Region, region: ^Region) -> instancetype ---

	@(objc_type = Region, objc_selector = "containsPoint:", objc_name = "containsPoint")
	Region_containsPoint :: proc(self: ^Region, point: CG.Point) -> bool ---
}
