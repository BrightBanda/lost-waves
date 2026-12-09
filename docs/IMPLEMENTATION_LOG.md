# Implementation Log

Chronological record of changes to the project. Every change should add an
entry here (newest last) and update the matching feature doc.

## 2026-12-09 — Phase 1: project foundation

### Added

- `src/core/event_bus.gd` — `EventBus` autoload. Cross-cutting signals only:
  `game_state_changed`, `player_died`, `relay_activated`,
  `puzzle_completed`, `signal_coverage_changed`.
- `src/core/game_manager.gd` — `GameManager` autoload. High-level
  `MENU → PLAYING → PAUSED / GAME_OVER / ENDING` state, pause ownership and
  state-change notifications on `EventBus`.
- `src/gameplay/interaction/interactable.gd` — `Interactable` base contract:
  `can_interact()`, `get_interaction_prompt()`, `interact()`, `interacted`
  signal and `resolve()` helper.
- `src/gameplay/interaction/simple_interactable.gd` —
  `SimpleInteractable`, a configurable object with a prompt, a `locked` flag
  and an interaction counter. Used by the worlds and tests.
- `src/player/interaction_component.gd` — `InteractionComponent` player
  component. Reads a forward ray, tracks `focused`, emits `focus_changed` /
  `interacted`, and runs `try_interact()`.
- `src/levels/test_world.tscn` — minimal world with a floor and one
  `TestInteractable` for the interaction test.
- `src/levels/game_world.tscn` — main world (ground, wall, crates, signal
  console, player). Now the project main scene.
- `tools/interaction_test.gd` / `.tscn` — headless interaction test.
- `tools/core_test.gd` / `.tscn` — headless `GameManager`/`EventBus` test.
- `docs/CORE.md`, `docs/INTERACTION.md`, `docs/README.md` — new
  documentation.

### Changed

- `src/player/player.tscn` — added `InteractionRay` (RayCast3D under `Head`)
  and the `InteractionComponent` node; bumped `load_steps`.
- `src/player/player.gd` — added the `interaction` onready reference.
- `src/core/components/first_person_camera.gd` — removed pause handling and
  the `pause_action` export. Pausing and mouse release are now owned by
  `GameManager`; the camera only re-captures on click.
- `project.godot` — registered `EventBus` and `GameManager` autoloads, added
  the `interact` action (`E`), and set the main scene to
  `res://src/levels/game_world.tscn`.
- `tools/smoke_test.gd` — also checks the interaction component, ray and
  `interact` action.
- `docs/MOVEMENT.md` — pause now documented as `GameManager`'s job.

### Verification

- `godot --headless --path . --quit-after 60` — no script errors.
- `smoke_test.tscn` — PASSED.
- `movement_test.tscn` — PASSED.
- `interaction_test.tscn` — PASSED.
- `core_test.tscn` — PASSED.

### Notes

- New global `class_name` scripts require Godot to refresh its class cache:
  run `godot --headless --path . --import` once after adding them.
- Player code stays in `src/player/` (the existing convention); gameplay
  systems follow `folder structure.txt` domains under `src/` (e.g.
  `src/gameplay/interaction/`). See `docs/README.md`.

## 2026-12-09 — Phase 2: inventory, pickups and UI

### Added

- `src/gameplay/inventory/item_definition.gd` — `ItemDefinition` resource
  (`id`, `display_name`, `description`, `icon`, `max_stack`, `category`,
  `tags`).
- `src/gameplay/inventory/item_stack.gd` — `ItemStack` (definition + quantity).
- `src/gameplay/inventory/item_database.gd` — `ItemDatabase` id → definition
  lookup for save loading.
- `src/gameplay/inventory/inventory_component.gd` — fixed-slot
  `InventoryComponent` with stacking, atomic removal, capacity queries,
  signals and save/load.
- `src/gameplay/inventory/item_pickup.gd` / `.tscn` — `ItemPickup` interactable
  that moves items into the interactor's inventory and leaves the remainder.
- `src/ui/inventory/inventory_ui.gd` / `.tscn` — visible `InventoryUI` panel
  with a 4-column slot grid, quantities and a full-inventory status.
- `src/data/items/scrap_metal.tres`, `copper_wire.tres`,
  `filter_canister.tres`, `signal_fuse.tres`.
