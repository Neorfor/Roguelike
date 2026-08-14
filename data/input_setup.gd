class_name InputSetup
extends RefCounted

const ACTION_KEYS := {
	"move_up": [KEY_W, KEY_UP, KEY_KP_8],
	"move_down": [KEY_S, KEY_DOWN, KEY_KP_2],
	"move_left": [KEY_A, KEY_LEFT, KEY_KP_4],
	"move_right": [KEY_D, KEY_RIGHT, KEY_KP_6],
	"move_up_left": [KEY_KP_7],
	"move_up_right": [KEY_KP_9],
	"move_down_left": [KEY_KP_1],
	"move_down_right": [KEY_KP_3],
}

static func configure() -> void:
	for action: StringName in ACTION_KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for keycode: Key in ACTION_KEYS[action]:
			_add_key_if_missing(action, keycode)

static func _add_key_if_missing(action: StringName, keycode: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	for existing: InputEvent in InputMap.action_get_events(action):
		if existing is InputEventKey and existing.physical_keycode == keycode:
			return
	InputMap.action_add_event(action, event)

