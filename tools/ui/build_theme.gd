extends SceneTree
## Builds res://ui/theme.tres from the docs/UI_STYLE.md tokens (industrial-neon). Run:
##   $GODOT --headless --path . --script res://tools/ui/build_theme.gd
## The theme is the single source of UI styling (CLAUDE.md: one UI theme); screens use these
## type variations instead of per-control overrides.

const OUT := "res://ui/theme.tres"
const DISPLAY_FONT := "res://assets/fonts/sairastencilone/SairaStencilOne-Regular.ttf"
const UI_FONT := "res://assets/fonts/barlowsemicondensed/BarlowSemiCondensed-Medium.ttf"
const NUM_FONT := "res://assets/fonts/barlowsemicondensed/BarlowSemiCondensed-SemiBold.ttf"

const BG := Color("0e1118e0")
const PANEL := Color("1a1f2b")
const PANEL_HI := Color("242b3a")
const LINE := Color(1, 1, 1, 0.18)
const TEXT := Color("f2f4f8")
const TEXT_DIM := Color("a7aebd")
const ACCENT := Color("ff8a1f")
const ACCENT_DARK := Color("c2620c")
const BOOST := Color("2ee6ff")
const PICKUP := Color("3ddc6a")
const INK := Color("0e1118")
const CUT := 8  ## chamfer size (dp)
const BORDER := 2

var display: FontFile
var ui: FontFile
var num: FontFile

func _init() -> void:
	display = load(DISPLAY_FONT)
	ui = load(UI_FONT)
	num = load(NUM_FONT)
	var t := Theme.new()
	t.default_font = ui
	t.default_font_size = 20
	_buttons(t)
	_text(t)
	_containers(t)
	_inputs(t)
	_variations(t)
	_redline_hub(t)
	var err := ResourceSaver.save(t, OUT)
	print("theme -> %s (%s)" % [OUT, error_string(err)])
	quit(0 if err == OK else 1)

