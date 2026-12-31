class_name InputSetup
## Default key bindings, registered at startup so the project needs no
## hand-edited input map. Rebind in Project Settings > Input Map if preferred:
## actions that already exist there are left alone.

const KEYS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
	"tool_dig": [KEY_1],
	"tool_raise": [KEY_2],
	"tool_flatten": [KEY_3],
	"tool_build": [KEY_4],
	"rotate_building": [KEY_R],
	"cycle_building": [KEY_T],
	"save_game": [KEY_F5],
	"load_game": [KEY_F9],
	"buy_plot": [KEY_B],
	"interact": [KEY_E],
	"work": [KEY_Q],
	"show_keys": [KEY_H],
	"hud_mode": [KEY_F2],
	"study": [KEY_F],
	"sketchbook": [KEY_TAB],
	"time_on": [KEY_F6],
	"season": [KEY_F7],
}


static func ensure() -> void:
	for action: String in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action("use_tool"):
		InputMap.add_action("use_tool")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("use_tool", mb)
