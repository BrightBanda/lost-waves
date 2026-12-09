# Core autoloads

Phase 1 adds two small global services. Keep the autoload list short — only
services that are genuinely cross-cutting belong here.

| Autoload | Script | Responsibility |
|---|---|---|
| `EventBus` | `src/core/event_bus.gd` | Cross-cutting notifications only |
| `GameManager` | `src/core/game_manager.gd` | High-level session state and pause |

Autoloads are declared in `project.godot` under `[autoload]`:

```ini
EventBus="*res://src/core/event_bus.gd"
GameManager="*res://src/core/game_manager.gd"
```

## GameManager

`GameManager` owns the high-level session state and is the only place that
pauses the tree or changes the mouse mode. It does not own inventory, suit,
health or radio rules.

### States

`GameManager.GameState`:

| State | Meaning |
|---|---|
| `MENU` | Main menu / not in a run |
| `PLAYING` | Normal gameplay |
| `PAUSED` | Tree paused, mouse released |
| `GAME_OVER` | Player died |
| `ENDING` | Final distress transmission / ending |

The project has no menu scene yet, so the game starts in `PLAYING`.

### API

| Method / property | Behaviour |
|---|---|
| `state` | Current `GameState` |
| `previous_state` | State before the last change |
| `set_state(new_state)` | Changes state and emits `EventBus.game_state_changed` |
| `start_game()` | Unpauses, enters `PLAYING`, captures the mouse; also the respawn path |
| `pause_game()` | From `PLAYING`: enters `PAUSED`, pauses the tree, releases the mouse |
| `resume_game()` | From `PAUSED`: enters `PLAYING`, unpauses, captures the mouse |
| `game_over()` | Enters `GAME_OVER`, pauses the tree and releases the mouse |
| `play_ending()` | Enters `ENDING` |
| `is_playing()` / `is_paused()` | Convenience checks |

### Pause

`GameManager` uses `process_mode = PROCESS_MODE_ALWAYS`, so it keeps receiving
input while the rest of the tree is frozen. Pressing `Esc` (the `pause`
action) toggles pause:

1. `PLAYING` → `PAUSED`: `get_tree().paused = true`, mouse visible.
2. `PAUSED` → `PLAYING`: `get_tree().paused = false`, mouse captured.

The camera no longer handles pause; it only re-captures the mouse when the
player clicks back into the view. This keeps session-level concerns in one
place.

### Death and respawn

`GameManager.game_over()` freezes the session and releases the mouse. The
`DeathScreen` UI runs with `PROCESS_MODE_ALWAYS`, shows over the frozen game and
calls `GameManager.start_game()` when the player respawns. `start_game()`
unpauses the tree, enters `PLAYING` and captures the mouse.

## EventBus

`EventBus` is for events that several unrelated systems must react to. Keep
local signals on the object or component that owns them.

| Signal | Emitted when |
|---|---|
| `game_state_changed(previous, current)` | `GameManager` changes state |
| `player_died(player)` | Player health reaches zero |
| `relay_activated(station_id)` | A relay station becomes operational |
| `puzzle_completed(puzzle_id)` | A puzzle is solved |
| `signal_coverage_changed(covered_regions)` | Usable radio coverage changes |

`Player` connects `HealthComponent.died`, emits `player_died(self)` and then
calls `GameManager.game_over()`. Health itself never touches the event bus.

Do **not** add inventory slot changes, interaction prompts or other local
notifications here. If only one system cares, use that system's own signal.

## Adding an autoload

Before adding one, check all of these:

- The service is used by unrelated systems.
- It has no gameplay rules of its own (those belong to the owning system).
- It cannot reasonably be a scene-level service or component.

Update `project.godot`, this doc and `docs/IMPLEMENTATION_LOG.md` in the same
change.

## Tests

```bash
godot --headless --path . res://tools/core_test.tscn
```

The test checks the autoloads exist, the pause flow freezes/unfreezes the
tree, state changes are emitted on `EventBus`, and `game_over()` /
`start_game()` transition correctly.
