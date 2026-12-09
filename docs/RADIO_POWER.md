# Radio and power

Phase 5 adds the radio network progression system: stations, a registry,
power generation/storage, and usable signal range. The defining progression
mechanic is restoring and upgrading radio towers to expand coverage.

## Layout

| File | Role |
|---|---|
| `src/world/radio/radio_network.gd` | `RadioNetwork` autoload — station registry, coverage queries, signals |
| `src/world/radio/radio_station_definition.gd` | `RadioStationDefinition` — tuning resource |
| `src/world/radio/radio_station.gd` / `.tscn` | `RadioStation` — tower/relay node with power, auto-registration |
| `src/world/radio/relay_station.tscn` | Relay station variant (dish mesh, smaller solar) |
| `src/world/power/power_component.gd` | `PowerComponent` — generation, storage, consumption, tick |
| `src/data/radio/primary_tower.tres` | Primary tower tuning |
| `src/data/radio/relay_station.tres` | Relay station tuning |
| `src/data/power/solar_generator.tres` | Solar generator preset (25 W, 500 J) |
| `src/data/power/station_battery.tres` | Station battery preset (2000 J) |
| `src/world/power/power_generator.tscn` | Standalone generator scene |
| `src/levels/game_world.tscn` | Primary tower at `(0, 0, -12)`, relay at `(-15, 0, 10)` |
| `tools/radio_test.gd` / `.tscn` | Headless integration test |

## RadioNetwork (autoload)

Single registry for all stations. Stations register themselves in `_ready()`
and unregister in `_exit_tree()`.

### Signals

| Signal | Emitted when |
|---|---|
| `station_registered(station_id)` | Station added to registry |
| `station_unregistered(station_id)` | Station removed |
| `station_status_changed(station_id, operational)` | Station power state flips |
| `coverage_changed(covered_station_ids)` | Any operational station set changes |

### API

| Method | Behaviour |
|---|---|
| `register_station(station)` | Adds station, connects its signals, emits `station_registered` |
| `unregister_station(station_id)` | Removes station, disconnects signals, emits `station_unregistered` |
| `get_station(station_id)` | Returns `RadioStation` or `null` |
| `is_position_covered(global_pos)` | True if any operational station covers the position |
| `get_signal_at(global_pos)` | Best signal: `{station_id, range, strength 0–1}` |
| `get_covering_stations(global_pos)` | Array of all stations covering the position |
| `get_all_stations()` | Array of all registered stations |
| `get_operational_stations()` | Array of operational stations |
| `get_save_data()` / `load_save_data(data)` | Persists station tier, operational, range, power state |

## RadioStationDefinition

Tuning resource (stable `station_id` for save/load).

| Field | Default | Meaning |
|---|---|---|
| `station_id` | `""` | Unique stable ID (e.g. `primary_tower`) |
| `display_name` | `""` | UI name |
| `description` | `""` | UI description |
| `base_range` | `50.0` | Range at tier 0 with minimum power |
| `max_range` | `200.0` | Range at max tier with full power |
| `base_power_cost` | `10.0` | Watts required at tier 0 |
| `max_power_cost` | `50.0` | Watts required at max tier |
| `is_primary` | `false` | Only one primary tower per game |
| `upgrade_tiers` | `[]` | Array of tier dicts: `name`, `range`, `power_cost`, `description` |

`primary_tower.tres`: 50→300 m, 20→100 W, primary, 3 tiers.
`relay_station.tres`: 30→150 m, 10→40 W, not primary, 3 tiers.

## RadioStation

Scene node (`Node3D`) with script. One per tower/relay in the world.

### Exports

| Property | Type | Purpose |
|---|---|---|
| `definition` | `RadioStationDefinition` | Tuning (set in scene) |
| `upgrade_tier` | `int` | Current tier (0 = base) |
| `power_path` | `NodePath` | Optional path to `PowerComponent` child |

### State

| Variable | Meaning |
|---|---|
| `is_operational` | True if powered for current tier |
| `current_range` | Effective range in meters |
| `_power` | Resolved `PowerComponent` |

### Signals

| Signal | Emitted when |
|---|---|
| `station_activated(station_id)` | Became operational |
| `station_deactivated(station_id)` | Lost power |
| `range_changed(old, new)` | Effective range changed |
| `upgrade_changed(old_tier, new_tier)` | Tier changed |
| `power_status_changed(operational)` | Power state flipped |

### API

| Method | Behaviour |
|---|---|
| `try_upgrade()` | Increments tier if not at max; returns success |
| `set_upgrade_tier(tier)` | Sets tier directly (save/load) |
| `covers_position(global_pos)` | Distance check against `current_range` |
| `get_save_data()` / `load_save_data(data)` | Persists tier, operational, range, power |

### Operational logic

- Primary tower: operational if `_power.stored_energy >= base_power_cost`.
- Relays: operational if `_power.stored_energy >= tier_power_cost` (from
  `upgrade_tiers[tier].power_cost` or `base_power_cost`).
- Range: at tier 0, `base_range` if powered else `base_range` (no power = base).
  At tier > 0, uses `upgrade_tiers[tier].range` if powered for that tier,
  otherwise falls back to `base_range`.
- At max tier (index == `upgrade_tiers.size()`), uses `max_range` if powered
  for max tier, else `base_range`.

### Scene structure

```
RadioStation (RadioStation.gd)
├── PowerSystem (PowerComponent) — generator + battery
├── TowerBase / RelayBase (MeshInstance3D)
├── TowerMid / RelayPole (MeshInstance3D)
├── TowerTop / Dish (MeshInstance3D)
├── Antenna (MeshInstance3D)
├── SolarPanelArray / SolarPanel (MeshInstance3D)
├── BatteryBank / BatteryBox (MeshInstance3D)
├── Collision (StaticBody3D)
│   ├── TowerCollision / RelayCollision (CollisionShape3D)
│   └── InteractionArea (Area3D)
│       └── InteractionShape (CollisionShape3D)
```

