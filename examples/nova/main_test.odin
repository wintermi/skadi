#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:testing"
import NS "vendor:darwin/AppKit"
import GC "vendor:darwin/GameController"

import "skadi:skadi"

@(test)
test_nova_controller_disconnect_never_resumes_paused_or_starts_title :: proc(t: ^testing.T) {
	skadi.scoped_autoreleasepool()

	n: Nova_App
	n.focused = true
	n.gamepads = skadi.gamepad_manager_create()
	defer skadi.gamepad_manager_destroy(&n.gamepads)
	game_init(&n.game, Game_Hooks{})

	center := NS.NotificationCenter.defaultCenter()
	ctrl := GC.Controller.controllerWithExtendedGamepad()
	testing.expect(t, ctrl != nil)

	// Connect and disconnect while on Title must not start gameplay.
	n.game.mode = .Title
	center->postNotificationName(GC.ControllerDidConnectNotification, ctrl)
	skadi.gamepad_manager_poll(n.gamepads)
	center->postNotificationName(GC.ControllerDidDisconnectNotification, ctrl)
	skadi.gamepad_manager_poll(n.gamepads)
	testing.expect(t, skadi.gamepad_was_disconnected(n.gamepads, 0))
	apply_mode_transitions(&n, false, skadi.gamepad_was_disconnected(n.gamepads, 0), false)
	testing.expect_value(t, n.game.mode, Game_Mode.Title)

	// Disconnect during active play pauses the game.
	center->postNotificationName(GC.ControllerDidConnectNotification, ctrl)
	skadi.gamepad_manager_poll(n.gamepads)
	n.game.mode = .Playing
	center->postNotificationName(GC.ControllerDidDisconnectNotification, ctrl)
	skadi.gamepad_manager_poll(n.gamepads)
	testing.expect(t, skadi.gamepad_was_disconnected(n.gamepads, 0))
	apply_mode_transitions(&n, false, skadi.gamepad_was_disconnected(n.gamepads, 0), false)
	testing.expect_value(t, n.game.mode, Game_Mode.Paused)

	// Disconnect while already paused (including after focus loss) must keep the game paused.
	center->postNotificationName(GC.ControllerDidConnectNotification, ctrl)
	skadi.gamepad_manager_poll(n.gamepads)
	n.game.mode = .Paused
	center->postNotificationName(GC.ControllerDidDisconnectNotification, ctrl)
	skadi.gamepad_manager_poll(n.gamepads)
	testing.expect(t, skadi.gamepad_was_disconnected(n.gamepads, 0))
	apply_mode_transitions(&n, false, skadi.gamepad_was_disconnected(n.gamepads, 0), false)
	testing.expect_value(t, n.game.mode, Game_Mode.Paused)

	// Simultaneous disconnect + confirm while paused must stay paused.
	apply_mode_transitions(&n, false, true, true)
	testing.expect_value(t, n.game.mode, Game_Mode.Paused)

	// Unfocused pause cannot be resumed by confirm or pause toggle.
	n.focused = false
	apply_mode_transitions(&n, true, false, true)
	testing.expect_value(t, n.game.mode, Game_Mode.Paused)

	// Explicit pause toggle and confirm resume cleanly once refocused.
	n.focused = true
	apply_mode_transitions(&n, true, false, false)
	testing.expect_value(t, n.game.mode, Game_Mode.Playing)

	apply_mode_transitions(&n, true, false, false)
	testing.expect_value(t, n.game.mode, Game_Mode.Paused)

	apply_mode_transitions(&n, false, false, true)
	testing.expect_value(t, n.game.mode, Game_Mode.Playing)
}
