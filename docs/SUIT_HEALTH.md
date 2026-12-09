# Suit and health

Phase 4 adds the survival loop: a suit simulation, player health, a helmet
telemetry HUD, procedural breathing/warning audio, and a toxic-spore hazard.

The suit and health models are deliberately separate:

| Component | Owns | Does not |
|---|---|---|
| `SuitComponent` | Oxygen, temperature, contamination, integrity, warnings | Store hit points or death |
| `HealthComponent` | Health, damage, healing, death | Know why damage happened |
| `HazardBase` / `ToxicSpores` | Applying exposure to a suit | Editing health directly |
| `HelmetHUD` | Rendering telemetry and warnings | Owning any stats |
| `PlayerAudioComponent` | Breathing bed, warning beep, low-oxygen mix | Owning suit rules |

Exposure calls `SuitComponent.apply_*()`. When a suit stat crosses a damage
band, the suit calls `HealthComponent.apply_damage()` explicitly, so the
damage source is visible in the health signals.

## Layout

| File | Role |
|---|---|
| `src/gameplay/suit/suit_definition.gd` | `SuitDefinition` tuning resource |
| `src/gameplay/suit/suit_component.gd` | `SuitComponent` simulation and warnings |
| `src/gameplay/health/health_component.gd` | `HealthComponent` health/death model |
| `src/data/suit/default_suit.tres` | Default suit tuning |
| `src/world/hazards/hazard_base.gd` | `HazardBase` trigger volume |
| `src/world/hazards/toxic_spores.gd` / `.tscn` | `ToxicSpores` contamination hazard |
| `src/ui/helmet_hud/helmet_hud.gd` / `.tscn` | `HelmetHUD` telemetry panel |
| `src/ui/death_screen/death_screen.gd` / `.tscn` | `DeathScreen` overlay and respawn |
| `src/player/player_audio_component.gd` | `PlayerAudioComponent` procedural audio |
| `src/player/player.tscn` / `player.gd` | Component wiring and death path |
| `src/levels/test_world.tscn` | Fast test hazard at `(6, 0, 0)` |
| `src/levels/game_world.tscn` | Gameplay hazard at `(8, 0, -6)` |
| `tools/suit_test.gd` / `.tscn` | Model + world integration test |

## SuitDefinition

`SuitDefinition` is static tuning only. The default resource is
`src/data/suit/default_suit.tres`.

| Field | Default | Meaning |
|---|---|---|
| `max_oxygen` | 180 | Oxygen capacity (seconds of supply) |
| `oxygen_drain_per_second` | 0.6 | Base drain; 300 s from full |
| `low_oxygen_threshold` | 30 | `OXYGEN LOW` warning band |
| `suffocation_damage_per_second` | 4 | Damage at zero oxygen |
| `normal_temperature` | 21 | Regulation target |
| `max_safe_temperature` | 35 | `TEMPERATURE HIGH` band |
| `heat_damage_threshold` | 42 | `TEMPERATURE CRITICAL` and heat damage |
| `temperature_regulation_per_second` | 0.4 | Passive return to normal |
| `heat_damage_per_second` | 5 | Damage above the heat threshold |
| `max_contamination` | 100 | Cap and `CONTAMINATION CRITICAL` band |
| `contamination_warning_threshold` | 60 | `CONTAMINATION HIGH` band |
| `contamination_damage_per_second` | 3 | Damage at full contamination |
| `max_integrity` | 100 | Integrity capacity |
| `integrity_warning_threshold` | 40 | `SUIT INTEGRITY LOW` band |
| `update_interval` | 0.5 | Survival simulation tick in seconds |

`is_valid()` checks the positive capacities and interval. Values are clamped by
the component.

## SuitComponent

Signals:

| Signal | Emitted when |
|---|---|
| `suit_changed` | Any suit value changes or a simulation tick runs |
| `warnings_changed(warnings)` | The warning list changes |

