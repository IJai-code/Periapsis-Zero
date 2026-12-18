class_name HomeClock
extends Node
## Time only goes forward. Home (the last city, on the Shelf of Cradle,
## the broken world, where the Founders' core was dug up) has forty years of air, and the
## Reach sits deep in the Nadir's well, where time runs slow: every minute
## you fly here is two months there, and near the Nadir itself, where the
## slowing comes on top, it costs years (as the square of the slowing).
## Wren, your daughter, grows up in the messages the relay passes on; those
## sent while you are deep in the well wait at the relay and arrive together
## when you climb out. Each sortie ends with a report: what it cost Home and
## what it bought. When Home's air is gone the run ends; you take your log
## down past the Nadir's edge, where time folds, and start the first
## morning again with everything you knew.

signal transmission(sender: String, text: String)

## Years of air Home had when you first flew.
const LIMIT := 40.0
## Home years for each second of the system's clock, away from the Nadir:
## a full 22-minute sortie is a little under four years.
const RATE := 2.0 / 12.0 / 60.0
## What a death costs (the salvage, the repairs, the long tow back).
const DEATH_YEARS := 3.0

var reach: Node
var years := 0.0
var run := 1
var sortie_n := 0
var _last_t := -1.0
var _held: Array = []
var _next_msg := 0
var _deliver_in := 0.0
var _save_in := 0.0
var _ended := false
# This sortie's start, for its report.
var _s_years := 0.0
var _s_facts := 0
var _s_msgs := 0

## [home years, who, words].
const MESSAGES := [
	[0.15, "Wren, 9", "Grandad says you can't hear me yet, but the relay keeps everything. So: hi. I did the airlock drill and I was fastest. I'm keeping a list of things to tell you. This is number one."],
	[1.5, "Wren, 10", "I'm ten. Grandad made a cake out of ration bars. It was bad and we ate all of it. The council says the Kestrel came through the Fold all right. Mum would have said you're showing off. Are you?"],
	[3.5, "Colony Council", "Scrubber stack two has failed. North ring sealed; families moved inward. Reserve now thirty-six years. The core is our only way out. Godspeed."],
	[6.0, "Wren, 15", "Two more birthdays. I drive the rover on the outer ring now and I've only hit one wall, and the wall started it. Ines and I built a radio out of a dead scrubber controller. It gets the relay, and one station that only reads weather for a city that isn't there any more. We like that one best."],
	[9.0, "Wren, 18", "I'm on the air crew now. I fix the things that keep us breathing, which is funny, because so are you. Grandad died in the spring. He wasn't scared. He said he was proud of you, and to tell you to look at things properly. So: look properly."],
	[13.0, "Colony Council", "Reserve twenty-seven years. On the strength of your reports, the council has voted to start building barges for a crossing."],
	[17.0, "Wren, 26", "Something I should say plainly. When I was small I was angry you went. I'm not now; I'd have gone too. I've read every report you sent, and I have notes on your landings. Ines says I'm not allowed to send them. I'm sending one: slower."],
	[22.0, "Wren, 31", "I run the air crew now. Reserve eighteen. We're rationing light, so the ring is all lanterns and long shadows, and the night shift has started singing. They play your messages too. They're popular. Don't let it go to your head."],
	[27.0, "Wren, 36", "The barges are finished. Nine of them, for six thousand people. I painted a kestrel on the side of mine. Nobody asked permission. We're ready when you are."],
	[33.0, "Wren, 42", "I have a daughter. She's nine. Her name is Sadie. She wants to know if the Reach has weather. I said I'd ask. Does it?"],
	[38.0, "Wren, 47", "We're all in the core ring now, warm and crowded and mostly fine. Sadie runs a betting pool on when your next report comes in. She's winning, and she's insufferable about it. I told her you'd want to know. Fly well."],
]

## On Hearthstone, within a few hundred metres of its ground: where the
## relay mast is, and where Wren's own answers wait for you.
func _at_hearth() -> bool:
	var sys: ReachSystem = reach.system
	var cam := get_viewport().get_camera_3d()
	if cam == null or not sys.bodies.has("hearthstone"):
		return false
	var b: ReachBody = sys.bodies["hearthstone"]
	var p := cam.global_position
	return p.distance_to(sys.world("hearthstone")) < b.radius + 400.0

## Checks start Home's clock fresh and never save it (a test save that ran
## the air out would end every later check's run).
var _volatile := false

