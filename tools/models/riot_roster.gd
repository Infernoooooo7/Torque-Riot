extends SceneTree
## Puts every REDLINE car into RIOT's roster (data/cars.tres) after the cars built for RIOT, measuring each
## model for its headlight, bonnet, gun and exhaust positions. Run again after a REDLINE model changes:
## $GODOT --headless --path . --script res://tools/models/riot_roster.gd

const ROSTER := "res://data/cars.tres"
const OWN := 9  ## cars built for RIOT, first in the list
const BONNET := 0.95  ## m behind the nose: where the race number goes
const SLOPE := 0.2  ## m either side the tilt is measured over
const GUN_BACK := 0.08  ## share of the length the gun stands behind the middle
const GUN_FOOT := 0.2  ## m half the width of its mount

func _init() -> void:
	var r := load(ROSTER) as CarRoster
	for list: Array in [r.ids, r.names, r.taglines, r.models, r.headlights, r.hoods, r.hood_tilts, r.lets_go, r.engines, r.exhausts, r.exhaust_pairs, r.specs, r.turrets]:
		list.resize(OWN)
	for i in OWN:
		r.specs[i] = ""
	var k := r.spec_scale
	for s in RedlineCars.cars():
		var m := (load(s.model) as PackedScene).instantiate() as Node3D
		var body := m.get_node("Body") as MeshInstance3D
		var tm := body.mesh.generate_triangle_mesh()
		var box := body.get_aabb()
		var z := box.position.z + BONNET
		var y := _top(tm, 0.0, z)
		var gun_z := box.get_center().z + box.size.z * GUN_BACK
		var gun_y := 0.0
		for dx: float in [-GUN_FOOT, 0.0, GUN_FOOT]:
			for dz: float in [-GUN_FOOT, 0.0, GUN_FOOT]:
				gun_y = maxf(gun_y, _top(tm, dx, gun_z + dz))
		var lamps := Vector3.ZERO
		var n := 0
		var tips: Array[Vector3] = []
		for c: Node in m.get_children():
			if c.name.begins_with("Headlight_"):
				lamps += (c as Node3D).position
				n += 1
			elif c.name.begins_with("Exhaust_"):
				tips.append((c as Node3D).position)
		var tip := Vector3(0, 0.3, box.end.z)  # electric: nothing to see, but the boost flame needs a place
		if not tips.is_empty():
			tip = tips[0]
			tip.x = absf(tip.x)
		r.ids.append(str(s.id))
		r.names.append(s.display_name)
		r.taglines.append(s.tagline)
		r.models.append(s.model)
		r.headlights.append((lamps / maxf(n, 1) * k).snappedf(0.001))
		r.hoods.append((Vector3(0, y, z) * k).snappedf(0.001))
		r.hood_tilts.append(snappedf(rad_to_deg(atan2(_top(tm, 0.0, z - SLOPE) - _top(tm, 0.0, z + SLOPE), SLOPE * 2.0)), 0.1))
		r.lets_go.append(false)
		r.engines.append(s.engine_voice)
		r.exhausts.append((tip * k).snappedf(0.001))
		r.exhaust_pairs.append(tip.x > 0.01)
		r.specs.append(str(s.id))
		r.turrets.append((Vector3(0, gun_y, gun_z) * k).snappedf(0.001))
		m.free()
	print("saved ", ResourceSaver.save(r, ROSTER), " cars ", r.count())
	quit()

static func _top(tm: TriangleMesh, x: float, z: float) -> float:
	var hit := tm.intersect_ray(Vector3(x, 5.0, z), Vector3.DOWN)
	return (hit["position"] as Vector3).y if not hit.is_empty() else 0.0
