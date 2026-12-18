class_name PrologueText
extends CanvasLayer
## The Prologue's words, set like a film's: spoken lines as subtitles low in
## the frame (the speaker's name small, the line in a book serif), what Wren
## notices in italics above them, a quiet hint at the top, a choice of two
## things to say, and the title at the end. No panels, no portraits.

var _sub: Label
var _who: Label
var _note: Label
var _hint: Label
var _choice: VBoxContainer
var _title: Label
var _title_sub: Label
var _gen := 0
var _picked := -1

func _ready() -> void:
	layer = 40
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_who = _label(root, ReachStyle.round_bold, 15, Color(0.95, 0.78, 0.55, 0.9))
	_at(_who, Control.PRESET_CENTER_BOTTOM, -148, -124)
	_sub = _label(root, ReachStyle.serif, 30, Color(0.97, 0.95, 0.91))
	_at(_sub, Control.PRESET_CENTER_BOTTOM, -124, -40)
	_note = _label(root, ReachStyle.serif_italic, 24, Color(0.92, 0.9, 0.86, 0.9))
	_at(_note, Control.PRESET_CENTER_BOTTOM, -230, -150)
	_hint = _label(root, ReachStyle.round, 16, Color(0.92, 0.9, 0.86, 0.7))
	_at(_hint, Control.PRESET_CENTER_TOP, 36, 64)
	_choice = VBoxContainer.new()
	_at(_choice, Control.PRESET_CENTER_BOTTOM, -150, -40)
	_choice.offset_left = -260
	_choice.offset_right = 260
	_choice.add_theme_constant_override("separation", 10)
	_choice.modulate.a = 0.0
	root.add_child(_choice)
	_title = _label(root, ReachStyle.chunky, 72, Color(0.97, 0.95, 0.91))
	_at(_title, Control.PRESET_CENTER, -70, 20)
	_title_sub = _label(root, ReachStyle.serif_italic, 22, Color(0.92, 0.9, 0.86, 0.8))
	_at(_title_sub, Control.PRESET_CENTER, 40, 80)

## Anchor a label (1120 wide, centred) and set its band; the preset is
## applied first, since applying it resets the offsets.
func _at(c: Control, preset: int, top: int, bottom: int) -> void:
	c.set_anchors_and_offsets_preset(preset)
	c.offset_left = -560
	c.offset_right = 560
	c.offset_top = top
	c.offset_bottom = bottom

func _label(root: Control, font: Font, size: int, colour: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate.a = 0.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(l)
	return l

func _fade(c: CanvasItem, a: float, secs: float) -> Tween:
	var t := create_tween()
	t.tween_property(c, "modulate:a", a, secs)
	return t

## A spoken line; returns when it has been on screen its time.
func say(who: String, line: String, secs := 0.0) -> void:
	_gen += 1
	var g := _gen
	var hold := secs if secs > 0.0 else clampf(1.4 + line.length() * 0.05, 2.2, 7.0)
	_who.text = who.to_upper()
	_sub.text = line
	_fade(_who, 1.0, 0.25)
	_fade(_sub, 1.0, 0.25)
	await get_tree().create_timer(hold).timeout
	if g == _gen:
		_fade(_who, 0.0, 0.35)
		_fade(_sub, 0.0, 0.35)
		await get_tree().create_timer(0.35).timeout

## A voice on the radio: the same, the name marked as a broadcast.
func radio(who: String, line: String, secs := 0.0) -> void:
	await say("%s  ·  ON THE RADIO" % who, line, secs)

## What Wren notices (no voice): in italics, above the subtitles.
func note(line: String, secs := 5.0) -> void:
	_note.text = line
	var t := _fade(_note, 1.0, 0.6)
	t.tween_interval(secs)
	t.tween_property(_note, "modulate:a", 0.0, 0.9)

func hint(line: String, secs := 6.0) -> void:
	_hint.text = line
	var t := _fade(_hint, 1.0, 0.8)
	t.tween_interval(secs)
	t.tween_property(_hint, "modulate:a", 0.0, 1.2)

## Two (or more) things Wren could say: click one, or press its number.
## Returns the index picked.
func choose(options: Array) -> int:
	for c in _choice.get_children():
		c.queue_free()
	_picked = -1
	var i := 0
	for o in options:
		var b := Button.new()
		b.text = "%d    %s" % [i + 1, o]
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", ReachStyle.serif)
		b.add_theme_font_size_override("font_size", 28)
		b.add_theme_color_override("font_color", Color(0.92, 0.9, 0.86, 0.78))
		b.add_theme_color_override("font_hover_color", Color(1.0, 0.82, 0.58))
		var k := i
		b.pressed.connect(func(): _picked = k)
		_choice.add_child(b)
		i += 1
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_fade(_choice, 1.0, 0.4)
	# The automated tour answers for Wren (the first line).
	if "--prologuetour" in OS.get_cmdline_user_args() or (get_parent() and get_parent().get("_test")):
		await get_tree().create_timer(0.5).timeout
		_picked = 0
	while _picked < 0:
		for n in options.size():
			if Input.is_key_pressed(KEY_1 + n):
				_picked = n
		await get_tree().process_frame
	_fade(_choice, 0.0, 0.3)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return _picked

func title(name: String, sub: String) -> void:
	_title.text = name
	_title_sub.text = sub
	await _fade(_title, 1.0, 2.0).finished
	_fade(_title_sub, 1.0, 1.5)
	await get_tree().create_timer(4.5).timeout
	_fade(_title_sub, 0.0, 1.5)
	await _fade(_title, 0.0, 2.0).finished
