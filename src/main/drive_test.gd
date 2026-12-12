extends Node3D
## M1 playable scene: greybox arena, the local kart (touch / keyboard / gamepad), bot "dummy" karts
## driving laps, chase cam and a speed readout. Args: --autodrive (bot drives the player kart, for
## screenshots/benchmarks), --touch (force touch controls on desktop), --bots=N.

const ARENA_SCENE := preload("res://src/arena/greybox_arena.tscn")
const DEFAULT_BOTS := 3

var player: Kart
var bots: Array[Kart] = []
var drivers: Array[BotDriver] = []
var local_input: LocalInput
var autodrive: BotDriver
var _tick: int = 0
var _speed_label: Label

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var bot_count := DEFAULT_BOTS
	for a in args:
		if a.begins_with("--bots="):
			bot_count = clampi(a.substr(7).to_int(), 0, 7)
	var arena: GreyboxArena = ARENA_SCENE.instantiate()
	add_child(arena)
	var spawns := arena.get_spawn_points()
	player = _spawn(arena, spawns[0])
	for i in bot_count:
		var k := _spawn(arena, spawns[(i + 1) % spawns.size()])
		bots.append(k)
		drivers.append(BotDriver.new(arena.get_waypoints(), 4 + i))
	var cam := KartCamera.new()
	add_child(cam)
	cam.follow(player)
	local_input = LocalInput.new()
	add_child(local_input)
	if args.has("--autodrive"):
		autodrive = BotDriver.new(arena.get_waypoints(), 5)
	_build_hud(args.has("--touch") or TouchControls.wanted())

func _spawn(arena: Node3D, pos: Vector3) -> Kart:
	var k: Kart = load("res://src/kart/kart.tscn").instantiate()
	k.position = pos
	k.rotation.y = PI  # spawns face +Z... into the arena centre
	arena.add_child(k)
	return k

func _build_hud(touch: bool) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_speed_label = Label.new()
	_speed_label.position = Vector2(24, 16)
	layer.add_child(_speed_label)
	if touch:
		var tc := TouchControls.new()
		layer.add_child(tc)
		local_input.touch = tc

func _physics_process(_delta: float) -> void:
	_tick += 1
	player.set_input(autodrive.think(player, _tick) if autodrive != null else local_input.sample(_tick))
	for i in bots.size():
		bots[i].set_input(drivers[i].think(bots[i], _tick))
	var kmh := int(round(player.get_speed() * 3.6))
	var drift := "  DRIFT T%d" % player.drift_tier if player.is_drifting() else ""
	var boost := "  BOOST" if player.is_boosting() else ""
	_speed_label.text = "%d km/h%s%s\nTorque Riot %s (M1 greybox)" % [kmh, drift, boost,
		ProjectSettings.get_setting("application/config/version")]
