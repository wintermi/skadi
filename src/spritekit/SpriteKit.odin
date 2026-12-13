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

@(export)
foreign import lib "system:SpriteKit.framework"
