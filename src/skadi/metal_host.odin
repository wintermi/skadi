#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import "base:runtime"
import "core:log"
import "core:sync"
import CG "core:sys/darwin/CoreGraphics"
import ObjC "core:sys/darwin/ObjectiveC"
import "core:time"
import NS "vendor:darwin/AppKit"
import MTL "vendor:darwin/Metal"
import MTK "vendor:darwin/MetalKit"

import SK "../spritekit"

// Selects the rendering backend hosted inside App's window:
// - SpriteKit_View: native SKView supporting SKTransition and SKView debug HUD flags (shows_fps, etc.).
// - Metal_Pipeline: MTKView + SKRenderer enabling HDR Post_Pipeline and Overlay callbacks;
//   SKTransition and SKView-only HUD flags are unsupported (falls back to SpriteKit_View on init failure).
Render_Backend :: enum {
	SpriteKit_View,
	Metal_Pipeline,
}

// Hosts an MTKView + SKRenderer + HDR Post_Pipeline + batched Overlay inside an App window.
Metal_Host :: struct {
	device:                 ^MTL.Device,
	queue:                  ^MTL.CommandQueue,
	mtk_view:               ^MTK.View,
	delegate:               ^MTK.ViewDelegate,
	renderer:               Renderer,
	post:                   ^Post_Pipeline,
	overlay:                ^Overlay,
	post_overlay:           ^Overlay,
	scene:                  Scene,
	app:                    ^App,
	on_render_overlay:      proc(app: ^App, overlay: ^Overlay),
	on_render_post_overlay: proc(app: ^App, overlay: ^Overlay),
	start_tick:             time.Tick,
	last_frame_time:        f64,
	has_frame_time:         bool,
	avg_frame_time:         f64,
	fps:                    f64,
	allocator:              runtime.Allocator,
}

metal_host_create :: proc(
	frame: Rect,
	preferred_fps: int,
	ignores_sibling_order: bool,
	shows_physics: bool,
	allocator := context.allocator,
) -> (
	host: ^Metal_Host,
	ok: bool,
) {
	scoped_autoreleasepool()

	device := MTL.CreateSystemDefaultDevice()
	if device == nil {
		return nil, false
	}

	queue := device->newCommandQueue()
	if queue == nil {
		device->release()
		return nil, false
	}

	renderer, ren_ok := renderer_create(device)
	if !ren_ok {
		queue->release()
		device->release()
		return nil, false
	}
	renderer_set_ignores_sibling_order(renderer, ignores_sibling_order)
	renderer_set_shows_physics(renderer, shows_physics)

	post, post_ok := post_pipeline_create(device, .BGRA8Unorm, allocator)
	if !post_ok {
		renderer_destroy(&renderer)
		queue->release()
		device->release()
		return nil, false
	}

	overlay, ov_ok := overlay_create(device, .RGBA16Float, 16384, allocator)
	if !ov_ok {
		post_pipeline_destroy(&post)
		renderer_destroy(&renderer)
		queue->release()
		device->release()
		return nil, false
	}

	post_overlay, pov_ok := overlay_create(device, .BGRA8Unorm, 8192, allocator)
	if !pov_ok {
		overlay_destroy(&overlay)
		post_pipeline_destroy(&post)
		renderer_destroy(&renderer)
		queue->release()
		device->release()
		return nil, false
	}

	view_cls := metal_input_view_class()
	raw_view := intrinsics.objc_send(^MTK.View, (^NS.Object)(view_cls), "alloc")
	mtk_view := raw_view->initWithFrame(rect_to_cg(frame), device)
	if mtk_view == nil {
		overlay_destroy(&post_overlay)
		overlay_destroy(&overlay)
		post_pipeline_destroy(&post)
		renderer_destroy(&renderer)
		queue->release()
		device->release()
		return nil, false
	}

	mtk_view->setColorPixelFormat(.BGRA8Unorm)
	mtk_view->setClearColor(MTL.ClearColor{0, 0, 0, 1})
	mtk_view->setEnableSetNeedsDisplay(false)
	mtk_view->setPaused(false)
	if preferred_fps > 0 {
		mtk_view->setPreferredFramesPerSecond(NS.Integer(preferred_fps))
	}

	h := new(Metal_Host, allocator)
	h.device = device
	h.queue = queue
	h.mtk_view = mtk_view
	h.renderer = renderer
	h.post = post
	h.overlay = overlay
	h.post_overlay = post_overlay
	h.start_tick = time.tick_now()
	h.allocator = allocator

	// Associate Metal_Host pointer with the view so NSResponder events route to the active Scene.
	box := (^NS.Object)(ObjC.class_createInstance(metal_view_box_class(), size_of(^Metal_Host)))
	(^^Metal_Host)(ObjC.object_getIndexedIvars(box))^ = h
	ObjC.objc_setAssociatedObject(mtk_view, &metal_view_host_key, box, .Retain)
	box->release()

	del := (^MTK.ViewDelegate)(
		ObjC.class_createInstance(metal_delegate_class(), size_of(Metal_Delegate_Ivars)),
	)
	ivars := (^Metal_Delegate_Ivars)(ObjC.object_getIndexedIvars(del))
	ivars.host = h
	ivars.ctx = callback_context_capture(context)
	h.delegate = del
	mtk_view->setDelegate(del)

	return h, true
}

