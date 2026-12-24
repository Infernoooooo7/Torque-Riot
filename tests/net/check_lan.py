#!/usr/bin/env python3
"""Checks the JSON reports written by LanTestAgent processes (scripts/run_lan_test.sh).
Usage: check_lan.py <scenario> <dir>. Exit 0 = all checks passed."""
import json
import math
import sys
from pathlib import Path

ERROR_MARKERS = ("SCRIPT ERROR", "ERROR:")


def load(d: Path) -> dict:
    out = {}
    for f in sorted(d.glob("*.json")):
        out[f.stem] = json.loads(f.read_text())
    return out


def events(r, kind):
    return [e for e in r.get("events", []) if e["kind"] == kind]


def snaps_per_second(r):
    """Average snapshots/s over the 5 fully-elapsed seconds after the first full second."""
    b = {int(k): v for k, v in r.get("snap_ticks_by_second", {}).items()}
    secs = [b.get(s, 0) for s in range(1, 6)]
    return sum(secs) / len(secs), secs


def kart_pos(sample, kart_id):
    k = sample["karts"].get(str(kart_id))
    return None if k is None else (k["x"], k["y"], k["z"])


def displacement(r, kart_id, t0_ms, t1_ms):
    pos = r.get("positions", [])
    a = next((p for p in pos if p["t_ms"] >= t0_ms and kart_pos(p, kart_id)), None)
    b = next((p for p in pos if p["t_ms"] >= t1_ms and kart_pos(p, kart_id)), None)
    if a is None or b is None:
        return None
    pa, pb = kart_pos(a, kart_id), kart_pos(b, kart_id)
    return math.dist((pa[0], pa[2]), (pb[0], pb[2]))


