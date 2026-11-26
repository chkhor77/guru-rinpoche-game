extends Node

## Pure signal hub with no gameplay state of its own.
##
## Registered as the "EventBus" autoload in project.godot. This script
## deliberately has NO class_name: an autoload whose script also declares
## class_name EventBus makes every `EventBus.x` reference resolve to the class
## (static) instead of the singleton instance, so `EventBus.signal_name.connect`
## fails with "Cannot find member ... in base EventBus". Without class_name,
## `EventBus` unambiguously resolves to the autoload instance.
##
## Systems declare intent here and consumers react. This decouples publishers
## from subscribers and replaces the recursive find_child() lookups that coupled
## every script to the scene tree root (finding C2).
##
## Example (Call Down, Signal Up):
##   GameState.request_dawn_restore()  ->  emits player_requested_dawn_restore
##   DayNightCycle.force_dawn()        ->  emits day_started / phase_changed

## Player asked to restore dawn (from the HUD eclipse overlay). GameState owns
## the mutation; DayNightCycle performs it.
signal player_requested_dawn_restore()

## Building economy
signal building_completed(plot: Object)
signal building_dismantled(plot: Object)
signal resource_harvested(node: Object, amount: float)
signal resource_depleted(node: Object)

## Combat / aura
signal aura_pulsed(radius: float)
signal spirit_cleansed(spirit: Object)

## Waves
signal wave_started(day_number: int, spirit_count: int)

## Sanctuary / foundation
signal sanctity_changed(current: float, max: float)
signal foundation_progress(current: float, target: float)
signal foundation_completed()
signal dharmapala_joined(total: int)

## Time of day
signal phase_changed(new_phase: int)
signal day_started(day_number: int)
signal night_started(day_number: int)