metal_host_destroy :: proc(host_ptr: ^^Metal_Host) {
	if host_ptr == nil || host_ptr^ == nil {
		return
	}
	h := host_ptr^
	host_ptr^ = nil

	if h.mtk_view != nil {
		h.mtk_view->setPaused(true)
		h.mtk_view->setDelegate(nil)
		ObjC.objc_setAssociatedObject(h.mtk_view, &metal_view_host_key, nil, .Assign)
		h.mtk_view->release()
		h.mtk_view = nil
	}
	if h.delegate != nil {
		// Clear the back-pointer before releasing so any late display-link draw safely no-ops.
		ivars := (^Metal_Delegate_Ivars)(ObjC.object_getIndexedIvars(h.delegate))
		ivars.host = nil
		h.delegate->release()
		h.delegate = nil
	}
	scene_destroy(&h.scene)
	overlay_destroy(&h.post_overlay)
	overlay_destroy(&h.overlay)
	post_pipeline_destroy(&h.post)
	renderer_destroy(&h.renderer)
	if h.queue != nil {
		h.queue->release()
		h.queue = nil
	}
	if h.device != nil {
		h.device->release()
		h.device = nil
	}
	free(h, h.allocator)
}

metal_host_present_scene :: proc(h: ^Metal_Host, s: Scene) {
	if h == nil {
		return
	}
	if s.raw != nil {
		node_retain(s)
	}
	scene_destroy(&h.scene)
	h.scene = s
	renderer_set_scene(h.renderer, s)
}

// Encodes the scene, pre-post overlay, HDR post-processing pipeline, and post-overlay onto
// `cmd_buf`. Returns false if a required pass (scene render pass or post composite) failed so
// the caller avoids presenting an unrendered drawable.
@(private)
metal_host_encode_frame :: proc(
	h: ^Metal_Host,
	cmd_buf: ^MTL.CommandBuffer,
	out_pass: ^MTL.RenderPassDescriptor,
	dw, dh: int,
) -> bool {
	if h == nil || cmd_buf == nil || out_pass == nil || h.scene.raw == nil || dw <= 0 || dh <= 0 {
		return false
	}

	// Retain the scene and camera rendered this frame so mid-frame scene/camera swaps inside
	// on_render_overlay cannot free the camera or misalign the post-composite overlay.
	frame_scene := Scene {
		node = node_retain(h.scene),
	}
	defer scene_destroy(&frame_scene)

	bg := scene_background_color(frame_scene)
	scene_pass := post_pipeline_scene_render_pass(h.post, bg)
	if scene_pass == nil {
		log.warn("skadi: Metal_Host scene render pass unavailable; skipping present")
		return false
	}

	renderer_render(h.renderer, Rect{0, 0, f64(dw), f64(dh)}, cmd_buf, scene_pass)

	frame_cam, has_cam := scene_camera(frame_scene)
	if has_cam {
		node_retain(frame_cam)
	}
	defer if has_cam {
		node_destroy(&frame_cam)
	}
	vp_size := Size{f64(dw), f64(dh)}

	if h.on_render_overlay != nil && h.app != nil {
		if !overlay_begin_camera(h.overlay, frame_cam, frame_scene, vp_size) {
			overlay_begin(h.overlay, vp_size)
		}
		h.on_render_overlay(h.app, h.overlay)
		if !overlay_encode(h.overlay, cmd_buf, post_pipeline_scene_texture(h.post)) {
			log.warn("skadi: pre-post overlay_encode failed")
		}
	}

	if !post_pipeline_execute(h.post, cmd_buf, out_pass) {
		log.warn("skadi: post_pipeline_execute failed; skipping drawable presentation")
		return false
	}

	if h.on_render_post_overlay != nil && h.app != nil {
		if out_tex := out_pass->colorAttachments()->objectAtIndexedSubscript(0)->texture();
		   out_tex != nil {
			if !overlay_begin_camera(h.post_overlay, frame_cam, frame_scene, vp_size) {
				overlay_begin(h.post_overlay, vp_size)
			}
			h.on_render_post_overlay(h.app, h.post_overlay)
			if !overlay_encode(h.post_overlay, cmd_buf, out_tex) {
				log.warn("skadi: post-composite overlay_encode failed")
			}
		}
	}

	return true
}