class Checker:
    def __init__(self, scenario, d):
        self.scenario, self.dir = scenario, Path(d)
        self.r = load(self.dir)
        self.failures, self.notes = [], []

    def check(self, cond, msg):
        (self.notes if cond else self.failures).append(("ok   " if cond else "FAIL ") + msg)
        return cond

    def logs_clean(self, names=None):
        for log in sorted(self.dir.glob("*.log")):
            if names and log.stem not in names:
                continue
            bad = [l for l in log.read_text(errors="replace").splitlines() if l.startswith(ERROR_MARKERS)]
            self.check(not bad, f"{log.name}: no engine/script errors" + (f" (first: {bad[0][:120]})" if bad else ""))

    def kart_of(self, client):
        return self.r[client].get("local_kart_id", -1)

    def run(self):
        getattr(self, "s_" + self.scenario)()
        for line in self.notes + self.failures:
            print(line)
        print(f"LAN {self.scenario}: {'PASS' if not self.failures else 'FAIL'} "
              f"({len(self.notes)} ok, {len(self.failures)} failed)")
        return 0 if not self.failures else 1

    # ------------------------------------------------------------------ scenarios
    def _two_client_match(self, expected_karts):
        h, a, b = self.r.get("host"), self.r.get("clientA"), self.r.get("clientB")
        if not self.check(h and a and b, "host, clientA, clientB reports exist"):
            return None
        for name, c in (("clientA", a), ("clientB", b)):
            self.check(c.get("connected_ms", 1e9) < 5000, f"{name} connected in {c.get('connected_ms')} ms (< 5000)")
            avg, secs = snaps_per_second(c)
            self.check(avg >= 25, f"{name} snapshots/s avg {avg:.1f} (>= 25) per-second {secs}")
        spawned = {e["kart_id"] for e in events(h, "kart_spawned")}
        self.check(len(spawned) == expected_karts, f"host spawned {len(spawned)} karts (expected {expected_karts})")
        ka, kb = self.kart_of("clientA"), self.kart_of("clientB")
        da = displacement(h, ka, 0, 3000)
        db = displacement(h, kb, 0, 3000)
        self.check(da is not None and da > 5.0, f"clientA's kart (id {ka}) moved {da} m on the host in 3 s (> 5)")
        self.check(db is not None and db < 0.5, f"clientB's kart (id {kb}) moved {db} m on the host (< 0.5, no input)")
        # Same first 3 s as the host's check: the gas-only kart can reach a wall soon after.
        da_seen = displacement(b, ka, 0, 3000)
        self.check(da_seen is not None and da_seen > 5.0, f"clientB sees clientA's kart move ({da_seen} m)")
        return h, a, b

    def s_basic(self):
        res = self._two_client_match(3)
        if res:
            # Garage look: clientA joined with paint 5; the host and clientB both paint its kart 5.
            ka = self.kart_of("clientA")
            for name, r in (("host", res[0]), ("clientB", res[2])):
                paints = [e.get("paint") for e in events(r, "kart_spawned") if e["kart_id"] == ka]
                self.check(bool(paints) and paints[0] == 5, f"{name} sees clientA's garage paint {paints} (== 5)")
                cars = [e.get("car") for e in events(r, "kart_spawned") if e["kart_id"] == ka]
                self.check(bool(cars) and cars[0] == 7, f"{name} sees clientA's car {cars} (== 7, the meme car)")
                tags = [e.get("name") for e in events(r, "kart_spawned") if e["kart_id"] == ka]
                self.check(bool(tags) and tags[0] == "clientA", f"{name} labels clientA's car with its name {tags}")
        self.logs_clean()

    def s_dedicated(self):
        res = self._two_client_match(2)
        if res:
            h = res[0]
            self.check(events(h, "hosted")[0].get("dedicated") is True, "host ran dedicated (--server)")
        self.logs_clean()

    def s_disconnect(self):
        kill_ms = int((self.dir / "kill_ms").read_text())
        h, a = self.r.get("host"), self.r.get("clientA")
        kb = None
        # clientB was killed, so it wrote no report: find its kart as the one that isn't host's or A's.
        spawned = {e["kart_id"]: e.get("owner") for e in events(h, "kart_spawned")}
        ka = self.kart_of("clientA")
        host_peer = 1
        candidates = [k for k, o in spawned.items() if k != ka and o != host_peer]
        if self.check(len(candidates) == 1, f"identified clientB's kart {candidates}"):
            kb = candidates[0]
        for name, r in (("host", h), ("clientA", a)):
            rem = [e for e in events(r, "kart_removed") if e["kart_id"] == kb]
            if self.check(bool(rem), f"{name} removed clientB's kart"):
                lag = rem[0]["unix_ms"] - kill_ms
                self.check(0 <= lag <= 3000, f"{name} removed it {lag} ms after the kill (<= 3000)")
        self.logs_clean(["host", "clientA"])

    def s_hostquit(self):
        kill_ms = int((self.dir / "kill_ms").read_text())
        a = self.r.get("clientA")
        left = events(a, "host_left")
        if self.check(bool(left), "clientA got host_left"):
            lag = left[0]["unix_ms"] - kill_ms
            self.check(0 <= lag <= 3500, f"noticed {lag} ms after the host died (<= 3500)")
            self.check("host left" in left[0]["message"].lower(), f"message: {left[0]['message']!r}")
        self.check(a.get("final_state") == 0, f"clientA back to OFFLINE/menu state (state {a.get('final_state')})")
        self.logs_clean(["clientA"])

    def s_full(self):
        clients = {k: v for k, v in self.r.items() if k.startswith("client")}
        refused = {k: v for k, v in clients.items() if events(v, "refused")}
        self.check(len(clients) == 8, f"8 client reports ({len(clients)})")
        self.check(len(refused) == 1, f"exactly one client refused ({sorted(refused)})")
        for k, v in refused.items():
            msg = events(v, "refused")[0]["message"]
            self.check("full" in msg.lower(), f"{k} refusal says lobby full: {msg!r}")
        h = self.r.get("host", {})
        spawned = {e["kart_id"] for e in events(h, "kart_spawned")}
        self.check(len(spawned) == 8, f"match started with 8 karts ({len(spawned)})")
        ok = [k for k, v in clients.items() if k not in refused and events(v, "match_started")]
        self.check(len(ok) == 7, f"the other 7 clients stayed connected into the match ({len(ok)})")
        self.logs_clean()

    def _nobody_dropped(self):
        h = self.r.get("host", {})
        start = events(h, "match_started")[0]["t_ms"] if events(h, "match_started") else 0
        # Clients finish 10 s into the match; any removal before 9 s is a wrongful drop.
        early = [e for e in events(h, "kart_removed") if e["t_ms"] - start < 9000]
        self.check(not early, f"host removed no karts during the match {early}")
        for name in ("clientA", "clientB"):
            c = self.r.get(name, {})
            self.check(bool(c), f"{name} report exists")
            self.check(not events(c, "host_left"), f"{name} was not dropped ({events(c, 'host_left')})")
            late = sum(v for k, v in c.get("snap_ticks_by_second", {}).items() if int(k) >= 6)
            self.check(late > 60, f"{name} still receiving snapshots after the stall ({late} from 6 s on)")

    def s_hoststall(self):
        self._nobody_dropped()
        self.logs_clean()

    def s_clientstall(self):
        self._nobody_dropped()
        self.logs_clean()

    def s_smash(self):
        h, a, b = self.r.get("host"), self.r.get("clientA"), self.r.get("clientB")
        if not self.check(h and a and b, "reports exist"):
            return
        hs = [(e["victim"], e["attacker"]) for e in events(h, "smash")]
        self.check(len(hs) >= 1, f"at least one smash happened ({len(hs)})")
        for name, c in (("clientA", a), ("clientB", b)):
            cs = [(e["victim"], e["attacker"]) for e in events(c, "smash")]
            self.check(cs == hs, f"{name} saw the same {len(hs)} smash events in order")
        drums = {n: [(e["what"], e["group"], e["by"], e["standing"]) for e in events(r, "drums")] for n, r in (("host", h), ("clientA", a), ("clientB", b))}
        self.check(len(drums["host"]) >= 1, f"at least one group of fuel drums went off ({len(drums['host'])})")
        for name in ("clientA", "clientB"):
            self.check(drums[name] == drums["host"], f"{name}: the same drums went off and came back, in order")
        ends = {n: events(r, "round_end") for n, r in (("host", h), ("clientA", a), ("clientB", b))}
        if self.check(all(len(v) == 1 for v in ends.values()), "round ended on all three"):
            st = {n: v[0]["standings"] for n, v in ends.items()}
            self.check(st["host"] == st["clientA"] == st["clientB"], f"identical final scores {st['host']}")
            self.check(sum(r[2] for r in st["host"]) > 0, "points were scored")
        for name, c in (("clientA", a), ("clientB", b)):
            errs = [e["error_m"] for e in events(c, "proj_end")]
            if self.check(len(errs) > 0, f"{name}: saw projectiles end ({len(errs)})"):
                worst = max(errs)
                self.check(worst <= 0.8, f"{name}: where the client DREW each projectile when removing it vs the host's end point <= 0.8 m (one tick of rocket travel; worst {worst:.3f})")
        self.logs_clean()

    def _mode_match(self, mode):
        h, a, b = self.r.get("host"), self.r.get("clientA"), self.r.get("clientB")
        if not self.check(h and a and b, "reports exist"):
            return
        ends = {n: events(r, "round_end") for n, r in (("host", h), ("clientA", a), ("clientB", b))}
        if not self.check(all(len(v) == 1 for v in ends.values()), f"{mode}: round ended on all three"):
            return
        host_st = ends["host"][0]["standings"]
        self.check(ends["host"][0]["mode"] == mode, f"host ran {ends['host'][0]['mode']}")
        for n in ("clientA", "clientB"):
            own = ends[n][0]["own_standings"]
            self.check(own == host_st, f"{n}: standings from its own replicated state == host's ({own})")
        self.check(len(host_st) == 8, f"8 karts ranked ({len(host_st)})")
        if mode == "beacon_hold":
            self.check(any(r[2] < 60 for r in host_st), "someone actually held the beacon")
        else:
            self.check(any(r[2] > 0 for r in host_st), "someone actually scored")
        self.logs_clean()

    def s_crew(self):
        self._mode_match("crew_brawl")

    def s_beacon(self):
        self._mode_match("beacon_hold")
        for n in ("host", "clientA", "clientB"):  # the host's lobby map reaches every peer
            st = events(self.r.get(n, {}), "match_started")
            self.check(bool(st) and st[0].get("map") == "winter", f"{n} plays the Winter Zone ({[e.get('map') for e in st]})")

    def s_bolts(self):
        self._mode_match("bolt_rush")

    def s_ticktock(self):
        self._mode_match("tick_tock")

    def s_race(self):
        self._mode_match("race")
        h = self.r.get("host", {})
        fin = [(e["kart_id"], e["place"]) for e in events(h, "race_finish")]
        self.check(len(fin) >= 1, f"someone finished the race ({fin})")
        drivers = sorted(e["name"] for e in events(h, "kart_spawned"))
        self.check(drivers and not any(d.startswith("Bot ") for d in drivers), f"bots race as named rivals ({drivers})")
        for n in ("clientA", "clientB"):
            theirs_d = sorted(e["name"] for e in events(self.r.get(n, {}), "kart_spawned"))
            self.check(theirs_d == drivers, f"{n}: same drivers as the host")
        for n in ("clientA", "clientB"):
            r = self.r.get(n, {})
            self.check(bool(events(r, "race_go")), f"{n} saw the start (GO)")
            clocks = [abs(e["race_time"] - e["finish_time"]) for e in events(r, "race_finish") if "race_time" in e]
            self.check(clocks and max(clocks) < 1.5, f"{n}: race clock runs with the host's (off by {[round(c, 2) for c in clocks]} s at finishes)")
            theirs = [(e["kart_id"], e["place"]) for e in events(r, "race_finish")]
            self.check(theirs == fin, f"{n}: same finish order as the host ({theirs})")

    def s_redline(self):
        names = ("host", "clientA", "clientB")
        if not self.check(all(self.r.get(n) for n in names), "reports exist"):
            return
        h = self.r["host"]
        spawned = {n: {e["kart_id"]: (e["name"], e["redline"]) for e in events(self.r[n], "kart_spawned")} for n in names}
        self.check(len(spawned["host"]) == 6, f"3 players and 3 rivals ({[v[0] for v in spawned['host'].values()]})")
        want = {"host": ("solenne_w16", 2, "1f4fbf"), "clientA": ("nocturne_x", 5, "ff2255"), "clientB": ("falcata_v10", 3, "22ff88")}
        for n in names:
            self.check(spawned[n] == spawned["host"], f"{n}: same drivers, cars, upgrades and paints as the host")
        for name, (car, level, paint) in want.items():
            look = next((v[1]["look"] for v in spawned["host"].values() if v[0] == name), {})
            self.check(look.get("car") == car and set(look.get("levels", {}).values()) == {level} and look.get("paint", "").startswith(paint),
                       f"{name} drives the {car} at level {level} in {paint} ({look.get('car')}, {look.get('paint')})")
        fin = [(e["kart_id"], e["place"]) for e in events(h, "race_finish")]
        self.check(len(fin) >= 5, f"at least 5 of 6 finished ({fin})")
        res = {n: {str(e["kart_id"]): e["result"] for e in events(self.r[n], "race_result")} for n in names}
        ends = {n: events(self.r[n], "round_end") for n in names}
        self.check(len(res["host"]) == 6, f"a result for all 6 cars ({len(res['host'])})")
        for n in names:
            self.check(bool(events(self.r[n], "race_go")), f"{n} saw GO")
            theirs = [(e["kart_id"], e["place"]) for e in events(self.r[n], "race_finish")]
            self.check(theirs == fin, f"{n}: same finish order")
            self.check(res[n] == res["host"], f"{n}: same results")
            self.check(len(ends[n]) == 1 and ends[n][0]["own_standings"] == ends["host"][0]["standings"], f"{n}: standings from its own state == host's")
        street = {n: [(e["kart_id"], e["car"]) for e in events(self.r[n], "civ_hit")] for n in names}
        self.check(bool(street["host"]), f"ordinary traffic is on the road ({len(street['host'])} cars hit)")
        for n in names:
            self.check(street[n] == street["host"], f"{n}: the same cars of the traffic were hit")
        for r in res["host"].values():
            ok = 100 < r["top_speed"] < 520 and r["drift_m"] >= 0 and (r["time"] > 20 or not r["finished"])
            if not ok:
                self.check(False, f"a sane result ({r})")
        for n in ("clientA", "clientB"):
            b = self.r[n].get("snap_ticks_by_second", {})  # while racing: the first seconds load the circuit
            secs = [b.get(str(s), 0) for s in range(10, 40)]
            avg = sum(secs) / len(secs)
            self.check(avg >= 28, f"{n} snapshots/s avg {avg:.1f}, worst second {min(secs)} (>= 28 while racing)")
            self.redline_picture(n)
        self.logs_clean()

    def s_arcade(self):
        names = ("host", "clientA", "clientB")
        if not self.check(all(self.r.get(n) for n in names), "host, clientA, clientB reports exist"):
            return
        h = self.r["host"]
        fin = [(e["kart_id"], e["place"]) for e in events(h, "race_finish")]
        total = {n: {} for n in names}
        res = {n: {str(e["kart_id"]): e["result"] for e in events(self.r[n], "race_result")} for n in names}
        ends = {n: events(self.r[n], "round_end") for n in names}
        for n in names:
            for e in events(self.r[n], "arcade_points"):
                total[n][e["kart_id"]] = e["points"]
        self.check(len(res["host"]) == 6, f"a result for all 6 cars ({len(res['host'])})")
        self.check(sorted(r["place"] for r in res["host"].values()) == [1, 2, 3, 4, 5, 6], "places 1 to 6, each once")
        self.check(max(total["host"].values(), default=0) > 0, f"somebody scored ({total['host']})")
        for n in names:
            theirs = [(e["kart_id"], e["place"]) for e in events(self.r[n], "race_finish")]
            self.check(theirs == fin, f"{n}: same finishes ({theirs})")
            self.check(total[n] == total["host"], f"{n}: same points")
            self.check(res[n] == res["host"], f"{n}: same results")
            self.check(len(ends[n]) == 1 and ends[n][0]["own_standings"] == ends["host"][0]["standings"], f"{n}: standings from its own state == host's")
            outs = {e["kart_id"]: e["race_time"] for e in events(self.r[n], "arcade_out")}
            for e in events(h, "arcade_out"):
                self.check(abs(outs.get(e["kart_id"], -9) - e["race_time"]) < 0.5, f"{n}: car {e['kart_id']} knocked out at the same moment")
        self.logs_clean()

    def redline_picture(self, n):
        """What the client showed against where the host had it, for 30 s of the race."""
        h, c = self.r["host"]["probe"], self.r[n]["probe"]
        me = str(self.kart_of(n))
        truth = {row[0]: row[1] for row in h["rows"]}
        used = {}  # our input -> the first host tick whose state has it
        for t, cars in sorted(truth.items()):
            if me in cars:
                for q in range(int(used.get("last", cars[me][3])), int(cars[me][3]) + 1):
                    used.setdefault(q, t)
                used["last"] = int(cars[me][3]) + 1
        first = min(truth) if truth else 0
        others, own, own_side, late, shake, own_shake, speeds = [], [], [], [], [], [], []
        prev, prev2 = None, None
        for sent, cars in c["rows"]:
            for i, p in cars.items():
                at = p[3]
                t = math.floor(at)
                a, b = truth.get(t), truth.get(t + 1)
                if i == me:
                    # Our own car: how old is the input it shows, and where does the host have it for the same input?
                    t2 = used.get(sent)
                    if self.predicted(c) and t2 and i in truth.get(t2, {}) and i in truth.get(t2 + 2, {}):
                        g, k = truth[t2][i], truth[t2 + 2][i]
                        v = [(k[j] - g[j]) / 2 for j in range(3)]
                        speed = math.dist(k[:3], g[:3]) / 2
                        off = [p[j] - g[j] for j in range(3)]
                        if speed > 0.1:
                            along = sum(off[j] * v[j] / speed for j in range(3))
                            own.append(abs(along))
                            own_side.append(math.sqrt(max(0.0, sum(x * x for x in off) - along * along)))
                            speeds.append(speed * 60)
                        late.append(0)
                    elif not self.predicted(c) and a and i in a:
                        late.append(sent - a[i][3])
                elif a and b and i in a and i in b:
                    f = at - t
                    others.append(math.dist([a[i][j] + (b[i][j] - a[i][j]) * f for j in range(3)], p[:3]))
                    speeds.append(math.dist(a[i][:3], b[i][:3]) * 60)
                if prev2 and i in prev and i in prev2:
                    jerk = math.dist([p[j] - prev[i][j] for j in range(3)], [prev[i][j] - prev2[i][j] for j in range(3)])
                    (own_shake if i == me else shake).append(jerk)
            prev2, prev = prev, cars

        def pct(v, q):
            return sorted(v)[int(len(v) * q)] if v else float("nan")
        print(f"{n}: top speed in view {max(speeds, default=0) * 3.6:.0f} km/h; other cars {pct(others, .5):.2f} m off (median), {pct(others, .95):.2f} m (95%), "
              f"{pct(others, 1 - 1e-9):.2f} m (worst); uneven steps {pct(shake, .95) * 100:.1f} cm (95%)")
        print(f"{n}: own car shows an input {pct(late, .5) * 1000 / 60:.0f} ms old (median), {pct(late, .95) * 1000 / 60:.0f} ms (95%); "
              f"off the host's: along {pct(own, .5):.2f} / {pct(own, .95):.2f} m, sideways {pct(own_side, .5):.2f} / {pct(own_side, .95):.2f} m; "
              f"uneven steps {pct(own_shake, .95) * 100:.1f} cm (95%); set back {c.get('set_back', 0)} times")
        self.check(len(others) > 3000, f"{n}: compared {len(others)} pictures of other cars")
        self.check(pct(others, .95) < 1.5, f"{n}: other cars shown within 1.5 m of the truth at that moment, 95% of the time ({pct(others, .95):.2f})")
        self.check(pct(own_side, .95) < 1.0, f"{n}: own car within 1 m sideways of the host's, 95% ({pct(own_side, .95):.2f})")
        self.check(pct(shake, .95) < 0.12, f"{n}: other cars move evenly ({pct(shake, .95) * 100:.1f} cm)")
        for i, t in h["tanks"].items():
            mine = c["tanks"].get(i, [9, 9])
            if abs(mine[0] - t[0]) > 0.12 or abs(mine[1] - t[1]) > 0.12:
                self.check(False, f"{n}: car {i}'s nitro tank range {mine} like the host's {t}")
        burn = sum(c["nitro"].values()) / max(1, sum(h["nitro"].values()))
        self.check(0.85 < burn < 1.15, f"{n}: nitro seen burning as long as on the host (x {burn:.2f})")

    @staticmethod
    def predicted(probe):
        return "set_back" in probe

    def s_cup(self):
        names = ("host", "clientA", "clientB")
        if not self.check(all(self.r.get(n) for n in names), "reports exist"):
            return
        starts = {n: events(self.r[n], "match_started") for n in names}
        ends = {n: events(self.r[n], "round_end") for n in names}
        self.check(all(len(starts[n]) == 2 for n in names), f"two races started everywhere ({[len(starts[n]) for n in names]})")
        self.check(all(len(ends[n]) == 2 for n in names), f"two races finished everywhere ({[len(ends[n]) for n in names]})")
        if not all(len(starts[n]) == 2 and len(ends[n]) == 2 for n in names):
            return
        for n in names:
            a, b = starts[n]
            self.check((a["track"], a["map"]) == ("riot_ring", "harbor"), f"{n}: race 1 Riot Ring at the harbor ({a['track']}, {a['map']})")
            self.check((b["track"], b["map"]) == ("canopy_run", "jungle"), f"{n}: race 2 Canopy Run in the jungle ({b['track']}, {b['map']})")
            self.check(b["cup_round"] == 1, f"{n}: cup round 1 ({b['cup_round']})")
        pts = starts["host"][1]["cup_points"]
        first = ends["host"][0]["standings"]
        self.check(pts and all(pts.get(r[1]) == r[2] for r in first), f"cup points = race 1 points ({pts})")
        for n in ("clientA", "clientB"):
            self.check(starts[n][1]["cup_points"] == pts, f"{n}: same cup points as the host")
            self.check(ends[n][1]["own_standings"] == ends["host"][1]["standings"], f"{n}: race 2 standings agree")
        self.logs_clean()

    def s_latejoin(self):
        late = self.r.get("clientLate", {})
        lob = late.get("lobby", [])
        if self.check(bool(lob), "late client received lobby state"):
            first = lob[0]
            self.check(len(first["players"]) == 3, f"late joiner sees 3 players {first['players']}")
            self.check(str(first["settings"].get("bots")) == "2", f"late joiner sees changed setting bots=2 ({first['settings']})")
        self.check(bool(events(late, "match_started")), "late joiner entered the match")
        self.logs_clean()

    def s_autofire(self):
        h, a = self.r.get("host"), self.r.get("clientA")
        if not self.check(h and a, "host and clientA reports exist"):
            return
        ka = self.kart_of("clientA")
        shots = [e for e in events(h, "fired") if e["kart_id"] == ka and e.get("weapon") == "scrap_pistol"]
        self.check(len(shots) >= 6, f"clientA held Fire: the host fired its turret {len(shots)} times (>= 6, full auto)")
        mirrored = [e for e in events(a, "fired") if e["kart_id"] == ka]
        self.check(len(mirrored) >= 6, f"clientA sees its own rounds too ({len(mirrored)})")
        self.logs_clean()

    def s_crewpick(self):
        h = self.r.get("host")
        if not self.check(bool(h), "host report exists"):
            return
        # Newest lobby snapshot that still lists both clients (later ones come after they leave).
        full = [e.get("flags", {}) for e in h.get("lobby", []) if {"clientA", "clientB"} <= set(e.get("flags", {}))]
        last = full[-1] if full else {}
        for n in ("clientA", "clientB"):
            f = last.get(n, {})
            self.check(f.get("ready") is True and f.get("team") == 1, f"host lobby shows {n} ready on crew 1 ({f})")
        teams = events(h, "teams")
        if self.check(bool(teams), "host ran Crew Brawl"):
            t = teams[0]["teams"]
            self.check(t.get("clientA") == 1 and t.get("clientB") == 1, f"both clients play on their picked crew ({t})")
        self.logs_clean()

    def s_tolobby(self):
        h, a, late = self.r.get("host"), self.r.get("clientA"), self.r.get("clientLate")
        if not self.check(h and a and late, "host, clientA, clientLate reports exist"):
            return
        self.check(len(events(h, "round_end")) >= 1, "round 1 ended on the host")
        back = events(a, "back_in_lobby")
        self.check(bool(back), f"clientA returned to the lobby ({len(back)})")
        self.check(len(events(a, "match_started")) >= 2, f"clientA played the rematch ({len(events(a, 'match_started'))} matches)")
        self.check(not events(late, "refused"), "late player was not refused")
        self.check(bool(events(late, "match_started")), "late player joined in the lobby and played the next match")
        self.logs_clean()


if __name__ == "__main__":
    sys.exit(Checker(sys.argv[1], sys.argv[2]).run())
