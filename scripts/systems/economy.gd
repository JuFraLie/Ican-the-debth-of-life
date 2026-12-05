extends Node
## Everything that has to do with money. Fish only become money when they
## are dropped on the boat, so a catch carried during death is lost.

signal money_changed(boat_total: int)
signal target_reached(tier: int)
signal catch_deposited(value: int)

var TIER_ONE := 800_000
var TIER_TWO := 1_600_000
var SPEAR_REPLACEMENT := 15_000
var ZONE_VALUE_BONUS := {1: 1.0, 2: 1.3, 3: 1.8, 4: 2.5}

var boat_money := 0
var carried: Array[Dictionary] = []
var tier_reached := 0


func apply_tuning(tuning: GameTuning) -> void:
	if tuning == null:
		return
	TIER_ONE = tuning.tier_one
	TIER_TWO = tuning.tier_two
	SPEAR_REPLACEMENT = tuning.spear_replacement
	ZONE_VALUE_BONUS = tuning.zone_value_bonus


func reset_run() -> void:
	boat_money = 0
	carried.clear()
	tier_reached = 0
	money_changed.emit(boat_money)


## catch data: { "name": String, "value": int, "weight": float, "condition": float }
func add_catch(data: Dictionary) -> void:
	carried.append(data)


func carried_value() -> int:
	var total := 0
	for entry in carried:
		total += int(entry.get("value", 0))
	return total


func carried_weight() -> float:
	var total := 0.0
	for entry in carried:
		total += float(entry.get("weight", 1.0))
	return total


func drop_all() -> void:
	carried.clear()


func deposit_all() -> int:
	var total := 0
	for entry in carried:
		total += int(entry.get("value", 0))
	carried.clear()
	if total > 0:
		boat_money += total
		money_changed.emit(boat_money)
		catch_deposited.emit(total)
		_check_tier()
	return total


func lose_spear() -> void:
	boat_money = maxi(0, boat_money - SPEAR_REPLACEMENT)
	money_changed.emit(boat_money)


## Debug-only credit so endings can be tested before fish exist.
func debug_credit(amount: int) -> void:
	boat_money += amount
	money_changed.emit(boat_money)
	_check_tier()


func _check_tier() -> void:
	if boat_money >= TIER_TWO and tier_reached < 2:
		tier_reached = 2
		target_reached.emit(2)
	elif boat_money >= TIER_ONE and tier_reached < 1:
		tier_reached = 1
		target_reached.emit(1)


## Value = base * size * condition * depth bonus (GDD 4.4).
func catch_value(base_value: int, size_mult: float, condition_mult: float, zone: int) -> int:
	var depth_bonus: float = float(ZONE_VALUE_BONUS.get(zone, 1.0))
	return int(round(base_value * size_mult * condition_mult * depth_bonus))


func format_rp(amount: int) -> String:
	var digits := str(absi(amount))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "." + out
	return ("-Rp " if amount < 0 else "Rp ") + out