## Welded-plate box: chamfered top-left and bottom-right corners, 2 dp border, lighter top edge.
func plate(bg: Color, border: Color, border_w: int = BORDER, pad_h: int = 20, pad_v: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.border_width_top = border_w + 1 if border_w > 0 else 0
	s.corner_radius_top_left = CUT
	s.corner_radius_bottom_right = CUT
	s.corner_detail = 1  # straight cut, not rounded
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	s.anti_aliasing = true
	return s

func focus_ring() -> StyleBoxFlat:
	var s := plate(Color(0, 0, 0, 0), ACCENT, 3)
	s.draw_center = false
	s.expand_margin_left = 3
	s.expand_margin_right = 3
	s.expand_margin_top = 3
	s.expand_margin_bottom = 3
	return s

func _button_styles(t: Theme, type: String, normal_bg: Color, normal_border: Color) -> void:
	t.set_stylebox("normal", type, plate(normal_bg, normal_border))
	t.set_stylebox("hover", type, plate(PANEL_HI, ACCENT))
	t.set_stylebox("pressed", type, plate(ACCENT, ACCENT))
	t.set_stylebox("hover_pressed", type, plate(ACCENT, ACCENT))
	t.set_stylebox("disabled", type, plate(Color(PANEL, 0.5), Color(LINE, 0.08)))
	t.set_stylebox("focus", type, focus_ring())
	t.set_color("font_color", type, TEXT)
	t.set_color("font_hover_color", type, TEXT)
	t.set_color("font_focus_color", type, TEXT)
	t.set_color("font_pressed_color", type, INK)
	t.set_color("font_hover_pressed_color", type, INK)
	t.set_color("font_disabled_color", type, Color(TEXT_DIM, 0.5))

func _buttons(t: Theme) -> void:
	for type in ["Button", "OptionButton", "MenuButton"]:
		_button_styles(t, type, PANEL, LINE)
	t.set_constant("h_separation", "Button", 12)
	for type in ["CheckBox", "CheckButton"]:
		var flat := StyleBoxEmpty.new()
		flat.content_margin_left = 8
		flat.content_margin_right = 8
		flat.content_margin_top = 10
		flat.content_margin_bottom = 10
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			t.set_stylebox(st, type, flat)
		t.set_stylebox("focus", type, focus_ring())
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, TEXT)
		t.set_color("font_pressed_color", type, TEXT)
		t.set_color("font_hover_pressed_color", type, TEXT)
		t.set_color("font_focus_color", type, TEXT)
	for st: Array in [["checked", "on"], ["checked_disabled", "on"], ["unchecked", "off"], ["unchecked_disabled", "off"]]:
		t.set_icon(st[0], "CheckButton", load("res://assets/ui/switch_%s.svg" % st[1]))
	# Popup list of an OptionButton.
	t.set_stylebox("panel", "PopupMenu", plate(PANEL, ACCENT, BORDER, 8, 8))
	t.set_stylebox("hover", "PopupMenu", plate(PANEL_HI, ACCENT, 0, 8, 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", TEXT)
	t.set_font_size("font_size", "PopupMenu", 20)
	t.set_constant("v_separation", "PopupMenu", 14)

func _text(t: Theme) -> void:
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_outline_color", "Label", Color.BLACK)
	t.set_constant("line_spacing", "Label", 2)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", ui)
	t.set_font("bold_font", "RichTextLabel", num)
	t.set_font_size("normal_font_size", "RichTextLabel", 18)
	t.set_font_size("bold_font_size", "RichTextLabel", 18)

func _containers(t: Theme) -> void:
	t.set_constant("separation", "VBoxContainer", 12)
	t.set_constant("separation", "HBoxContainer", 12)
	t.set_constant("h_separation", "GridContainer", 12)
	t.set_constant("v_separation", "GridContainer", 12)
	t.set_stylebox("panel", "Panel", plate(BG, LINE))
	t.set_stylebox("panel", "PanelContainer", plate(BG, LINE, BORDER, 24, 20))
	# Tabs
	var tab_sel := plate(PANEL_HI, ACCENT, BORDER, 20, 10)
	var tab_un := plate(PANEL, LINE, BORDER, 20, 10)
	for type in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", type, tab_sel)
		t.set_stylebox("tab_unselected", type, tab_un)
		t.set_stylebox("tab_hovered", type, plate(PANEL_HI, LINE, BORDER, 20, 10))
		t.set_stylebox("tab_focus", type, focus_ring())
		t.set_color("font_selected_color", type, ACCENT)
		t.set_color("font_unselected_color", type, TEXT_DIM)
		t.set_color("font_hovered_color", type, TEXT)
		t.set_font_size("font_size", type, 20)
	t.set_stylebox("panel", "TabContainer", plate(BG, LINE, BORDER, 20, 16))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.06)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	t.set_stylebox("scroll", "VScrollBar", sb)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(TEXT_DIM, 0.6)
	grab.content_margin_left = 6
	grab.content_margin_right = 6
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab)

func _inputs(t: Theme) -> void:
	t.set_stylebox("normal", "LineEdit", plate(PANEL, LINE, BORDER, 14, 12))
	t.set_stylebox("focus", "LineEdit", focus_ring())
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, 0.4))
	t.set_color("font_placeholder_color", "LineEdit", TEXT_DIM)
	# Multi-line text boxes (Settings > Show phone report): the LineEdit plate, read-only too.
	t.set_stylebox("normal", "TextEdit", plate(PANEL, LINE, BORDER, 14, 12))
	t.set_stylebox("read_only", "TextEdit", plate(PANEL, LINE, BORDER, 14, 12))
	t.set_stylebox("focus", "TextEdit", focus_ring())
	t.set_color("font_color", "TextEdit", TEXT)
	t.set_color("font_readonly_color", "TextEdit", TEXT)
	t.set_color("caret_color", "TextEdit", ACCENT)
	t.set_color("selection_color", "TextEdit", Color(ACCENT, 0.4))
	t.set_color("background_color", "TextEdit", Color(0, 0, 0, 0))
	t.set_font("font", "TextEdit", num)
	t.set_font_size("font_size", "TextEdit", 18)
	# Sliders: a track with an accent fill, chunky grab area for thumbs.
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.14)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_stylebox("focus", "HSlider", focus_ring())
	t.set_icon("grabber", "HSlider", _grabber(TEXT))
	t.set_icon("grabber_highlight", "HSlider", _grabber(ACCENT))