`radio_station.tscn` — primary tower (tall tower, antenna, dual solar, dual
battery). `relay_station.tscn` — shorter pole, paraboloid dish, single solar,
single battery.

## PowerComponent

Node that simulates energy generation, storage, and consumption at a
controlled tick (called from parent `_physics_process`).

### Exports

| Property | Default | Meaning |
|---|---|---|
| `generation_rate` | `0.0` | Watts generated (if `is_generator`) |
| `max_capacity` | `1000.0` | Stored energy capacity (joules) |
| `stored_energy` | `0.0` | Current stored energy |
| `consumption_rate` | `0.0` | Watts consumed (if `is_consumer`) |
| `is_generator` | `false` | Produces power |
| `is_consumer` | `false` | Consumes power |
| `is_battery` | `false` | Stores power (allows discharge) |
| `min_operating_energy` | `0.0` | Minimum energy to operate |

### Signals

| Signal | Emitted when |
|---|---|
| `power_changed(previous, current)` | Stored energy changed |
| `generation_changed(rate)` | Generation rate changed |
| `consumption_changed(rate)` | Consumption rate changed |
| `depleted()` | Energy reached 0 |
| `fully_charged()` | Energy reached capacity |

### API

| Method | Behaviour |
|---|---|
| `advance(delta)` | Generates + consumes for `delta` seconds; returns energy delta |
| `add_energy(amount)` | Adds energy (clamped to capacity); returns amount added |
| `remove_energy(amount)` | Removes energy (clamped to 0); returns amount removed |
| `set_generation_rate(rate)` | Updates generation |
| `set_consumption_rate(rate)` | Updates consumption |
| `get_fill_ratio()` | 0.0–1.0 |
| `can_operate()` | True if not consumer or energy >= min_operating |
| `get_available_power(delta)` | Energy available for consumers this tick |
| `get_save_data()` / `load_save_data(data)` | Persists all tuning + stored energy |

### Station power setup

Both tower and relay use a `PowerComponent` with:
- `generation_rate = 25` (tower) / `10` (relay) — solar
- `max_capacity = 500` (tower) / `1000` (relay) — battery
- `stored_energy = 100` (tower) / `50` (relay) — initial charge
- `is_generator = true`, `is_battery = true`

This means stations generate power continuously and store surplus. They
operate as long as stored energy meets the tier's `power_cost`.

## Signal model

Simple radius-based coverage with linear falloff:

```
strength = 1.0 - (distance / current_range)  for distance <= current_range
strength = 0                                 otherwise
```

`RadioNetwork.get_signal_at(pos)` returns the strongest signal from all
operational stations. `is_position_covered(pos)` is true if any station
covers the position.

Terrain occlusion, interference, weather, and relay-to-relay connectivity
are deferred to Phase 6+.

## Upgrade progression

Each `upgrade_tiers` entry defines a tier with `range` and `power_cost`.
Calling `try_upgrade()` increments the tier. The station's `current_range`
updates on the next physics tick if sufficient stored energy exists for the
new tier's `power_cost`.

Example (primary tower):
| Tier | Name | Range | Power cost |
|---|---|---|---|
| 0 | Base | 50 m | 20 W |
| 1 | Basic Repair | 100 m | 30 W |
| 2 | Signal Amplifier | 200 m | 60 W |
| 3 | Long-Range Array | 300 m | 100 W |

With 100 J initial energy and 25 W generation, tier 1 (30 W) is sustainable;
tier 2 (60 W) drains the battery; tier 3 (100 W) requires more generation.

## Save/load

`RadioNetwork.get_save_data()` returns:
```gdscript
{
  "stations": {
    "primary_tower": {
      "upgrade_tier": 1,
      "is_operational": true,
      "current_range": 100.0,
      "power": { "generation_rate": 25.0, "stored_energy": 87.3, ... }
    },
    "relay_alpha": { ... }
  }
}
```

`load_save_data()` restores tier, operational state, range, and power
component state, then recalculates coverage.

Stable `station_id` on the definition ensures stations can be matched
across saves without relying on node paths.

## Tests

```bash
godot --headless --path . res://tools/radio_test.tscn
```

Covers:
- `RadioNetwork` autoload exists
- Both stations register automatically
- Definitions have correct IDs, ranges, primary flag
- Player spawn position is covered by primary tower
- `PowerComponent.advance(1.0)` increases stored energy (generation > 0)
- Upgrading primary tower increases `current_range`

## HelmetHUD integration

`HelmetHUD` (`src/ui/helmet_hud/helmet_hud.gd`) now displays signal strength:

- **SIGNAL row**: Shows percentage (0–100%) and station ID of strongest signal
- **Signal severity**: Green (≥30%), orange (<30%), red (0% / no signal)
- **Status line**: Adds `SIGNAL WEAK` (<30%) or `SIGNAL LOST` (0%) warnings

The HUD binds to `RadioNetworkSystem` autoload and the player node (group `players`)
in `_bind()`, queries `RadioNetwork.get_signal_at(player.global_position)` each refresh.

## Integration notes

- Stations are scene-owned; only `RadioNetwork` is an autoload.
- `RadioStation` accesses `RadioNetworkSystem` directly in `_ready`/
  `_exit_tree` for registration.
- Power tick runs in `RadioStation._physics_process` via
  `_power.advance(delta)`.
- Signal strength displayed on HelmetHUD (bottom-right panel).
- `filter_canister` (decontamination) and suit repair consumables remain
  unused; power/oxygen/suit repair items are a later content pass.