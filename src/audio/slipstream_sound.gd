class_name SlipstreamSound
extends AudioStreamPlayer
## 1.0.4: the rush of air you hear tucked into another car's slipstream (local driver only, races).
## Swells while in a tow, a touch brighter once the tow pays out its speed bonus, fades when you
## pull out. `level` (0..1) is the current loudness share (tests read it).

const RISE := 2.5  ## level per second while in a tow
const FALL := 3.0  ## level per second out of it
const TOW_DB := -8.0  ## loudness at full level
const DRAFT_PITCH := 1.12  ## pitch once drafting pays out

var level: float = 0.0
var _session: MatchSession
var _kart_id: int = -1

func setup(p_session: MatchSession, p_kart_id: int) -> void:
	_session = p_session
	_kart_id = p_kart_id
	bus = "SFX"
	stream = SfxSynth.get_stream("wind_tow")
	volume_db = linear_to_db(0.0001)

func _process(delta: float) -> void:
	var race := _session.mode as RaceMode if _session != null else null
	if race == null:
		return
	var in_tow := race.go and race.draft_target(_kart_id) != -1
	level = move_toward(level, 1.0 if in_tow else 0.0, (RISE if in_tow else FALL) * delta)
	pitch_scale = lerpf(pitch_scale, DRAFT_PITCH if race.drafting(_kart_id) else 1.0, minf(1.0, 4.0 * delta))
	volume_db = TOW_DB + linear_to_db(maxf(level, 0.0001))
	if level > 0.01 and not playing:
		play()
	elif level <= 0.01 and playing:
		stop()
