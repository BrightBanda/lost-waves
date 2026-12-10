# Lost Waves documentation

Working docs for the project. The two reference documents at the repository
root describe the target design:

- `folder structure.txt` — planned project/folder layout.
- `LOST WAVES.txt` — technical architecture and implementation plan.

**Start with `PROJECT_STATE.md`** for the current phase, compact roadmap and
next action instead of re-reading the full plan.

## Guides

| Doc | Covers |
|---|---|
| `PROJECT_STATE.md` | Current phase, compact roadmap, commands, next action |
| `MOVEMENT.md` | First-person controller, camera, movement tuning and tests |
| `CORE.md` | `EventBus` / `GameManager` autoloads, session state and pause |
| `INTERACTION.md` | `Interactable` contract, `InteractionComponent`, test object |
| `INVENTORY.md` | Items, fixed-slot inventory, pickups and the inventory UI |
| `RESOURCES.md` | Resource definitions, harvestable deposits, cooldown/depletion |
| `CRAFTING.md` | Recipes, atomic crafting, keyboard crafting UI |
| `SUIT_HEALTH.md` | Suit, health, HUD, audio, hazards, death/respawn |
| `RADIO_POWER.md` | Radio network, stations, power, signal range |
| `PLANET.md` | Spherical planet generation, movement, biomes, landmarks/resources, MultiMesh LOD decor, save/restore, tests |
| `IMPLEMENTATION_LOG.md` | What changed, when, and how it was verified |

## Implementation root

All code lives under `src/`, which is the implementation of the logical
`res://` tree in `folder structure.txt`. Player code keeps its existing
`src/player/` home; new gameplay systems follow the document's domains.

| Document domain | Implementation |
|---|---|
| `core/` | `src/core/` (`event_bus.gd`, `game_manager.gd`, components, resources) |
| `gameplay/player/` | `src/player/` (existing convention) |
| `gameplay/inventory/`, `crafting/`, `suit/`, `health/`, `puzzles/`, `equipment/` | `src/gameplay/...` |
| `gameplay/interaction/` (part of the player per the doc) | `src/gameplay/interaction/` + `src/player/interaction_component.gd` |
| `world/` | `src/world/` (resource nodes, hazards, radio, power, planet) |
| `ui/` | `src/ui/` (inventory, crafting, helmet HUD, death screen) |
| `data/` | `src/data/` (items, resources, recipes, suit, radio, power, databases) |
| `scenes/` | `src/levels/` (main/test worlds) |

## Tests

```bash
godot --headless --path . --quit-after 120         # script/parse check
godot --headless --path . res://tools/core_test.tscn
godot --headless --path . res://tools/smoke_test.tscn
godot --headless --path . res://tools/movement_test.tscn
godot --headless --path . res://tools/interaction_test.tscn
godot --headless --path . res://tools/inventory_test.tscn
godot --headless --path . res://tools/pickup_test.tscn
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

New global `class_name` scripts need the class cache refreshed once:

```bash
godot --headless --path . --import
```

## Conventions

- Keep systems independent and data-driven, as described in
  `LOST WAVES.txt`.
- Local signals stay on their owner; only cross-cutting events go on
  `EventBus`.
- Every change gets an entry in `IMPLEMENTATION_LOG.md` and a matching
  feature-doc update. Update `PROJECT_STATE.md` when the current phase,
  status or next action changes.

## Repository

The public GitHub repository excludes the local `addons/godot_mcp` AI plugin.
Its autoload and editor-plugin entries were removed from `project.godot`, so a
fresh clone runs without it.
