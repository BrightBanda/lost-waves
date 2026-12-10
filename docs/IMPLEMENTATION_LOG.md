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
- Player death ends the session through `GameManager`; the death screen and
  respawn flow were added immediately afterwards (next entry).

## 2026-12-09 — Death screen and respawn

### Added

- `src/ui/death_screen/death_screen.gd` / `.tscn` — full-screen `DeathScreen`
  overlay with a paused session, cause line, focused `RESPAWN` button and
  `Enter` / `Space` / `R` support. Runs with `PROCESS_MODE_ALWAYS` so it keeps
  working while the tree is paused.
- Cause labels from the last `HealthComponent.damaged` source:
  `OXYGEN DEPLETION`, `THERMAL FAILURE`, `TOXIC EXPOSURE` or `VITAL FAILURE`.
- `Player.respawn()` — restores the spawn transform captured on ready, clears
  velocity/movement state, resets the state machine, health and suit, and
  resets the camera view. Inventory is kept.
- `FirstPersonCamera.reset_view()` — clears pitch and head bob for respawn.

### Changed

- `src/core/game_manager.gd` — `game_over()` now enters `GAME_OVER`, pauses the
  tree and releases the mouse. `start_game()` remains the respawn/resume path.
- `src/player/player.gd` — captures the initial transform and implements
  `respawn()`.
- `src/levels/test_world.tscn`, `game_world.tscn` — added the `DeathScreen`.
- `tools/core_test.gd` — checks that `game_over()` pauses and `start_game()`
  unpauses.
- `tools/suit_test.gd` — checks that death shows the screen, reports the
  cause, pauses, then respawns with full health/suit at the spawn point.
- `docs/SUIT_HEALTH.md`, `docs/CORE.md`, `docs/README.md`,
  `docs/PROJECT_STATE.md` — document the death/respawn flow.

### Verification

- `godot --headless --path . --import` — registered `DeathScreen`.
- `godot --headless --path . --quit-after 120` — no script/parse errors.
- Rendered a temporary death-screen preview with a toxic-exposure cause and
  inspected the overlay; the preview scene was deleted afterwards.
- `core_test.tscn` — PASSED.
- `suit_test.tscn` — PASSED, including death-screen visibility, cause text,
  pause state, respawn health/oxygen/contamination and spawn position.
- `inventory`, `pickup`, `smoke`, `movement`, `interaction`, `resource`,
  `crafting` — PASSED.

### Notes

- Respawn keeps the inventory and returns to one spawn point per world. Staged
  checkpoints and save-backed respawns are later work.
- The death screen is scene-owned like the HUD; no new autoload was added.
- `GameManager.game_over()` now owns the death pause and mouse release, keeping
  session-level pause behavior in one place.


## 2026-12-09 — Phase 5: radio and power

### Added

- `src/world/radio/radio_network.gd` — `RadioNetwork` autoload. Registry of
  stations by stable ID, coverage queries (`is_position_covered`,
  `get_signal_at`, `get_covering_stations`), status/range change signals,
  save/load.
- `src/world/radio/radio_station_definition.gd` — `RadioStationDefinition`
  tuning resource: station_id, base/max range, base/max power cost, primary
  flag, upgrade tiers with range/power_cost per tier.
- `src/world/radio/radio_station.gd` / `.tscn` — `RadioStation` scene node.
  Wires a `PowerComponent`, tracks operational state based on power, computes
  current range from tier + power, emits signals on activation/deactivation/
  range/upgrade changes, auto-registers/unregisters with `RadioNetwork`.
- `src/world/radio/relay_station.tscn` — Relay station variant with dish
  mesh, smaller solar panel, same script.
- `src/world/power/power_component.gd` — `PowerComponent` node. Generation,
  storage capacity, consumption, generator/consumer/battery flags, controlled
  `advance(delta)` tick, `add_energy`/`remove_energy`, fill ratio, save/load.
- `src/data/radio/primary_tower.tres` — Primary tower definition (50–300 m,
  20–100 W, 3 upgrade tiers).
- `src/data/radio/relay_station.tres` — Relay station definition (30–150 m,
  10–40 W, 3 upgrade tiers).
- `src/data/power/solar_generator.tres`, `station_battery.tres` — Power
  presets.