## Square, chamfer-less grabber drawn into an image (24 dp).
func _grabber(c: Color) -> ImageTexture:
	var n := 28
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			if x + y >= 5 and (n - 1 - x) + (n - 1 - y) >= 5:  # cut two corners like the plates
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

func _label_variation(t: Theme, name: String, font: Font, size: int, color: Color, outline: int = 0) -> void:
	t.set_type_variation(name, "Label")
	t.set_font("font", name, font)
	t.set_font_size("font_size", name, size)
	t.set_color("font_color", name, color)
	if outline > 0:
		t.set_constant("outline_size", name, outline)
		t.set_color("font_outline_color", name, Color.BLACK)

func _variations(t: Theme) -> void:
	_label_variation(t, "TitleLabel", display, 56, ACCENT)
	_label_variation(t, "HeaderLabel", display, 36, TEXT)
	_label_variation(t, "BannerLabel", display, 32, ACCENT, 6)
	_label_variation(t, "PopupLabel", display, 54, ACCENT, 8)
	_label_variation(t, "DimLabel", ui, 16, TEXT_DIM)
	_label_variation(t, "SectionLabel", num, 18, ACCENT)
	_label_variation(t, "HudLabel", num, 20, TEXT, 6)
	_label_variation(t, "HudSmall", num, 16, TEXT, 4)
	_label_variation(t, "HudTimer", num, 34, TEXT, 6)
	_label_variation(t, "HudStatus", num, 30, TEXT, 6)
	_label_variation(t, "HudWeapon", num, 22, TEXT, 6)
	_label_variation(t, "CaptionLabel", ui, 18, TEXT, 6)
	_label_variation(t, "BoostLabel", num, 20, BOOST, 6)
	_label_variation(t, "PickupLabel", num, 20, PICKUP, 6)
	# Race guns (0.12.2): pickup callout and weapon line in the gun's rarity colour.
	for rarity: String in Rarity.COLORS:
		var rc: Color = Rarity.COLORS[rarity]
		_label_variation(t, "PopupGun" + rarity.capitalize(), display, 54, rc, 8)
		_label_variation(t, "HudGun" + rarity.capitalize(), num, 22, rc, 6)
	_race_variations(t)
	_game_menus(t)
	# Primary action: accent plate, dark text.
	t.set_type_variation("PrimaryButton", "Button")
	t.set_stylebox("normal", "PrimaryButton", plate(ACCENT, ACCENT))
	t.set_stylebox("hover", "PrimaryButton", plate(Color(ACCENT).lightened(0.12), ACCENT))
	t.set_stylebox("pressed", "PrimaryButton", plate(ACCENT_DARK, ACCENT_DARK))
	t.set_color("font_color", "PrimaryButton", INK)
	t.set_color("font_hover_color", "PrimaryButton", INK)
	t.set_color("font_focus_color", "PrimaryButton", INK)
	t.set_font("font", "PrimaryButton", num)
	# Profile picture tile: thin frame, thick accent frame when chosen.
	t.set_type_variation("AvatarButton", "Button")
	t.set_stylebox("normal", "AvatarButton", plate(Color(PANEL, 0.6), LINE, BORDER, 6, 6))
	t.set_stylebox("hover", "AvatarButton", plate(Color(PANEL, 0.8), Color(ACCENT).lightened(0.2), BORDER, 6, 6))
	t.set_stylebox("pressed", "AvatarButton", plate(Color(PANEL, 0.9), ACCENT, 5, 6, 6))
	t.set_stylebox("hover_pressed", "AvatarButton", plate(Color(PANEL, 0.9), ACCENT, 5, 6, 6))
	# Small icon-ish button (pause) and swatch button.
	t.set_type_variation("SmallButton", "Button")
	t.set_stylebox("normal", "SmallButton", plate(Color(PANEL, 0.7), LINE, BORDER, 12, 8))
	t.set_font_size("font_size", "SmallButton", 18)
	t.set_type_variation("CardPanel", "PanelContainer")
	t.set_stylebox("panel", "CardPanel", plate(PANEL, LINE, BORDER, 16, 14))
	t.set_type_variation("Backdrop", "Panel")
	t.set_stylebox("panel", "Backdrop", _flat(Color("0a0c12")))
	t.set_type_variation("Scrim", "Panel")
	t.set_stylebox("panel", "Scrim", _flat(Color(0.02, 0.025, 0.04, 0.82)))