@(private)
metal_host_record_frame_dt :: proc(h: ^Metal_Host, dt: f64) {
	if h == nil || dt <= 1e-6 || dt >= 1.0 {
		return
	}
	h.avg_frame_time = dt if h.avg_frame_time <= 0 else (h.avg_frame_time * 0.9 + dt * 0.1)
	h.fps = 1.0 / h.avg_frame_time
}

@(private = "file")
metal_host_render_frame :: proc(h: ^Metal_Host, view: ^MTK.View) {
	if h == nil || view == nil || h.scene.raw == nil {
		return
	}
	scoped_autoreleasepool()

	drawable := view->currentDrawable()
	out_pass := view->currentRenderPassDescriptor()
	if drawable == nil || out_pass == nil {
		return
	}

	dsize := view->drawableSize()
	dw := int(dsize.width)
	dh := int(dsize.height)
	if dw <= 0 || dh <= 0 {
		return
	}
	if !post_pipeline_resize(h.post, dw, dh) {
		return
	}

	now := time.duration_seconds(time.tick_since(h.start_tick))
	if h.has_frame_time {
		metal_host_record_frame_dt(h, now - h.last_frame_time)
	}
	h.last_frame_time = now
	h.has_frame_time = true
	renderer_update(h.renderer, now)

	cmd_buf := h.queue->commandBuffer()
	if cmd_buf == nil {
		return
	}

	if metal_host_encode_frame(h, cmd_buf, out_pass, dw, dh) {
		cmd_buf->presentDrawable((^MTL.Drawable)(drawable))
	}
	cmd_buf->commit()
}

// ===================================================================
// Internal MTKViewDelegate & Input-Forwarding MTKView Subclass
// ===================================================================

@(private = "file")
Metal_Delegate_Ivars :: struct {
	host: ^Metal_Host,
	ctx:  Callback_Context,
}

@(private = "file")
metal_view_host_key: u8

@(private = "file")
metal_class_mutex: sync.Mutex

@(private = "file")
metal_view_box_class :: proc "c" () -> ObjC.Class {
	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&metal_class_mutex)
	defer sync.mutex_unlock(&metal_class_mutex)

	cls := ObjC.objc_lookUpClass("SkadiMetalViewHostBox")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiMetalViewHostBox",
			0,
		)
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}

@(private = "file")
metal_delegate_class :: proc "c" () -> ObjC.Class {
	draw_in_view :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, view: ^MTK.View) {
		ivars := (^Metal_Delegate_Ivars)(ObjC.object_getIndexedIvars(self))
		if ivars.host == nil {
			return
		}
		context = callback_context_resolve(ivars.ctx)
		metal_host_render_frame(ivars.host, view)
	}
	drawable_resized :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, view: ^MTK.View, size: CG.Size) {
		_ = self
		_ = cmd
		_ = view
		_ = size
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&metal_class_mutex)
	defer sync.mutex_unlock(&metal_class_mutex)

	cls := ObjC.objc_lookUpClass("SkadiMetalViewDelegate")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("NSObject"),
			"SkadiMetalViewDelegate",
			0,
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("drawInMTKView:"),
			auto_cast draw_in_view,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("mtkView:drawableSizeWillChange:"),
			auto_cast drawable_resized,
			"v@:@{CGSize=dd}",
		)
		if protocol := ObjC.objc_getProtocol("MTKViewDelegate"); protocol != nil {
			ObjC.class_addProtocol(cls, protocol)
		}
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}

