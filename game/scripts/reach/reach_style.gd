class_name ReachStyle
## The Reach's interface: instruments, not a storybook (docs/art-direction.md).
## Ink-black glass, paper white for reading, lamp amber for Home and what is
## human (the one active lead, Home's clock, Wren), ice for the ship's own
## readings. Sharp corners, thin rules, a film-title serif for places and
## people, a narrow grotesk for everything read in passing, mono for numbers.

const CHARCOAL := Color("#0b0d10")
const PANEL := Color(0.035, 0.045, 0.055, 0.84)
const EMBER := Color("#f0a860")
const PINE := Color("#8fd3c8")
const BONE := Color("#ebe6dc")
const MUTE := Color(0.92, 0.9, 0.86, 0.62)
const FAINT := Color(0.92, 0.9, 0.86, 0.26)

## A storybook serif for titles, place names, the Choir's words (Fraunces,
## OFL, game/fonts), soft and a little wonky, as a hand-lettered log would be.
static var serif: FontVariation
static var serif_bold: FontVariation
static var serif_italic: FontVariation

## The title's display faces: a chunky friendly one for the logo (Lilita
## One) and a rounded one for menus (Fredoka); both OFL, game/fonts.
static var chunky: Font
static var round: FontVariation
static var round_bold: FontVariation

static func _static_init() -> void:
	# (The names stay from the storybook faces they replaced: "round" is the
	# reading grotesk now, "chunky" the logo's light serif.)
	var roman: FontFile = load("res://fonts/Fraunces.ttf")
	var italic: FontFile = load("res://fonts/Fraunces-Italic.ttf")
	var logo := FontVariation.new()
	logo.base_font = roman
	logo.variation_opentype = {"wght": 300, "SOFT": 0, "WONK": 0, "opsz": 144}
	logo.spacing_glyph = 6
	chunky = logo
	var grot: FontFile = load("res://fonts/BricolageGrotesque.ttf")
	round = FontVariation.new()
	round.base_font = grot
	round.variation_opentype = {"wght": 420, "wdth": 82, "opsz": 14}
	round_bold = FontVariation.new()
	round_bold.base_font = grot
	round_bold.variation_opentype = {"wght": 620, "wdth": 82, "opsz": 14}
	round_bold.spacing_glyph = 1
	serif = FontVariation.new()
	serif.base_font = roman
	serif.variation_opentype = {"wght": 380, "SOFT": 0, "WONK": 0, "opsz": 48}
	serif_bold = FontVariation.new()
	serif_bold.base_font = roman
	serif_bold.variation_opentype = {"wght": 520, "SOFT": 0, "WONK": 0, "opsz": 96}
	serif_italic = FontVariation.new()
	serif_italic.base_font = italic
	serif_italic.variation_opentype = {"wght": 380, "SOFT": 0, "WONK": 0, "opsz": 24}

## A label in the serif (titles, names, the Choir).
static func title(text: String, size: int, color := BONE, bold := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", serif_bold if bold else serif)
	return l

## A key on the keyboard, for prompts: bone, rounded, a darker lip below.
static func keycap() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = BONE
	s.set_corner_radius_all(2)
	s.border_color = Color(0.45, 0.47, 0.5)
	s.border_width_bottom = 3
	s.content_margin_left = 9
	s.content_margin_right = 9
	s.content_margin_top = 2
	s.content_margin_bottom = 1
	return s

## A choice in a list (a conversation, a menu): words, not boxes; ember
## with a marker while it has the focus or the mouse.
static func choice(b: Button, size := 19) -> void:
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var none := StyleBoxEmpty.new()
	none.content_margin_left = 22
	none.content_margin_top = 3
	none.content_margin_bottom = 3
	for st in ["normal", "hover", "focus", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, none)
	b.add_theme_font_override("font", round)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color(BONE, 0.82))
	for st in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, EMBER)
	var mark := label("›", size + 4, EMBER)
	mark.add_theme_font_override("font", serif_bold)
	mark.position = Vector2(2, -3)
	mark.visible = false
	b.add_child(mark)
	b.focus_entered.connect(func(): mark.visible = true)
	b.focus_exited.connect(func(): mark.visible = false)
	b.mouse_entered.connect(func(): b.grab_focus())

static func panel(radius := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = PANEL
	# Glass, not wood: square-cornered, a hairline lamp rule on top.
	s.set_corner_radius_all(mini(radius, 2))
	s.border_color = Color(EMBER, 0.55)
	s.border_width_top = 1
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 16
	s.content_margin_bottom = 16
	return s

static func label(text: String, size: int, color := BONE, mono := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	# The rounded face of the title's menu (Fredoka) for words; mono for
	# keys and readouts.
	l.add_theme_font_override("font", Style.mono if mono else round)
	return l

static func theme() -> Theme:
	var t := Style.theme().duplicate() as Theme
	var b := StyleBoxFlat.new()
	b.bg_color = Color(EMBER, 0.14)
	b.border_color = Color(EMBER, 0.6)
	b.set_border_width_all(1)
	b.set_corner_radius_all(6)
	b.content_margin_left = 16
	b.content_margin_right = 16
	b.content_margin_top = 8
	b.content_margin_bottom = 8
	t.set_stylebox("normal", "Button", b)
	var h := b.duplicate() as StyleBoxFlat
	h.bg_color = Color(EMBER, 0.32)
	t.set_stylebox("hover", "Button", h)
	t.set_stylebox("focus", "Button", h)
	t.set_color("font_color", "Button", BONE)
	return t
