class_name ShaderPrep
extends Node
## Gets the phone's graphics ready once after each update, before anything 3D is drawn (2.14.0).
## Why: the engine compiles a shader when it is first needed. In Godot 4.7.2's Mobile renderer the main thread
## then waits for the workers while it holds a lock they need for their pipelines: with more pipelines queued
## than workers, the game stands still for good (godotengine/godot#123060, fixed in 4.8). Here every shader is
## started, taken by the workers and only then used, which always ends. From then on the phone reads it from
## its own storage and never waits, and the first race doesn't jerk either.

signal moved(share: float)  ## 0..1
signal finished

const DECK := "res://data/shader_deck.tres"
const STAMP := "user://graphics_ready.cfg"
const STORE := "user://shader_cache/SceneForwardMobileShaderRD"  ## nearly all of what the engine keeps
const STORE_FULL := 40 * 1048576  ## bytes: one build takes 13 MB, the rest is from older ones
const PLACE := "getting the graphics ready"  ## for the phone report
const BATCH := 8
const LIMIT_S := 90.0  ## then on into the game; the rest at the next start

static var stamp_path: String = STAMP

var deck: ShaderDeck
var _in_use: Array = []

## True on the first start after an update. Not when a shader ended the game here last time: then each is
## compiled when it is needed, as before.
static func due() -> bool:
	return DisplayServer.get_name() != "headless" and not BlackBox.died_on(PLACE) and missing()

static func missing() -> bool:
	return stored() < 0

## How many shaders this build has in the phone's storage: 0 = it gave up, -1 = it didn't try yet.
static func stored() -> int:
	var c := ConfigFile.new()
	if c.load(stamp_path) != OK or str(c.get_value("ready", "version", "")) != _version():
		return -1
	return int(c.get_value("ready", "shaders", 0))

static func _version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))

## The engine keeps every shader it ever compiled. Too much of it: start afresh, this build's come right back.
static func clear_old(store: String, full: int) -> void:
	var files := _files(store)
	var bytes := 0
	for f in files:
		bytes += FileAccess.get_size(f)
	if bytes > full:
		for f in files:
			DirAccess.remove_absolute(f)

static func _files(folder: String) -> PackedStringArray:
	var out: PackedStringArray = []
	if DirAccess.dir_exists_absolute(folder):
		for d in DirAccess.get_directories_at(folder):
			out.append_array(_files(folder.path_join(d)))
		for f in DirAccess.get_files_at(folder):
			out.append(folder.path_join(f))
	return out

func run() -> void:
	clear_old(STORE, STORE_FULL)
	deck = load(DECK) as ShaderDeck
	ShaderKeep.held.clear()
	var begun := Time.get_ticks_msec()
	var n := deck.looks.size()
	for i in range(0, n, BATCH):
		if Time.get_ticks_msec() - begun > LIMIT_S * 1000.0:
			break
		BlackBox.at("%s, %s" % [PLACE, _names(i)])
		await _batch(i, mini(i + BATCH, n))
		moved.emit(minf(1.0, float(i + BATCH) / n))
		if i + BATCH >= n:
			_remember(n, (Time.get_ticks_msec() - begun) / 1000.0)
	_in_use.clear()
	BlackBox.at("start")
	finished.emit()

## Something went wrong: not again with this build. Each shader is compiled when it is needed, as before 2.14.0.
func give_up() -> void:
	_remember(0, 0.0)
	BlackBox.at("start")

func _names(from: int) -> String:
	var out: PackedStringArray = []
	for look in deck.looks.slice(from, from + BATCH):
		out.append(str(look[ShaderLook.FILE]).get_file().get_basename() if look.has(ShaderLook.FILE) else "engine material")
	return " ".join(out)

func _batch(from: int, to: int) -> void:
	var made: Array[Material] = []
	for i in range(from, to):
		made.append(_start(deck.looks[i]))
	_taken()
	ShaderKeep.held.append_array(made)
	var using: Array = []
	for i in made.size():
		using.append(_use(made[i], from + i))
	await get_tree().process_frame  # draws the 2D ones, and the bar
	await get_tree().process_frame
	for u: Variant in _in_use:  # letting go waits for their pipelines: the batch before is through by now
		if u is Node:
			(u as Node).queue_free()
	_in_use = using

func _start(look: Dictionary) -> Material:
	return start(look)

## Asking for its RID makes the engine compile the shader, on the workers, or read it from the phone's storage.
static func start(look: Dictionary) -> Material:
	var m := ShaderLook.make(look)
	m.get_rid()
	return m

## Returns once the workers have taken everything asked of them so far: they work through one queue in order.
func _taken() -> void:
	WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(_nothing, true, "every shader taken"))

func _nothing() -> void:
	pass

## Using it is what makes the engine keep the result in the phone's storage. Skies do so by themselves.
func _use(m: Material, i: int) -> Variant:
	var mode := Shader.MODE_SPATIAL
	if m is ShaderMaterial:
		mode = (m as ShaderMaterial).shader.get_mode()
	elif not m is BaseMaterial3D:
		return m
	match mode:
		Shader.MODE_SPATIAL:
			var s := deck.shapes[deck.shape_of[i]].duplicate()
			s["material"] = m
			var mesh := ArrayMesh.new()
			mesh.set(&"_surfaces", [s])
			return mesh
		Shader.MODE_CANVAS_ITEM:
			var dot := ColorRect.new()  # one pixel, under the page
			dot.size = Vector2.ONE
			dot.material = m
			add_child(dot)
			return dot
	return m

func _remember(count: int, seconds: float) -> void:
	var c := ConfigFile.new()
	c.set_value("ready", "version", _version())
	c.set_value("ready", "shaders", count)
	c.set_value("ready", "at", BlackBox.place())
	c.set_value("ready", "seconds", seconds)
	c.save(stamp_path)

## For the phone report: which build's shaders are ready, how many, how long it took. "" before the first time.
static func report() -> String:
	var c := ConfigFile.new()
	if c.load(stamp_path) != OK:
		return ""
	var n := int(c.get_value("ready", "shaders", 0))
	if n == 0:
		return "%s: gave up %s" % [c.get_value("ready", "version", ""), c.get_value("ready", "at", "")]
	return "%s: %d in %.1f s" % [c.get_value("ready", "version", ""), n, float(c.get_value("ready", "seconds", 0.0))]
