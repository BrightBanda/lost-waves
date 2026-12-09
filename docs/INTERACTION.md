# Interaction

Interaction is a small explicit contract. The player only knows how to find a
target and call it; world objects own their own rules. No target node names
or per-object type checks live in the player.

## The contract: `Interactable`

`src/gameplay/interaction/interactable.gd` — `class_name Interactable`
extends `Node3D`.

| Member | Purpose |
|---|---|
| `can_interact(interactor) -> bool` | Whether the target can be used right now. Default `true`. |
| `get_interaction_prompt(interactor) -> String` | Short label for the HUD. Default `"Interact"`. |
| `interact(interactor) -> void` | Runs the interaction. Default emits `interacted`. |
| `interacted(interactor)` signal | Local notification that the object was used. |
| `static resolve(node) -> Interactable` | Walks up from a physics collider to the owning `Interactable`. |

Override `can_interact` to reject use while the object is busy, unpowered,
locked or otherwise unavailable. A refused interaction must leave state
unchanged.

`Interactable` is a `Node3D` so the target can hold ordinary
`StaticBody3D`/`Area3D`, collision and visual children. `resolve()` lets the
ray hit a child collider and still find the owning target.

### Example

```gdscript
class_name Terminal
extends Interactable

@export var powered: bool = false

func can_interact(_interactor: Node) -> bool:
	return powered

func get_interaction_prompt(_interactor: Node) -> String:
	return "Access terminal"

func interact(interactor: Node) -> void:
	super.interact(interactor)
	# ... open the terminal, start a puzzle, etc.
```

`SimpleInteractable` in the same folder is a ready-made object with a
configurable `prompt`, a `locked` flag and an `activation_count` counter. It
is used by the test world and the Phase 1 main world.

## Player component: `InteractionComponent`

`src/player/interaction_component.gd` — `class_name InteractionComponent`
extends `Node`. It sits on the player and acts on behalf of its parent.

| Export / member | Default | Purpose |
|---|---|---|
| `ray` | required | `RayCast3D` used to find targets |
| `interact_action` | `interact` | Input action that triggers an interaction |
| `max_distance` | `3.0` | Reach in metres |
| `focused` | `null` | Current `Interactable`, or `null` |
| `focus_changed(target, prompt)` signal | — | Focus gained/lost; UI shows/hides the prompt |
| `interacted(target)` signal | — | A successful interaction happened |
| `try_interact() -> bool` | — | Runs the focused target; returns success |
| `get_prompt() -> String` | — | Prompt for the focused target, or `""` |
| `get_interactor() -> Node` | — | The component's parent (the player) |

Each physics frame it updates a forward ray, resolves the collider with
`Interactable.resolve()`, and only focuses a target whose
`can_interact()` accepts the player. Focus changes emit `focus_changed`; the
`interact` action calls `try_interact()`.

These are **local** signals. A HUD listens to `focus_changed`; nothing is put
on the global `EventBus`.

## Scene wiring

In `src/player/player.tscn`:

- `Head/InteractionRay` — `RayCast3D`, `target_position = (0, 0, -3)`,
  `collide_with_areas = true`. It sits under `Head` so it follows camera
  pitch as well as body yaw.
- `InteractionComponent` — child of `Player`, with
  `ray = ../Head/InteractionRay`.

The ray starts inside the player's own capsule. Godot ignores shapes the ray
starts inside (`hit_from_inside` is off by default), and any non-interactable
collider resolves to `null`, so the player never focuses itself.

## Worlds

- `src/levels/game_world.tscn` — main world with a `SignalConsole`
  (`SimpleInteractable`, prompt `"Use the signal console"`).
- `src/levels/test_world.tscn` — floor plus `TestInteractable`
  (`SimpleInteractable`, prompt `"Inspect"`) at `z = -2.5`, with the player
  facing it. It also holds scrap/copper `ItemPickup`s at `x = ±3` (clear of
  the forward ray), `ResourceNode` deposits at `z = -7`, an `InventoryUI` and
  a `CraftingUI`; see `docs/INVENTORY.md`, `docs/RESOURCES.md` and
  `docs/CRAFTING.md`.

`ItemPickup` is another `Interactable` implementation: it validates against
the interactor's inventory and gives the component no special knowledge of
pickups.

## Tests

```bash
godot --headless --path . res://tools/interaction_test.tscn
godot --headless --path . res://tools/smoke_test.tscn
```

`interaction_test.tscn` checks: the ray focuses the target, the prompt comes
from the target, `focus_changed` fires, interaction increments the target and
emits `interacted`, a locked target is not focused and refuses use, looking
away clears focus, and focus returns when looking back.

`smoke_test.tscn` additionally checks that the player has the interaction
component and ray and that the `interact` action exists.

## Rules

- Targets validate their own interaction; the component does not special-case
  object types.
- Local signals stay local. Only genuinely cross-cutting events go on
  `EventBus`.
- Add new interactables by extending `Interactable` (or reusing
  `SimpleInteractable`) and putting a collider under the root.
