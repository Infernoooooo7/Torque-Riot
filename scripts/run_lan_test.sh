#!/usr/bin/env bash
# Multi-process LAN test on 127.0.0.1: separate headless host and client processes.
# Usage: scripts/run_lan_test.sh [--scenario basic|disconnect|full|latejoin|dedicated|hostquit|tolobby|redline|arcade|all]
#   arcade: LAN_GAME=knockout|speed_trap|drift_attack (default knockout)
#                                [--dedicated] [--binary path/to/exported_build]
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
SCEN="basic"; BIN=""; DEDICATED=0
while [ $# -gt 0 ]; do
  case "$1" in
    --scenario) SCEN="$2"; shift 2 ;;
    --dedicated) SCEN="dedicated"; shift ;;
    --binary) BIN="$2"; shift 2 ;;
    *) echo "unknown arg $1"; exit 2 ;;
  esac
done
if [ -n "$BIN" ]; then G=("$BIN" --headless --max-fps 60); else G=("$GODOT" --headless --path "$ROOT" --max-fps 60); fi
PORT="${LAN_TEST_PORT:-47800}"
now_ms() { date +%s%3N; }

launch() {  # launch NAME LOGDIR ARGS...  -> pid in $LAST_PID
  local name="$1" dir="$2"; shift 2
  "${G[@]}" -- --port="$PORT" --name="$name" --result="$dir/$name.json" "$@" >"$dir/$name.log" 2>&1 &
  LAST_PID=$!
}

