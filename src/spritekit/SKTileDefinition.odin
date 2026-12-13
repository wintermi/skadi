#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import CG "core:sys/darwin/CoreGraphics"
import NS "vendor:darwin/AppKit"

TileDefinitionRotation :: enum NS.UInteger {
	Rotation0   = 0,
	Rotation90  = 1,
	Rotation180 = 2,
	Rotation270 = 3,
}

@(objc_class = "SKTileDefinition", objc_superclass = NS.Object)
TileDefinition :: struct {
	using _: NS.Object,
	using _: NS.Copying,
	using _: NS.SecureCoding,
}

@(default_calling_convention = "c")
foreign lib {
	@(objc_type = TileDefinition, objc_selector = "tileDefinitionWithTexture:", objc_name = "tileDefinitionWithTexture_", objc_is_class_method = true)
	TileDefinition_tileDefinitionWithTexture_ :: proc(texture: ^Texture) -> instancetype ---

	@(objc_type = TileDefinition, objc_selector = "tileDefinitionWithTexture:size:", objc_name = "tileDefinitionWithTexture_size", objc_is_class_method = true)
	TileDefinition_tileDefinitionWithTexture_size :: proc(texture: ^Texture, size: CG.Size) -> instancetype ---

	@(objc_type = TileDefinition, objc_selector = "tileDefinitionWithTexture:normalTexture:size:", objc_name = "tileDefinitionWithTexture_normalTexture_size", objc_is_class_method = true)
	TileDefinition_tileDefinitionWithTexture_normalTexture_size :: proc(texture: ^Texture, normalTexture: ^Texture, size: CG.Size) -> instancetype ---

	@(objc_type = TileDefinition, objc_selector = "tileDefinitionWithTextures:size:timePerFrame:", objc_name = "tileDefinitionWithTextures_size_timePerFrame", objc_is_class_method = true)
	TileDefinition_tileDefinitionWithTextures_size_timePerFrame :: proc(textures: ^NS.Array, size: CG.Size, timePerFrame: CG.Float) -> instancetype ---

	@(objc_type = TileDefinition, objc_selector = "tileDefinitionWithTextures:normalTextures:size:timePerFrame:", objc_name = "tileDefinitionWithTextures_normalTextures_size_timePerFrame", objc_is_class_method = true)
	TileDefinition_tileDefinitionWithTextures_normalTextures_size_timePerFrame :: proc(textures: ^NS.Array, normalTextures: ^NS.Array, size: CG.Size, timePerFrame: CG.Float) -> instancetype ---

	@(objc_type = TileDefinition, objc_selector = "initWithTexture:", objc_name = "initWithTexture_")
	TileDefinition_initWithTexture_ :: proc(self: ^TileDefinition, texture: ^Texture) -> instancetype ---

	@(objc_type = TileDefinition, objc_selector = "initWithTexture:size:", objc_name = "initWithTexture_size")
	TileDefinition_initWithTexture_size :: proc(self: ^TileDefinition, texture: ^Texture, size: CG.Size) -> instancetype ---

	@(objc_type = TileDefinition, objc_selector = "initWithTexture:normalTexture:size:", objc_name = "initWithTexture_normalTexture_size")
	TileDefinition_initWithTexture_normalTexture_size :: proc(self: ^TileDefinition, texture: ^Texture, normalTexture: ^Texture, size: CG.Size) -> instancetype ---

	@(objc_type = TileDefinition, objc_selector = "initWithTextures:size:timePerFrame:", objc_name = "initWithTextures_size_timePerFrame")
	TileDefinition_initWithTextures_size_timePerFrame :: proc(self: ^TileDefinition, textures: ^NS.Array, size: CG.Size, timePerFrame: CG.Float) -> instancetype ---

	@(objc_type = TileDefinition, objc_selector = "initWithTextures:normalTextures:size:timePerFrame:", objc_name = "initWithTextures_normalTextures_size_timePerFrame")
	TileDefinition_initWithTextures_normalTextures_size_timePerFrame :: proc(self: ^TileDefinition, textures: ^NS.Array, normalTextures: ^NS.Array, size: CG.Size, timePerFrame: CG.Float) -> instancetype ---

	@(objc_type = TileDefinition, objc_selector = "textures", objc_name = "textures")
	TileDefinition_textures :: proc(self: ^TileDefinition) -> ^NS.Array ---

	@(objc_type = TileDefinition, objc_selector = "setTextures:", objc_name = "setTextures")
	TileDefinition_setTextures :: proc(self: ^TileDefinition, textures: ^NS.Array) ---

	@(objc_type = TileDefinition, objc_selector = "normalTextures", objc_name = "normalTextures")
	TileDefinition_normalTextures :: proc(self: ^TileDefinition) -> ^NS.Array ---

	@(objc_type = TileDefinition, objc_selector = "setNormalTextures:", objc_name = "setNormalTextures")
	TileDefinition_setNormalTextures :: proc(self: ^TileDefinition, normalTextures: ^NS.Array) ---

	@(objc_type = TileDefinition, objc_selector = "userData", objc_name = "userData")
	TileDefinition_userData :: proc(self: ^TileDefinition) -> ^NS.MutableDictionary ---

	@(objc_type = TileDefinition, objc_selector = "setUserData:", objc_name = "setUserData")
	TileDefinition_setUserData :: proc(self: ^TileDefinition, userData: ^NS.MutableDictionary) ---

	@(objc_type = TileDefinition, objc_selector = "name", objc_name = "name")
	TileDefinition_name :: proc(self: ^TileDefinition) -> ^NS.String ---

	@(objc_type = TileDefinition, objc_selector = "setName:", objc_name = "setName")
	TileDefinition_setName :: proc(self: ^TileDefinition, name: ^NS.String) ---

	@(objc_type = TileDefinition, objc_selector = "size", objc_name = "size")
	TileDefinition_size :: proc(self: ^TileDefinition) -> CG.Size ---

	@(objc_type = TileDefinition, objc_selector = "setSize:", objc_name = "setSize")
	TileDefinition_setSize :: proc(self: ^TileDefinition, size: CG.Size) ---

	@(objc_type = TileDefinition, objc_selector = "timePerFrame", objc_name = "timePerFrame")
	TileDefinition_timePerFrame :: proc(self: ^TileDefinition) -> CG.Float ---

	@(objc_type = TileDefinition, objc_selector = "setTimePerFrame:", objc_name = "setTimePerFrame")
	TileDefinition_setTimePerFrame :: proc(self: ^TileDefinition, timePerFrame: CG.Float) ---

	@(objc_type = TileDefinition, objc_selector = "placementWeight", objc_name = "placementWeight")
	TileDefinition_placementWeight :: proc(self: ^TileDefinition) -> NS.UInteger ---

	@(objc_type = TileDefinition, objc_selector = "setPlacementWeight:", objc_name = "setPlacementWeight")
	TileDefinition_setPlacementWeight :: proc(self: ^TileDefinition, weight: NS.UInteger) ---

	@(objc_type = TileDefinition, objc_selector = "rotation", objc_name = "rotation")
	TileDefinition_rotation :: proc(self: ^TileDefinition) -> TileDefinitionRotation ---

	@(objc_type = TileDefinition, objc_selector = "setRotation:", objc_name = "setRotation")
	TileDefinition_setRotation :: proc(self: ^TileDefinition, rotation: TileDefinitionRotation) ---

	@(objc_type = TileDefinition, objc_selector = "flipVertically", objc_name = "flipVertically")
	TileDefinition_flipVertically :: proc(self: ^TileDefinition) -> bool ---

	@(objc_type = TileDefinition, objc_selector = "setFlipVertically:", objc_name = "setFlipVertically")
	TileDefinition_setFlipVertically :: proc(self: ^TileDefinition, flip: bool) ---

	@(objc_type = TileDefinition, objc_selector = "flipHorizontally", objc_name = "flipHorizontally")
	TileDefinition_flipHorizontally :: proc(self: ^TileDefinition) -> bool ---

	@(objc_type = TileDefinition, objc_selector = "setFlipHorizontally:", objc_name = "setFlipHorizontally")
	TileDefinition_setFlipHorizontally :: proc(self: ^TileDefinition, flip: bool) ---
}

@(objc_type = TileDefinition, objc_name = "tileDefinitionWithTexture", objc_is_class_method = true)
TileDefinition_tileDefinitionWithTexture :: proc {
	TileDefinition_tileDefinitionWithTexture_,
	TileDefinition_tileDefinitionWithTexture_size,
	TileDefinition_tileDefinitionWithTexture_normalTexture_size,
}

@(objc_type = TileDefinition, objc_name = "tileDefinitionWithTextures", objc_is_class_method = true)
TileDefinition_tileDefinitionWithTextures :: proc {
	TileDefinition_tileDefinitionWithTextures_size_timePerFrame,
	TileDefinition_tileDefinitionWithTextures_normalTextures_size_timePerFrame,
}

@(objc_type = TileDefinition, objc_name = "initWithTexture")
TileDefinition_initWithTexture :: proc {
	TileDefinition_initWithTexture_,
	TileDefinition_initWithTexture_size,
	TileDefinition_initWithTexture_normalTexture_size,
}

@(objc_type = TileDefinition, objc_name = "initWithTextures")
TileDefinition_initWithTextures :: proc {
	TileDefinition_initWithTextures_size_timePerFrame,
	TileDefinition_initWithTextures_normalTextures_size_timePerFrame,
}