- `src/world/power/power_generator.tscn` — Standalone generator scene.
- `tools/radio_test.gd` / `.tscn` — Headless test: network autoload, station
  registration, definitions, signal coverage, power tick, upgrade range change.
- `docs/RADIO_POWER.md` — Architecture, API, tuning, scenes, signals, save/load.

### Changed (HUD integration)

- `src/ui/helmet_hud/helmet_hud.gd` — Added SIGNAL row, signal strength
  percentage, station ID display, SIGNAL WEAK/LOST warnings in status line.
  Binds to `RadioNetworkSystem` and player group in `_bind()`.
- `src/levels/test_world.tscn` — Added `PrimaryTower` so suit tests have signal
  coverage for HUD nominal checks.

### Changed

- `project.godot` — Added `RadioNetworkSystem` autoload.
- `src/levels/game_world.tscn` — Added `PrimaryTower` at `(0, 0, -12)` with
  `primary_tower.tres`, `RelayStationAlpha` at `(-15, 0, 10)` with
  `relay_station.tres`.
- `docs/README.md` — Added `RADIO_POWER.md` to doc index.
- `docs/PROJECT_STATE.md` — Phase 5 marked done, Phase 6 next, systems table
  updated, data contracts, test commands, docs index updated.

### Verification

- `godot --headless --path . --import` — registered new global classes.
- `godot --headless --path . --quit-after 120` — no script/parse errors.
- All existing tests pass: core, smoke, movement, interaction, inventory,
  pickup, resource, crafting, suit.
- `radio_test.tscn` — PASSED: autoload exists, both stations register,
  definitions correct, signal covers player spawn, power advances, upgrade
  increases range.

### Notes

- Stations are scene-owned; no new autoload for stations themselves.
  `RadioNetwork` is the only new autoload.
- `RadioStation` auto-registers in `_ready()` and unregisters in `_exit_tree()`
  via the `RadioNetworkSystem` autoload reference.
- Power simulation runs on `PowerComponent.advance(delta)` called from
  `RadioStation._physics_process`.
- Upgrade tiers only increase range when the station has sufficient stored
  energy for that tier's `power_cost`.
- `filter_canister` remains unused; suit consumables deferred to later pass.
- Signal model is simple radius falloff; terrain occlusion and interference
  are Phase 6+ work.
- Stable `station_id` on `RadioStationDefinition` enables save/load and
  network registry without fragile node paths.

## 2026-12-10 — World generation Phase 1: spherical planet prototype

### Added

- `src/world/planet/planet_config.gd` — `PlanetConfig` resource: generation
  version, seed, radius, resolution, amplitude, noise frequency/octaves,
  collision resolution, `fingerprint()`.
- `src/world/planet/planet_terrain_noise.gd` — `PlanetTerrainNoise`
  deterministic direction-sampled displacement using `FastNoiseLite`.
- `src/world/planet/planet_mesh_builder.gd` — `PlanetMeshBuilder`: six-face
  cube-sphere, welded shared edges/corners, outward smooth normals, Godot
  clockwise winding, collision faces.
- `src/world/planet/planet_body.gd` / `.tscn` — `PlanetBody` scene node that
  builds mesh and `ConcavePolygonShape3D` collision on ready.
- `src/data/planet/default_planet.tres` — seed 1337, radius 500 m, resolution
  32, amplitude 12 m.
- `src/levels/planet_world.tscn` / `.gd` — prototype planet scene; places the
  player on the surface. Not the project main scene.
- `tools/planet_test.gd` / `.tscn` — headless geometry test: six faces,
  welding, watertightness, normals, determinism, seed sensitivity, collision
  and player landing.

### Notes

- Face edges and corners are welded by quantizing the direction at `1e-5`.
- Normals are accumulated from welded triangles, so seams do not shade
  differently.
- Triangles are wound counter-clockwise for outward normals and then reversed
  because Godot treats clockwise triangles as front faces. Without this the
  one-sided collision lets the player fall through the sphere.
- No UVs; the material is triplanar-capable to avoid cube-sphere UV seams.
- Measured at resolution 32: 6,146 vertices, 12,288 triangles, ~50–60 ms.
- `run/main_scene` is unchanged; the flat `game_world.tscn` remains playable.

