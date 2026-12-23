class_name Matchmaking
extends Control
## Between the menu and a match (2.2): a radar looks for drivers while the track is built, then the grid
## fills card by card, and the screen splits along the game's slant onto the running match. The match
## waits (paused) until it is seen; a LAN match can't wait, so there it only shows the grid.

const COLUMNS := 4
const CARD := Vector2(300, 104)
const CARD_GAP := Vector2(14, 14)
const LEAN := 18.0  ## UI units a card's sides lean
const SPLIT_LEAN := 0.13  ## as the launch page's cut
const RIOT := Color("ff8a1f")
const RED := Color("ff2b3d")
const DARK := Color(0.02, 0.025, 0.04)
const GLASS := Color(0.08, 0.1, 0.14, 0.9)
const DIM := Color("a7aebd")
const RADAR_R := 120.0

enum Phase { IN, SEARCH, GRID, OUT }

var cards: Array[Dictionary] = []  ## {"name", "car", "paint", "you"}: everybody in the match
var accent: Color = RIOT
var _title: String = ""
var _kicker: String = "Finding drivers"
var _picture: Texture2D
var _phase: Phase = Phase.IN
var _t: float = 0.0  ## s in this phase
var _age: float = 0.0
var _shown: int = 0
var _hurry: bool = false

func _init() -> void:
	name = "Matchmaking"
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = load("res://ui/theme.tres")

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if str(Prefs.get_value("profile", "practice_mode")) == Redline.MODE:
		accent = RED

func covered() -> bool:
	return _phase != Phase.IN

func searched() -> bool:
	return _phase == Phase.SEARCH and _t >= UiMotion.rules().search_s

## The match is there: who drives, what, where.
func meet(s: MatchSession) -> void:
	accent = RED if s.redline() else RIOT
	cards.clear()
	var ids := s.names.keys()
	ids.sort()
	for id: int in ids:
		cards.append(_card(s, id))
	var track := s.arena as RaceTrack
	_title = track.track_def.display_name if track != null else s.arena.theme.display_name
	_kicker = _mode_name(s)
	_picture = MenuArt.pic("rl_" + str(track.track_def.id)) if s.redline() and track != null else MenuArt.map(str(s.arena.theme.id))
	if _phase != Phase.GRID:
		_go(Phase.GRID)

static func _card(s: MatchSession, id: int) -> Dictionary:
	var look: Dictionary = s.looks.get(id, {})
	var car := ""
	var paint := Color.WHITE
	if s.redline():
		var own := RedlineCars.sanitize_look(look.get(RedlineCars.LOOK_KEY, {}))
		car = RedlineCars.car(str(own["car"])).display_name
		paint = Color.html(str(own["paint"]))
	else:
		car = str(Prefs.GARAGE.CARS.names[clampi(int(look.get("car", 0)), 0, Prefs.GARAGE.CARS.names.size() - 1)])
		paint = Prefs.GARAGE.paint(int(look.get("paint", 0)))
	return {"name": str(s.names[id]), "car": car, "paint": paint, "you": id == s.local_kart_id}

static func _mode_name(s: MatchSession) -> String:
	var game := str(s.settings.get(RedlineArcade.KEY, ""))
	for d: RedlineArcadeDef in RedlineArcade.all():
		if s.redline() and str(d.id) == game:
			return d.title
	if bool(s.settings.get("time_trial", false)):
		return "Time Trial"
	return s.mode.def.display_name

func grid_shown() -> bool:
	var r := UiMotion.rules()
	return _phase == Phase.GRID and (_hurry or _t >= cards.size() * r.slot_s + r.flip_s + r.found_s)

func open_up() -> void:
	_go(Phase.OUT)

func gone() -> bool:
	return _phase == Phase.OUT and _t >= OUT_S

const IN_S := 0.24
const OUT_S := 0.42

func _go(p: Phase) -> void:
	_phase = p
	_t = 0.0

func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed():
		accept_event()
		_hurry = _phase == Phase.GRID

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)  # building the track takes a long frame: the picture waits, it doesn't jump
	_t += delta
	_age += delta
	if _phase == Phase.IN and _t >= IN_S:
		_go(Phase.SEARCH)
	if _phase == Phase.GRID:
		var n := mini(cards.size(), int(_t / UiMotion.rules().slot_s))
		if n > _shown:
			_shown = n
	queue_redraw()

# ------------------------------------------------------------------ drawing

func _draw() -> void:
	var w := size.x
	var h := size.y
	var lean := w * SPLIT_LEAN * 0.5
	if _phase == Phase.IN:  # a slanted sheet sweeps in from the left, an accent edge first
		var k := 1.0 - pow(1.0 - _t / IN_S, 3.0)
		var x := lerpf(-lean * 2.0, w + lean * 2.0, k)
		draw_colored_polygon(PackedVector2Array([Vector2(-lean * 4.0, 0), Vector2(x + lean, 0), Vector2(x - lean, h), Vector2(-lean * 4.0, h)]), DARK)
		draw_line(Vector2(x + lean, 0), Vector2(x - lean, h), accent, 14.0, true)
		return
	if _phase == Phase.OUT:  # the sheet splits and both halves slide away
		var k := clampf(_t / OUT_S, 0.0, 1.0)
		k = k * k * (3.0 - 2.0 * k)
		var off := k * (w * 0.5 + lean * 2.0)
		var mid := w * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(-w, 0), Vector2(mid + lean - off, 0), Vector2(mid - lean - off, h), Vector2(-w, h)]), DARK)
		draw_colored_polygon(PackedVector2Array([Vector2(mid + lean + off, 0), Vector2(w * 2.0, 0), Vector2(w * 2.0, h), Vector2(mid - lean + off, h)]), DARK)
		for s: float in [-1.0, 1.0]:
			draw_line(Vector2(mid + lean + off * s, 0), Vector2(mid - lean + off * s, h), accent, 10.0, true)
		return
	draw_rect(Rect2(Vector2.ZERO, size), DARK)
	if _picture != null:
		var box := PackedVector2Array([Vector2.ZERO, Vector2(w, 0), size, Vector2(0, h)])
		MenuArt.draw(self, _picture, box, Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.34 * clampf(_t / 0.4, 0.0, 1.0)), 1.04 + 0.02 * _t)
	_stripes()
	if _phase == Phase.SEARCH:
		_search()
	else:
		_grid()

