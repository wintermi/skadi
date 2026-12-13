#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package spritekit

import "base:intrinsics"
import NS "vendor:darwin/AppKit"

id :: ^intrinsics.objc_object
SEL :: ^intrinsics.objc_selector
Class :: ^intrinsics.objc_class
IMP :: rawptr
Protocol :: distinct id
instancetype :: intrinsics.objc_instancetype

// On macOS, SKColor is NSColor.
Color :: NS.Color

// Matches Clang's `vector_float3` (__ext_vector_type__(3)): 16-byte SIMD vector on ARM64.
vector_float3 :: #simd[4]f32

@(export)
foreign import lib "system:SpriteKit.framework"