## 2026-12-10 — World generation Phase 2: planetary movement and gravity

### Changed

- `src/player/player.gd` — optional `planet` reference with `planets` group
  fallback; radial `up`; surface-aligned basis with heading preservation;
  tangent-plane accelerate/decelerate; gravity along `-up`; planetary jump
  helpers; `snap_to_surface()` and `set_spawn_transform()`.
- `src/core/resources/scripts/movement_data.gd` — added
  `planet_orientation_speed` (18) and `planet_ground_stick_speed` (1 m/s).
- `src/core/components/first_person_camera.gd` — yaw uses
  `rotate_object_local(UP)` so it turns around the local up; head bob measures
  tangent speed.
- `src/player/states/jump_state.gd` — uses `launch()`, `cut_jump()` and
  `get_vertical_speed()` instead of `velocity.y`.
- `src/world/planet/planet_body.gd` — joins the `planets` group.
- `src/levels/planet_world.gd` — wires the planet, snaps the player to the
  surface and registers the spawn transform.

### Added

- `tools/planet_movement_test.gd` / `.tscn` — headless planetary movement
  test: initial alignment, full great-circle circumnavigation across cube
  faces, surface contact, continuity and planetary jump.

### Verification

- `godot --headless --path . --import` — registered the new global classes.
- All existing gameplay tests pass unchanged: core, smoke, movement,
  interaction, inventory, pickup, resource, crafting, suit, radio.
- `planet_test.tscn` — PASSED: six faces, welded/watertight mesh, unit outward
  normals, deterministic seed, collision, player lands on the surface.
- `planet_movement_test.tscn` — PASSED: 580 frames / 96.3 m circumnavigation
  on a 15 m planet, 4 faces, returned within 2.29 m, grounded every frame,
  max radial error 0.02 m, max body lag 7°, jump clears 0.86 m.

### Notes

- Flat levels (`game_world.tscn`, `test_world.tscn`, `playground.tscn`) do not
  reference a planet, so they keep the original global-Y controller path.
- Planetary gravity is radial toward the `PlanetBody` origin; `up` is the
  opposite direction. `up_direction` is radial so slope limits stay meaningful.
- The body aligns to the floor normal when grounded and to radial up in the
  air, with the current heading projected onto the tangent plane.
- Chunking, layered terrain, biomes, landmarks and persistence remain later
  phases; see `docs/PLANET.md`.

## 2026-12-10 — World generation Phase 3: fixed-resolution chunk streaming

### Added

- `src/world/planet/planet_chunk.gd` — `PlanetChunk`: one fixed-resolution
  chunk with a chunk-local `ArrayMesh`, lazy `ConcavePolygonShape3D` collision,
  and collision removal without unloading the visual mesh.
- `src/world/planet/planet_chunk_manager.gd` — `PlanetChunkManager`: stable
  `Vector3i(face, chunk_x, chunk_y)` keys, lookup of chunk centres, nearest-chunk
  detection, visual load radius, collision radius, viewer tracking through
  `viewer_path` or the `players` group, and load/unload bookkeeping.
- `tools/planet_chunk_test.gd` / `.tscn` — headless Phase 3 test.

### Changed

- `src/world/planet/planet_mesh_builder.gd` — added `face_direction()`,
  `surface_point()`, `build_chunk()` and direction-only finite-difference
  normals. The Phase 1 full-mesh builder remains for reference tests.
- `src/world/planet/planet_body.gd` — now owns a `PlanetChunkManager`, loads the
  initial chunk ring, reports loaded totals, and exposes `refresh_chunks()`.
- `src/world/planet/planet_body.tscn` — replaced the single mesh/static body
  with the chunk manager.
- `src/world/planet/planet_config.gd` — added `chunks_per_face` and
  `chunk_resolution`, plus `chunked_face_resolution()`. The fingerprint now
  includes the chunk layout. Removed the obsolete `collision_resolution`
  setting; chunk collision uses the chunk resolution.
- `src/data/planet/default_planet.tres` — explicit 4×4 chunks per face and
  8 cells per chunk edge (32 samples across a face).
- `src/levels/planet_world.gd` — preloads chunks at the player spawn.
- `tools/planet_test.gd` — validates chunk-manager collision instead of the old
  single collision shape.
