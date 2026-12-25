extends Node3D
## The same still views of a circuit or arena with graphics effects on and off, side by side, and what each does
## to the picture's light (docs: GRAPHICS_PROGRESS.md). Args after --:
##   --scene=redline/crown_city/day | race/riot_ring[/underwater] | riot/harbor   --at=0.02,0.4   shares of the lap (RIOT's yards: a view of YARD)
##   --variants="off:aces=false|on:aces=true"  GraphicsPreset fields; "tone.gain=1.2" sets data/film_tone.tres, "bloom.flame=4.0" data/bloom.tres, "edge.power=5" data/edge_light.tres
##   --preset=MEDIUM  --out=builds/shots/gfx  --rain  --fog  --near  cars close to the camera  --scale=1
##   --high=60  from 60 m up, looking steeply down: does anything repeat?
##   --mirror  also saves what FlatMirror's camera sees (_under.png) and prints what it draws
##   --lake=20  looks across the water that mirrors, at a point so many metres over it
##   --cars=0,3,8  which of RIOT's cars   --finish=1  their paint
##   --brake  the cars stand on their brakes;  a variant "view.glow=true" shows only what the bloom adds, "env.fog_density=0.01" sets the map's Environment
## Prints per picture: mean light, the darkest and brightest twentieth, and the share crushed to black or blown to white.

const YARD := [[Vector3(0, 3.0, 30), Vector3(-14, 2.0, -20)], [Vector3(-30, 3.0, 10), Vector3(40, 4.0, -20)], [Vector3(26, 3.0, -26), Vector3(-40, 2.5, 34)]]
const CARS := ["falcata_v10", "halden_gt", "bellona_v12"]
const PAINTS := [Color(0.62, 0.02, 0.02), Color(0.85, 0.85, 0.86), Color(0.02, 0.09, 0.35)]
const SETTLE := 8
const SWITCHED := 24  ## frames after a switch: until its own pipelines stand, the engine draws leaves without the light through them

var args := {}
var arena_: GreyboxArena

