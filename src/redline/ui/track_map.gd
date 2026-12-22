class_name RedlineTrackMap
extends Control
## A track's outline with its start line, fitted into the control.

const PAD := 8.0
const STEP := 4  ## path samples skipped between drawn points
const START_LEN := 9.0

var _points: PackedVector2Array = []

func set_track(t: RedlineTrackDef) -> void:
	_points.clear()
	var path := TrackPath.new(t)
	for i in range(0, path.positions.size(), STEP):
		_points.append(Vector2(path.positions[i].x, path.positions[i].z))
	queue_redraw()

func _draw() -> void:
	if _points.size() < 3:
		return
	var box := Rect2(_points[0], Vector2.ZERO)
	for p in _points:
		box = box.expand(p)
	var room := size - Vector2.ONE * PAD * 2.0
	var k := minf(room.x / maxf(1.0, box.size.x), room.y / maxf(1.0, box.size.y))
	var line := PackedVector2Array()
	for p in _points:
		line.append((p - box.get_center()) * k + size * 0.5)
	line.append(line[0])
	draw_polyline(line, Color(0, 0, 0, 0.6), 7.0, true)
	draw_polyline(line, Color("f2f4f8"), 3.5, true)
	var across := (line[1] - line[0]).normalized().orthogonal() * START_LEN
	draw_line(line[0] - across, line[0] + across, Color("ff3b4c"), 4.0, true)
