# Crafting

Phase 3 adds data-driven recipes, an atomic `CraftingSystem`, and a
keyboard-first crafting panel. Crafting consumes items already in the player's
inventory and never creates a second inventory.

## Layout

| Path | Purpose |
|---|---|
| `src/gameplay/crafting/recipe_ingredient.gd` | `RecipeIngredient` — one item id + quantity |
| `src/gameplay/crafting/crafting_recipe.gd` | `CraftingRecipe` — ingredients, output, requirements |
| `src/gameplay/crafting/recipe_database.gd` | `RecipeDatabase` — id → recipe lookup |
| `src/gameplay/crafting/crafting_system.gd` | `CraftingSystem` — validation and atomic execution |
| `src/ui/crafting/crafting_ui.gd` / `.tscn` | `CraftingUI` panel |
| `src/ui/shared/ui_theme.gd` | `UITheme` palette and style helpers for all panels |
| `src/data/recipes/*.tres` | Authored recipes |
| `src/data/recipe_database.tres` | The project's recipe database |

## Data

`RecipeIngredient` (`Resource`):

| Field | Meaning |
|---|---|
| `item_id: StringName` | Stable item id, resolved through the inventory's `ItemDatabase` |
| `quantity` | Amount required |

`CraftingRecipe` (`Resource`):

| Field | Meaning |
|---|---|
| `recipe_id: StringName` | Stable id for saves and UI references |
| `display_name` | Shown in the UI |
| `description` | Flavour text |
| `ingredients: Array` | `RecipeIngredient` resources; must not be empty |
| `output_item: ItemDefinition` | Item produced |
| `output_quantity` | Amount produced |
| `required_station: StringName` | Optional station id; empty means anywhere |
| `unlocked: bool` | Reserved unlock flag; locked recipes are rejected |

`RecipeDatabase` holds a plain `recipes` array with `get_recipe(id)` and
`get_recipes()`. Ids are the save contract; do not rename them after release.

### Current recipes

| Id | Output | Ingredients |
|---|---|---|
| `signal_fuse` | Signal Fuse ×1 | Scrap Metal ×3, Copper Wire ×2 |
| `filter_canister` | Filter Canister ×1 | Scrap Metal ×2, Copper Wire ×1 |

## CraftingSystem

`CraftingSystem` is a scene-level `Node`, not an autoload. In `player.tscn` it
is the `CraftingSystem` child in the `player_crafting` group, with:

- `inventory = ../InventoryComponent`
- `recipe_database = res://src/data/recipe_database.tres`

### API

| Member | Behaviour |
|---|---|
| `get_recipes() -> Array` | Database recipes, or the direct `recipes` fallback |
| `get_recipe(id) -> CraftingRecipe` | Lookup by stable id |
| `can_craft(recipe) -> bool` | True when validation returns no reason |
| `get_validation_reason(recipe) -> StringName` | Empty on success, otherwise a reason |
| `craft(recipe) -> bool` | Validates, consumes ingredients, grants output |
| `craft_recipe_by_id(id) -> bool` | Resolves the recipe then crafts |

### Signals

| Signal | When |
|---|---|
| `crafting_completed(recipe_id, output_id, quantity)` | Output was added |
| `crafting_failed(recipe_id, reason)` | The craft was rejected |

Failure reasons: `invalid`, `locked`, `station`, `missing_ingredients`,
`no_space`, `unknown_recipe`.

### Atomic validation

`craft()` checks everything before changing state:

1. The recipe, its output and the inventory are valid.
2. The recipe is unlocked and needs no unavailable station.
3. Every ingredient is present in the required amount.
4. The output fits **after** the ingredients are removed. This uses
   `InventoryComponent.can_fit_after_removal()`, which simulates the slots
   without mutating them.

If any check fails, no slot changes and `crafting_failed` is emitted. A
successful craft removes each ingredient, adds the output, then emits
`crafting_completed`. `required_station` is checked but no stations exist yet,
so recipes that need one cannot be crafted; both current recipes are
station-free.

## Crafting UI

`CraftingUI` (`Control`) is presentation only:

- Finds the player's `CraftingSystem` through the `player_crafting` group.
- Uses `UITheme` for the shared amber/brown panel, card and typography
  styling.
- Shows a header with the page title and recipe count.
- Renders one card per recipe, with a hotkey chip, output quantity, live
  `have/need` ingredient counts and a status line (`READY`,
  `MISSING INGREDIENTS`, `INVENTORY FULL`, `LOCKED`, `REQUIRES STATION`).
- Colours counted ingredients amber when satisfied and red when missing;
  ready cards get a brighter border.
- Rebuilds on `inventory_changed`, `crafting_completed` and `crafting_failed`.
- Starts visible. Press `C` (the `crafting` action) to toggle it.
- Press `1`–`9` to craft the matching row. Clicking is not required because
  the mouse is captured during play.
- Ignores mouse input so clicks still reach the game.

`get_row_texts()` and `get_craftable_states()` expose the rendered state for
tests.

### Controls

| Action | Key |
|---|---|
| Toggle crafting panel | `C` |
| Craft recipe 1–9 | `1`–`9` while the panel is visible |

`C` was previously an alternate crouch key; crouch is now `Ctrl` only.

## Tests

```bash
godot --headless --path . res://tools/crafting_test.tscn
```

The test covers two layers:

- **Model** (standalone `InventoryComponent` + `CraftingSystem`): empty
  rejection, successful consumption/output, insufficient-ingredient atomicity,
  and an output that cannot fit even after ingredients are consumed.
- **World/UI**: the panel binds to the player system, lists both recipes,
  updates craftable state as ingredients arrive, crafts from row 1, consumes
  inputs, grants the fuse, refreshes the row, and toggles visibility.

## Adding a recipe

1. Create `src/data/recipes/<id>.tres` from `CraftingRecipe`.
2. Add `RecipeIngredient` sub-resources for each input, using existing item ids.
3. Point `output_item` at an existing `ItemDefinition`.
4. Add the recipe to `src/data/recipe_database.tres`.
5. Add or reuse a `CraftingUI` instance in the world.

Until stations and unlock conditions exist, leave `required_station` empty and
`unlocked` true for recipes that should be available immediately.
