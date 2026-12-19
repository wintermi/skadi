# Skadi

Idiomatic [Odin](https://odin-lang.org) library and Objective-C binding layer for Apple's SpriteKit framework on macOS (Apple Silicon).

## Architecture

Skadi ships two sibling packages under `src/`:

- **`src/skadi`** (`package skadi`) — a thin, idiomatic Odin library over SpriteKit's scene graph using Odin strings, math/color types, plain callback structs, explicit memory management, and a lightweight macOS `App`/`Window` host. Every wrapper exposes its underlying raw SpriteKit handle so you can drop down to the bindings at any time.
- **`src/spritekit`** (`package spritekit`) — direct Objective-C bindings to `system:SpriteKit.framework`, following Odin's `vendor:darwin` conventions (`@(objc_class=...)`, `->` message sends, `CG`/`NS` types, and Odin delegate helpers).

## Importing Skadi

Point an Odin collection at `skadi/src` (for example `-collection:skadi=/path/to/skadi/src`), then import either or both layers:

```odin
import "skadi:skadi"
import SK "skadi:spritekit"
```

Because `src/skadi` imports `src/spritekit` via a relative path (`"../spritekit"`), it works under any collection name your project chooses (e.g. `-collection:libs=/path/to/skadi/src` -> `import "libs:skadi"`).

## Rendering Backends

`App_Config.render_backend` selects between two macOS rendering hosts:

- **`.SpriteKit_View` (default)** — hosts an `SKView` directly. Supports `app_present_scene_transition` (`SKTransition`) and `SKView` HUD flags (`shows_fps`, `shows_node_count`, `shows_draw_count`, `shows_physics`, `shows_fields`).
- **`.Metal_Pipeline`** — hosts an `MTKView` + `SKRenderer` driving an offscreen `RGBA16Float` HDR `Post_Pipeline` (bloom, shockwaves, color grading, custom MSL passes) and pre/post-composite `Overlay` callbacks. Because `SKRenderer` does not implement `SKTransition`, `app_present_scene_transition` presents scenes immediately under `.Metal_Pipeline`. If Metal initialization fails at startup, `skadi.run` logs a warning and falls back to `.SpriteKit_View`; query the active backend with `skadi.app_render_backend(app)`.

## Quick Example

```odin
package main

import "skadi:skadi"

main :: proc() {
	skadi.run(skadi.App_Config{
		title     = "Hello Skadi",
		size      = {800, 600},
		shows_fps = true,
		on_ready  = proc(app: ^skadi.App) {
			scene := skadi.scene_create({800, 600})
			defer skadi.scene_destroy(&scene)

			skadi.scene_set_background_color(scene, skadi.color_rgba(0.08, 0.10, 0.16, 1.0))

			box := skadi.sprite_create_color(skadi.color_rgba(0.25, 0.72, 0.95, 1.0), {96, 96})
			defer skadi.node_destroy(&box)
			skadi.node_set_position(box, {400, 300})
			skadi.node_add_child(scene, box)

			spin := skadi.action_repeat_forever(skadi.action_rotate_by(3.14159, 2.0))
			skadi.node_run_action(box, spin)

			skadi.app_present_scene(app, scene)
		},
	})
}
```

## Development

All tools (`odin`, `ols`/`odinfmt`) are pinned in [mise.toml](mise.toml):

```sh
mise install
mise run verify                # fmt:check, check, test, build
mise run test                  # run all package tests
mise run example               # run examples/hello
mise run example physics       # run examples/physics
mise run example input         # run examples/input
mise run example effects       # run examples/effects
mise run example tilemap       # run examples/tilemap
mise run example window        # run examples/window
mise run example audio         # run examples/audio
mise run example postprocess   # run examples/postprocess
mise run example showcase      # run examples/showcase (tinting, scissor/arcs, shapes, outlined text)
mise run example nova          # run examples/nova (arcade mini-game)
```

## License

MIT — see [LICENSE](LICENSE).
