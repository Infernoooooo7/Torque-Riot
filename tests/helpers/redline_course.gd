class_name RedlineCourse
extends RefCounted
## Test courses for REDLINE physics: road ribbons (trimesh, layer 1), walls, and cars driven by frames.

const STEP := 4.0

static func world(test: Node) -> Node3D:
	var w := Node3D.new()
	w.name = "Course"
	test.add_child(w)
	return w

## A road down -Z from z = `from`: `height`(m along) -> y, `bank`(m along) -> deg (+ = right side lower).
static func road(w: Node3D, length: float, width: float = 40.0, height: Callable = Callable(),
		bank: Callable = Callable(), x: float = 0.0, from: float = 20.0) -> void:
	var verts := PackedVector3Array()
	var rows: Array[PackedVector3Array] = []
	for i in int(length / STEP) + 1:
		var s := i * STEP
		var y: float = height.call(s - from) if height.is_valid() else 0.0
		var b := deg_to_rad(float(bank.call(s - from))) if bank.is_valid() else 0.0
		var half := Vector3(cos(b), -sin(b), 0.0) * width * 0.5
		var c := Vector3(x, y, from - s)
		rows.append(PackedVector3Array([c - half, c + half]))
	for i in rows.size() - 1:
		var a := rows[i]
		var b := rows[i + 1]
		verts.append_array([a[0], b[0], a[1], a[1], b[0], b[1]])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(verts)
	_body(w, shape, Transform3D.IDENTITY)

static func flat(w: Node3D, size: float = 4000.0) -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(size, 2.0, size)
	_body(w, box, Transform3D(Basis.IDENTITY, Vector3(0, -1.0, 0)))

## A thin barrier from `a` to `b`, as the tracks build them: a trimesh sheet.
static func wall(w: Node3D, a: Vector3, b: Vector3, high: float = 1.1) -> void:
	var up := Vector3.UP * high
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(PackedVector3Array([a, b, a + up, a + up, b, b + up]))
	_body(w, shape, Transform3D.IDENTITY)

static func _body(w: Node3D, shape: Shape3D, xf: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.transform = xf
	w.add_child(body)

static func car(w: Node3D, id: String, pos: Vector3 = Vector3.ZERO, heading: float = 0.0, levels: Dictionary = {}) -> RedlineCar:
	var c: RedlineCar = (load(Redline.CAR_SCENE) as PackedScene).instantiate()
	c.setup_car({"car": id, "levels": levels})
	c.position = pos
	c.rotation.y = heading
	w.add_child(c)
	return c

## Run-up done: the car is already rolling at `speed` (spawn setup).
static func rolling(c: RedlineCar, speed: float) -> void:
	c.push(c.forward_dir() * (speed - c.get_speed()))

static func drive(t: TestCase, c: RedlineCar, frame: InputFrame, ticks: int) -> void:
	c.set_input(frame)
	await t.physics_frames(ticks)
