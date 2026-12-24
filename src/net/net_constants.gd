class_name NetConstants
extends RefCounted
## Every networking constant lives here (SPEC §10).

const GAME_PORT := 47800  ## ENet UDP
const DISCOVERY_PORT := 47801  ## UDP broadcast beacons
const PING_PORT := 47802  ## UDP ping replies for the host list
const PROTOCOL_VERSION := "tr-net-12"  ## 2: garage looks; 3: lobby ready/team flags; 4: cars; 5: REDLINE; 6: its cars and cities in RIOT; 7: ramps, wet roads; 8: tap nitro, wrecks, twisted ramps; 9: Wreck Run; 10: ordinary traffic; 11: Blue Lights; 12: fuel drums
const GAME_ID := "torque_riot"
const MAX_KARTS := 8  ## host + clients + bots
const MAX_CLIENT_CONNECTIONS := 8  ## one spare so a 9th human can be told "lobby full"
const TICK_RATE := 60
const SNAPSHOT_EVERY_TICKS := 2  ## 60 / 2 = 30 Hz
const INTERP_DELAY_MS := 100.0
const INTERP_DELAY_MIN_MS := 50.0
const INTERP_DELAY_MAX_MS := 150.0
const MAX_EXTRAPOLATION_MS := 100.0
const INPUT_TIMEOUT_TICKS := 30  ## host uses a neutral input if a client is silent this long
const PEER_SILENT_DROP_MS := 1500  ## host drops a client that sent no input this long mid-match
const HOST_SILENT_DROP_MS := 2000  ## client gives up on a host that sent no snapshot this long
const JOIN_GRACE_MS := 5000  ## silence allowed at match start (phones load the arena, compile shaders)
const HITCH_MS := 250  ## a frame gap this long means we stalled: don't judge silence until we've polled
const FIRE_LATCH_TICKS := 6  ## clients repeat a Fire press for 100 ms so one lost packet can't eat it
const PEER_TIMEOUT_MIN_MS := 3000  ## ENet: lobby-time disconnect detection (matches use the faster app-level checks)
const PEER_TIMEOUT_MAX_MS := 6000
## ENet drops unreliable packets for seconds after its delay estimate jumps, as it does when a device stops to load an
## arena: snapshots came at 6-20 a second at the start of a match. Never slowing down keeps all of them (2.0.5).
const THROTTLE_INTERVAL_MS := 5000
const THROTTLE_ACCELERATION := 32  ## ENet's full scale: back to everything in one step
const THROTTLE_DECELERATION := 0
const BEACON_INTERVAL_S := 1.0
const HOST_EXPIRY_S := 3.0
const CONNECT_TIMEOUT_S := 5.0
const REFUSE_DISCONNECT_DELAY_S := 0.5

static func tick_to_ms(tick: int) -> float:
	return tick * 1000.0 / TICK_RATE
const MAX_TEAMS := 4  ## Crew Brawl crews
