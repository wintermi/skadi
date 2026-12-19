# Skadi Construction Plan

Skadi is an idiomatic Odin library and Objective-C binding layer for Apple's SpriteKit framework on macOS (Apple Silicon / `darwin:default`).

## Architecture

Skadi is structured in two cleanly separated layers so consumers can import a single repository/submodule with no extra build system or C glue:

1. **Binding Layer (`src/spritekit/`, `package spritekit`)**
   - Direct Objective-C bindings to `system:SpriteKit.framework`, matching Odin's `vendor:darwin` conventions (`@(objc_class=...)`, `@(objc_type=...)`, `->` message sends, `CG`/`NS` stdlib types, `bit_set` options where applicable, and `Odin*Delegate` helpers using `ObjC.objc_setAssociatedObject`).
   - Can be used standalone by callers who want direct SpriteKit API fidelity.

2. **Idiomatic Odin Library (`src/skadi/`, `package skadi`)**
   - Thin, ergonomic Odin API built directly over `src/spritekit/`'s scene graph with zero hidden magic.
   - Uses Odin `string`, `[2]f64` (`Vec2`), `Size`, `Rect`, `Color`, plain Odin callback structs instead of `@(objc_implement)` Objective-C classes, explicit `retain`/`release`/`destroy` lifecycle helpers, scoped autorelease pools, and a simple macOS `App` / `Window` host for presenting scenes.
   - Exposes underlying `^spritekit.*` handles on every wrapper so callers can always drop down to the binding layer without friction.

## Milestones

- [x] **Milestone 1 — Core Vertical Slice**
  - Project scaffold with Mise (`mise.toml`), `odinfmt.json`, `ols.json`, `.editorconfig`, `.gitignore`, `README.md`, `AGENTS.md`, `docs/PLAN.md`.
  - Core `src/spritekit/` bindings:
    - `SpriteKit.odin` (framework link, common ObjC aliases, `BlendMode`, `SKColor` alias)
    - `SKNode.odin` (`Node`, scene graph hierarchy, transforms, actions, coordinate conversion, hit testing, `NSEvent` location helper)
    - `SKEffectNode.odin` (`EffectNode`, superclass of `Scene`)
    - `SKScene.odin` (`Scene`, `SceneScaleMode`, `SceneDelegate`)
    - `SKCameraNode.odin` (`CameraNode`)
    - `SKSpriteNode.odin` (`SpriteNode`)
    - `SKShapeNode.odin` (`ShapeNode`)
    - `SKLabelNode.odin` (`LabelNode`, alignment modes)
    - `SKTexture.odin` (`Texture`, `TextureFilteringMode`)
    - `SKAction.odin` (`Action`, `ActionTimingMode`, motion/scale/rotate/fade/sequence/group/repeat/wait/colorize/texture/sound/remove)
    - `SKTransition.odin` (`Transition`, `TransitionDirection`)
    - `SKView.odin` (`View`, `ViewDelegate`)
    - `SpriteKit_extras.odin` (`OdinSceneDelegate`, `OdinViewDelegate`, slice/array helpers)
  - Idiomatic `skadi` layer:
    - Math & value types (`Vec2`, `Size`, `Rect`, `Color`, `Blend_Mode`, `Scale_Mode`, `Label_Align_*`, `Texture_Filter`, `Timing_Mode`, `Transition_Direction`)
    - Explicit lifecycle & autorelease pool helpers (`scoped_autoreleasepool`, `retain`, `release`)
    - Wrappers: `Node`, `Sprite`, `Shape`, `Label`, `Camera`, `Texture`, `Action`, `Transition`, `Scene`, `View`, and macOS `Window` / `App` runner with `Scene_Callbacks`
  - Behavioural tests for both `src/spritekit/` and `src/skadi/`.
  - Runnable macOS example (`examples/hello`) presenting an animated SpriteKit scene in an AppKit window.

