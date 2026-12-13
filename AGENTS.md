# Behavioural Guidelines

## 1. Think Before Coding

**Don't assume. Don't hide confusion. Surface tradeoffs.**

Before implementing:
- State your assumptions explicitly. If uncertain, ask.
- If multiple interpretations exist, present them - don't pick silently.
- If a simpler approach exists, say so. Push back when warranted.
- If something is unclear, stop. Name what's confusing. Ask.

## 2. Simplicity First

**Minimum code that solves the problem. Nothing speculative.**

- No features beyond what was asked.
- No abstractions for single-use code.
- No "flexibility" or "configurability" that wasn't requested.
- No error handling for impossible scenarios.
- If you write 200 lines and it could be 50, rewrite it.

Ask yourself: "Would a senior engineer say this is overcomplicated?" If yes, simplify.

## 3. Surgical Changes

**Touch only what you must. Clean up only your own mess.**

When editing existing code:
- Don't "improve" adjacent code, comments, or formatting.
- Don't refactor things that aren't broken.
- Match existing style, even if you'd do it differently.
- If you notice unrelated dead code, mention it - don't delete it.

When your changes create orphans:
- Remove imports/variables/functions that YOUR changes made unused.
- Don't remove pre-existing dead code unless asked.

The test: Every changed line should trace directly to the user's request.

## 4. Goal-Driven Execution

**Define success criteria. Loop until verified.**

Transform tasks into verifiable goals:
- "Add validation" → "Write tests for invalid inputs, then make them pass"
- "Fix the bug" → "Write a test that reproduces it, then make it pass"
- "Refactor X" → "Ensure tests pass before and after"

For multi-step tasks, state a brief plan:
```
1. [Step] → verify: [check]
2. [Step] → verify: [check]
3. [Step] → verify: [check]
```

Strong success criteria let you loop independently. Weak criteria ("make it work") require constant clarification.

## 5. Project Guidelines

**Respect the structure. Match conventions. Maintain contracts.**

### Odin Source Comment Standard

Apply these rules to every `*.odin` file.

- Include this MIT license header at the start of every file. When file tags (`#+build`, `#+private`, `#+feature`, ...) are present, keep them before the header.

```odin
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************
```

- Keep explanatory comments concise and shorter than the code they explain. Describe intent, constraints, or non-obvious reasoning; do not narrate self-explanatory code.

### Testing Standard

#### Write Behavioural Tests, Not Value Snapshots

Tests must verify **behaviour, logic, and edge cases** — not re-state what the source code already says.

**DO NOT write tests that:**
- Assert every field of a struct matches its hardcoded default (snapshot tests of constructors)
- Mirror the implementation line-by-line (if the test breaks only when the code changes intentionally, it has zero safety value)
- Test that standard library functions work (e.g. `os.get_env` returns a value, `strconv.parse_int` parses `"42"`)
- Test simple passthrough/assignment with no branching or transformation
- Assert log output contains specific field names (fragile, cosmetic)

**DO write tests that:**
- Cover branching logic and edge cases (invalid input, missing values, fallback behaviour)
- Test shared helper functions directly instead of indirectly through every call site
- Verify error paths and boundary conditions
- Test business rules, precedence, and override logic
- Smoke-test functions that could panic on unexpected input

**Decision rules:**
- If the assertion restates the fixture, the mock return, or a source literal, delete the test.
- If you cannot name the branch, edge, or invariant the test protects, delete the test.
- Never leave a test that builds a result and discards it. When removing assertions, remove the test too.

**DO NOT write tautological tests**
**DO NOT write change detector tests**

**Ask yourself:** "If this test didn't exist, could a real bug slip through?" If the answer is no, don't write it.

### Git Conventions

- Never add `Co-Authored-By:` trailers or any co-authoring attribution to Git commits.

### Development

#### Toolchain

Skadi is an idiomatic [Odin](https://odin-lang.org) library and Objective-C binding layer for Apple's SpriteKit framework, targeting macOS on Apple Silicon (`darwin:default`). It links directly against Apple's system frameworks (`SpriteKit`, `AppKit`, `Foundation`, `CoreGraphics`) via Odin's built-in Objective-C interop (`core:sys/darwin/*`, `vendor:darwin/AppKit`) with zero third-party dependencies. All tools (`odin`, `ols`/`odinfmt`) are pinned in `mise.toml` and installed with `mise install`; there is no separate Makefile or build script. Odin ships monthly `dev-YYYY-MM` releases rather than semver, so bump the `odin` pin deliberately and run `mise run verify` afterwards.

#### Commands

```sh
mise run check          # odin check (type-check + vet, no codegen) on spritekit, skadi, and examples
mise run test           # odin test on every package that has *_test.odin files
mise run build          # debug build of all examples -> build/debug/<example>
mise run build:release  # -o:speed build of all examples -> build/release/<example>
mise run example [name] # build and run an example from examples/ (default: hello)
mise run fmt            # odinfmt -w .
mise run fmt:check      # fail if any Odin source is not formatted
mise run verify         # fmt:check, check, test, build
mise run clean          # remove build/
```

Run one package's tests, or a single test in it:

```sh
mise run test:one src/spritekit               # every test in src/spritekit
mise run test:one src/spritekit <test_proc>   # just spritekit.<test_proc>
mise run test:one src/skadi <test_proc>       # just skadi.<test_proc>
```

Every compile uses `-vet -strict-style -collection:skadi=src`, so unused imports/variables, shadowing and style violations are errors. Code must also pass `odinfmt` (config in `odinfmt.json`: tabs, 100-column width) or `fmt:check` fails.

#### Layout

- `src/skadi/` (`package skadi`): the idiomatic Odin library over SpriteKit. Imports the binding layer via the relative path `"../spritekit"`, so downstream projects can import Skadi under any collection name (e.g. `-collection:skadi=path/to/skadi/src`).
- `src/spritekit/` (`package spritekit`): direct Objective-C bindings to `system:SpriteKit.framework`, matching Odin's `vendor:darwin` conventions (`@(objc_class=...)`, `->` message sends, `CG`/`NS` types, and Odin delegate helpers in `SpriteKit_extras.odin`). Every file uses `#+build darwin:default` since Skadi targets macOS.
- `examples/`: standalone runnable demo applications (e.g. `examples/hello`).
- `docs/PLAN.md`: construction plan and milestones. Keep it current as decisions change and milestones land.

#### Objective-C Memory Management

Odin does not have ARC, so Cocoa ownership rules apply throughout both layers:
- Methods starting with `alloc`, `new`, `copy`, or `mutableCopy` return an owned (+1) reference that must be released.
- Convenience constructors (`node()`, `sceneWithSize(...)`, `spriteNodeWithColor(...)`, `action...`, etc.) return autoreleased objects; wrap scopes in `NS.scoped_autoreleasepool()` (or `skadi.scoped_autoreleasepool()`).
- In the idiomatic `skadi` layer, `*_create*` constructors return owned references (retained) paired with `*_destroy` (which releases and zeroes the handle) so callers get predictable `defer` cleanup even across autorelease pool boundaries. Actions and transitions are typically short-lived value-like specs consumed immediately by `node_run_action` / `view_present_scene` (which retain them), so `action_*` and `transition_*` return autoreleased handles; use `retain`/`release` if keeping them across pool drains.
