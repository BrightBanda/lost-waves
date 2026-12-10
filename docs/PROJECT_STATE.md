# Project state cache

Read this first when asked "what's next". It is a short snapshot of the
roadmap, current state and commands; it does not replace the feature docs or
`IMPLEMENTATION_LOG.md`.

Last updated: 2026-12-10 (planet Phase 8 complete; gameplay Phase 6 next)

## Current status

| Phase | Status |
|---|---|
| 1 — Project foundation | Done |
| 2 — Inventory | Done |
| 3 — Resource collection and crafting | Done |
| 4 — Suit and health | Done |
| 5 — Radio and power | **Done** |
| 6 — Exploration and radar | **Next** |
| 7 — Puzzles and relay restoration | Not started |
| 8 — Hazards and world content | Not started |
| 9 — Save/load and ending | Not started |

### Phase 4 delivered

`SuitComponent` (oxygen, temperature, contamination, integrity), player
`HealthComponent` wiring, a controlled survival tick, `HelmetHUD`,
procedural breathing/warning audio, a paused `DeathScreen` with respawn, and a
`ToxicSpores` test hazard. A fast hazard in `test_world.tscn` at `(6, 0, 0)`
crosses the warning bands quickly; the gameplay hazard is at `(8, 0, -6)` in
`game_world.tscn`.

### Phase 5 delivered

`RadioNetwork` autoload registry, `RadioStation` with `RadioStationDefinition`
tuning, `PowerComponent` for generation/storage/consumption, primary tower and
relay station scenes in `game_world.tscn`. Tower at `(0, 0, -12)` with 50 m base
range (upgradable to 300 m), relay at `(-15, 0, 10)` with 30 m base range
(upgradable to 150 m). Solar generator + battery on each station. Stations
auto-register with network on ready. Signal coverage queries work via
`RadioNetwork.is_position_covered()` and `get_signal_at()`. Upgrade tiers
increase range when powered. Save/load support for station state.

### World generation track (parallel)

The spherical-planet plan in
`DEAD_FREQUENCY_World_Generation_Implementation_Plan.txt` runs on its own phase
ladder alongside the gameplay phases above. See `docs/PLANET.md`.

| Planet phase | Status |
|---|---|
| 1 — Sphere prototype | **Done** |
| 2 — Planetary movement | **Done** |
| 3 — Fixed-resolution chunks | **Done** |
| 4 — Natural terrain | **Done** |
| 5 — Biomes | **Done** |
| 6 — Landmarks/resources | **Done** |
| 7 — Decoration / instancing | **Done** |
| 8 — Persistence / save-restore | **Done** |
| 9 — Profiling / optimization | **Next on this track** |

Delivered: `PlanetConfig`, deterministic layered continental/mountain/detail
noise, welded cube-sphere reference mesh, fixed-resolution chunk streaming
through `PlanetChunkManager`/`PlanetChunk` (near chunk loading, distant
unloading, selective per-chunk collision, matching seam positions and normals),
an elevation/slope terrain shader palette, deterministic biome resources with
temperature/moisture fields, per-biome chunk materials and spawn-rule payloads,
deterministic landmarks and resource deposits, biome-driven decor (rocks,
crystals, shrubs, scrap, glow moss and ice shards) batched into MultiMesh
with near/far LOD and distance-based visibility, save/restore of visited
landmarks and harvested deposits via world fingerprint validation, a separate
prototype world `src/levels/planet_world.tscn`, and an optional planetary mode
on the existing player (radial gravity, surface alignment, tangent movement,
planetary jump). The flat `game_world.tscn` and all gameplay phases are
unchanged; `run/main_scene` still points at the flat world.


## Roadmap quick reference

| Phase | Deliverable | Acceptance |
|---|---|---|
| 1 | Movement, camera, interaction, GameManager, EventBus, worlds | Move and interact |
| 2 | Items, stacks, slots, pickup, inventory UI | Collect and stack items |
| 3 | Resource nodes, recipes, atomic crafting, crafting UI | Collect and craft |
| 4 | Suit + health, controlled survival ticks, HUD, audio | Hazard changes stats/HUD/audio |
| 5 | Radio stations, towers, power, signal range | Station upgrade changes coverage |
| 6 | Discovery, map rendering, radar, scanning | Relay reveals terrain, not all hazards |
| 7 | Puzzle lifecycle, circuit puzzle, relay restoration | Solve puzzle, network expands |
| 8 | Toxic spores, geothermal vents, warnings, content | Prepare before dangerous areas |
| 9 | Save/load, stable IDs, ending sequence | Restore progress and finish transmission |

## Implemented systems

| Area | Main files |
|---|---|
| Core | `src/core/event_bus.gd`, `src/core/game_manager.gd` |
| Player | `src/player/player.gd/.tscn`, `src/player/states/`, `src/player/interaction_component.gd`, `src/player/player_audio_component.gd` |
| Interaction | `src/gameplay/interaction/interactable.gd`, `simple_interactable.gd` |
| Inventory | `src/gameplay/inventory/` |
| Crafting | `src/gameplay/crafting/`, `src/data/recipes/` |
| Suit / health | `src/gameplay/suit/`, `src/gameplay/health/`, `src/data/suit/default_suit.tres` |
| Hazards | `src/world/hazards/` (`HazardBase`, `ToxicSpores`) |
| Resources | `src/world/resources/`, `src/data/resources/` |
| Radio / Power | `src/world/radio/`, `src/world/power/`, `src/data/radio/`, `src/data/power/` |
| Planet generation | `src/world/planet/`, `src/data/planet/`, `src/levels/planet_world.tscn` |
| UI | `src/ui/shared/ui_theme.gd`, `src/ui/inventory/`, `src/ui/crafting/`, `src/ui/helmet_hud/`, `src/ui/death_screen/` |
| Worlds | `src/levels/game_world.tscn`, `test_world.tscn`, `playground.tscn` |