- [x] **Milestone 2 — Physics & Collisions**
  - Bindings (`src/spritekit/`): `SKPhysicsBody`, `SKPhysicsWorld`, `SKPhysicsContact`, `SKPhysicsJoint` (Pin, Spring, Fixed, Sliding, Limit), `SKFieldNode`, `SKRegion`, `OdinPhysicsContactDelegate`, `Node.physicsBody`, `Scene.physicsWorld`, and physics/field `SKAction`s.
  - Idiomatic `src/skadi/` layer: `Physics_Body`, `Physics_World`, `Physics_Contact`, `Physics_Contact_Callbacks`, `physics_contact_match`, `Physics_Joint` (and subtypes), `Field`, `Region`, category bitmask helpers, physics/field actions, and `shows_physics`/`shows_fields` view options.
  - Behavioural tests for both `src/spritekit/` and `src/skadi/`, plus interactive physics demo in `examples/physics/`.

- [x] **Milestone 3 — Input, Events & Audio**
  - Bindings (`src/spritekit/`): `SKAudioNode`, `SKVideoNode`, `Scene.audioEngine`, playback/mixer/audio-node `SKAction`s, and `OdinInputHandler` / `Scene_allocInputScene` macOS `NSResponder` input subclass.
  - Idiomatic `src/skadi/` layer: `Key_Code`, `Key_Modifiers`, `Key_Event`, `Mouse_Button`, `Mouse_Event`, `Scroll_Event`, `Input_Callbacks`, `Input_State`, `scene_set_input_callbacks`, `Audio`, `Video`, `scene_listener`/`scene_audio_engine`, playback/mixer/spatial audio actions, and mouse-moved window tracking.
  - Behavioural tests for both `src/spritekit/` and `src/skadi/`, plus interactive input demo in `examples/input/`.

- [x] **Milestone 4 — Visual Effects, Textures & Shaders**
  - Bindings (`src/spritekit/`): `SKTextureAtlas`, `SKMutableTexture`, `SKCropNode`, `SKEmitterNode`, `SKLightNode`, `SKShader`, `SKUniform`, `SKAttribute`/`SKAttributeValue`, `SKKeyframeSequence`, `SKWarpGeometry`/`SKWarpGeometryGrid`/`SKWarpable`, SIMD float2/3/4 & matrix2/3/4 types, warp `SKAction`s, and shader/attribute/warp support on `SKSpriteNode`, `SKEffectNode`, and `SKShapeNode`.
  - Idiomatic `src/skadi/` layer: `Texture_Atlas`, `Mutable_Texture`, `texture_create_normal_map`, `Crop`, `Light`, `Effect`, `Emitter`, `Keyframe_Sequence`, `Shader`, `Uniform`, `Attribute`/`Attribute_Value`, `Warp_Grid`, `action_warp_to`, and sprite/shape/effect lighting & shader helpers.
  - Behavioural tests for both `src/spritekit/` and `src/skadi/`, plus visual effects demo in `examples/effects/`.

- [x] **Milestone 5 — Tile Maps, Constraints & Advanced Rendering**
  - Bindings (`src/spritekit/`): `SKTileDefinition`, `SKTileSet`/`SKTileGroup`/`SKTileGroupRule`, `SKTileMapNode`, `SKConstraint`/`SKRange`, `SKReachConstraints`, `SKReferenceNode`, `SKTransformNode`, `SK3DNode`, `SKRenderer` (Metal integration), `simd_quatf`, `Node.constraints`/`reachConstraints`, and IK reach `SKAction`s.
  - Idiomatic `src/skadi/` layer: `Tile_Definition`, `Tile_Rule`, `Tile_Group`, `Tile_Set`, `Tile_Map`, `Range`, `Constraint`, `Reach_Constraints`, `Reference`, `Transform_Node`, `Node_3D`, `Renderer` (Metal), and IK reach actions.
  - Behavioural tests for both `src/spritekit/` and `src/skadi/` (including headless `SKRenderer` simulation + constraint solving), plus interactive demo in `examples/tilemap/`.

