extends Node
## Startup router: --server (dedicated host) and --lan-role (LAN test agent) run headless roles;
## otherwise the title screen.

const MENU_SCENE := "res://src/ui/launch.tscn"
const PREP_SCENE := "res://src/ui/prep_page.tscn"  ## first start after an update; opens the menu scene when it is through
const BENCHMARK_SCENE := "res://src/main/benchmark.tscn"

func _ready() -> void:
	var opts := LanTestAgent.parse_args(OS.get_cmdline_user_args())
	if opts.has("lan-role") or opts.has("server"):
		add_child(LanTestAgent.new())
		return
	if opts.has("benchmark"):
		get_tree().change_scene_to_file.call_deferred(BENCHMARK_SCENE)
		return
	StartShow.due = true
	get_tree().change_scene_to_file.call_deferred(PREP_SCENE if ShaderPrep.due() else MENU_SCENE)
