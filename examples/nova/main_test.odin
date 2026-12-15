#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:testing"

@(test)
test_nova_mode_transitions_handle_disconnect_focus_and_resume :: proc(t: ^testing.T) {
	n: Nova_App
	n.focused = true
	game_init(&n.game, Game_Hooks{})

	// Disconnect on Title or Game_Over must never start gameplay.
	n.game.mode = .Title
	apply_mode_transitions(&n, false, true, false)
	testing.expect_value(t, n.game.mode, Game_Mode.Title)

	n.game.mode = .Game_Over
	apply_mode_transitions(&n, false, true, false)
	testing.expect_value(t, n.game.mode, Game_Mode.Game_Over)

	// Confirm starts a run from Title or Game_Over only when focused.
	n.focused = false
	n.game.mode = .Title
	apply_mode_transitions(&n, false, false, true)
	testing.expect_value(t, n.game.mode, Game_Mode.Title)

	n.game.mode = .Game_Over
	apply_mode_transitions(&n, false, false, true)
	testing.expect_value(t, n.game.mode, Game_Mode.Game_Over)

	n.focused = true
	n.game.mode = .Title
	apply_mode_transitions(&n, false, false, true)
	testing.expect_value(t, n.game.mode, Game_Mode.Playing)

	// Disconnect during active play pauses the game.
	apply_mode_transitions(&n, false, true, false)
	testing.expect_value(t, n.game.mode, Game_Mode.Paused)

	// Disconnect while already paused (including with confirm) must keep the game paused.
	apply_mode_transitions(&n, false, true, false)
	testing.expect_value(t, n.game.mode, Game_Mode.Paused)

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

	// Focused confirm also restarts from Game_Over.
	n.game.mode = .Game_Over
	apply_mode_transitions(&n, false, false, true)
	testing.expect_value(t, n.game.mode, Game_Mode.Playing)
}