- [x] **Milestone 6 — Windowing, Display & App Lifecycle**
  - Window & display management (`src/skadi/window.odin`): native macOS full-screen Space toggling, borderless mode, title/content/min/max size helpers, Retina backing scale & drawable pixel size queries, and display refresh rate (`NSScreen.maximumFramesPerSecond`).
  - Window delegate & lifecycle callbacks (`Window_Callbacks`, `window_set_callbacks`, and `App_Config` hooks): focus (`on_focus_changed`), resize / backing-scale changes (`on_resize`), full-screen transitions (`on_fullscreen_changed`), and close interception (`on_should_close`).
  - Focus-safe, idempotent cursor policy (`Cursor_State`, `app_set_cursor_hidden`, `app_set_cursor_confined`) that automatically restores cursor visibility/confinement on focus loss and shutdown.
  - Aspect-preserving virtual canvas framing with full-bleed background support (`Canvas_Fit`, `canvas_fit`, `canvas_to_viewport`, `viewport_to_canvas`, `camera_fit_canvas`).
  - Behavioural tests in `src/skadi/skadi_test.odin` and interactive demo in `examples/window/`.

- [x] **Milestone 7 — Complete Input: Gamepads, Haptics & Frame-Edge Polling**
  - `GameController` + `CoreHaptics` gamepad subsystem (`src/skadi/gamepad.odin`): hot-plug connect/disconnect notifications, multi-controller slots (`MAX_GAMEPADS = 4`), normalized extended/micro gamepad state, radial/axial deadzones, controller glyph family & last-used input tracking, and rumble.
  - Keyboard & text upgrades (`src/skadi/input.odin`): full virtual key codes (including keypad/navigation/punctuation/right modifiers), per-frame edge transitions (`pressed`/`released`/`down`), filtered character ring buffer, and `input_reset` for focus loss.
  - Behavioural tests in `src/skadi/skadi_test.odin` and updated demo in `examples/input/`.

- [x] **Milestone 8 — Audio Engine, Real-Time PCM Streams & Mixing**
  - `AVAudioEngine` wrapper (`src/skadi/audio_engine.odin`) supporting standalone or scene-shared engines, offline manual rendering, submix buses (`Audio_Bus` / `AVAudioMixerNode`) with mute/volume/pan, and DSP inserts (`Reverb`, `Delay`, `EQ`).
  - Real-time PCM `Audio_Stream` (`AVAudioSourceNode` via `intrinsics.objc_block`) with zero-allocation chunked stereo rendering and planar/interleaved/mono `AudioBufferList` support for custom synths and trackers.
  - `Audio_Buffer` (in-memory stereo/mono float32 and file decoding via `AVAudioFile`) and polyphonic `Audio_Voice_Pool` (`AVAudioPlayerNode` + `AVAudioUnitVarispeed`) with dynamic volume, pan, pitch/rate, and round-robin voice stealing.
  - Offline-rendered `AVAudioEngine` behavioural tests in `src/skadi/skadi_test.odin` and interactive demo in `examples/audio/`.

- [x] **Milestone 9 — Textures, Mutable GPU Data, Pooling & Bitmap Fonts**
  - Texture pipeline upgrades (`src/skadi/texture.odin`, `src/skadi/view.odin`): `rgba8_premultiply`, `texture_create_rgba8_straight`, in-memory `texture_create_png` (`core:image/png` with optional straight-RGBA pixel `adjust` hook, mipmaps, and filtering), `mutable_texture_write` / `mutable_texture_upload_rgba8` (`SKMutableTexture` block bridge via `intrinsics.objc_block`), and `view_render_to_texture` / `view_render_to_texture_crop`.
  - Zero-allocation `Sprite_Pool` (`src/skadi/pool.odin`) for transient per-frame visuals with cached per-slot state and delta hiding.
  - Custom `Bitmap_Font` and diffing `Bitmap_Text` (`src/skadi/bitmap_font.odin`) with top-down grid construction, cached sub-textures, ASCII fast path + UTF-8 map + fallback glyph, multi-line measurement/fitting, alignment, and DPI-aware large-sheet switching.
  - Behavioural tests in `src/skadi/skadi_test.odin`.