- `docs/PLANET.md`, `docs/PROJECT_STATE.md`, `docs/README.md` — Phase 3
  architecture, limits, status, chunk coordinates and test command.

### Verification

- `godot --headless --path . --import` — new classes registered, no parse
  errors.
- `planet_chunk_test.tscn` — PASSED: all 54 test chunks valid, 866 shared grid
  samples covered, seam positions within 0.00001 m, seam normals within 0.0000°,
  33 chunks loaded / 9 with collision, old viewer chunk unloaded after moving to
  the opposite pole, same chunk set and vertices after returning, three repeated
  load/unload cycles consistent, player rests on streamed collision.
- `planet_test.tscn` — PASSED with chunked `PlanetBody`.
- `planet_movement_test.tscn` — PASSED unchanged on chunked collision:
  580 frames / 96.3 m, 4 faces, return within 2.28 m, grounded every frame.
- Full suite passes: core, smoke, movement, interaction, inventory, pickup,
  resource, crafting, suit, radio, planet, planet_movement, planet_chunk.
- Main scene still loads; only the pre-existing radio-station
  `InteractionArea` warnings remain.

### Notes

- Chunk meshes are local to their displaced centre to preserve precision and
  keep tight AABBs. Seam positions come from identical global face coordinates.
- Chunk normals are a function of surface direction only, so neighbouring
  chunks and cube faces agree without stitching.
- Streaming is synchronous and only recalculates when the nearest chunk changes.
  Background generation, LOD and persistence remain later work.

## 2026-12-10 — World generation Phase 4: layered natural terrain

### Added

- `src/world/planet/planet_terrain.gdshader` — elevation/slope terrain palette:
  lowland, mid, highland and exposed-rock colours.
- `src/world/planet/planet_terrain_material.gd` — `PlanetTerrainMaterial`
  resource with exported colours and slope thresholds; builds the shader
  material and supplies planet radius, height range and centre uniforms.
- `src/data/planet/default_terrain_material.tres` — default terrain palette.
- `tools/planet_terrain_test.gd` / `.tscn` — headless Phase 4 test.

### Changed

- `src/world/planet/planet_terrain_noise.gd` — replaced the single noise field
  with three deterministic direction-sampled layers: broad continental FBM,
  ridged mountains gated by a continental mask, and fine detail. Added
  `height_components()` for per-layer contribution; normalised weights keep the
  combined height inside the configured amplitude.
- `src/world/planet/planet_config.gd` — replaced `noise_frequency` and
  `noise_octaves` with continental, mountain and detail frequency/octave/weight
  settings plus the mountain mask range. Fingerprint now includes every layer
  parameter.
- `src/data/planet/default_planet.tres` — explicit layered terrain defaults.
- `src/world/planet/planet_body.gd` — optional `terrain_material` palette and
  shader material creation at the planet centre.
- `src/levels/planet_world.tscn` — assigns the default terrain palette.
- `tools/planet_movement_test.gd`, `tools/planet_chunk_test.gd` — layer tuning
  updated for the new config fields.
- `docs/PLANET.md`, `docs/PROJECT_STATE.md`, `docs/README.md` — Phase 4
  architecture, tuning, limits, status and test command.

### Verification

- `planet_terrain_test.tscn` — PASSED: sampled 2,048 directions; uplift up to
  8.09 m, depressions to -4.68 m, mountain contribution up to 3.53 m, detail
  peak-to-peak 3.20 m; layer components sum to the final height; height stays
  inside the amplitude band; deterministic seed and layer-weight sensitivity;
  direction-only continuity and representative face-edge continuity; layer
  settings in the fingerprint; reference mesh radius band and outward normals;
  chunks use the shader material with the correct uniforms.
- `planet_test.tscn` — PASSED with layered terrain.
- `planet_movement_test.tscn` — PASSED: circumnavigation and jump unchanged on
  chunked layered terrain.
- `planet_chunk_test.tscn` — PASSED: seam positions/normals, streaming and
  chunked player support unchanged.
- Full suite re-run after Phase 4 (core through planet_terrain) passes.

### Notes

- Water, atmosphere and biome-specific palettes are not part of this phase.
  The single terrain palette is elevation/slope driven and texture-free.