@(private = "file")
metal_view_active_scene :: proc "c" (view: ObjC.id) -> ^SK.Scene {
	box := ObjC.objc_getAssociatedObject(view, &metal_view_host_key)
	if box == nil {
		return nil
	}
	h := (^^Metal_Host)(ObjC.object_getIndexedIvars(box))^
	if h == nil || h.scene.raw == nil {
		return nil
	}
	return (^SK.Scene)(h.scene.raw)
}

@(private = "file")
metal_input_view_class :: proc "c" () -> ObjC.Class {
	accepts_first :: proc "c" (self: ObjC.id, cmd: ObjC.SEL) -> bool {
		return true
	}
	fwd_key_down :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.keyDown != nil {
				h.keyDown(h, sc, event)
			}
		}
	}
	fwd_key_up :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.keyUp != nil {
				h.keyUp(h, sc, event)
			}
		}
	}
	fwd_flags :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.flagsChanged != nil {
				h.flagsChanged(h, sc, event)
			}
		}
	}
	fwd_mouse_down :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.mouseDown != nil {
				h.mouseDown(h, sc, event)
			}
		}
	}
	fwd_mouse_up :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.mouseUp != nil {
				h.mouseUp(h, sc, event)
			}
		}
	}
	fwd_mouse_drag :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.mouseDragged != nil {
				h.mouseDragged(h, sc, event)
			}
		}
	}
	fwd_mouse_move :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.mouseMoved != nil {
				h.mouseMoved(h, sc, event)
			}
		}
	}
	fwd_rmouse_down :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.rightMouseDown != nil {
				h.rightMouseDown(h, sc, event)
			}
		}
	}
	fwd_rmouse_up :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.rightMouseUp != nil {
				h.rightMouseUp(h, sc, event)
			}
		}
	}
	fwd_rmouse_drag :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.rightMouseDragged != nil {
				h.rightMouseDragged(h, sc, event)
			}
		}
	}
	fwd_omouse_down :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.otherMouseDown != nil {
				h.otherMouseDown(h, sc, event)
			}
		}
	}
	fwd_omouse_up :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.otherMouseUp != nil {
				h.otherMouseUp(h, sc, event)
			}
		}
	}
	fwd_omouse_drag :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.otherMouseDragged != nil {
				h.otherMouseDragged(h, sc, event)
			}
		}
	}
	fwd_scroll :: proc "c" (self: ObjC.id, cmd: ObjC.SEL, event: ^NS.Event) {
		if sc := metal_view_active_scene(self); sc != nil {
			if h := sc->odinInputHandler(); h != nil && h.scrollWheel != nil {
				h.scrollWheel(h, sc, event)
			}
		}
	}

	@(static) cached: ObjC.Class
	if cls := sync.atomic_load_explicit(&cached, .Acquire); cls != nil {
		return cls
	}
	sync.mutex_lock(&metal_class_mutex)
	defer sync.mutex_unlock(&metal_class_mutex)

	cls := ObjC.objc_lookUpClass("SkadiMetalInputView")
	if cls == nil {
		cls = ObjC.objc_allocateClassPair(
			intrinsics.objc_find_class("MTKView"),
			"SkadiMetalInputView",
			0,
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("acceptsFirstResponder"),
			auto_cast accepts_first,
			"B@:",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("keyDown:"),
			auto_cast fwd_key_down,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("keyUp:"),
			auto_cast fwd_key_up,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("flagsChanged:"),
			auto_cast fwd_flags,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("mouseDown:"),
			auto_cast fwd_mouse_down,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("mouseUp:"),
			auto_cast fwd_mouse_up,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("mouseDragged:"),
			auto_cast fwd_mouse_drag,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("mouseMoved:"),
			auto_cast fwd_mouse_move,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("rightMouseDown:"),
			auto_cast fwd_rmouse_down,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("rightMouseUp:"),
			auto_cast fwd_rmouse_up,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("rightMouseDragged:"),
			auto_cast fwd_rmouse_drag,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("otherMouseDown:"),
			auto_cast fwd_omouse_down,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("otherMouseUp:"),
			auto_cast fwd_omouse_up,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("otherMouseDragged:"),
			auto_cast fwd_omouse_drag,
			"v@:@",
		)
		ObjC.class_addMethod(
			cls,
			intrinsics.objc_find_selector("scrollWheel:"),
			auto_cast fwd_scroll,
			"v@:@",
		)
		ObjC.objc_registerClassPair(cls)
	}
	sync.atomic_store_explicit(&cached, cls, .Release)
	return cls
}
