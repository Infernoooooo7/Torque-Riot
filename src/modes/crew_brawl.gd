class_name CrewBrawl
extends BaseMode
## Crew Brawl (SPEC §6): 2–4 teams, friendly fire off, team score = sum of members, team colours
## from the player's colourblind-safe palette (Settings > Accessibility; Okabe–Ito by default).
## Crew names don't name a colour, so they stay right in every palette.

const TEAM_NAMES: PackedStringArray = ["Rivet Crew", "Anchor Crew", "Spark Crew", "Hook Crew"]

static func team_color(team: int) -> Color:
	var pal := Prefs.team_colors()
	return pal[posmod(team, pal.size())]

var team_count: int = 2
var teams: Dictionary = {}  ## kart_id -> team index

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives)
	team_count = clampi(int(p_session.settings.get("teams", p_def.teams)), 2, 4)

func add_kart(kart_id: int) -> void:
	super.add_kart(kart_id)
	var picks: Dictionary = session.settings.get("team_of", {})
	var owner: int = session.owners.get(kart_id, -1)
	teams[kart_id] = int(picks[owner]) % team_count if picks.has(owner) else kart_id % team_count
	var k: Kart = session.karts.get(kart_id)
	if k != null:
		k.visual.set_body_color(team_color(teams[kart_id]))

func allows_damage(attacker: int, victim: int) -> bool:
	return attacker < 0 or not teams.has(attacker) or not teams.has(victim) or teams[attacker] != teams[victim]

func team_score(team: int) -> int:
	var total := 0
	for id: int in scores:
		if int(teams.get(id, -1)) == team:
			total += int(scores[id])
	return total

func host_on_smash(victim: int, attacker: int, revenge_flag: bool) -> void:
	if attacker >= 0 and not allows_damage(attacker, victim):
		attacker = -1  # a teammate's bomb/ram: nobody scores
	super.host_on_smash(victim, attacker, revenge_flag)
	if not over and def.score_limit > 0:
		for t in team_count:
			if team_score(t) >= def.score_limit:
				host_end()
				return

func host_check_last_standing() -> void:
	var alive_teams := {}
	for id: int in lives:
		if int(lives[id]) > 0:
			alive_teams[teams.get(id, -1)] = true
	if alive_teams.size() <= 1:
		host_end()

## Individual rows ([id, name, score, team]) ordered by team total, then score.
func standings() -> Array:
	var rows: Array = []
	for id: int in scores:
		var t: int = teams.get(id, 0)
		rows.append([id, str(session.names.get(id, "?")), int(scores[id]), t])
	rows.sort_custom(func(a: Array, b: Array) -> bool:
		var ta := team_score(a[3])
		var tb := team_score(b[3])
		if ta != tb:
			return ta > tb
		return a[2] > b[2] or (a[2] == b[2] and a[0] < b[0]))
	return rows

func winning_team() -> int:
	var best := -1
	var best_score := -1
	for t in team_count:
		if team_score(t) > best_score:
			best_score = team_score(t)
			best = t
	return best

func awards() -> Dictionary:
	var out := super.awards()
	out["Winning Crew"] = TEAM_NAMES[winning_team()]
	return out