## Controls

| Action | Key |
|---|---|
| Move / jump | `WASD` / `Space` |
| Sprint / crouch | `Shift` / `Ctrl` |
| Interact | `E` |
| Inventory | `I` |
| Crafting panel | `C` |
| Craft recipe 1–9 | `1`–`9` |
| Respawn (death screen) | `Enter` / `Space` / `R` or click |
| Pause / release mouse | `Esc` |

## Data contracts

- Item ids: `scrap_metal`, `copper_wire`, `filter_canister`, `signal_fuse`.
- Resource ids: `scrap_deposit`, `copper_deposit`.
- Recipe ids: `signal_fuse`, `filter_canister`.
- Recipes: fuse = 3 scrap + 2 copper; filter = 2 scrap + 1 copper.
- Hazard id: `toxic_spores` (contamination).
- Station ids: `primary_tower`, `relay_alpha`.
- Suit tuning: `src/data/suit/default_suit.tres`.
- Planet config: `src/data/planet/default_planet.tres` (seed 1337, radius 500,
  4×4 chunks per face, 8 cells per chunk edge).
- Planet save key: `PlanetBody.world_fingerprint()` (config + biome set +
  content set).
- Chunk key: `Vector3i(face, chunk_x, chunk_y)`; stable across unload/reload.
- Content set: `src/data/planet/content/default_content.tres`.
- Content anchors: `landmark:<definition>:<index>` and
  `resource:<definition>:<index>`; loaded nodes expose these ids.
- Landmark ids: `crash_beacon`, `survey_camp`, `crashed_probe`; resource spawn
  ids: `scrap`, `copper`; decor ids: `rock_cluster`, `crystal_cluster`,
  `dead_shrub`, `scrap_debris`, `glow_moss`, `ice_shard`.
- Terrain palette: `src/data/planet/default_terrain_material.tres`.
- Biome set: `src/data/planet/default_biomes.tres`.
- Biome ids: `polar`, `alpine`, `desert`, `wetland`, `highland`, `plains`.
- Biome spawn rules: `PlanetBiome.spawn_rules()` / `PlanetBody.get_spawn_rules_at()`.
- Keep ids stable once saved content exists.

## Test commands

```bash
godot --headless --path . --import                       # after new class_name scripts
godot --headless --path . --quit-after 120               # parse/world check
godot --headless --path . res://tools/core_test.tscn
godot --headless --path . res://tools/inventory_test.tscn
godot --headless --path . res://tools/pickup_test.tscn
godot --headless --path . res://tools/smoke_test.tscn
godot --headless --path . res://tools/movement_test.tscn
godot --headless --path . res://tools/interaction_test.tscn
godot --headless --path . res://tools/resource_test.tscn
godot --headless --path . res://tools/crafting_test.tscn
godot --headless --path . res://tools/suit_test.tscn
godot --headless --path . res://tools/radio_test.tscn
godot --headless --path . res://tools/planet_test.tscn
godot --headless --path . res://tools/planet_movement_test.tscn
godot --headless --path . res://tools/planet_chunk_test.tscn
godot --headless --path . res://tools/planet_terrain_test.tscn
godot --headless --path . res://tools/planet_biome_test.tscn
godot --headless --path . res://tools/planet_content_test.tscn
godot --headless --path . res://tools/planet_persistence_test.tscn
```

Each prints `... PASSED` and exits non-zero on failure.

## Docs

| Doc | Covers |
|---|---|
| `CORE.md` | Autoloads, session state, pause |
| `MOVEMENT.md` | Controller, camera, tuning |
| `INTERACTION.md` | Interactable contract and ray |
| `INVENTORY.md` | Items, slots, pickups, inventory UI |
| `RESOURCES.md` | Deposits, yields, cooldown/depletion |
| `CRAFTING.md` | Recipes, atomic crafting, crafting UI |
| `SUIT_HEALTH.md` | Suit, health, HUD, audio, hazards |
| `RADIO_POWER.md` | Radio network, stations, power, signal range |
| `PLANET.md` | Spherical planet generation, terrain, biomes, landmarks/resources, tests |
| `IMPLEMENTATION_LOG.md` | Chronological change record |

## Working rules

- The user's GitHub identity is the only author; no AI co-author trailers.
- Public repo: https://github.com/BrightBanda/lost-waves.
- Keep `addons/` and `.godot/` out of git.
- Every change: update `IMPLEMENTATION_LOG.md`, the matching feature doc and
  this cache when the phase/status/next step changes.
- Prefer scene-level components over new autoloads.

## Next actions

1. Planet track: Phase 9 — profile terrain generation and streaming, optimize
   chunk loading and collision, add terrain LOD if justified. Phase 8 already
   delivers save/restore with fingerprint validation. See `docs/PLANET.md`.
2. Gameplay track: Phase 6 — exploration/discovery grid, map rendering, radar
   display, scanning rules. Activating a relay reveals new map terrain without
   automatically identifying every hazard.
3. When the exploration grid lands, use a cube-face `PlanetCell` index so the
   discovery grid and planet chunks share coordinates instead of a flat grid.
4. Persist visited landmarks and harvested deposits when the world save phase
   lands; `persistent_id` is already assigned to every loaded content node.
5. Keep the suit consumables (oxygen, decontamination, repair) as a later
   content pass; `filter_canister` is still unused.
6. Add checkpoints and save-backed respawns when Phase 9 needs them; the
   current respawn always returns to the world spawn and keeps the inventory.