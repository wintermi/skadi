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

// Matches Clang's <simd/simd.h> vector and column-major matrix ABI on ARM64.
vector_float2 :: #simd[2]f32
vector_float3 :: #simd[4]f32
vector_float4 :: #simd[4]f32

matrix_float2x2 :: struct {
	columns: [2]vector_float2,
}

matrix_float3x3 :: struct {
	columns: [3]vector_float3,
}

matrix_float4x4 :: struct {
	columns: [4]vector_float4,
}

simd_quatf :: struct {
	vector: vector_float4,
}

@(export)
foreign import lib "system:SpriteKit.framework"