## Messages your own discoveries bring (the relay carries your log home,
## and Home answers): [fact, who, words], each once.
const STORY := [
	["ash_hale", "Colony Council", "Your report on Captain Hale reached us. He was carrying the only core we ever found. Everything we are is in that crate. Whatever it costs."],
	["ph_shrine", "Colony Archive", "We ran the Founders' recording you sent through the archive. The calendar in it is ours: the colony's, not Hearth's. The voices match no one living. It is a hundred years old, and it was made by people from Home. We cannot explain it."],
	["ash_core", "Wren", "They said you have it. The core. Everyone in the ring cheered. I cried, the good kind. Then I went back to work, because the scrubbers don't care."],
	# Wren's own answers to what you find: held at Hearth's relay mast, so
	# they are what is waiting when you come home (see `_home_only`).
	["ash_vex", "Wren", "A salvager called Vex, camped by a wreck with drums? Ines says that's the most romantic thing she's ever heard. I said it sounds cold and she should check her seals. We're not speaking. Tell Vex the air crew says hello. And to check her seals."],
	["ash_hale", "Wren", "Grandad listened to the Aster's captain on your report three times. Then he went and sat in the hydroponics bay, which is where he goes to be quiet. He says to tell you Hale was a good man and a terrible card player. He knew him. I didn't know that."],
	["verd_cargo", "Wren", "The archive put your Verdance pictures on the big screen in the commons. Waterfalls. Real ones. Mrs Adeyemi cried and then said the colour was wrong, because she's like that. The colour was right. I checked it against nothing, because there's nothing here to check it against."],
	["ph_moves", "Wren", "A moon that moves when nobody's looking. Grandad says that's just like you. He is very pleased with that one. He has said it four times today."],
	["ash_hold", "Wren", "An empty cradle with the straps torn, and a groove in the deck pointing at where you live? Absolutely not. I read that out at dinner and Sadie put her fork down. Ines says it's a cargo robot. I say cargo robots don't need straps. Go and look, but take a torch, and tell me first."],
	["hearth_lantern", "Wren", "You met an astronomer! Ask him whether the Lantern has spots. I have a bet with Ines. If it has spots I win her dessert ration for a month, so: it has spots. Please."],
	["wan_door", "Wren", "The archive says the Founders talk about the Nadir like a door, not a grave. 'Past the edge, time folds.' If that's what you're thinking of doing, don't you dare do it without telling me."],
]
var _told: Array = []

func _ready() -> void:
	_volatile = Reach._testing(OS.get_cmdline_user_args())
	if _volatile:
		_mark()
		return
	years = float(Flow.progress("home_years", 0.0))
	_told = Flow.progress("home_told", []).duplicate()
	run = int(Flow.progress("home_run", 1))
	sortie_n = int(Flow.progress("home_sortie", 0))
	_next_msg = int(Flow.progress("home_msg", 0))
	_mark()

func _process(dt: float) -> void:
	if not reach or _ended or reach.finished:
		return
	var sys: ReachSystem = reach.system
	var t := sys.t
	if _last_t >= 0.0 and t > _last_t and t - _last_t < 30.0:
		# The system's clock already runs fast near the Nadir; on top of it,
		# its slowing again, so the cost there is the square of the slowing.
		years += (t - _last_t) * RATE * maxf(sys.dilation, 1.0)
	_last_t = t
	while _next_msg < MESSAGES.size() and years >= float(MESSAGES[_next_msg][0]):
		_held.append(MESSAGES[_next_msg])
		_next_msg += 1
	for st in STORY:
		if not st[0] in _told and Lore.known(st[0]):
			_told.append(st[0])
			_held.append([years, st[1], st[2], st[1] == "Wren"])
			if not _volatile:
				Flow.set_progress("home_told", _told)
	# Messages wait at the relay while you are deep in the well.
	_deliver_in -= dt
	var at_home := _at_hearth()
	var pick := -1
	for i in _held.size():
		if not (_held[i].size() > 3 and _held[i][3]) or at_home:
			pick = i
			break
	if pick >= 0 and sys.dilation < 1.4 and _deliver_in <= 0.0 and not reach.loop.ending:
		var m: Array = _held.pop_at(pick)
		_s_msgs += 1
		transmission.emit(m[1], m[2])
		var hud: ReachHud = reach.hud
		var waiting := "" if _held.is_empty() else "\n\n(%d more waiting at the relay)" % _held.size()
		hud.guide("Message from Home: %s" % m[1], String(m[2]) + waiting, 14.0)
		Sfx.play("comm", -6.0)
		Report.line("HOMECLOCK message %s at %.2f y" % [m[1], years])
		_deliver_in = 16.0
	_save_in -= dt
	if _save_in <= 0.0:
		_save_in = 3.0
		_save()
	if years >= LIMIT:
		_end_run()

