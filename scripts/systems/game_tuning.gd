@tool
class_name GameTuning
extends Resource
## Tuning run global yang dipake bareng sama autoload. Edit
## resources/game_tuning.tres (atau slot Game Tuning di node Main), jangan
## edit script kalau cuma mau ubah angka.

@export_group("Hidden Clock")
## Menit in-game (detik elapsed) waktu laut berubah jadi malam.
@export var night_time := 540.0
@export var noon_hour := 12

@export_group("Threat & Hunt")
## Menit in-game (detik elapsed) waktu Ikan Raja Laut mulai hunt.
@export var hunt_time := 570.0
@export var warning_lead := 30.0
## Swimming di kedalaman ini atau lebih dalam bikin hunt bangun lebih cepat.
@export var deep_hunt_depth := 190.0
@export var zone_rates: Dictionary = {1: 0.0, 2: 0.2, 3: 0.6, 4: 1.5}
@export var shallow_decay := 0.3

@export_group("Economy")
@export var tier_one := 2_000_000
@export var tier_two := 4_000_000
@export var zone_value_bonus: Dictionary = {1: 1.0, 2: 1.3, 3: 1.8, 4: 2.5}
