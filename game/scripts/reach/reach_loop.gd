class_name ReachLoop
extends Node
## A sortie: the Kestrel carries twenty-two minutes of air. When it runs
## low she flies you home on her own and you start again at dawn, older
## by however long the camp waited (HomeClock: time only goes forward).
## Dying ends a sortie early and costs the camp years.

signal woke(loop: int, first: bool)
signal collapsing

const FLICKER_AT := 1200.0
const SONG_AT := 1262.0

var reach: Node
var loops := 0
var ending := false
var _song_started := false
var _warp: ColorRect
var _warp_mat: ShaderMaterial

func _ready() -> void:
	loops = int(Flow.progress("reach_loops", 0))
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_warp = ColorRect.new()
	_warp.set_anchors_preset(Control.PRESET_FULL_RECT)
	_warp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warp_mat = ShaderMaterial.new()
	_warp_mat.shader = load("res://shaders/reach/warp.gdshader")
	_warp.material = _warp_mat
	_warp.visible = false
	layer.add_child(_warp)

## The last minute and a half: the view bends toward the Lantern.
func _bend(_t: float) -> void:
	# (The star no longer dies: nothing bends.)
	var k := 0.0
	_warp.visible = k > 0.01
	if not _warp.visible:
		return
	_warp_mat.set_shader_parameter("amount", k + (reach.lantern.collapse as float) * 0.6)
	var cam := get_viewport().get_camera_3d()
	var star: Vector3 = reach.system.world("lantern")
	var c := Vector2(0.5, 0.5)
	if cam and not cam.is_position_behind(star):
		c = cam.unproject_position(star) / get_viewport().get_visible_rect().size
	_warp_mat.set_shader_parameter("center", c.clamp(Vector2(-0.5, -0.5), Vector2(1.5, 1.5)))

func _process(_dt: float) -> void:
	if not reach:
		return
	_bend((reach.system as ReachSystem).t)
	if ending:
		return
	var sys: ReachSystem = reach.system
	if sys.t >= ReachSystem.LOOP:
		_recall()

## The sortie's air at reserve: she turns for home on her own.
func _recall() -> void:
	ending = true
	var hud: ReachHud = reach.hud
	Sfx.play("warn", -4.0, 0.8)
	hud.caption("Life support at reserve. The Kestrel is taking you home.", 3.0)
	await get_tree().create_timer(2.6).timeout
	await hud.fade_to(Color(0, 0, 0, 1), 1.6)
	await _remember()
	wake("recall", reach.home.report("recall") if reach.home else {})

## Death: the light goes white, the memories, and you wake.
func die(cause: String) -> void:
	if ending:
		return
	ending = true
	Report.line("LOOP ended: %s at %.0f s" % [cause, (reach.system as ReachSystem).t])
	var hud: ReachHud = reach.hud
	var words := {"impact": "You hit the ground too hard.", "suffocation": "Your air ran out.", "crash": "Your ship broke apart.",
		"lantern": "You flew into the star.", "drones": "Rook's drones found you.", "ash": "The ash swallowed you.", "meteor": "A falling stone found you.",
		"nadir": "Past the Nadir's edge, time stopped for you. The whole morning went by in a heartbeat."}
	Sfx.play("big", -6.0, 0.8)
	if reach.home:
		reach.home.died()
	await hud.fade_to(Color(1.0, 1.0, 1.0, 1.0), 1.4)
	hud.caption(String(words.get(cause, "")) + "\nThe salvage and the tow home: %d years at Hearth." % int(HomeClock.DEATH_YEARS), 3.0)
	await get_tree().create_timer(1.6).timeout
	await _remember()
	wake(cause, reach.home.report(cause) if reach.home else {})

## The loop's pictures, backwards, into the light (skipped by checks).
func _remember() -> void:
	var mem: Memories = reach.memories
	if not mem or Reach._testing(OS.get_cmdline_user_args()):
		return
	await mem.play()
	mem.clear()

## Wake at the campfire: the loop begins again. Dying fades out first; a
## collapse has already gone white. Then the morning itself (Wake): lying
## with your eyes shut, the lids opening on the sky, sitting up, standing.
func wake(cause := "", report := {}) -> void:
	loops += 1
	Flow.set_progress("reach_loops", loops)
	var first := loops == 1 and cause == ""
	if not first:
		Season.note("loop")
	ending = false
	_song_started = false
	var hud: ReachHud = reach.hud
	await hud.fade_to(Color(0, 0, 0, 1), 0.4 if cause != "" else 0.0)
	reach.reset_loop()
	await get_tree().create_timer(0.5).timeout
	var w := Wake.new()
	w.reach = reach
	reach.add_child(w)
	# The first morning is at Hearth's fire, where the story starts. Every
	# morning after, once she is yours, you wake in the Kestrel's seat on
	# the tower, ready to fly: the loop is a pilot's, and the walk back to
	# her each time is the part nobody needs twice.
	var args := OS.get_cmdline_user_args()
	if not first and Lore.known("hearth_codes") and (not Reach._testing(args) or "--cockpitwaketest" in args):
		await w.in_cockpit()
	else:
		await w.morning(first)
	woke.emit(loops, first)
	if reach.home:
		reach.home.show_report(report)