## REDLINE's race HUD (2.0): slanted condensed numbers with even widths, so a running clock stands still.
func _race_variations(t: Theme) -> void:
	var slant := FontVariation.new()
	slant.base_font = num
	slant.variation_transform = Transform2D(Vector2(1.0, 0.18), Vector2(0.0, 1.0), Vector2.ZERO)
	slant.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	var ink := Color(INK, 0.75)
	for v: Array in [["RaceBigLabel", 200, TEXT, 18], ["RacePlaceLabel", 112, TEXT, 12], ["RaceSpeedLabel", 92, TEXT, 12],
			["RaceGearLabel", 44, ACCENT, 8], ["RaceTimeLabel", 40, TEXT, 8], ["RaceTotalLabel", 40, TEXT_DIM, 8],
			["RaceNoticeLabel", 46, TEXT, 10], ["RaceWarnLabel", 52, Color("ff4a3a"), 10],
			["RaceCalloutLabel", 38, TEXT, 9], ["RaceNitroLabel", 32, BOOST, 8],
			["RaceSmallLabel", 25, TEXT, 7], ["RaceDimLabel", 25, TEXT_DIM, 7],
			["RaceGoodLabel", 28, PICKUP, 7], ["RaceBadLabel", 28, Color("ff6a50"), 7],
			["RaceCardLabel", 34, TEXT, 0], ["RaceCardDimLabel", 25, TEXT_DIM, 0]]:
		_label_variation(t, v[0], slant, v[1], v[2], v[3])
		if int(v[3]) > 0:
			t.set_color("font_outline_color", v[0], ink)

