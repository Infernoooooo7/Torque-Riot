extends Node
## How a race feels to a thumb, no screen: one car steered by RedlineThumbPlayer.
##   godot --headless --path . --fixed-fps 60 res://tools/redline/thumb.tscn -- [--track=a,b] [--car=brisk_rs,falcata_v10]
##     [--laps=2] [--brakes=0,1] [--set=steer_in_fast:20,yaw_response:22] [--grip=1.3]

const LIMIT_S := 400.0

func _ready() -> void:
	var o := LanTestAgent.parse_args(OS.get_cmdline_user_args())
	for kv: String in str(o.get("set", "")).split(",", false):  # try a handling value without editing the data
		RedlineCar.HANDLING.set(kv.get_slice(":", 0), str_to_var(kv.get_slice(":", 1)))
	for t: String in str(o.get("track", "neon_bay,costa_alta,glacier_pass,red_mesa,sakura_heights,crown_city")).split(","):
		for c: String in str(o.get("car", "brisk_rs,falcata_v10")).split(","):
			for b: String in str(o.get("brakes", "0,1")).split(","):
				await _lap(t, c, b == "1", o)
	get_tree().quit()

func _lap(track: String, id: String, brakes: bool, o: Dictionary) -> void:
	var p := RedlineThumbPlayer.race(self, track, id, brakes, int(o.get("laps", 2)), str(o.get("weather", "clear")), float(o.get("grip", 1.0)))
	while not p.finished() and p.mode.race_time < LIMIT_S:
		await get_tree().physics_frame
	print("%-13s %-12s %-10s lap %6.2f s | on walls %5.1f s, %2d hits (%d hard), %d resets" % [track, id, "brakes" if brakes else "flat out",
		p.mean_lap(), p.total(p.scrape), int(p.total(p.wall_hits)), p.hard_hits, p.resets.size()])
	p.queue_free()
	await get_tree().physics_frame