## Air left at Home, 0..1.
func air() -> float:
	return clampf(1.0 - years / LIMIT, 0.0, 1.0)

## "12 y 4 m".
static func span(y: float) -> String:
	var whole := int(y)
	return "%d y %d m" % [whole, int((y - whole) * 12.0)]

## Home years a real minute costs now.
func rate_per_minute() -> float:
	var k := maxf((reach.system as ReachSystem).dilation, 1.0)
	return RATE * 60.0 * k * k

## A death costs Home the salvage and the tow.
func died() -> void:
	years += DEATH_YEARS
	_save()

## The sortie is over (air, a death, or the end of a run): its report, for
## the next morning.
func report(cause: String) -> Dictionary:
	sortie_n += 1
	if not _volatile:
		Flow.set_progress("home_sortie", sortie_n)
	var r := {"n": sortie_n, "cost": years - _s_years, "facts": Lore._facts().size() - _s_facts,
		"msgs": _s_msgs, "cause": cause}
	_save()
	return r

## The next morning: show the report and start counting again.
func show_report(r: Dictionary) -> void:
	_last_t = -1.0
	_mark()
	if r.is_empty():
		return
	# The report has the screen first; messages wait their turn.
	_deliver_in = 17.0
	var cost: float = r.cost
	var facts: int = r.facts
	# What the sortie bought for what it cost: new things in the log per
	# Home year.
	var worth := float(facts) / maxf(cost, 0.25)
	var grade := "Wasted" if facts == 0 else ("Costly" if worth < 1.0 else ("Sound" if worth < 2.5 else "Sharp"))
	var how := {"recall": "Air at reserve; she flew you back to Hearth.", "run": "Home's air ran out. The Nadir sent you back to the first morning."}
	var lines := PackedStringArray()
	lines.append(String(how.get(r.cause, "Lost: %s" % r.cause)))
	var salvage := "" if how.has(r.cause) else "  (%d of them the salvage)" % int(DEATH_YEARS)
	lines.append("Cost to Home:  %s%s" % [span(cost), salvage])
	lines.append("New in the log:  %d" % facts)
	if r.msgs > 0:
		lines.append("Messages from Home:  %d" % r.msgs)
	lines.append("Home has %s of air left (%d%%)." % [span(maxf(LIMIT - years, 0.0)), int(air() * 100.0)])
	var best := float(Flow.progress("home_best", -1.0))
	if best >= 0.0:
		lines.append("Your best: finished with %s to spare." % span(LIMIT - best))
	lines.append("")
	lines.append(reach._lead())
	(reach.hud as ReachHud).guide("Sortie %d: %s" % [r.n, grade], "\n".join(lines), 16.0)
	Report.line("HOMECLOCK report sortie %d %s cost %.2f facts %d" % [r.n, grade, cost, facts])

## The end: a record, if it is one.
func finished() -> void:
	if _volatile:
		return
	var best := float(Flow.progress("home_best", -1.0))
	if best < 0.0 or years < best:
		Flow.set_progress("home_best", years)
	_save()

func _mark() -> void:
	_s_years = years
	_s_facts = Lore._facts().size()
	_s_msgs = 0

func _save() -> void:
	if _volatile:
		return
	Flow.set_progress("home_years", years)
	Flow.set_progress("home_msg", _next_msg)

## Home's air is gone. The last messages, then the Nadir takes what you
## know back to the first morning; Home's clock starts again, your log
## does not.
func _end_run() -> void:
	_ended = true
	var hud: ReachHud = reach.hud
	Report.line("HOMECLOCK run %d ended at %.1f years" % [run, years])
	reach.loop.ending = true
	while _held.size() > 0:
		var m: Array = _held.pop_front()
		hud.guide("Message from Home: %s" % m[1], m[2], 9.0)
		Sfx.play("comm", -6.0)
		await get_tree().create_timer(9.5).timeout
	await hud.fade_to(Color(1, 1, 1, 1), 2.0)
	hud.caption("Home's air ran out after %d years. You take the Kestrel down past the Nadir's edge, where time folds back on itself, and come out on the first morning with everything you knew." % int(years), 7.0)
	await get_tree().create_timer(7.5).timeout
	var r := report("run")
	run += 1
	years = 0.0
	_next_msg = 0
	sortie_n = 0
	_told.clear()
	if not _volatile:
		Flow.set_progress("home_told", [])
	Flow.set_progress("home_run", run)
	Flow.set_progress("home_sortie", 0)
	_save()
	_ended = false
	reach.loop.ending = false
	reach.loop.wake("run", r)