## Faint slanted lines gliding by, so the picture is never still.
func _stripes() -> void:
	var step := 170.0
	var x := fposmod(_age * 90.0, step) - step * 2.0
	while x < size.x + step:
		draw_line(Vector2(x + 90.0, 0), Vector2(x, size.y), Color(accent, 0.05), 34.0)
		x += step

func _search() -> void:
	var c := Vector2(size.x * 0.5, size.y * 0.43)
	RadarSweep.paint(self, c, RADAR_R, _age, accent)
	_words(_kicker + ".".repeat(1 + int(_age * 3.0) % 3), Vector2(0, c.y + RADAR_R + 74), "MenuTitleLabel", Color.WHITE)

func _grid() -> void:
	var r := UiMotion.rules()
	var rows := ceili(cards.size() / float(COLUMNS))
	var fit := minf(1.0, (size.x - 80.0) / (COLUMNS * (CARD.x + CARD_GAP.x)))
	var block := rows * (CARD.y + CARD_GAP.y) * fit
	var top := maxf(150.0, (size.y - block) * 0.5 + 40.0)
	var k := clampf(_t / 0.25, 0.0, 1.0)
	_words(_kicker, Vector2(0, top - 84.0), "MenuGroupLabel", Color(accent, k))
	_words(_title, Vector2(0, top - 38.0), "MenuTitleLabel", Color(1, 1, 1, k))
	for i in cards.size():
		var row := i / COLUMNS
		var in_row := mini(COLUMNS, cards.size() - row * COLUMNS)
		var x := (size.x - (in_row * (CARD.x + CARD_GAP.x) - CARD_GAP.x) * fit) * 0.5 + (i % COLUMNS) * (CARD.x + CARD_GAP.x) * fit
		_draw_card(cards[i], Vector2(x, top + row * (CARD.y + CARD_GAP.y) * fit), fit, clampf((_t - i * r.slot_s) / r.flip_s, 0.0, 1.0))
	draw_set_transform(Vector2.ZERO)
	var full := cards.size() > 1 and _t > cards.size() * r.slot_s + r.flip_s
	_words("Everybody is here" if full else ("%d of %d" % [_shown, cards.size()] if cards.size() > 1 else ""),
		Vector2(0, top + block + 42.0), "MenuTextLabel", Color.WHITE if full else DIM)

## A slanted plate that turns over (scaled about its middle) from "searching" to the driver.
func _draw_card(c: Dictionary, at: Vector2, fit: float, k: float) -> void:
	var turn := absf(cos(k * PI))
	var front := k > 0.5
	draw_set_transform(at + Vector2(0, CARD.y * fit * 0.5 * (1.0 - turn)), 0.0, Vector2(fit, fit * maxf(turn, 0.02)))
	var plate := PackedVector2Array([Vector2(LEAN, 0), Vector2(CARD.x, 0), Vector2(CARD.x - LEAN, CARD.y), Vector2(0, CARD.y)])
	draw_colored_polygon(plate, GLASS)
	var edge := PackedVector2Array(plate)
	edge.append(plate[0])
	if not front:
		draw_polyline(edge, Color(1, 1, 1, 0.12 + 0.1 * sin(_age * 9.0)), 1.5, true)
		for i in 3:
			draw_circle(CARD * 0.5 + Vector2((i - 1) * 22.0, 0), 5.0, Color(1, 1, 1, 0.15 + 0.4 * maxf(0.0, sin(_age * 8.0 - i))), true, -1.0, true)
		return
	var you: bool = c["you"]
	draw_colored_polygon(PackedVector2Array([Vector2(LEAN, 0), Vector2(LEAN + 14, 0), Vector2(14, CARD.y), Vector2(0, CARD.y)]), c["paint"])
	draw_polyline(edge, accent if you else Color(1, 1, 1, 0.25), 3.0 if you else 1.5, true)
	_line(str(c["name"]), Vector2(38, 44), "MenuTileLabel", Color.WHITE, CARD.x - 66)
	_line(str(c["car"]), Vector2(34, 76), "MenuDimLabel", DIM, CARD.x - 70)
	if you:
		_line("You", Vector2(CARD.x - 62, 24), "MenuKickerLabel", accent, 50)

func _line(text: String, at: Vector2, kind: String, tone: Color, wide: float) -> void:
	draw_string(get_theme_font("font", kind), at, text, HORIZONTAL_ALIGNMENT_LEFT, wide, get_theme_font_size("font_size", kind), tone)

func _words(text: String, at: Vector2, kind: String, tone: Color) -> void:
	draw_string(get_theme_font("font", kind), at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, get_theme_font_size("font_size", kind), tone)
