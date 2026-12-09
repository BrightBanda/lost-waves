## Cross-cutting notifications only. Local component/object signals stay on
## their owners; this bus is for events other systems genuinely react to.
##
## Autoload name: EventBus. Do not add every interaction or inventory slot
## change here — see docs/CORE.md for the rules.
extends Node

## Emitted by GameManager whenever the high-level session state changes.
## States are the GameManager.GameState enum values, passed as ints so
## listeners do not need to depend on the GameManager script.
signal game_state_changed(previous_state: int, current_state: int)

## The player's health reached zero.
signal player_died(player: Node)

## A relay station became operational. The station id is its stable save id.
signal relay_activated(station_id: StringName)

## A puzzle was solved. The puzzle id is its stable save id.
signal puzzle_completed(puzzle_id: StringName)

## The set of regions with usable radio signal changed.
signal signal_coverage_changed(covered_regions: Array)