- `src/data/item_database.tres` — the four items above.
- `tools/inventory_test.gd` / `.tscn` — model unit tests.
- `tools/pickup_test.gd` / `.tscn` — interaction → inventory → UI integration
  test.
- `docs/INVENTORY.md` — feature documentation.

### Changed

- `src/player/player.tscn` — added the `InventoryComponent` child in the
  `player_inventory` group, with 12 slots and the item database.
- `src/player/player.gd` — added the `inventory` onready reference.
- `project.godot` — added the `inventory` action (`I`).
- `src/levels/test_world.tscn` — scrap (3) and copper (2) pickups off-axis,
  plus an `InventoryUI`.
- `src/levels/game_world.tscn` — scrap (5), copper (3) and filter (1) pickups,
  plus an `InventoryUI`.
- `tools/smoke_test.gd` — checks the inventory component, database and
  `inventory` action.
- `docs/README.md`, `docs/INTERACTION.md` — document the new system and test
  commands.

### Verification

- `godot --headless --path . --quit-after 90` — no script errors.
- `inventory_test.tscn` — PASSED.
- `pickup_test.tscn` — PASSED.
- `core_test.tscn` — PASSED.
- `smoke_test.tscn` — PASSED.
- `movement_test.tscn` — PASSED.
- `interaction_test.tscn` — PASSED.

### Notes

- `add_item()` returns the amount accepted; callers keep the remainder. This
  is what lets pickups leave unfitted items in the world.
- `remove_item()` is atomic: insufficient amounts change nothing.
- Save files store item ids and quantities, resolved through
  `ItemDatabase`; unknown or malformed entries are skipped and stale slots are
  cleared before loading.
- The inventory UI binds through the `player_inventory` group, so worlds do
  not need a fragile node path.

## 2026-12-09 — Repository setup (Git + GitHub)

### Changed

- Initialised a Git repository on the `main` branch and published it as the
  public GitHub repository `lost-waves`.
- `project.godot` — removed the `MCPGameBridge` autoload and the
  `[editor_plugins]` / `[godot_mcp]` entries so a fresh clone runs without the
  local plugin.
- `.gitignore` — ignores `/addons/godot_mcp/`.
- `docs/README.md` — documents the omission.

### Verification

- `godot --headless --path . --quit-after 120` — no script errors.
- `core`, `inventory`, `pickup`, `smoke`, `movement` and `interaction` test
  scenes — PASSED.

### Notes

- The commit author is the repository owner's GitHub identity. No AI identity
  or co-author trailer is added.

## 2026-12-09 — Phase 3: resource collection and crafting

### Added

- `src/world/resources/resource_definition.gd` — `ResourceDefinition` resource
  (`resource_id`, `display_name`, `item`, `yield_per_collection`,
  `max_quantity`, `collection_duration`, `required_tool`, `respawn_time`).
- `src/world/resources/resource_node.gd` / `.tscn` — `ResourceNode`
  interactable. Collects into the interactor's inventory, keeps remainders,
  enforces a cooldown, hides on depletion and optionally respawns.
- `src/data/resources/scrap_deposit.tres`, `copper_deposit.tres` — scrap
  (yield 2, max 6) and copper (yield 2, max 4) deposits, 0.15s cooldown.
- `src/gameplay/crafting/recipe_ingredient.gd` — `RecipeIngredient`.
- `src/gameplay/crafting/crafting_recipe.gd` — `CraftingRecipe` with
  ingredients, output, optional station and unlock flag.
- `src/gameplay/crafting/recipe_database.gd` — `RecipeDatabase` lookup.
- `src/gameplay/crafting/crafting_system.gd` — `CraftingSystem` with
  `can_craft()`, `get_validation_reason()`, `craft()`,
  `craft_recipe_by_id()` and completion/failure signals.
- `src/data/recipes/signal_fuse.tres`, `filter_canister.tres`,
  `src/data/recipe_database.tres` — two station-free recipes.
- `src/ui/crafting/crafting_ui.gd` / `.tscn` — `CraftingUI`, a live recipe
  list with `1`-`9` hotkeys and a `C` toggle.
- `tools/resource_test.gd` / `.tscn` — collection, cooldown and depletion
  integration test.
- `tools/crafting_test.gd` / `.tscn` — standalone model tests plus world/UI
  crafting test.
- `docs/RESOURCES.md`, `docs/CRAFTING.md` — feature documentation.

### Changed