run_one() {
  local scen="$1" dir; dir="$(mktemp -d)"
  echo "=== LAN scenario: $scen  (logs: $dir)"
  local pids=()
  case "$scen" in
    basic)
      launch host "$dir" --lan-role=host --expect=3 --duration=12; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --script=gas --duration=10 --paint=5 --car=7; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --script=idle --duration=10; pids+=($LAST_PID) ;;
    dedicated)
      # Real dedicated hosts wait 15 s in the lobby; 3 s here lets the joiners finish loading first.
      launch host "$dir" --lan-role=host --server --expect=2 --start-after=3 --duration=12; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --script=gas --duration=10; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --script=idle --duration=10; pids+=($LAST_PID) ;;
    disconnect)
      launch host "$dir" --lan-role=host --expect=3 --duration=14; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --script=gas --duration=12; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --script=idle --duration=30; local victim=$LAST_PID
      sleep 6; kill -9 "$victim"; echo "$(now_ms)" > "$dir/kill_ms" ;;
    hostquit)
      launch host "$dir" --lan-role=host --expect=2 --duration=60; local hpid=$LAST_PID; sleep 1
      launch clientA "$dir" --lan-role=client --script=gas --duration=30; pids+=($LAST_PID)
      sleep 6; kill -9 "$hpid"; echo "$(now_ms)" > "$dir/kill_ms" ;;
    full)
      launch host "$dir" --lan-role=host --expect=8 --start-after=12 --duration=4; pids+=($LAST_PID); sleep 1
      for i in 1 2 3 4 5 6 7 8; do
        launch "client$i" "$dir" --lan-role=client --script=idle --duration=3 --timeout=40; pids+=($LAST_PID); sleep 0.5
      done ;;
    hoststall)
      launch host "$dir" --lan-role=host --expect=3 --duration=12 --stall-at=3:1600; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --script=gas --duration=10; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --script=idle --duration=10; pids+=($LAST_PID) ;;
    clientstall)
      launch host "$dir" --lan-role=host --expect=3 --duration=12; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --script=gas --duration=10 --stall-at=0:2500; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --script=idle --duration=10; pids+=($LAST_PID) ;;
    smash)
      launch host "$dir" --lan-role=host --expect=3 --bots=6 --round-time=45 --duration=50 --weapons=flare_rocket,mortar_pod,rivet_spitter; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --script=circle --duration=49; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --script=gas --duration=49; pids+=($LAST_PID) ;;
    crew|beacon|bolts|ticktock)
      local mode="crew_brawl"; [ "$scen" = "beacon" ] && mode="beacon_hold"
      [ "$scen" = "bolts" ] && mode="bolt_rush"; [ "$scen" = "ticktock" ] && mode="tick_tock"
      local map="harbor"; [ "$scen" = "beacon" ] && map="winter"  # one mode match on a themed map
      launch host "$dir" --lan-role=host --expect=3 --bots=5 --mode="$mode" --map="$map" --round-time=40 --duration=45; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --script=circle --duration=44; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --script=gas --duration=44; pids+=($LAST_PID) ;;
    race)  # race mode over LAN: countdown, laps, finish order and standings agree on every peer
      launch host "$dir" --lan-role=host --expect=3 --bots=5 --mode=race --race-laps=1 --map=desert --duration=80; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --script=gas --duration=79; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --script=circle --duration=79; pids+=($LAST_PID) ;;
    redline)  # REDLINE: a whole race; cars, upgrades, paints, tank, order, results and the picture at speed
      # LAN_DELAY_MS / LAN_JITTER_MS / LAN_LOSS put a slow link in between; LAN_ARGS goes to both clients.
      DEADLINE=170; local cport="$PORT" relay=""
      if [ -n "${LAN_DELAY_MS:-}" ]; then
        cport=$((PORT + 7)); python3 -I "$ROOT/tests/net/udp_relay.py" "$cport" "$PORT" "$LAN_DELAY_MS" "${LAN_JITTER_MS:-0}" "${LAN_LOSS:-0}" & relay=$!
      fi
      local common=(--probe=6:36 --duration=0 --matches=1 --timeout=60 --script=rival)
      launch host "$dir" --lan-role=host --expect=3 --start-after=2 --bots=3 --mode=redline --track=neon_bay --traffic=busy --race-laps=1 --race-grace=30 "${common[@]}" --redline-car=solenne_w16 --redline-level=2 --redline-paint=1f4fbf --rival=9; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --port="$cport" "${common[@]}" --redline-car=nocturne_x --redline-level=5 --redline-paint=ff2255 --rival=11 ${LAN_ARGS:-}; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --port="$cport" "${common[@]}" --redline-car=falcata_v10 --redline-level=3 --redline-paint=22ff88 --rival=8 ${LAN_ARGS:-}; pids+=($LAST_PID) ;;
    arcade)  # a REDLINE arcade game: points, knock-outs, clock, order and results agree on every peer
      DEADLINE=240
      local common=(--duration=0 --matches=1 --timeout=60 --script=rival)
      launch host "$dir" --lan-role=host --expect=3 --start-after=2 --bots=3 --mode=redline --track=costa_alta --arcade="${LAN_GAME:-knockout}" "${common[@]}" --redline-car=solenne_w16 --redline-level=2 --rival=9; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client "${common[@]}" --redline-car=nocturne_x --redline-level=5 --rival=11; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client "${common[@]}" --redline-car=falcata_v10 --redline-level=3 --rival=8; pids+=($LAST_PID) ;;
    cup)  # two Cup races back to back: everyone moves to race 2's circuit and venue with the same points
      DEADLINE=200
      launch host "$dir" --lan-role=host --expect=3 --bots=3 --mode=race --cup=riot_cup --race-laps=1 --race-grace=5 --next-race --matches=2 --duration=0; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --script=gas --duration=0 --matches=2; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --script=circle --duration=0 --matches=2; pids+=($LAST_PID) ;;
    latejoin)
      launch host "$dir" --lan-role=host --expect=3 --start-after=8 --set-at=2:bots=2 --duration=4; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --duration=3; pids+=($LAST_PID)
      sleep 4
      launch clientLate "$dir" --lan-role=client --duration=3; pids+=($LAST_PID) ;;
    autofire)  # a client holds Fire: the host's turret must keep firing for that client (full auto over LAN)
      launch host "$dir" --lan-role=host --expect=2 --start-after=3 --duration=8; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --script=fire_hold --duration=7; pids+=($LAST_PID) ;;
    crewpick)  # clients pick a crew and ready up in the lobby; the host's match uses their picks
      launch host "$dir" --lan-role=host --expect=3 --start-after=5 --mode=crew_brawl --bots=1 --duration=4; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --team=1 --ready --duration=3; pids+=($LAST_PID)
      launch clientB "$dir" --lan-role=client --team=1 --ready --duration=3; pids+=($LAST_PID) ;;
    tolobby)  # round ends -> host takes everyone back to the lobby -> a late player joins -> rematch
      launch host "$dir" --lan-role=host --expect=2 --lobby-expect=3 --bots=1 --round-time=6 --loop=1 --duration=0 --matches=2; pids+=($LAST_PID); sleep 1
      launch clientA "$dir" --lan-role=client --duration=0 --matches=2; pids+=($LAST_PID)
      sleep 20  # round (6 s) + results pause (10 s): the host is back in the lobby
      launch clientLate "$dir" --lan-role=client --duration=0 --matches=1; pids+=($LAST_PID) ;;
    *) echo "unknown scenario $scen"; return 2 ;;
  esac
  local deadline=$(( $(date +%s) + ${DEADLINE:-90} ))
  for p in "${pids[@]}"; do
    while kill -0 "$p" 2>/dev/null; do
      [ "$(date +%s)" -gt "$deadline" ] && { kill -9 "$p" 2>/dev/null; echo "timeout: killed $p"; }
      sleep 0.2
    done
  done
  [ -n "${relay:-}" ] && kill "$relay" 2>/dev/null
  python3 -I "$ROOT/tests/net/check_lan.py" "$scen" "$dir"
}

STATUS=0
if [ "$SCEN" = "modes" ]; then
  for s in smash crew beacon bolts ticktock race; do run_one "$s" || STATUS=1; done
elif [ "$SCEN" = "all" ]; then
  for s in basic dedicated disconnect hostquit full latejoin hoststall clientstall smash crew beacon bolts ticktock tolobby crewpick autofire race cup redline arcade; do run_one "$s" || STATUS=1; done
else
  run_one "$SCEN" || STATUS=1
fi
exit $STATUS
