class_name Snapshot
extends RefCounted
## WorldSnapshot (SPEC §10): host tick + per-kart state. Encoded compactly with StreamPeerBuffer.

## State flag bits
const F_GROUNDED := 1
const F_DRIFTING := 2
const F_DRIFT_RIGHT := 4
const F_BOOSTING := 8
const F_STUNNED := 16
const F_DRIFT_TIER_SHIFT := 5  ## 2 bits: drift tier 0..3

class KartState:
	var id: int = 0
	var position: Vector3
	var rotation: Quaternion = Quaternion.IDENTITY
	var velocity: Vector3
	var flags: int = 0
	var plates: int = 2
	var last_input_seq: int = 0

var tick: int = 0
var karts: Array[KartState] = []

func encode() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u32(tick)
	b.put_u8(karts.size())
	for k in karts:
		b.put_u8(k.id)
		for v: float in [k.position.x, k.position.y, k.position.z, k.rotation.x, k.rotation.y, k.rotation.z,
				k.rotation.w, k.velocity.x, k.velocity.y, k.velocity.z]:
			b.put_float(v)
		b.put_u16(k.flags)
		b.put_u8(k.plates)
		b.put_u32(k.last_input_seq)
	return b.data_array

## Returns null on malformed data.
static func decode(data: PackedByteArray) -> Snapshot:
	var per_kart := 1 + 10 * 4 + 2 + 1 + 4
	if data.size() < 5:
		return null
	var b := StreamPeerBuffer.new()
	b.data_array = data
	var s := Snapshot.new()
	s.tick = b.get_u32()
	var n := b.get_u8()
	if n > NetConstants.MAX_KARTS or data.size() != 5 + n * per_kart:
		return null
	for i in n:
		var k := KartState.new()
		k.id = b.get_u8()
		k.position = Vector3(b.get_float(), b.get_float(), b.get_float())
		k.rotation = Quaternion(b.get_float(), b.get_float(), b.get_float(), b.get_float())
		k.velocity = Vector3(b.get_float(), b.get_float(), b.get_float())
		k.flags = b.get_u16()
		k.plates = b.get_u8()
		k.last_input_seq = b.get_u32()
		s.karts.append(k)
	return s

static func flags_for(kart: Kart) -> int:
	var f := 0
	if kart.is_grounded():
		f |= F_GROUNDED
	if kart.is_drifting():
		f |= F_DRIFTING
		if kart.drift_dir > 0:
			f |= F_DRIFT_RIGHT
	if kart.is_boosting():
		f |= F_BOOSTING
	if kart.stun_time > 0.0:
		f |= F_STUNNED
	f |= (clampi(kart.drift_tier, 0, 3) << F_DRIFT_TIER_SHIFT)
	return f
