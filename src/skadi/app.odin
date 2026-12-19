#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import "core:log"
import "core:strings"
import NS "vendor:darwin/AppKit"
import MTL "vendor:darwin/Metal"

App_Config :: struct {
	title:                   string,
	size:                    Size,
	min_size:                Size,
	max_size:                Size,
	resizable:               bool,
	borderless:              bool,
	fullscreen:              bool,
	fullscreen_behavior:     Fullscreen_Behavior,
	disable_fullscreen_menu: bool,
	hide_cursor:             bool,
	confine_cursor:          bool,
	render_backend:          Render_Backend,
	shows_fps:               bool,
	shows_node_count:        bool,
	shows_draw_count:        bool,
	shows_physics:           bool,
	shows_fields:            bool,
	ignores_sibling_order:   bool,
	preferred_fps:           int,
	on_ready:                proc(app: ^App),
	on_will_terminate:       proc(app: ^App),
	on_focus_changed:        proc(app: ^App, focused: bool),
	on_resize:               proc(app: ^App, logical_size: Size, drawable_size: Size),
	on_fullscreen_changed:   proc(app: ^App, fullscreen: bool),
	on_should_close:         proc(app: ^App) -> bool,
	on_render_overlay:       proc(app: ^App, overlay: ^Overlay),
	on_render_post_overlay:  proc(app: ^App, overlay: ^Overlay),
	user_data:               rawptr,
}

App :: struct {
	window:    ^NS.Window,
	view:      View,
	metal:     ^Metal_Host,
	user_data: rawptr,
	cursor:    Cursor_State,
}

app_present_scene :: proc(app: ^App, s: Scene) {
	if app == nil {
		return
	}
	if app.metal != nil {
		metal_host_present_scene(app.metal, s)
		return
	}
	view_present_scene(app.view, s)
}

// Presents `s` using `t` under the `.SpriteKit_View` backend. Under `.Metal_Pipeline`
// (SKRenderer), SpriteKit does not support SKTransition, so `s` is presented immediately.
app_present_scene_transition :: proc(app: ^App, s: Scene, t: Transition) {
	if app == nil {
		return
	}
	if app.metal != nil {
		if t.raw != nil {
			log.warn(
				"skadi: SKTransition is unsupported under Render_Backend.Metal_Pipeline; presenting immediately",
			)
		}
		metal_host_present_scene(app.metal, s)
		return
	}
	view_present_scene_transition(app.view, s, t)
}

// Returns the active rendering backend for `app` (may be `.SpriteKit_View` if `.Metal_Pipeline`
// was requested but Metal initialization failed and fell back).
app_render_backend :: proc(app: ^App) -> Render_Backend {
	if app != nil && app.metal != nil {
		return .Metal_Pipeline
	}
	return .SpriteKit_View
}

app_post_pipeline :: proc(app: ^App) -> ^Post_Pipeline {
	if app == nil || app.metal == nil {
		return nil
	}
	return app.metal.post
}

app_overlay :: proc(app: ^App) -> ^Overlay {
	if app == nil || app.metal == nil {
		return nil
	}
	return app.metal.overlay
}

app_post_overlay :: proc(app: ^App) -> ^Overlay {
	if app == nil || app.metal == nil {
		return nil
	}
	return app.metal.post_overlay
}

app_metal_device :: proc(app: ^App) -> ^MTL.Device {
	if app == nil || app.metal == nil {
		return nil
	}
	return app.metal.device
}

app_quit :: proc(app: ^App) {
	if app != nil {
		cursor_state_restore(&app.cursor)
	}
	NS.Application.sharedApplication()->terminate(nil)
}

app_set_cursor_hidden :: proc(app: ^App, hidden: bool) {
	if app == nil {
		return
	}
	cursor_state_set_hidden(&app.cursor, hidden)
}

app_cursor_hidden :: proc(app: ^App) -> bool {
	if app == nil {
		return false
	}
	return app.cursor.hidden_wanted
}

app_set_cursor_confined :: proc(app: ^App, confined: bool) {
	if app == nil {
		return
	}
	cursor_state_set_confined(&app.cursor, confined)
}

app_cursor_confined :: proc(app: ^App) -> bool {
	if app == nil {
		return false
	}
	return app.cursor.confined_wanted
}

app_is_focused :: proc(app: ^App) -> bool {
	if app == nil {
		return false
	}
	return window_is_focused(app.window)
}

app_is_fullscreen :: proc(app: ^App) -> bool {
	if app == nil {
		return false
	}
	return window_is_fullscreen(app.window)
}

app_set_fullscreen :: proc(app: ^App, fullscreen: bool) {
	if app == nil {
		return
	}
	window_set_fullscreen(app.window, fullscreen)
}

app_toggle_fullscreen :: proc(app: ^App) {
	if app == nil {
		return
	}
	window_toggle_fullscreen(app.window)
}

