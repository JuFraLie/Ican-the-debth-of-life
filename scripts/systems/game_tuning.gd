@tool
class_name GameTuning
extends Resource
## Global run tuning shared by the autoloads. Edit resources/game_tuning.tres
## (or the Game Tuning slot on the Main node) instead of editing scripts.

@export_group("Hidden Clock")
## In-game minute (elapsed seconds) when the sea turns to night.
@export var night_time := 540.0
@export var run_length := 600.0
@export var noon_hour := 12

@export_group("Threat & Hunt")
## In-game minute (elapsed seconds) when the Sea King hunt begins.
@export var hunt_time := 570.0
@export var warning_lead := 30.0
## Swimming at or below this depth wakes the hunt early.
@export var deep_hunt_depth := 190.0
@export var zone_rates: Dictionary = {1: 0.0, 2: 0.2, 3: 0.6, 4: 1.5}
@export var hide_relief := 2.0
@export var shallow_decay := 0.3

@export_group("Economy")
@export var tier_one := 800_000
@export var tier_two := 1_600_000
@export var spear_replacement := 15_000
@export var zone_value_bonus: Dictionary = {1: 1.0, 2: 1.3, 3: 1.8, 4: 2.5}
