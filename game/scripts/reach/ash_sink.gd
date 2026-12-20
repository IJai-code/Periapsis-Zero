class_name AshSink
extends Node3D
## A pit of loose ash on Ashfall that pulls a walker down (Explorer.sunk):
## slowly while you keep moving, fast if you stand still. Jumping wrenches
## you up a little. Under to the chin, you are gone ("ash"). Seen as a
## funnel of paler ash with slump cracks round it and dull heat in its
## throat (in the ground's own shader) and dust lifting off it; heard as
## a low grinding hiss close to.

static var _all: Array[AshSink] = []

var radius := 6.0

## How far into a pit a point is: 0 outside, 1 at the heart.
static func pull(p: Vector3) -> float:
	var k := 0.0
	for s in _all:
		if is_instance_valid(s) and s.is_inside_tree() and s.is_visible_in_tree():
			var d := p.distance_to(s.global_position)
			if d < s.radius:
				k = maxf(k, 1.0 - d / s.radius)
	return k

## The grains thrown up from the pit (lit with DawnJets' grain material).
var dust: CPUParticles3D

## DawnJets' grain material for these pits' grains, whichever is made first.
static func lend(m: ShaderMaterial) -> void:
	for s: AshSink in _all:
		if s.dust and s.dust.mesh:
			(s.dust.mesh as QuadMesh).material = m

func _enter_tree() -> void:
	_all.append(self)

func _exit_tree() -> void:
	_all.erase(self)

func _ready() -> void:
	# The pit itself is drawn into the ground (planet.gdshader, Planet.set_pits).
	# Grains thrown up where the gas bursts through the ash. There is no
	# air, so nothing drifts: each grain flies a short arc and falls back
	# (Ashfall pulls 4.5 m/s², so a burst of 1 to 2.4 m/s lifts them up to
	# about 60 cm). Lit by the sun as DawnJets' grains are, with their
	# material (DawnJets.lend), so no new shader. They were grey squares
	# rising slowly as if in air (2026-12-19).
	dust = CPUParticles3D.new()
	var g := 4.5
	dust.amount = 70
	dust.lifetime = 2.0 * 2.4 / g
	dust.randomness = 0.5
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(radius * 0.55, 0.05, radius * 0.55)
	dust.direction = Vector3.UP
	dust.spread = 22.0
	dust.gravity = Vector3(0, -g, 0)
	dust.initial_velocity_min = 1.0
	dust.initial_velocity_max = 2.4
	dust.scale_amount_min = 0.05
	dust.scale_amount_max = 0.12
	dust.color_ramp = Fx._ramp([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.9), Color(0.9, 0.9, 0.9, 0.75), Color(0.8, 0.8, 0.8, 0.0)])
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var dq := QuadMesh.new()
	dq.size = Vector2.ONE
	dq.material = DawnJets.grain_mats.get("ashfall")
	dust.mesh = dq
	dust.local_coords = true
	dust.visibility_aabb = AABB(Vector3(-radius, -1, -radius), Vector3(radius * 2, 3, radius * 2))
	add_child(dust)
	var hiss := AudioStreamPlayer3D.new()
	hiss.stream = Explorer._air_stream(false)
	hiss.pitch_scale = 0.45
	hiss.unit_size = radius * 0.6
	hiss.max_distance = radius * 4.0
	hiss.volume_db = -6.0
	hiss.autoplay = true
	add_child(hiss)