- Layer weights are normalised, so increasing one layer does not push terrain
  outside the configured radius band.
- Chunk layout, streaming and collision are independent of the noise layers;
  only `PlanetTerrainNoise` changed.

## 2026-12-10 — World generation Phase 5: biomes

### Added

- `src/world/planet/planet_biome.gd` — `PlanetBiome` resource: stable id,
  priority, elevation/temperature/moisture ranges, terrain palette and
  landmark/resource/decoration spawn-rule fields.
- `src/world/planet/planet_biome_set.gd` — `PlanetBiomeSet`: ordered biomes,
  fallback, priority sorting and a fingerprint covering ranges, spawn rules and
  palettes.
- `src/world/planet/planet_biome_map.gd` — `PlanetBiomeMap`: deterministic
  elevation, temperature and moisture fields plus biome selection.
- `src/data/planet/default_biomes.tres` — six-biome set: `polar`, `alpine`,
  `desert`, `wetland`, `highland`, `plains`.
- `src/data/planet/{polar,alpine,desert,wetland,highland,plains}.tres` — biome
  definitions and spawn-rule tuning.
- `src/data/planet/{polar,alpine,desert,wetland,highland,plains}_material.tres`
  — one terrain palette per biome.
- `tools/planet_biome_test.gd` / `.tscn` — headless Phase 5 test.

### Changed

- `src/world/planet/planet_config.gd` — added temperature/moisture frequencies,
  octaves, noise strengths and latitude/altitude temperature falloff; the
  fingerprint includes all biome-environment tuning.
- `src/world/planet/planet_mesh_builder.gd` — `build_chunk()` accepts an
  optional `PlanetBiomeMap` and returns `surface_indices`, grouping each cell's
  six indices by selected biome while preserving the combined collision stream.
- `src/world/planet/planet_chunk.gd` — creates one `ArrayMesh` surface per biome
  and assigns materials from a biome-id dictionary, with the old single-material
  path retained.
- `src/world/planet/planet_chunk_manager.gd` — passes the biome map and biome
  materials through chunk construction.
- `src/world/planet/planet_body.gd` — optional `biome_set`, biome map and
  material cache; environmental/biome/spawn queries plus `world_fingerprint()`.
- `src/world/planet/planet_terrain_material.gd` — palette fingerprint.
- `src/levels/planet_world.tscn` — assigns `default_biomes.tres`.
- `docs/PLANET.md`, `docs/PROJECT_STATE.md`, `docs/README.md` — Phase 5
  architecture, defaults, limits, status and test command.

### Verification

- `planet_biome_test.tscn` — PASSED: six valid unique biome resources; all
  environmental fields stay normalized; selected biomes contain their values;
  all six biomes appear across 4,096 sampled directions (`polar` 1,644,
  `plains` 994, `wetland` 507, `desert` 493, `highland` 370, `alpine` 88);
  poles average 0.00 temperature versus 0.95 at the equator; same-seed
  determinism; different-seed field and biome changes; direction-only and
  face-edge continuity; all chunk triangles covered by biome surfaces; 70 of 96
  default chunks span multiple biome surfaces; chunk surfaces deterministic;
  every streamed surface has a shader material; environment/biome stable after
  unload/reload; combined world fingerprint; complete spawn rules.
- Existing planet and gameplay tests re-run in the full suite after Phase 5.

### Notes

- The committed terrain tuning in `default_planet.tres`
  (`continental_frequency = 2.0`, `mountain_frequency = 20.0`) was preserved;
  Phase 5 only added the biome-environment fields and packages.
- Biome boundaries are per-triangle hard edges at the chunk resolution. No
  texture blending, water, atmosphere or vegetation yet.
- Spawn-rule payloads are ready for Phase 6 landmarks/resources and Phase 7
  decoration, but no world content consumes them yet.


## 2026-12-10 — World generation Phase 6: landmarks, resources and living decor

### Added

- `src/world/planet/planet_landmark_definition.gd` — `PlanetLandmarkDefinition`:
  reusable scene, global count, spacing, elevation/slope limits and biome tags.