- [x] **Milestone 10 — Metal Post-Processing Pipeline & Advanced 2D Lighting**
  - Optional `.Metal_Pipeline` backend in `App_Config` (`src/skadi/metal_host.odin`, `src/skadi/app.odin`) hosting `MTKView` + `SKRenderer` with `NSResponder` input forwarding and offscreen `RGBA16Float` HDR rendering.
  - Composable `Post_Pipeline` (`src/skadi/post.odin`) with built-in multi-level dual-filter Kawase bloom, up to 8 screen-space shockwaves, soft-knee HDR rolloff, lift/gamma/gain color grading + vignette, and custom user MSL passes (`post_pass_create`), plus `SKEffectNode.filter` (`CIFilter`) bindings (`src/spritekit/SKEffectNode.odin`, `src/skadi/effect.odin`).
  - Scalable 2D normal-mapped lighting (`Lighting_2D` in `src/skadi/lighting_2d.odin`) supporting 64 HDR point lights via a 16-bit packed `64x2` `Mutable_Texture` data table + `SKShader` and per-sprite orientation attributes, plus a batched Metal 2D primitive `Overlay` (`src/skadi/overlay.odin`).
  - Headless Metal GPU & lighting behavioural tests in `src/skadi/skadi_test.odin` and interactive demo in `examples/postprocess/`.

- [x] **Milestone 11 — Hardening, Ownership & Audit Remediation**
  - Callback & async lifetimes: heap-owned block contexts with `callback_context_capture`/`resolve` and cloned upload snapshots for `SKMutableTexture`; reentrancy-safe `flagsChanged` input bridge; lock-free callback dispatch for `Gamepad_Manager` hot-plug notifications; checked `u32` native frame/channel bounds for `AVAudioPCMBuffer` and offline rendering.
  - Rendering & resource ownership: command-buffer-status-tracked `Overlay` GPU vertex buffer pool; full scene-graph camera hierarchy transforms for Metal picking and affine `overlay_begin_camera` projection (rotation, reflection, parent transforms); shared vs standalone ownership on `Audio_Engine` (`audio_engine_from_scene` releases without stopping playback); pipeline retention for scheduled `Post_Custom_Pass` entries.
  - Input, text, backend observability & tests: accurate `Key_Event.key` and focus-loss modifier reset (`scene_reset_input_modifiers`); fixed-tracking-aware `bitmap_font_fit_size` and revision-tracked `Bitmap_Text` cache invalidation; micro-jitter-filtered mouse movement input-source detection; `app_render_backend`, Metal fallback/encoding failure handling, visible Metal skip reporting (`SKADI_REQUIRE_METAL`), and example test discovery in `mise.toml`.

- [x] **Milestone 12 — Arcade Presentation, Scissor/Vector Primitives & Audio Route Recovery**
  - `Lighting_2D` & `Sprite_Pool` (`src/skadi/lighting_2d.odin`, `src/skadi/pool.odin`): multiplicative RGBA sprite tinting (`a_tint`, `lighting_2d_set_sprite_tint`), `lighting_2d_set_light_height`/`lighting_2d_set_max_radius`, `lighting_2d_create_packed_texture` (albedo-only premultiplication with opaque normal alpha and optional sub-rect inset), and cached/reset `lighting_2d` attribute syncing inside `Sprite_Pool`.
  - `Overlay` & `Shape` (`src/skadi/overlay.odin`, `src/skadi/shape.odin`): coordinate-space Metal scissor clipping (`overlay_set_scissor`/`overlay_clear_scissor`), `overlay_arc`, `overlay_ellipse`, `overlay_rounded_rect`, `overlay_ribbon_tapered`; `Shape_Path` (`CGMutablePath`) builders, `shape_create_arc`/`shape_create_polygon`, in-place `shape_set_path`/`shape_set_arc`/`shape_set_points`, and `line_cap`/`line_join`/`miter_limit` setters.
  - `Audio_Engine`, `Bitmap_Font`, `Post_Pipeline` & `App` (`src/skadi/audio_engine.odin`, `src/skadi/bitmap_font.odin`, `src/skadi/post.odin`, `src/skadi/app.odin`, `src/skadi/metal_host.odin`): automatic `AVAudioEngineConfigurationChangeNotification` recovery with reentrancy-safe teardown and callback hook; `bitmap_font_emit` and `bitmap_font_emit_outlined` into shared `Sprite_Pool`s; configurable `Post_Bloom_Config.upsample_spread`; titled Quit menu, `App_Config.disable_fullscreen_menu`, and `app_fps`.
  - Behavioural & headless Metal GPU tests in `src/skadi/skadi_test.odin` and interactive verification demo in `examples/showcase/`.