State: `oxygen`, `temperature`, `contamination`, `integrity`.

API:

| Method | Behaviour |
|---|---|
| `advance(seconds)` | Drain oxygen, regulate temperature, apply damage, emit signals |
| `consume_oxygen(amount)` / `restore_oxygen(amount)` | Spend or refill oxygen |
| `apply_heat(amount)` / `cool(amount)` | Raise or lower temperature |
| `apply_contamination(amount)` / `decontaminate(amount)` | Add or remove contamination |
| `damage_integrity(amount)` / `repair_integrity(amount)` | Damage or repair the suit |
| `reset()` | Full oxygen, normal temperature, zero contamination, full integrity |
| `get_warnings()` | Ordered warning strings |
| `is_critical()` | True in any damage/death band |
| `get_damage_multiplier()` | `1.0` at full integrity, up to `2.0` at zero |

The automatic simulation accumulates frame time and only calls `advance()` when
`update_interval` elapses. `auto_update` can be switched off for exact tests.

Damage rules:

- Oxygen at `0` applies suffocation damage.
- Temperature at or above `heat_damage_threshold` applies heat damage.
- Contamination at `max_contamination` applies toxin damage.
- All three are multiplied by `get_damage_multiplier()`.
- Damage is applied per source via `HealthComponent.apply_damage(amount, source)`
  with sources `suffocation`, `heat` and `contamination`.

Contamination does not decay on its own; decontamination items will remove it
in a later content pass. Temperature returns to `normal_temperature` at
`temperature_regulation_per_second`.

Warnings, in order:

```
OXYGEN DEPLETED / OXYGEN LOW
TEMPERATURE CRITICAL / TEMPERATURE HIGH
CONTAMINATION CRITICAL / CONTAMINATION HIGH
SUIT INTEGRITY FAILED / SUIT INTEGRITY LOW
```

## HealthComponent

State: `health`, `is_dead`. Tuning: `max_health`.

| Signal | Emitted when |
|---|---|
| `health_changed(current, maximum)` | Health changes or resets |
| `damaged(amount, source)` | Damage was actually applied |
| `healed(amount)` | Health was actually restored |
| `died` | Health reaches zero (once per life) |

| Method | Behaviour |
|---|---|
| `apply_damage(amount, source)` | Applies damage, returns the amount applied |
| `heal(amount)` | Restores health, returns the amount healed |
| `set_health(value)` | Scripted/save setup; does not revive |
| `reset()` | Full health, clears death |

Dead players ignore further damage and healing. `reset()` is the only revive
path until save/load exists.

## Player wiring

`player.tscn` adds:

- `HealthComponent` in the `player_health` group.
- `SuitComponent` in the `player_suit` group, with `definition` set to
  `default_suit.tres` and `health` pointing at the health node.
- `PlayerAudioComponent`.

`Player._ready()` connects `HealthComponent.died`; `_on_died()` emits
`EventBus.player_died(self)` and calls `GameManager.game_over()`.

`GameManager.game_over()` enters `GAME_OVER`, pauses the tree and releases the
mouse. `GameManager.start_game()` is the resume path after respawning.

The suit's `definition` and `health` are wired in the scene, not searched for at
runtime.

## Death screen and respawn

`DeathScreen` is added to both worlds. It runs with `PROCESS_MODE_ALWAYS`, so it
keeps receiving GUI input while the rest of the tree is paused.

Flow:

1. Health reaches zero and emits `died`.
2. `Player._on_died()` emits `EventBus.player_died`.
3. `DeathScreen` shows, records the cause from the last
   `HealthComponent.damaged` source and focuses the respawn button.
4. `GameManager.game_over()` pauses the tree and releases the mouse.
5. The player clicks `RESPAWN`, presses `Enter`/`Space` on the focused button,
   or presses `R`.
6. `Player.respawn()` restores the spawn transform captured on ready, clears
   movement state, resets health and suit, and resets the camera view.
