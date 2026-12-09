# Resources

Phase 3 adds harvestable world deposits. A resource node validates its own
state, collects into the interactor's inventory, and keeps whatever it still
has left. The player's interaction component stays generic; see
`docs/INTERACTION.md`.

## Layout

| Path | Purpose |
|---|---|
| `src/world/resources/resource_definition.gd` | `ResourceDefinition` resource — a deposit type |
| `src/world/resources/resource_node.gd` | `ResourceNode` interactable — one deposit in the world |
| `src/world/resources/resource_node.tscn` | Reusable 1.2 × 2 × 1.2 deposit scene |
| `src/data/resources/*.tres` | Authored deposit definitions |
| `src/data/items/*.tres` | The item granted by the deposit |

## ResourceDefinition

| Field | Meaning |
|---|---|
| `resource_id: StringName` | Stable id for saves |
| `display_name` | Prompt and label text |
| `item: ItemDefinition` | Item granted per successful collection |
| `yield_per_collection` | Amount granted per collection |
| `max_quantity` | Total amount before depletion |
| `collection_duration` | Cooldown between collections, in seconds |
| `required_tool` | Optional equipment tool id; empty means no requirement |
| `respawn_time` | Seconds before a depleted node refills; `0` disables respawn |

`is_valid()` requires an id, an item, a positive yield and a positive maximum.

Current content:

| Id | Name | Item | Yield | Max | Cooldown |
|---|---|---|---|---|---|
| `scrap_deposit` | Scrap Deposit | Scrap Metal | 2 | 6 | 0.15s |
| `copper_deposit` | Copper Deposit | Copper Wire | 2 | 4 | 0.15s |

## ResourceNode

`ResourceNode` extends `Interactable`.

| Member | Behaviour |
|---|---|
| `definition` | The `ResourceDefinition` to harvest |
| `available_quantity` | Remaining amount; `-1` means use `max_quantity` at ready |
| `persistent_id` | Stable id for future save/restore |
| `collected(amount, remaining)` | Local signal after a successful collection |
| `depleted` | Local signal when the node runs out |

`can_interact(interactor)` is false when the node is empty, on cooldown, missing
a required tool, or when the interactor's inventory cannot accept even one
item. The prompt is `"Collect <display_name>"`, or `"Inventory full"` when
nothing fits.

`interact(interactor)`:

1. Resolves the interactor's `InventoryComponent`.
2. Takes `min(yield_per_collection, available_quantity)`.
3. Calls `add_item()` and uses the amount actually accepted.
4. Reduces `available_quantity` by that amount.
5. Starts the collection cooldown.
6. Emits `collected`, updates the `Label3D`, and hides itself and emits
   `depleted` at zero.

The node never destroys items. If the inventory fills mid-collection, the
remainder stays available for the next grab.

### Cooldown and respawn

`collection_duration` is an instant-yield cooldown today: the first interaction
collects immediately, then further interactions wait. A later hold-to-collect
pass can reuse the field without changing the contract.

`respawn_time > 0` refills the node and makes it visible again after depletion.
Both current deposits use `0`, so they stay depleted for the session. Node state
is not saved yet; `persistent_id` is reserved for that work.

### Tool requirement

`required_tool` is checked against an `EquipmentComponent` child with
`has_equipped_tool(id)`. Equipment does not exist yet; both current definitions
leave the field empty, so collection works. Wiring the future equipment system
does not require changing `ResourceNode`.

## Worlds

- `game_world.tscn` — scrap deposit at `(-3, 0, -6)`, copper deposit at
  `(3, 0, -6)`.
- `test_world.tscn` — scrap deposit at `(0, 0, -7)`, copper deposit at
  `(4, 0, -7)`. Both are clear of the existing interaction and pickup rays.

## Tests

```bash
godot --headless --path . res://tools/resource_test.tscn
```

`resource_test` teleports the player in front of the test scrap deposit and
checks focus, prompt, the first yield, cooldown rejection, focus returning after
the cooldown, the second yield, depletion, hiding the node, the `collected`
signal count, and that an empty deposit refuses further interaction.

## Adding a resource

1. Create `src/data/resources/<id>.tres` from `ResourceDefinition`.
2. Point `item` at an existing `ItemDefinition`.
3. Add a `ResourceNode` instance to a world and assign the definition.
4. Optionally set `available_quantity`, `required_tool` or `persistent_id` on
   the instance.
