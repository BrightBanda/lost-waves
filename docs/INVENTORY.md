# Inventory

Phase 2 adds a fixed-slot, stackable inventory, item data, pickups and a basic
inventory panel. The inventory is the only owner of slot contents; UI and
pickups ask it to add or remove items and never edit slots.

## Layout

| Path | Purpose |
|---|---|
| `src/gameplay/inventory/item_definition.gd` | `ItemDefinition` resource — an item type |
| `src/gameplay/inventory/item_stack.gd` | `ItemStack` — an amount of one item |
| `src/gameplay/inventory/item_database.gd` | `ItemDatabase` — id → definition lookup |
| `src/gameplay/inventory/inventory_component.gd` | `InventoryComponent` — slots and mutation rules |
| `src/gameplay/inventory/item_pickup.gd` / `.tscn` | `ItemPickup` interactable |
| `src/ui/inventory/inventory_ui.gd` / `.tscn` | `InventoryUI` panel |
| `src/ui/shared/ui_theme.gd` | `UITheme` palette and style helpers for all panels |
| `src/data/items/*.tres` | Authored item definitions |
| `src/data/item_database.tres` | The project's item database |

## Definitions and stacks

`ItemDefinition` (`Resource`):

| Field | Meaning |
|---|---|
| `id: StringName` | Stable unique id used by saves/recipes |
| `display_name` | Shown in the UI |
| `description` | Flavour / tooltip text |
| `icon: Texture2D` | Optional |
| `max_stack` | Maximum amount per slot |
| `category` | `resource`, `component`, `consumable`, … |
| `tags` | Optional free-form filters |

`ItemStack` (`RefCounted`) holds a `definition` and a `quantity`. It is the
content of a slot, not something saved directly.

`ItemDatabase` (`Resource`) has an `items` array and `get_item(id)`. It is used
when loading saves to turn ids back into definitions.

### Sample items

| Id | Name | Max stack | Category |
|---|---|---|---|
| `scrap_metal` | Scrap Metal | 99 | resource |
| `copper_wire` | Copper Wire | 50 | component |
| `filter_canister` | Filter Canister | 10 | consumable |
| `signal_fuse` | Signal Fuse | 5 | component |

## InventoryComponent

Fixed `slot_count` slots (default 12). Put it on the player; in
`player.tscn` it is the `InventoryComponent` child in the `player_inventory`
group.

### API

| Method | Behaviour |
|---|---|
| `add_item(definition, quantity) -> int` | Adds as much as fits; returns the amount accepted |
| `can_add_item(definition, quantity) -> bool` | Predicts capacity without changing anything |
| `can_fit_after_removal(definition, quantity, removals) -> bool` | Predicts capacity after consuming `{id, quantity}` entries, without changing anything |
| `remove_item(item_id, quantity) -> bool` | Removes exactly that amount, or changes nothing |
| `has_item(item_id, quantity := 1) -> bool` | Quantity query |
| `get_item_count(item_id) -> int` | Total across slots |
| `get_slot(index) -> ItemStack` | One slot, or `null` |
| `get_slots() -> Array` | Read-only copy for UI |
| `get_used_slot_count() -> int` | Occupied slots |
| `is_full() -> bool` | True when no slot is empty |
| `clear()` | Empties every slot |
| `get_save_data() -> Dictionary` | Ids and quantities |
| `load_save_data(data)` | Validates and restores |

### Signals

| Signal | When |
|---|---|
| `inventory_changed` | Any slot content changed |
| `item_added(item_id, quantity)` | Items were accepted |
| `item_removed(item_id, quantity)` | Items were removed |
| `inventory_full` | Part of an add did not fit |

### Add order and remainders

1. Fill existing compatible stacks up to `max_stack`.
2. Fill empty slots.
3. Return the amount accepted.

The remainder is **not** discarded. Pickups keep what did not fit in the
world; callers can compare the return value to the request. `inventory_full`
is emitted when any part is left over.

### Removal

`remove_item()` is atomic: it first checks the total, and if the amount is
insufficient it changes nothing and returns `false`.

### Save format

Save item ids and quantities, not resource instances:

```json
{
  "slot_count": 12,
  "slots": [
    {"id": "scrap_metal", "quantity": 12},
    {},
    {"id": "copper_wire", "quantity": 3}
  ]
}
```

On load, ids resolve through `item_database`. Unknown ids, invalid
quantities, missing slots and malformed entries are skipped safely, and stale
slot contents are cleared first.

## Pickups

`ItemPickup` extends `Interactable` (see `docs/INTERACTION.md`). It has an
`item: ItemDefinition` and a `quantity`. On interaction it:

1. Finds the interactor's `InventoryComponent`.
2. Adds as much as fits.
3. Reduces its own quantity by the accepted amount.
4. Hides itself when empty.

`can_interact()` is false when the inventory cannot accept even one item, so a
full inventory leaves the pickup in place. The pickup shows its name and count
on a `Label3D`.

`item_pickup.tscn` is a reusable 0.6 × 1.8 × 0.6 crate. Instances override
`item`, `quantity` and their transform.

## Inventory UI

`InventoryUI` (`Control`) is a presentation layer only:

- Finds the player inventory through the `player_inventory` group.
- Rebuilds the slot grid on `inventory_changed`.
- Uses `UITheme` for the shared amber/brown panel, slot and typography
  styling.
- Shows a header with the page title and `used / total SLOTS`.
- Renders each slot as a card with a category colour swatch, slot number, item
  name and an `xN` quantity. Empty slots keep their number in a dimmed style.
- Shows `INVENTORY FULL` when the inventory reports no room.
- Starts visible; press `I` (the `inventory` action) to toggle it.
- Ignores mouse input so clicks still reach the game.

Its `get_displayed_item_names()` helper reads the live inventory slots for
tests. The UI never edits slot data.

## Worlds

Both `game_world.tscn` and `test_world.tscn` include pickups and an
`InventoryUI` instance:

- `game_world.tscn` — scrap (5), copper (3) and a filter (1) near the player.
- `test_world.tscn` — scrap (3) at `x = 3` and copper (2) at `x = -3`, clear of
  the interaction test's forward ray.

Both worlds also contain harvestable deposits and a `CraftingUI`; see
`docs/RESOURCES.md` and `docs/CRAFTING.md`.

## Tests

```bash
godot --headless --path . res://tools/inventory_test.tscn
godot --headless --path . res://tools/pickup_test.tscn
```

- `inventory_test` — empty state, stacking, splitting across slots, full
  inventory, atomic removal, queries and save/load (including malformed
  entries).
- `pickup_test` — aiming at each pickup, interacting, inventory counts, and
  the UI showing the item names; also toggles the panel.

## Adding an item

1. Create `src/data/items/<id>.tres` from `ItemDefinition`.
2. Add it to `src/data/item_database.tres`.
3. Add a `ItemPickup` instance to a world and set `item` / `quantity`.

Machine-readable `id` values are the save contract: do not rename an id after
releasing a save that uses it.