7. `GameManager.start_game()` unpauses the tree, returns to `PLAYING` and
   captures the mouse again.

Cause labels:

| Source | Label |
|---|---|
| `suffocation` | `OXYGEN DEPLETION` |
| `heat` | `THERMAL FAILURE` |
| `contamination` | `TOXIC EXPOSURE` |
| anything else | `VITAL FAILURE` |

Respawn keeps the inventory. There is one spawn point per world for now (the
player's initial transform); checkpoints and save-backed respawns come later.

## HelmetHUD

`HelmetHUD` binds through the groups, so it works in any world without a direct
player reference. It shows:

- `OXYGEN` (percent)
- `TEMP` (degrees Celsius)
- `CONTAM` (percent)
- `INTEGRITY` (percent)
- `HEALTH` (percent)
- A combined status line

Bars use the shared `UITheme` amber palette. Warning bands turn orange and
critical bands red. The status line is `SYSTEMS NOMINAL` when clean, otherwise
the suit warnings plus `HEALTH LOW`, `HEALTH CRITICAL` or `VITAL SIGNS LOST`.

The HUD is added to both worlds and starts visible. It ignores mouse input.

## Procedural audio

`PlayerAudioComponent` creates both streams at runtime, so there are no external
audio assets:

- A four-second looping brown-noise swell for breathing.
- A one-second looping two-pulse 660 Hz warning beep.

It binds to `player_suit` and listens to `warnings_changed`. Any warning starts
the beep loop; an empty warning list stops it. Low oxygen raises the breathing
volume and pitch. In headless runs the streams are still generated but playback
is skipped.

## Hazards

`HazardBase` is an `Area3D` that tracks bodies, looks for a `SuitComponent` child
on each body, and applies an effect on a controlled `tick_interval`:

| Effect | Calls |
|---|---|
| `CONTAMINATION` | `suit.apply_contamination(rate * seconds)` |
| `HEAT` | `suit.apply_heat(rate * seconds)` |
| `INTEGRITY` | `suit.damage_integrity(rate * seconds)` |

`ToxicSpores` is a contamination hazard with a translucent green 2 m cube, a
label and a collision shape from `y = 0` to `y = 2`.

- `test_world.tscn`: `(6, 0, 0)`, `rate_per_second = 120`,
  `tick_interval = 0.25`, so the test can cross the warning band quickly.
- `game_world.tscn`: `(8, 0, -6)`, default `18/s` and `0.5 s`, near the copper
  deposit.

The test hazard sits clear of the interaction ray targets used by the existing
movement, pickup, resource and crafting tests.

## Tests

```bash
godot --headless --path . res://tools/suit_test.tscn
```

The test covers:

- Default suit values, reset and clamping.
- Oxygen spend/restore, temperature regulation, contamination and integrity.
- Warning thresholds and `warnings_changed`.
- Suffocation, heat and toxin damage, including the integrity multiplier.
- Health damage, healing, death, dead-state rejection and reset.
- Player/HUD group binding and initial readings.
- HUD/audio response to the fast test hazard.
- Contamination stopping after leaving the hazard and warnings clearing after
  decontamination.
- Lethal damage entering `GameManager.GAME_OVER` and emitting
  `EventBus.player_died`.
- The death screen showing the cause, pausing, and respawning with full
  health/suit at the spawn point.

## Tuning notes

- Full oxygen lasts about five minutes before damage; this is intentionally
  generous for the current slice.
- The `filter_canister` item exists but is not consumed yet. Oxygen refills,
  decontamination and suit repair will be wired to consumables in a later
  content pass.
- The HUD and panels start visible for testability. A settings pass can hide
  them behind key toggles later.
- Player death freezes the session and opens the death screen. Respawn restores
  health and suit at the world spawn; inventory is kept. Checkpoints, death
  penalties and save-backed respawns are later work.
