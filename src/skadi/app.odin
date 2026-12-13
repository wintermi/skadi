#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package skadi

import "base:intrinsics"
import NS "vendor:darwin/AppKit"

App_Config :: struct {
	title:                 string,
	size:                  Size,
	resizable:             bool,
	shows_fps:             bool,
	shows_node_count:      bool,
	shows_draw_count:      bool,
	shows_physics:         bool,
	shows_fields:          bool,
	ignores_sibling_order: bool,
	preferred_fps:         int,
	on_ready:              proc(app: ^App),
	on_will_terminate:     proc(app: ^App),
	user_data:             rawptr,
}

App :: struct {
	window:    ^NS.Window,
	view:      View,
	user_data: rawptr,
}

app_present_scene :: proc(app: ^App, s: Scene) {
	if app == nil {
		return
	}
	view_present_scene(app.view, s)
}

app_present_scene_transition :: proc(app: ^App, s: Scene, t: Transition) {
	if app == nil {
		return
	}
	view_present_scene_transition(app.view, s, t)
}

app_quit :: proc(app: ^App) {
	_ = app
	NS.Application.sharedApplication()->terminate(nil)
}

// Starts the AppKit run loop, creates a window hosting an SKView, invokes config.on_ready,
// and blocks until the application terminates.
run :: proc(config: App_Config) {
	scoped_autoreleasepool()

	size := config.size
	if size.width <= 0 {
		size.width = 800
	}
	if size.height <= 0 {
		size.height = 600
	}

	ns_app := NS.Application.sharedApplication()
	ns_app->setActivationPolicy(.Regular)
	install_default_menu(ns_app)

	style := NS.WindowStyleMask{.Titled, .Closable, .Miniaturizable}
	if config.resizable {
		style += {.Resizable}
	}

	frame := NS.Rect{{0, 0}, {size.width, size.height}}
	window := NS.Window.alloc()->initWithContentRect(frame, style, .Buffered, false)
	// Disable auto-release on close so our deferred release is always the single balanced release.
	window->setReleasedWhenClosed(false)
	defer window->release()

	if len(config.title) > 0 {
		ns_title := ns_string_from_odin(config.title)
		defer ns_title->release()
		window->setTitle(ns_title)
	}

	view := view_create(Rect{0, 0, size.width, size.height})
	defer view_destroy(&view)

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
	window->setAcceptsMouseMovedEvents(true)
	window->center()

	app_state := App {
		window    = window,
		view      = view,
		user_data = config.user_data,
	}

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
				active_app.window->makeFirstResponder(active_app.view.raw)
				NS.Application.sharedApplication()->activateIgnoringOtherApps(true)
			},
			applicationShouldTerminateAfterLastWindowClosed = proc(
				sender: ^NS.Application,
			) -> bool {
				return true
			},
			applicationWillTerminate = proc(notification: ^NS.Notification) {
				if active_app != nil && active_config.on_will_terminate != nil {
					active_config.on_will_terminate(active_app)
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
install_default_menu :: proc(ns_app: ^NS.Application) {
	menubar := NS.Menu.alloc()->init()
	defer menubar->release()

	app_menu_item := NS.MenuItem.alloc()->init()
	defer app_menu_item->release()
	menubar->addItem(app_menu_item)

	app_menu := NS.Menu.alloc()->init()
	defer app_menu->release()

	quit_title := NS.AT("Quit")
	quit_key := NS.AT("q")
	quit_item := NS.MenuItem.alloc()->initWithTitle(
		quit_title,
		intrinsics.objc_find_selector("terminate:"),
		quit_key,
	)
	defer quit_item->release()

	app_menu->addItem(quit_item)
	app_menu_item->setSubmenu(app_menu)
	ns_app->setMainMenu(menubar)
}
