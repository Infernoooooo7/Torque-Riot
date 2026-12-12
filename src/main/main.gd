extends Node
## Startup router: --server (dedicated host) and --lan-role (LAN test agent) run headless roles;
## otherwise the main menu.

const MENU_SCENE := "res://src/ui/main_menu.tscn"

func _ready() -> void:
	var opts := LanTestAgent.parse_args(OS.get_cmdline_user_args())
	if opts.has("lan-role") or opts.has("server"):
		add_child(LanTestAgent.new())
		return
	get_tree().change_scene_to_file.call_deferred(MENU_SCENE)
