extends Node
## The market boat's upgrade catalog. Upgrades apply to the diver immediately
## and last until the run ends. Prices are paid from the money already unloaded
## at the home boat, so every purchase delays the surgery.

signal changed

var CATALOG := [
	{
		"id": "spear",
		"name": "Longer spear gun",
		"description": "+140 harpoon range and +140 cable length.",
		"prices": [90_000, 240_000],
	},
	{
		"id": "light",
		"name": "Brighter flashlight",
		"description": "+0.5 brightness, +0.5 beam length, +40s battery.",
		"prices": [75_000, 200_000],
	},
	{
		"id": "oxygen",
		"name": "Bigger oxygen tank",
		"description": "+60s oxygen capacity. Refills when you reach the surface.",
		"prices": [80_000, 200_000],
	},
	{
		"id": "fins",
		"name": "Fast fins",
		"description": "+12% swim speed and +10% sprint speed.",
		"prices": [80_000, 210_000],
	},
	{
		"id": "stealth",
		"name": "Quiet gear",
		"description": "-25% noise and threat gain while swimming.",
		"prices": [70_000, 180_000],
	},
	{
		"id": "reel",
		"name": "Reinforced reel",
		"description": "+80 reel speed and +100 cable length.",
		"prices": [60_000, 160_000],
	},
]

var levels := {}
var player: Node = null


func reset_run(target_player: Node) -> void:
	player = target_player
	levels.clear()
	for item in CATALOG:
		levels[String(item["id"])] = 0
	changed.emit()


func get_items() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in CATALOG:
		var id := String(item["id"])
		var level := int(levels.get(id, 0))
		var prices: Array = item["prices"]
		var max_level := prices.size()
		out.append({
			"id": id,
			"name": String(item["name"]),
			"description": String(item["description"]),
			"level": level,
			"max_level": max_level,
			"next_price": int(prices[level]) if level < max_level else -1,
		})
	return out


func item_name(id: String) -> String:
	for item in CATALOG:
		if String(item["id"]) == id:
			return String(item["name"])
	return id


func is_maxed(id: String) -> bool:
	var item := _find(id)
	if item.is_empty():
		return true
	var prices: Array = item["prices"]
	return int(levels.get(id, 0)) >= prices.size()


func buy(id: String) -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var item := _find(id)
	if item.is_empty() or is_maxed(id):
		return false

	var level := int(levels.get(id, 0))
	var prices: Array = item["prices"]
	if not Economy.spend(int(prices[level])):
		return false

	levels[id] = level + 1
	_apply(id)
	changed.emit()
	return true


func _find(id: String) -> Dictionary:
	for item in CATALOG:
		if String(item["id"]) == id:
			return item
	return {}


func _apply(id: String) -> void:
	match id:
		"spear":
			player.call("upgrade_spear", 140.0, 140.0)
		"light":
			player.call("upgrade_flashlight", 0.5, 0.5, 40.0)
		"oxygen":
			player.call("upgrade_oxygen", 60.0)
		"fins":
			player.call("upgrade_fins", 1.12, 1.10)
		"stealth":
			player.call("upgrade_stealth", 0.75)
		"reel":
			player.call("upgrade_reel", 80.0, 100.0)