func _ready() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	GraphicsSettings.save_path = "user://compare.cfg"
	GraphicsSettings.set_process(false)  # else it trades resolution for speed from one picture to the next
	GraphicsSettings.set_preset(str(args.get("preset", "MEDIUM")))
	if args.has("scale"):
		GraphicsSettings.set_override("render_scale", str(args["scale"]).to_float())
	var where := str(args.get("scene", "redline/crown_city")).split("/")
	var cam := Camera3D.new()
	cam.fov = 66.0
	cam.far = 4000.0
	add_child(cam)
	cam.make_current()
	var arena: GreyboxArena
	if where[0] == "redline":
		var t := RedlineTrack.new()
		t.track_def = load("res://data/redline/tracks/%s.tres" % where[1])
		if where.size() > 2:
			t.time = where[2]
		arena = t
	elif where[0] == "race":
		var c := RaceTrack.new()
		c.track_def = load("res://data/tracks/%s.tres" % where[1])
		if where.size() > 2:
			c.theme_id = where[2]
		arena = c
	else:
		arena = load("res://src/arena/greybox_arena.tscn").instantiate()
		arena.theme_id = where[1]
	add_child(arena)
	arena_ = arena
	if args.has("rain"):
		arena.set_rain(true, 0.95)
	if args.has("fog"):
		arena.set_fog_bank(GreyboxArena.WEATHER.road_fog_sight if arena is RaceTrack else GreyboxArena.WEATHER.yard_fog_sight)
	var cars: Array[Node3D] = []
	for k in CARS.size():
		var v := RedlineCarVisual.new() if where[0] == "redline" else KartVisual.new()
		add_child(v)
		v.setup_preview()
		if v is RedlineCarVisual:
			(v as RedlineCarVisual).show_car(RedlineCars.car(CARS[k]))
			(v as RedlineCarVisual).set_paint(PAINTS[k])
		else:
			v.apply_look({"car": int(str(args.get("cars", "0,1,2")).get_slice(",", k)), "paint": k + 1, "finish": int(str(args.get("finish", "0")))}, k)
		if args.has("brake"):
			v.set_braking(true)
		cars.append(v)
	for spot in str(args.get("at", "0.02")).split(","):
		_stand(arena, cam, cars, spot.to_float())
		for _f in SETTLE:
			await get_tree().process_frame
		for variant in str(args.get("variants", "now:")).split("|"):
			_wear(variant.get_slice(":", 1))
			for _f in SWITCHED:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var name_ := "%s_%s_%s" % ["_".join(where), spot, variant.get_slice(":", 0)]
			var out := ProjectSettings.globalize_path("res://%s/%s.png" % [args.get("out", "builds/shots/gfx"), name_])
			DirAccess.make_dir_recursive_absolute(out.get_base_dir())
			img.save_png(out)
			var flat := arena.find_child("FlatMirror", false, false) as FlatMirror
			if args.has("mirror") and flat != null and flat.view != null:  # what the camera under the ground sees, and its price
				flat.view.get_texture().get_image().save_png(out.replace(".png", "_under.png"))
				var info := func(v: Viewport, kind: int) -> int: return v.get_render_info(kind, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
				print("MIRROR %s %s on=%s draws %d (shadows %d), world %d (shadows %d)" % [name_, flat.view.size, flat.active(), info.call(flat.view, Viewport.RENDER_INFO_TYPE_VISIBLE),
					info.call(flat.view, Viewport.RENDER_INFO_TYPE_SHADOW), info.call(get_viewport(), Viewport.RENDER_INFO_TYPE_VISIBLE), info.call(get_viewport(), Viewport.RENDER_INFO_TYPE_SHADOW)])
			print("LIGHT %-44s %s" % [name_, _light(img)])
	get_tree().quit()

func _stand(arena: GreyboxArena, cam: Camera3D, cars: Array[Node3D], spot: float) -> void:
	if arena is RaceTrack:
		var path := (arena as RaceTrack).path
		var s := path.length * spot
		var i := path.index_at(s)
		var up := 1.25 if args.has("near") else 2.4
		cam.position = path.positions[i] + Vector3.UP * up
		cam.look_at(path.pos_at(s + 26.0) + Vector3.UP * 0.8)
		for k in cars.size():
			var ahead := s + (6.0 if args.has("near") else 9.0) + 5.5 * k
			var j := path.index_at(ahead)
			cars[k].position = path.positions[j] + path.right_at(j) * [-2.2, 2.3, -1.0][k]
			cars[k].rotation.y = path.heading_at(ahead) + 0.25 * (k - 1)
	else:
		var v: Array = YARD[int(spot)]
		cam.position = v[0]
		cam.look_at(v[1])
		var f := -cam.global_basis.z
		f.y = 0.0
		for k in cars.size():
			cars[k].position = cam.position * Vector3(1, 0, 1) + f.normalized() * (4.5 + 3.5 * k) + cam.global_basis.x * [-1.3, 1.5, -0.4][k]
			cars[k].rotation.y = cam.rotation.y + 0.6 * (k - 1)
	if args.has("lake"):  # over the wall, across the water that mirrors
		for n in arena.find_children("*", "MeshInstance3D", true, false):
			if n.has_meta(FlatMirror.FLAT):
				var box := (n as Node3D).global_transform * (n as MeshInstance3D).get_aabb()
				cam.position.y += 3.0
				var to := cam.position.clamp(box.position + Vector3(150, 0, 150), box.end - Vector3(150, 0, 150))
				cam.look_at(to + Vector3.UP * str(args["lake"]).to_float())
	if args.has("high"):
		var at := cars[0].position
		cam.position = at + Vector3(0, str(args["high"]).to_float(), 0.01) + cam.global_basis.z * str(args["high"]).to_float() * 0.6
		cam.look_at(at)

func _wear(what: String) -> void:
	GraphicsSettings.overrides.clear()
	if args.has("scale"):
		GraphicsSettings.overrides["render_scale"] = str(args["scale"]).to_float()
	var env := arena_._env
	var only_glow := false
	for kv in what.split("+", false):
		var key := kv.get_slice("=", 0)
		var value: Variant = str_to_var(kv.get_slice("=", 1))
		if key == "view.glow":
			only_glow = true
		elif key.begins_with("env."):
			env.set(key.trim_prefix("env."), value)
		elif key.begins_with("tone."):
			FilmTone.values().set(key.trim_prefix("tone."), value)
		elif key.begins_with("bloom."):
			Bloom.values().set(key.trim_prefix("bloom."), value)
		elif key.begins_with("edge."):
			EdgeLight.values().set(key.trim_prefix("edge."), value)
		else:
			GraphicsSettings.overrides[key] = value
	arena_._grade_lut = null
	GraphicsSettings.apply()
	Bloom.live(env)
	EdgeLight.live(env)
	if only_glow:
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_REPLACE
	get_viewport().scaling_3d_scale = GraphicsSettings.current.render_scale

func _light(img: Image) -> String:
	img.convert(Image.FORMAT_L8)
	var bins := PackedInt32Array()
	bins.resize(256)
	var sum := 0
	var data := img.get_data()
	for b in data:
		bins[b] += 1
		sum += b
	var n := data.size()
	var lo := 0
	var hi := 255
	var c := 0
	for k in 256:
		c += bins[k]
		if c >= n / 20:
			lo = k
			break
	c = 0
	for k in range(255, -1, -1):
		c += bins[k]
		if c >= n / 20:
			hi = k
			break
	var black := 0
	for k in 4:
		black += bins[k]
	var white := 0
	for k in range(252, 256):
		white += bins[k]
	return "mean %5.1f  dark %3d  bright %3d  black %4.1f%%  white %4.1f%%" % [float(sum) / n, lo, hi, 100.0 * black / n, 100.0 * white / n]