## The game menus (2.0.1): big pictures, dark glass and one bright button per screen. Orange is RIOT's
## colour, red is REDLINE's.
func _game_menus(t: Theme) -> void:
	for v: Array in [["LaunchNameLabel", display, 112, TEXT, 0], ["LaunchTextLabel", ui, 26, TEXT, 0], ["LaunchBrandLabel", display, 30, TEXT, 8],
			["LaunchSmallLabel", ui, 18, TEXT, 6], ["MenuTitleLabel", display, 38, TEXT, 0], ["MenuTileLabel", num, 27, TEXT, 6],
			["MenuTileSmallLabel", ui, 18, TEXT, 5], ["MenuTextLabel", ui, 20, TEXT, 0], ["MenuDimLabel", ui, 18, TEXT_DIM, 0],
			["MenuValueLabel", num, 22, TEXT, 0], ["MenuKickerLabel", num, 20, ACCENT, 0], ["MenuGroupLabel", num, 24, ACCENT, 0]]:
		_label_variation(t, v[0], v[1], v[2], v[3], v[4])
		if int(v[4]) > 0:
			t.set_color("font_outline_color", v[0], Color(INK, 0.7))
	for p: Array in [["MenuGlassPanel", 18, 14], ["MenuChipPanel", 14, 6], ["MenuGroupPanel", 24, 18]]:
		t.set_type_variation(p[0], "PanelContainer")
		t.set_stylebox("panel", p[0], plate(Color("10141ddc") if p[0] == "MenuGroupPanel" else RL_GLASS, Color(1, 1, 1, 0.1), 1, p[1], p[2]))
	# Picture tiles draw their own picture; these are only the frames over it.
	for b: Array in [["MenuTileButton", ACCENT], ["RlTileButton", RL_RED]]:
		t.set_type_variation(b[0], "Button")
		for st: Array in [["normal", Color(1, 1, 1, 0.22), 1], ["hover", Color(1, 1, 1, 0.7), 2], ["pressed", b[1], 4], ["hover_pressed", b[1], 4],
				["disabled", Color(1, 1, 1, 0.1), 1], ["focus", b[1], 4]]:
			var s := plate(Color(0, 0, 0, 0), st[1], st[2], 14, 10)
			s.draw_center = false
			t.set_stylebox(st[0], b[0], s)
	t.set_type_variation("LaunchColumn", "VBoxContainer")
	t.set_constant("separation", "LaunchColumn", -26)  # the stencil face has tall empty line boxes
	t.set_type_variation("MenuButton2", "Button")
	for st: Array in [["normal", Color("141924e6"), Color(1, 1, 1, 0.14)], ["hover", Color("202637f2"), Color(1, 1, 1, 0.4)], ["pressed", ACCENT, ACCENT],
			["hover_pressed", ACCENT, ACCENT], ["disabled", Color("14192480"), Color(1, 1, 1, 0.06)]]:
		t.set_stylebox(st[0], "MenuButton2", plate(st[1], st[2], 1, 14, 6))
	t.set_font("font", "MenuButton2", num)
	t.set_font_size("font_size", "MenuButton2", 22)
	t.set_type_variation("MenuPagesRow", "HBoxContainer")
	t.set_constant("separation", "MenuPagesRow", 20)
	t.set_type_variation("MenuColumnsRow", "HBoxContainer")
	t.set_constant("separation", "MenuColumnsRow", 14)
	t.set_type_variation("MenuGrid", "GridContainer")
	t.set_constant("h_separation", "MenuGrid", 32)
	t.set_constant("v_separation", "MenuGrid", 4)
	t.set_type_variation("MenuCardGrid", "GridContainer")
	t.set_constant("h_separation", "MenuCardGrid", 14)
	t.set_constant("v_separation", "MenuCardGrid", 14)
	t.set_type_variation("MenuProgress", "ProgressBar")
	for st: Array in [["background", Color(1, 1, 1, 0.1)], ["fill", ACCENT]]:
		var bar := StyleBoxFlat.new()
		bar.bg_color = st[1]
		t.set_stylebox(st[0], "MenuProgress", bar)
	t.set_type_variation("MenuRailButton", "MenuButton2")
	for st: Array in [["normal", Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.0)], ["hover", Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.2)],
			["pressed", Color("2a1c10"), ACCENT], ["hover_pressed", Color("2a1c10"), ACCENT]]:
		var box := plate(st[1], st[2], 0, 18, 8)
		box.border_width_left = 5  # the chosen page wears an orange edge
		t.set_stylebox(st[0], "MenuRailButton", box)
	for c: String in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "MenuRailButton", TEXT)
	t.set_color("font_color", "MenuRailButton", TEXT_DIM)
	t.set_font("font", "MenuRailButton", num)
	t.set_font_size("font_size", "MenuRailButton", 23)
	t.set_type_variation("MenuArrowButton", "Button")
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box := t.get_stylebox(st, "MenuButton2").duplicate() as StyleBoxFlat
		box.content_margin_left = 0
		box.content_margin_right = 0
		box.content_margin_top = 0
		box.content_margin_bottom = 8
		t.set_stylebox(st, "MenuArrowButton", box)
	t.set_font("font", "MenuArrowButton", num)
	t.set_font_size("font_size", "MenuArrowButton", 38)
	t.set_type_variation("MenuPlayButton", "PrimaryButton")
	t.set_font_size("font_size", "MenuPlayButton", 30)

const RL_RED := Color("e11d2e")  ## fills; white text on it reads at 4.9:1
const RL_RED_TEXT := Color("ff5a67")
const RL_GOLD := Color("ffd166")
const RL_GLASS := Color("080a10d9")