- `src/gameplay/inventory/inventory_component.gd` — added
  `can_fit_after_removal()`, which simulates ingredient consumption and output
  capacity without mutating slots. Crafting uses it for atomic validation.
- `src/player/player.tscn` — added the `CraftingSystem` child in the
  `player_crafting` group, wired to `../InventoryComponent` and the recipe
  database.
- `src/player/player.gd` — added the `crafting` onready reference.
- `project.godot` — added the `crafting` action on `C`; removed `C` from the
  `crouch` action, so crouch is `Ctrl` only.
- `src/levels/test_world.tscn` — scrap/copper deposits at `z = -7` and a
  `CraftingUI`.
- `src/levels/game_world.tscn` — scrap/copper deposits at `(±3, 0, -6)` and a
  `CraftingUI`.
- `tools/smoke_test.gd` — checks the crafting system, recipe database and
  `crafting` action.
- `docs/README.md`, `docs/INVENTORY.md`, `docs/MOVEMENT.md`,
  `docs/INTERACTION.md` — new systems, controls and test commands.

### Verification

- `godot --headless --path . --import` — registered the new global classes.
- `godot --headless --path . --quit-after 120` — no script errors.
- `core_test.tscn` — PASSED.
- `inventory_test.tscn` — PASSED.
- `pickup_test.tscn` — PASSED.
- `smoke_test.tscn` — PASSED.
- `movement_test.tscn` — PASSED.
- `interaction_test.tscn` — PASSED.
- `resource_test.tscn` — PASSED (focus, prompt, yields, cooldown, depletion,
  signals, refused interaction).
- `crafting_test.tscn` — PASSED (empty/insufficient/no-space atomicity,
  success, UI binding, live rows, UI craft, toggle).

### Notes

- Crafting is atomic: all ingredients and the output capacity are validated
  before any slot changes. Output capacity is checked **after** ingredients are
  removed, so a full inventory can still craft when the consumed stacks free
  space.
- `collection_duration` is an instant-yield cooldown for now; a hold-to-collect
  pass can reuse it. `respawn_time` is implemented but current deposits use
  `0`. `required_tool`, `required_station`, `unlocked` and `persistent_id` are
  wired as forward-compatible stubs.
- The crafting panel is keyboard-first because the mouse is captured during
  play. It ignores mouse input and does not pause the game.

## 2026-12-09 — Inventory/crafting UI polish and project state cache

### Added

- `src/ui/shared/ui_theme.gd` — `UITheme`, the shared amber/brown palette
  (`BG_PANEL`, `BG_CARD`, `BG_SLOT`, borders, text) and helpers for panel,
  slot, card and separator styles plus category colours.
- `docs/PROJECT_STATE.md` — compact snapshot of the roadmap, current phase,
  controls, data contracts, test commands, docs and next action. Linked from
  `docs/README.md` as the first thing to read.

### Changed

- `src/ui/inventory/inventory_ui.gd` / `.tscn` — restyled with `UITheme`;
  added a header count (`used / total SLOTS`), category colour swatches, slot
  numbers, dimmed empty slots and bottom-aligned quantities. The panel is
  taller and uses the shared border/corner style.
- `src/ui/crafting/crafting_ui.gd` / `.tscn` — replaced plain labels with
  recipe cards: hotkey chip, output quantity, live ingredient counts (amber
  when satisfied, red when missing), status line and a brighter border for
  ready recipes. Added a header recipe count and a scroll area.
- `docs/INVENTORY.md`, `docs/CRAFTING.md` — document the new panel structure
  and shared theme.
- `docs/README.md` — links `PROJECT_STATE.md` and requires updating it when
  the phase/status changes.

### Verification

- `godot --headless --path . --import` — registered `UITheme`.
- `godot --headless --path . --quit-after 120` — no script errors.
- Rendered a temporary UI preview scene (scrap/copper/filter/fuse states) and
  inspected the result; the preview scene was deleted afterwards.
- `inventory_test.tscn` — PASSED.
- `pickup_test.tscn` — PASSED (including `get_displayed_item_names()`).
- `crafting_test.tscn` — PASSED (including row text and craftable states).
- `core`, `smoke`, `movement`, `interaction`, `resource` — PASSED.

### Notes

- Both panels remain presentation-only; no inventory or crafting rules moved
  into the UI.
- `get_displayed_item_names()` and `get_row_texts()` keep their public shape so
  the existing integration tests still describe visible content.
- Phase 4 (suit and health) remains the next roadmap phase.