- `src/world/planet/planet_resource_spawn_definition.gd` —
  `PlanetResourceSpawnDefinition`: `ResourceDefinition`, scene, count, spacing,
  elevation/slope limits, biome tags and scale range.
- `src/world/planet/planet_decor_definition.gd` — `PlanetDecorDefinition`:
  weighted scene, biome tags, elevation/slope limits and scale range.
- `src/world/planet/planet_content_set.gd` — `PlanetContentSet`: landmark,
  resource and decor arrays, spawn-area tuning, stream radii, decor budget and
  a fingerprint covering all content data.
- `src/world/planet/planet_content_manager.gd` — `PlanetContentManager`:
  deterministic global anchors, constrained placement, streamed landmark and
  deposit loading, per-chunk weighted decor and stable ids.
- `src/world/planet/planet_landmark.gd` — `PlanetLandmark` `Interactable` with
  scan prompt, `scanned` signal and pulsing beacon light.
- `src/world/planet/content/` — handcrafted primitive scenes:
  `crash_beacon`, `survey_camp`, `crashed_probe`, `scrap_deposit`,
  `copper_deposit`, `rock_cluster`, `crystal_cluster`, `dead_shrub`,
  `scrap_debris`.
- `src/data/planet/content/` — default content set plus landmark, resource and
  decor definitions, including the dedicated spawn beacon definition.
- `tools/planet_content_test.gd` / `.tscn` — headless Phase 6 test.

### Changed

- `src/world/planet/planet_mesh_builder.gd` — added public
  `surface_normal()` so props share the terrain's direction-only normals.
- `src/world/planet/planet_body.gd` — optional `content_set`, content-manager
  configuration, immediate content refresh on teleport, and content
  fingerprinting in `world_fingerprint()`.
- `src/world/planet/planet_body.tscn` — added the `PlanetContentManager` child.
- `src/levels/planet_world.tscn` — assigns `default_content.tres`.
- `docs/PLANET.md`, `docs/PROJECT_STATE.md`, `docs/README.md` — Phase 6
  architecture, content ids, status, limits, next phase and test command.

### Verification

- `planet_content_test.tscn` — PASSED: valid unique scened definitions; 10
  deterministic landmarks and 194 resource deposits; elevation/slope/biome-tag
  and spacing constraints respected; anchors sit on the displaced surface with
  unique stable ids; spawn beacon 57.9 m from the player spawn; landmarks and
  deposits load through the existing `PlanetLandmark` / `ResourceNode`
  contracts; all four decor types appeared in the spawn area and followed biome
  tags; decor left the spawn point clear; distant deposits unloaded, decor
  streamed to the opposite pole; returning reloaded exactly the same content
  ids; same seed reproduced every anchor and a changed seed changed placement.
- `planet_world.tscn` loads headlessly with 32 chunks and all content systems.
- Full suite re-run after Phase 6: 16/16 test scenes passed (core, inventory,
  pickup, smoke, movement, interaction, resource, crafting, suit, radio, planet,
  planet_movement, planet_chunk, planet_terrain, planet_biome, planet_content).

### Notes

- Initial load with terrain, biomes, anchors and decor is roughly 200–220 ms in
  the headless test environment.
- Decor is intentionally simple Godot primitives for this pass. `PackedScene`
  definitions isolate the asset swap for Blender GLBs later.
- Landmarks, deposits and decor are streamed deterministically; visited/harvested
  state is not persisted yet.
- Efficient instancing/MultiMesh, distance-based density and richer biome props
  remain Phase 7 work.

## 2026-12-10 — World generation Phase 7: MultiMesh instancing, distance LOD and new biome decor

### Added

- `PlanetDecorDefinition` extended with `visibility_distance`, `collision_radius`,
  `collision_offset` and `cast_shadow` fields for rendering and collision tuning.
- `PlanetContentSet` extended with `decor_near_distance` and `decor_far_stride`
  for LOD control.
- `src/world/planet/content/glow_moss.tscn` and `ice_shard.tscn` — two new
  biome-specific decor scenes with emissive materials.
- `src/data/planet/content/glow_moss.tres` and `ice_shard.tres` — definitions
  for wetland/temperate and polar/alpine biomes respectively.

### Changed