app_is_borderless :: proc(app: ^App) -> bool {
	if app == nil {
		return false
	}
	return window_is_borderless(app.window)
}

app_set_borderless :: proc(app: ^App, borderless: bool) {
	if app == nil {
		return
	}
	window_set_borderless(app.window, borderless)
}

app_logical_size :: proc(app: ^App) -> Size {
	if app == nil {
		return {}
	}
	return window_logical_size(app.window)
}

app_drawable_size :: proc(app: ^App) -> Size {
	if app == nil {
		return {}
	}
	return window_drawable_size(app.window)
}

app_backing_scale :: proc(app: ^App) -> f64 {
	if app == nil {
		return 1.0
	}
	return window_backing_scale(app.window)
}

app_refresh_rate :: proc(app: ^App) -> int {
	if app == nil {
		return window_refresh_rate(nil)
	}
	return window_refresh_rate(app.window)
}

// Returns the smoothed frame rate under `.Metal_Pipeline`, or 0 when unavailable.
app_fps :: proc(app: ^App) -> f64 {
	if app == nil || app.metal == nil {
		return 0
	}
	return app.metal.fps
}

// Starts the AppKit run loop, creates a window hosting an SKView, invokes config.on_ready,
// and blocks until the application terminates.
run :: proc(config: App_Config) {
	scoped_autoreleasepool()

	size := config.size
	if !is_positive_finite(size.width) {
		size.width = 800
	}
	if !is_positive_finite(size.height) {
		size.height = 600
	}

	ns_app := NS.Application.sharedApplication()
	ns_app->setActivationPolicy(.Regular)
	install_default_menu(ns_app, config.title, config.disable_fullscreen_menu)

	style := window_style_mask_for_config(config.resizable, config.borderless, config.fullscreen)

	frame := NS.Rect{{0, 0}, {size.width, size.height}}
	window := window_alloc_host(frame, style)
	// Disable auto-release on close so our deferred release is always the single balanced release.
	window->setReleasedWhenClosed(false)
	defer window->release()

	if len(config.title) > 0 {
		window_set_title(window, config.title)
	}
	if is_positive_finite(config.min_size.width) && is_positive_finite(config.min_size.height) {
		window_set_content_min_size(window, config.min_size)
	}
	if is_positive_finite(config.max_size.width) && is_positive_finite(config.max_size.height) {
		window_set_content_max_size(window, config.max_size)
	}
	window_set_fullscreen_behavior(window, config.fullscreen_behavior)

	view: View
	metal: ^Metal_Host
	defer view_destroy(&view)
	defer metal_host_destroy(&metal)

	if config.render_backend == .Metal_Pipeline {
		ok: bool
		metal, ok = metal_host_create(
			Rect{0, 0, size.width, size.height},
			config.preferred_fps,
			config.ignores_sibling_order,
			config.shows_physics,
		)
		if ok {
			metal.on_render_overlay = config.on_render_overlay
			metal.on_render_post_overlay = config.on_render_post_overlay
			window->setContentView((^NS.View)(metal.mtk_view))
		} else {
			log.warn("skadi: Metal_Pipeline initialization failed; falling back to SpriteKit_View")
		}
	}

	if metal == nil {
		view = view_create(Rect{0, 0, size.width, size.height})
		view_set_shows_fps(view, config.shows_fps)
		view_set_shows_node_count(view, config.shows_node_count)
		view_set_shows_draw_count(view, config.shows_draw_count)
		view_set_shows_physics(view, config.shows_physics)
		view_set_shows_fields(view, config.shows_fields)
		view_set_ignores_sibling_order(view, config.ignores_sibling_order)
		if config.preferred_fps > 0 {
			view_set_preferred_fps(view, config.preferred_fps)
		}
		window->setContentView(view.raw)
	}

	window->setAcceptsMouseMovedEvents(true)
	window->center()

	app_state := App {
		window = window,
		view = view,
		metal = metal,
		user_data = config.user_data,
		cursor = Cursor_State {
			hidden_wanted = config.hide_cursor,
			confined_wanted = config.confine_cursor,
		},
	}
	if metal != nil {
		metal.app = &app_state
	}
	defer cursor_state_restore(&app_state.cursor)

	window_set_callbacks(
		window,
		Window_Callbacks {
			on_focus_changed = app_window_focus_changed,
			on_resize = app_window_resized,
			on_fullscreen_changed = app_window_fullscreen_changed,
			on_should_close = app_window_should_close,
			user_data = &app_state,
		},
	)
	defer window_clear_callbacks(window)

	// NSApplicationDelegateTemplate uses static callbacks without user_data, so keep a file-local
	// pointer for the single active NSApplication instance.
	active_app = &app_state
	active_config = config
	defer {
		active_app = nil
		active_config = {}
	}

	delegate := NS.application_delegate_register_and_alloc(NS.ApplicationDelegateTemplate {
			applicationDidFinishLaunching = proc(notification: ^NS.Notification) {
				if active_app == nil {
					return
				}
				if active_config.on_ready != nil {
					active_config.on_ready(active_app)
				}
				active_app.window->makeKeyAndOrderFront(nil)
				if active_app.metal != nil {
					active_app.window->makeFirstResponder(
						(^NS.Responder)(active_app.metal.mtk_view),
					)
				} else {
					active_app.window->makeFirstResponder(active_app.view.raw)
				}
				NS.Application.sharedApplication()->activateIgnoringOtherApps(true)
				cursor_state_set_focused(&active_app.cursor, window_is_focused(active_app.window))
				if active_config.fullscreen {
					window_set_fullscreen(active_app.window, true)
				}
			},
			applicationShouldTerminateAfterLastWindowClosed = proc(
				sender: ^NS.Application,
			) -> bool {
				return true
			},
			applicationWillTerminate = proc(notification: ^NS.Notification) {
				if active_app != nil {
					cursor_state_restore(&active_app.cursor)
					if active_config.on_will_terminate != nil {
						active_config.on_will_terminate(active_app)
					}
				}
			},
		}, "SkadiAppDelegate", context)
	defer delegate->release()

	ns_app->setDelegate(delegate)
	defer ns_app->setDelegate(nil)
	ns_app->run()
}