## 2026-12-09 — Phase 4: suit and health

### Added

- `src/gameplay/suit/suit_definition.gd` — `SuitDefinition`, the tuning
  resource for oxygen, temperature, contamination, integrity and the survival
  update interval.
- `src/gameplay/suit/suit_component.gd` — `SuitComponent`: controlled-interval
  simulation, oxygen drain, temperature regulation, contamination/integrity
  mutators, warnings, damage bands and `suit_changed` / `warnings_changed`
  signals. Damage scales from 1x at full integrity to 2x at zero.
- `src/gameplay/health/health_component.gd` — `HealthComponent`: health,
  damage, healing, death state, and the `health_changed`, `damaged`, `healed`
  and `died` signals.
- `src/data/suit/default_suit.tres` — 180 oxygen, 0.6/s drain, 21 C normal,
  35 C warning, 42 C damage, 100 contamination, 100 integrity, 0.5 s tick.
- `src/world/hazards/hazard_base.gd` — `HazardBase` trigger volume with
  contamination/heat/integrity effects and a controlled tick.
- `src/world/hazards/toxic_spores.gd` / `.tscn` — `ToxicSpores` contamination
  hazard with a translucent green volume and label.
- `src/ui/helmet_hud/helmet_hud.gd` / `.tscn` — `HelmetHUD` with oxygen,
  temperature, contamination, integrity and health bars, formatted values and
  a combined warning line. Binds through `player_suit` / `player_health`.
- `src/player/player_audio_component.gd` — procedural looping breathing noise
  and warning beep, with a low-oxygen volume/pitch shift. Playback is skipped
  in headless runs; streams are still generated.
- `tools/suit_test.gd` / `.tscn` — model and world integration coverage.
- `docs/SUIT_HEALTH.md` — architecture, tuning, API, HUD, audio, hazards and
  tuning notes.

### Changed

- `src/player/player.tscn` — added `HealthComponent`, `SuitComponent` (default
  definition, health link) and `PlayerAudioComponent`; groups `player_health`
  and `player_suit`.
- `src/player/player.gd` — exposes the new components, connects
  `HealthComponent.died` to `_on_died()`, and emits `EventBus.player_died`
  before calling `GameManager.game_over()`.
- `src/levels/test_world.tscn` — added `HelmetHUD` and a fast `ToxicSpores` at
  `(6, 0, 0)` (`120/s`, `0.25 s` tick), clear of the existing interaction-ray
  targets.
- `src/levels/game_world.tscn` — added `HelmetHUD` and a `ToxicSpores` at
  `(8, 0, -6)` with the default `18/s` rate.
- `docs/README.md` — added `SUIT_HEALTH.md`, the suit/health/hazard domains,
  the suit test and the `--quit-after 120` check.
- `docs/CORE.md` — documented that the player, not health, emits
  `player_died` and calls `game_over()`.
- `docs/PROJECT_STATE.md` — Phase 4 marked done, Phase 5 marked next, systems,
  data contracts, tests and docs updated.

### Verification

- `godot --headless --path . --import` — registered the new global classes.
- `godot --headless --path . --quit-after 120` — no script/parse errors.
- Rendered a temporary HUD/hazard preview scene with contamination and heat
  warnings, inspected the layout and deleted the preview scene.
- `suit_test.tscn` — PASSED: default values, clamping, warning bands, reset,
  suffocation/heat/toxin damage, integrity damage scaling, health healing and
  death, HUD binding, audio state, hazard contamination, exit,
  decontamination and the player death/game-over path.
- `core`, `inventory`, `pickup`, `smoke`, `movement`, `interaction`,
  `resource`, `crafting` — PASSED.

### Notes

- The survival simulation runs every `SuitDefinition.update_interval` (0.5 s),
  not every rendered frame; `advance(seconds)` remains available for exact
  tests.
- Health damage is always explicit: `SuitComponent` calls
  `HealthComponent.apply_damage()` with `suffocation`, `heat` or
  `contamination` as the source.
- Contamination has no passive decay yet; oxygen refills, decontamination and
  integrity repair will be consumable-driven in a later content pass.
  `filter_canister` remains unused.
- The toxic-spore test hazard is intentionally fast so the HUD and audio
  warning bands are reached in about a second; the gameplay hazard uses the
  slower default.
- Player death ends the session through `GameManager`; there is no respawn or
  death screen yet.