- `src/world/planet/planet_content_manager.gd` — full decor pipeline rewrite:
  - Decor placements are recorded per loaded chunk with transform, scale,
    normal and definition.
  - `_build_decor_batches()` groups records by definition, bakes a single
    `ArrayMesh` per decor type via `SurfaceTool`, and creates two
    `MultiMeshInstance3D` nodes: a full-detail "near" batch (visible up to
    `decor_near_distance`) and a sparse "far" batch (every
    `decor_far_stride` record, visible from `decor_near_distance` to the
    definition's `visibility_distance`).
  - Per-chunk `StaticBody3D` with batched `SphereShape3D` collisions for any
    decor with `collision_radius > 0`.
  - Visibility ranges on `MultiMeshInstance3D` implement GPU-side culling.
  - `_bake_decor_mesh()` extracts and merges meshes from the source scene,
    preserving materials.
- `tools/planet_content_test.gd` — new assertions for MultiMesh batches,
  instance counts, visibility ranges, surface materials and collision shape
  counts.
- `docs/PLANET.md`, `docs/PROJECT_STATE.md`, `docs/README.md` — Phase 7
  architecture, content ids, status, limits, next phase and test command.

### Verification

- `planet_content_test.tscn` — PASSED: 6 decor types in the spawn area,
  batched MultiMesh rendering, near-instance counts match record counts,
  far batches generated (91 in the default run), collidable decor contributes
  chunk collisions, every batch has instances, a visibility range and surface
  materials.
- Full suite re-run after Phase 7: **16/16 test scenes passed**.
- `planet_world.tscn` loads headlessly with 32 chunks and all content systems.
- Initial load with terrain, biomes, landmarks, resources and batched decor:
  roughly **210–230 ms** in the headless test environment.

### Notes

- Decor remains deterministic: same world seed reproduces identical transforms
  and LOD assignments.
- `glow_moss` and `ice_shard` are simple primitive scenes; Blender GLB swaps
  are isolated to the `PackedScene` definition.
- Visited landmark and harvested deposit persistence is not implemented yet.

## 2026-12-10 — World generation Phase 8: save/restore persistence and fingerprint validation

### Added

- `PlanetContentManager.get_mutable_state()` — collects `visited`/`scan_count`
  from loaded `PlanetLandmark` nodes and `available_quantity`/`_respawn_left`
  from loaded `ResourceNode` nodes.
- `PlanetContentManager.apply_mutable_state()` — reapplies saved state to
  currently loaded content nodes.
- `PlanetBody.save_world_state()` — returns a dictionary containing the
  generation version, world fingerprint and content mutable state.
- `PlanetBody.load_world_state()` — validates the fingerprint against the
  current world and applies content state; returns `false` on mismatch.
- `tools/planet_persistence_test.gd` / `.tscn` — headless Phase 8 test covering
  save/restore of visited landmarks and harvested deposits, fingerprint
  validation, and regeneration anchor stability.

### Changed

- `src/world/planet/planet_content_manager.gd` — added mutable state API.
- `src/world/planet/planet_body.gd` — added save/restore API and fingerprint
  validation.
- `docs/PLANET.md`, `docs/PROJECT_STATE.md`, `docs/README.md` — Phase 8
  architecture, content ids, status, limits, next phase and test command.

### Verification

- `planet_persistence_test.tscn` — PASSED: landmark visited state and scan
  count restored; resource quantity and respawn timer restored; fingerprint
  mismatch correctly rejects incompatible saves; regeneration preserves world
  fingerprint and content anchor positions.
- Full suite re-run after Phase 8: **17/17 test scenes passed** (core,
  inventory, pickup, smoke, movement, interaction, resource, crafting, suit,
  radio, planet, planet_movement, planet_chunk, planet_terrain, planet_biome,
  planet_content, planet_persistence).
- `planet_world.tscn` loads headlessly with all systems active.
- Initial load with terrain, biomes, landmarks, resources, batched decor and
  persistence APIs: roughly **210–240 ms** in the headless test environment.

### Notes

- Persistence is opt-in: call `save_world_state()` on world unload and
  `load_world_state()` after regeneration.
- Fingerprint includes config, biome set and content set, so any change to
  terrain, biome ranges or content definitions invalidates saves.
- Profiling, terrain/chunk LOD and further optimization remain Phase 9 work.