## REDLINE's hub and rewards (2.0): dark glass over the 3D showroom, red for the one main action.
func _redline_hub(t: Theme) -> void:
	_label_variation(t, "RlTitleLabel", display, 34, TEXT)
	_label_variation(t, "RlCarLabel", display, 38, TEXT)
	_label_variation(t, "RlPlaceLabel", display, 104, TEXT)
	_label_variation(t, "RlWinLabel", display, 104, RL_GOLD)
	_label_variation(t, "RlBigLabel", num, 34, TEXT)
	_label_variation(t, "RlValueLabel", num, 22, TEXT)
	_label_variation(t, "RlTextLabel", ui, 20, TEXT)
	_label_variation(t, "RlDimLabel", ui, 18, TEXT_DIM)
	_label_variation(t, "RlKickerLabel", num, 18, RL_RED_TEXT)
	_label_variation(t, "RlCreditsLabel", num, 26, RL_GOLD)
	_label_variation(t, "RlGoodLabel", num, 20, PICKUP)
	_label_variation(t, "RlBadLabel", num, 20, RL_RED_TEXT)
	_label_variation(t, "RlOwnerLabel", num, 18, INK)
	for b: Array in [["RlColumn", "VBoxContainer", 8], ["RlTightColumn", "VBoxContainer", 3], ["RlStatColumn", "VBoxContainer", 5], ["RlRow", "HBoxContainer", 10]]:
		t.set_type_variation(b[0], b[1])
		t.set_constant("separation", b[0], b[2])
	for p: Array in [["RlGlassPanel", RL_GLASS, Color(1, 1, 1, 0.1), 20, 14], ["RlChipPanel", RL_GLASS, Color(1, 1, 1, 0.1), 16, 6],
			["RlOwnerPanel", RL_GOLD, RL_GOLD, 14, 6]]:
		t.set_type_variation(p[0], "PanelContainer")
		t.set_stylebox("panel", p[0], plate(p[1], p[2], 1, p[3], p[4]))
	# [type, normal, hover border, pressed fill, pressed border, text when pressed, font size]
	for b: Array in [["RlTabButton", RL_GLASS, RL_RED, RL_RED, RL_RED, TEXT, 21], ["RlCardButton", Color("10141dd9"), Color(1, 1, 1, 0.4), Color("3a0f18f2"), RL_RED, TEXT, 20],
			["RlButton", Color("1a1f2be6"), RL_RED, RL_RED, RL_RED, TEXT, 21], ["RlArrowButton", Color("1a1f2be6"), RL_RED, RL_RED, RL_RED, TEXT, 40]]:
		t.set_type_variation(b[0], "Button")
		t.set_stylebox("normal", b[0], plate(b[1], Color(1, 1, 1, 0.12), 1, 12, 6))
		t.set_stylebox("hover", b[0], plate(Color(b[1]).lightened(0.06), b[2], 1, 12, 6))
		t.set_stylebox("pressed", b[0], plate(b[3], b[4], 2, 12, 6))
		t.set_stylebox("hover_pressed", b[0], plate(b[3], b[4], 2, 12, 6))
		t.set_stylebox("disabled", b[0], plate(Color(b[1], 0.55), Color(1, 1, 1, 0.06), 1, 12, 6))
		t.set_font("font", b[0], num)
		t.set_font_size("font_size", b[0], b[6])
		t.set_color("font_pressed_color", b[0], b[5])
		t.set_color("font_hover_pressed_color", b[0], b[5])
		t.set_color("font_disabled_color", b[0], TEXT_DIM)
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:  # the big ‹ › sit in the middle
		var box := (t.get_stylebox(st, "RlArrowButton") as StyleBoxFlat)
		box.content_margin_top = 0
		box.content_margin_bottom = 8
	t.set_type_variation("RlPrimaryButton", "Button")
	t.set_stylebox("normal", "RlPrimaryButton", plate(RL_RED, Color(RL_RED).lightened(0.25), 1, 20, 8))
	t.set_stylebox("hover", "RlPrimaryButton", plate(Color(RL_RED).lightened(0.1), Color.WHITE, 1, 20, 8))
	t.set_stylebox("pressed", "RlPrimaryButton", plate(Color(RL_RED).darkened(0.3), RL_RED, 1, 20, 8))
	t.set_stylebox("disabled", "RlPrimaryButton", plate(Color("1a1f2be6"), Color(1, 1, 1, 0.08), 1, 20, 8))
	t.set_font("font", "RlPrimaryButton", num)
	t.set_font_size("font_size", "RlPrimaryButton", 26)
	t.set_color("font_pressed_color", "RlPrimaryButton", TEXT)
	t.set_color("font_disabled_color", "RlPrimaryButton", TEXT_DIM)

func _flat(c: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	return s
