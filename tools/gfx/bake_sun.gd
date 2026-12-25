extends Node
## Bakes where the sun reaches REDLINE's roads, for every circuit and hour (SunShadow): one small grey picture a lap,
## u = distance, v = across. Only what casts a real shadow in the game counts, so nothing changes as the car gets near.
## Its alpha is ambient occlusion (ShadeValues): the share of the sky each spot sees past barriers, houses, trees
## and bridges, 1 = as open as the lap's most open quarter.
## Needs the renderer (headless forgets the scattered copies):
## xvfb-run -a $GODOT --path . --resolution 64x64 res://tools/gfx/bake_sun.tscn [-- --only=red_mesa]
## then an import.

const W := 2048
const H := 16  # the same grid as RoadLight
const LAYER := 1 << 27
const FAR := 900.0
const LOOKS := 72  # directions into the sky, more of them overhead, where most light comes from
const STEP := 4  # columns from one look to the next: the sky changes slowly along a road
const OPEN_SHARE := 0.75  # of the lap's spots see less than what counts as open
const LEAST := 0.1
const RAYS: Array[Vector2] = [Vector2(-0.3, -0.35), Vector2(0.35, -0.1), Vector2(-0.1, 0.3), Vector2(0.2, 0.4)]

func _ready() -> void:
	GreyboxArena.force_dressing = true
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SunShadow.BAKED.get_base_dir()))
	for f in DirAccess.get_files_at("res://data/redline/worlds"):
		var id := f.trim_suffix(".tres")
		if not only.is_empty() and id != only:
			continue
		var sky := PackedFloat32Array()  # the same at every hour, looked up by day: at night few things cast shadows
		var hours: Array = Array(RedlineTime.ids()).filter(func(h: String) -> bool: return SunShadow.hour_of(id, h) == h)
		hours.erase("day")
		for time: String in ["day"] + hours:
			var t := RedlineTrack.new()
			t.track_def = load("res://data/redline/tracks/%s.tres" % id)
			t.time = time
			add_child(t)
			var solid := make_solid(t)
			for k in 3:
				await get_tree().physics_frame
			if sky.is_empty():
				sky = open_sky(t)
			var img := Image.create_empty(W, H, false, Image.FORMAT_LA8)
			var lit := 0.0
			for y in H:
				for x in W:
					var sum := 0
					for r in RAYS:
						sum += int(sees_sun(t, x + 0.5 + r.x, y + 0.5 + r.y))
					var s := float(sum) / RAYS.size()
					lit += s
					img.set_pixel(x, y, Color(s, s, s, sky[y * W + x]))
			img.save_png(SunShadow.baked_path(id, time))
			print("BAKED %s %s: sun on %.0f%% of the road" % [id, time, lit / (W * H) * 100.0])
			solid.free()
			t.free()
	get_tree().quit()

## Everything on `t` that casts a shadow, as something a ray can hit.
static func make_solid(t: RedlineTrack) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = LAYER
	body.collision_mask = 0
	t.add_child(body)
	for g: GeometryInstance3D in t.find_children("*", "GeometryInstance3D", true, false):
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or g is CPUParticles3D or g is GPUParticles3D:
			continue
		if g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
			_add(body, (g as MeshInstance3D).mesh, [g.global_transform])
		elif g is MultiMeshInstance3D:
			var mm := (g as MultiMeshInstance3D).multimesh
			var at: Array[Transform3D] = []
			for k in mm.instance_count:
				at.append(g.global_transform * mm.get_instance_transform(k))
			_add(body, mm.mesh, at)
	return body

static func _add(body: StaticBody3D, mesh: Mesh, at: Array) -> void:
	var shape := mesh.create_trimesh_shape()
	if shape == null:
		return
	shape.backface_collision = true
	for x: Transform3D in at:
		if absf(x.basis.determinant()) < 0.000001:
			continue
		var cs := CollisionShape3D.new()
		if x.basis.is_equal_approx(x.basis.orthonormalized()):
			cs.shape = shape
			cs.transform = x
		else:  # shapes can't be stretched: a copy of its own
			var faces := shape.get_faces()
			for i in faces.size():
				faces[i] = x * faces[i]
			var own := ConcavePolygonShape3D.new()
			own.backface_collision = true
			own.set_faces(faces)
			cs.shape = own
		body.add_child(cs)

## The picture's alpha.
static func open_sky(t: RedlineTrack) -> PackedFloat32Array:
	var looks: Array[Vector3] = []  # each stands for the same share of the light on flat ground
	for i in LOOKS:
		var r := sqrt((i + 0.5) / LOOKS)
		var a := PI * (3.0 - sqrt(5.0)) * i
		looks.append(Vector3(cos(a) * r, sqrt(1.0 - r * r), sin(a) * r))
	var space := t.get_world_3d().direct_space_state
	var cols := W / STEP
	var seen := PackedFloat32Array()
	for y in H:
		for x in cols:
			var i := t.path.index_at((x + 0.5) * STEP / W * t.path.length)
			var hw := t.path.width_at(i) * 0.5 + 1.0
			var from := t.path.positions[i] + t.path.across_at(i) * ((y + 0.5) / H * 2.0 - 1.0) * hw + t.path.up_at(i) * 0.12
			var n := 0
			for d in looks:
				n += int(space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * FAR, LAYER)).is_empty())
			seen.append(float(n) / LOOKS)
	var sorted := seen.duplicate()
	sorted.sort()
	var open := maxf(sorted[int(sorted.size() * OPEN_SHARE)], 0.2)
	print("OPEN SKY %s: %.2f of it counts as open, least %.2f, median %.2f" % [t.track_def.id, open, sorted[0], sorted[sorted.size() / 2]])
	var out := PackedFloat32Array()
	for y in H:
		for x in W:
			var at := (x + 0.5) / STEP - 0.5
			var a := posmod(int(floor(at)), cols)
			var v := lerpf(seen[y * cols + a], seen[y * cols + (a + 1) % cols], at - floor(at))
			out.append(clampf(v / open, LEAST, 1.0))
	return out

## Does the sun reach the road at this point of the picture (u, v in its pixels)?
static func sees_sun(t: RedlineTrack, u: float, v: float) -> bool:
	var i := t.path.index_at(fposmod(u / W, 1.0) * t.path.length)
	var ahead := fposmod(u / W, 1.0) * t.path.length - t.path.dists[i]
	var across := t.path.across_at(i)
	var hw := t.path.width_at(i) * 0.5 + 1.0
	var from := t.path.positions[i] + across * (v / H * 2.0 - 1.0) * hw + t.path.up_at(i) * 0.08 + across.cross(t.path.up_at(i)) * -ahead
	var q := PhysicsRayQueryParameters3D.create(from, from + t._moon.global_basis.z * FAR, LAYER)
	return t.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
