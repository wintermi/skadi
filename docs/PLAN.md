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