@(private = "file")
active_app: ^App

@(private = "file")
active_config: App_Config

@(private = "file")
app_window_focus_changed :: proc(window: ^NS.Window, focused: bool, user_data: rawptr) {
	_ = window
	app := (^App)(user_data)
	if app == nil {
		return
	}
	cursor_state_set_focused(&app.cursor, focused)
	if !focused {
		if app.metal != nil {
			scene_reset_input_modifiers(app.metal.scene)
		} else if sc, ok := view_scene(app.view); ok {
			scene_reset_input_modifiers(sc)
		}
	}
	if active_config.on_focus_changed != nil {
		active_config.on_focus_changed(app, focused)
	}
}

@(private = "file")
app_window_resized :: proc(
	window: ^NS.Window,
	logical_size: Size,
	drawable_size: Size,
	user_data: rawptr,
) {
	_ = window
	app := (^App)(user_data)
	if app == nil {
		return
	}
	if active_config.on_resize != nil {
		active_config.on_resize(app, logical_size, drawable_size)
	}
}

@(private = "file")
app_window_fullscreen_changed :: proc(window: ^NS.Window, fullscreen: bool, user_data: rawptr) {
	_ = window
	app := (^App)(user_data)
	if app == nil {
		return
	}
	if active_config.on_fullscreen_changed != nil {
		active_config.on_fullscreen_changed(app, fullscreen)
	}
}

@(private = "file")
app_window_should_close :: proc(window: ^NS.Window, user_data: rawptr) -> bool {
	_ = window
	app := (^App)(user_data)
	if app != nil && active_config.on_should_close != nil {
		return active_config.on_should_close(app)
	}
	return true
}

@(private)
build_default_menu :: proc(title: string, disable_fullscreen_menu: bool) -> ^NS.Menu {
	menubar := NS.Menu.alloc()->init()

	app_menu_item := NS.MenuItem.alloc()->init()
	defer app_menu_item->release()
	menubar->addItem(app_menu_item)

	app_menu := NS.Menu.alloc()->init()
	defer app_menu->release()

	quit_label := "Quit"
	if len(title) > 0 {
		quit_label = strings.concatenate({"Quit ", title}, context.temp_allocator)
	}
	quit_title := ns_string_from_odin(quit_label)
	defer quit_title->release()
	quit_key := NS.AT("q")
	quit_item := NS.MenuItem.alloc()->initWithTitle(
		quit_title,
		intrinsics.objc_find_selector("terminate:"),
		quit_key,
	)
	defer quit_item->release()

	app_menu->addItem(quit_item)
	app_menu_item->setSubmenu(app_menu)

	if !disable_fullscreen_menu {
		view_menu_item := NS.MenuItem.alloc()->init()
		defer view_menu_item->release()
		menubar->addItem(view_menu_item)

		view_menu := NS.Menu.alloc()->initWithTitle(NS.AT("View"))
		defer view_menu->release()

		fs_item := NS.MenuItem.alloc()->initWithTitle(
			NS.AT("Toggle Full Screen"),
			intrinsics.objc_find_selector("toggleFullScreen:"),
			NS.AT("f"),
		)
		defer fs_item->release()
		fs_item->setKeyEquivalentModifierMask({.Command, .Control})

		view_menu->addItem(fs_item)
		view_menu_item->setSubmenu(view_menu)
	}

	return menubar
}

@(private = "file")
install_default_menu :: proc(
	ns_app: ^NS.Application,
	title: string,
	disable_fullscreen_menu: bool,
) {
	menubar := build_default_menu(title, disable_fullscreen_menu)
	defer menubar->release()
	ns_app->setMainMenu(menubar)
}
