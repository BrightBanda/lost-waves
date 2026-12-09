# Project state cache

Read this first when asked "what's next". It is a short snapshot of the
roadmap, current state and commands; it does not replace the feature docs or
`IMPLEMENTATION_LOG.md`.

Last updated: 2026-12-09 (Phase 3 + inventory/crafting UI polish)

## Current status

| Phase | Status |
|---|---|
| 1 — Project foundation | Done |
| 2 — Inventory | Done |
| 3 — Resource collection and crafting | Done |
| 4 — Suit and health | **Next** |
| 5 — Radio and power | Not started |
| 6 — Exploration and radar | Not started |
| 7 — Puzzles and relay restoration | Not started |
| 8 — Hazards and world content | Not started |
| 9 — Save/load and ending | Not started |

### Phase 4 preview

Not started. The intended slice is `SuitComponent` (oxygen, temperature,
contamination, integrity), player `HealthComponent` wiring, a controlled
survival tick, `HelmetHUD`, breathing/warning audio, and a test hazard that
changes suit stats, HUD and audio.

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
| Player | `src/player/player.gd/.tscn`, `src/player/states/`, `src/player/interaction_component.gd` |
| Interaction | `src/gameplay/interaction/interactable.gd`, `simple_interactable.gd` |
| Inventory | `src/gameplay/inventory/` |
| Crafting | `src/gameplay/crafting/`, `src/data/recipes/` |
| Resources | `src/world/resources/`, `src/data/resources/` |
| UI | `src/ui/shared/ui_theme.gd`, `src/ui/inventory/`, `src/ui/crafting/` |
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
| Pause / release mouse | `Esc` |

## Data contracts

- Item ids: `scrap_metal`, `copper_wire`, `filter_canister`, `signal_fuse`.
- Resource ids: `scrap_deposit`, `copper_deposit`.
- Recipe ids: `signal_fuse`, `filter_canister`.
- Recipes: fuse = 3 scrap + 2 copper; filter = 2 scrap + 1 copper.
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
| `IMPLEMENTATION_LOG.md` | Chronological change record |

## Working rules

- The user's GitHub identity is the only author; no AI co-author trailers.
- Public repo: https://github.com/BrightBanda/lost-waves.
- Keep `addons/` and `.godot/` out of git.
- Every change: update `IMPLEMENTATION_LOG.md`, the matching feature doc and
  this cache when the phase/status/next step changes.
- Prefer scene-level components over new autoloads.

## Next actions

1. Finish Phase 4: `SuitComponent`, player wiring, `HelmetHUD`,
   `PlayerAudioComponent`, toxic-spore test hazard, suit tests, docs.
2. Then Phase 5: radio stations, power model, network registry and signal
   range.
