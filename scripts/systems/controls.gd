extends Node
## Registers the prototype control scheme at runtime.

func _ready() -> void:
	_add("swim_left", KEY_A)
	_add("swim_right", KEY_D)
	_add("swim_up", KEY_W)
	_add("swim_down", KEY_S)
	_add("sprint", KEY_SHIFT)
	_add("interact", KEY_E)
	_add("toggle_light", KEY_T)
	_add("spear", KEY_SPACE)
	_add_mouse("spear", MOUSE_BUTTON_LEFT)
	_add("reel", KEY_R)
	_add_mouse("reel", MOUSE_BUTTON_RIGHT)
	_add("belt", KEY_TAB)


func _add(action: StringName, key: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	if not InputMap.action_get_events(action).is_empty():
		return
	var event := InputEventKey.new()
	event.physical_keycode = key
	InputMap.action_add_event(action, event)


func _add_mouse(action: StringName, button: int) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)
